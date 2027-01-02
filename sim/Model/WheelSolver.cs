using System;
using System.Collections.Generic;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Model;

/// <summary>Two parts held together by friction (a brake, the clutch, a differential's plates): they stick, or they slip at the capacity.</summary>
internal sealed class FrictionPair
{
    /// <summary>Relative speed = Row . x over ids 0..4 (wheels FL FR RL RR, engine).</summary>
    public readonly double[] Row = new double[5];
    /// <summary>Static = kinetic capacity. [N m]</summary>
    public double Cap;
    public bool Stuck;
    /// <summary>Motion direction while slipping.</summary>
    public int Dir;
    public bool UsesEngine;
    /// <summary>Friction torque along Row (stuck), or the kinetic value (slipping). [N m]</summary>
    public double Lambda;

    /// <summary>Ready for a new substep; the caller then fills Row.</summary>
    public void Set(double cap, bool stuck, int dir)
    {
        Cap = cap; Stuck = stuck; Dir = dir; Lambda = 0;
        Array.Clear(Row);
    }
}

/// <summary>Speeds, torques and slopes at the start of the substep, over ids 0..4 (wheels FL FR RL RR, engine) or 0..3.</summary>
internal sealed class BlockInputs
{
    public readonly double[] Inertia = new double[5];
    public readonly double[] X = new double[5];       // speeds
    public readonly double[] Tau = new double[5];     // generalised torques (tyre, engine)
    public readonly double[] DTauDx = new double[5];  // diagonal slope
    public readonly double[] DTauDk = new double[4];  // dTau_i / dkappa'_i
    public readonly double[] DTauDq = new double[4];  // dTau_i / dq'_i
    public readonly double[] DQ = new double[4];      // q' increment this step (already solved)
    public readonly double[] Vcx = new double[4];
    public readonly double[] Kappa = new double[4];
    public readonly double[] Re = new double[4], SigmaK = new double[4];
    public double Dt, PivotEps, Theta;
}

/// <summary>The clutch of the driven block, with what the solve needs to know about the engine and the gear.</summary>
internal sealed class ClutchContext(FrictionPair clutch)
{
    public readonly FrictionPair Clutch = clutch;
    public double EngineTorque, Ratio, EtaS, Eta;
}

internal struct BlockResult
{
    public double[] X;      // speeds, ids 0..4
    public double[] Kappa;
    public double ClutchTorque;
}

/// <summary>
/// New spin of the wheels (and the engine, when the clutch holds it to them) and their lagged slip ratios, found together with the
/// friction pairs on them: linearly implicit, with stick and slip (PHYSICS_MODEL §2.2.1). Each undriven wheel is one block, the
/// driven wheels are one. Knows nothing of where torques come from: the parts of the car fill <see cref="Inputs"/> and the pairs.
/// </summary>
internal sealed class WheelSolver
{
    public const int EngineId = 4;

    public readonly BlockInputs Inputs = new();
    /// <summary>The friction pairs of the block to solve next.</summary>
    public readonly List<FrictionPair> Pairs = [];

    private readonly Scratch _scratch = new();
    private readonly List<FrictionPair> _stuck = [];
    private readonly List<double[]> _rows = [];
    private readonly int[] _driven, _drivenAndEngine;
    /// <summary>Part of the gearbox torque that each driven wheel gets.</summary>
    private readonly double _share;

    public WheelSolver(Vehicle car, StepWork w, int[] driven)
    {
        _driven = driven;
        _drivenAndEngine = [.. driven, EngineId];
        _share = 1.0 / driven.Length;
        var b = Inputs;
        for (int i = 0; i < 4; i++)
        {
            b.Inertia[i] = w.SpinInertia[i]; b.Re[i] = w.RollingRadius[i];
            b.SigmaK[i] = car.Spec.TyreAt(i).RelaxationLengthLongM;
        }
        b.Inertia[EngineId] = car.Spec.Engine.InertiaKgM2;
        b.Dt = w.Dt; b.PivotEps = car.Settings.ImplicitPivotEpsilon; b.Theta = car.Settings.WheelSolveTheta;
    }

    /// <summary>Takes over the wheels for a new substep. The engine's values come from <see cref="DrivetrainModel"/>.</summary>
    public void Begin(VehicleState s, StepWork w)
    {
        _scratch.Reset();
        var b = Inputs;
        for (int i = 0; i < 4; i++)
        {
            ref readonly var k = ref w.Wheel[i];
            double re = w.RollingRadius[i];
            b.X[i] = s.WheelSpin[i];
            b.Tau[i] = -re * k.F.Fx + k.F.My;
            b.DTauDx[i] = -re * k.F.DFxDOmega;
            b.DTauDk[i] = -re * k.F.DFxDKappa;
            b.DTauDq[i] = -re * k.F.DFxDQ;
            b.Vcx[i] = k.Vcx;
            b.Kappa[i] = s.SlipKappa[i];
            b.DQ[i] = w.QNew[i] - s.SlipQ[i];
        }
    }

    /// <summary>
    /// Solves one block with the stick/slip rules of §2.2.1 item 2: release checks for STUCK pairs from the step-k
    /// torques, one linearly implicit solve, then for SLIPPING pairs whose relative speed reversed, a re-solve with
    /// that pair constrained, kept only if the required torque is within capacity. The block's pairs are in <see cref="Pairs"/>, the clutch last.
    /// </summary>
    public BlockResult Solve(int[] wheels, ClutchContext? cc, ref long guard)
    {
        var b = Inputs;
        var all = Pairs;
        // The locked block puts the gearbox loss on the engine torque (eta^s T_e), so its clutch multiplier is the torque
        // after losses. The plates carry the torque before them: that is what the rating is compared with (PM §7.12).
        double Held(FrictionPair p, double lambda) => cc != null && ReferenceEquals(p, cc.Clutch) ? lambda - cc.EngineTorque * (1 - cc.EtaS) : lambda;

        // Release checks (stuck pairs, step-k torques), worst first, repeated until consistent.
        while (true)
        {
            var stuck = _stuck;
            stuck.Clear();
            foreach (var p in all) if (p.Stuck) stuck.Add(p);
            if (stuck.Count == 0) break;
            var coords = Coords(wheels, cc != null && cc.Clutch.Stuck);
            var ext = ExternalTorques(all, cc);
            var lam = ExplicitConstraintTorques(b, coords, stuck, ext);
            int worst = -1;
            double worstRatio = 1.0;
            for (int k = 0; k < stuck.Count; k++)
            {
                lam[k] = Held(stuck[k], lam[k]);
                double ratio = stuck[k].Cap > 0 ? Math.Abs(lam[k]) / stuck[k].Cap : (lam[k] != 0 ? double.PositiveInfinity : 0);
                if (ratio > worstRatio) { worstRatio = ratio; worst = k; }
            }
            if (worst < 0) break;
            var rel = stuck[worst];
            rel.Stuck = false;
            rel.Dir = -Math.Sign(lam[worst]); // motion opposes the torque the friction could not supply
        }

        var result = SolveOnce(b, wheels, all, cc, ref guard);

        // Reversal checks for slipping pairs, fixed order.
        foreach (var p in all)
        {
            if (p.Stuck || p.Cap <= 0) continue;
            double relNew = 0;
            for (int j = 0; j < 5; j++) relNew += p.Row[j] * result.X[j];
            bool reversed = p.Dir == 0 || p.Dir * relNew <= 0;
            if (!reversed) continue;
            p.Stuck = true;
            long g2 = guard;
            var trial = SolveOnce(b, wheels, all, cc, ref g2);
            if (Math.Abs(Held(p, p.Lambda)) <= p.Cap)
            {
                result = trial;
                guard = g2;
            }
            else
            {
                p.Stuck = false;
                if (relNew != 0) p.Dir = Math.Sign(relNew);
                result = SolveOnce(b, wheels, all, cc, ref guard); // restore lambdas of the accepted set
            }
        }
        // Slipping pairs record their kinetic torque for telemetry/energy.
        foreach (var p in all)
            if (!p.Stuck) p.Lambda = -p.Cap * p.Dir;
        return result;
    }

    /// <summary>Ids of the block's unknown speeds. Only the driven block can hold the engine.</summary>
    private int[] Coords(int[] wheels, bool withEngine) => withEngine ? _drivenAndEngine : wheels;

    /// <summary>Constant torques this step over ids 0..4: kinetic friction of slipping pairs, slipping clutch.</summary>
    private double[] ExternalTorques(List<FrictionPair> all, ClutchContext? cc)
    {
        var ext = _scratch.Vector(5);
        foreach (var p in all)
        {
            if (p.Stuck) continue;
            double tk = -p.Cap * p.Dir;
            if (p.UsesEngine && cc != null)
            {
                // Slipping clutch: T_cl = Cap*Dir from engine to gearbox; carrier gets eta^s N T_cl split equally (D3, L1).
                double tcl = -tk;
                double etaCl = tcl >= 0 ? cc.Eta : 1.0 / cc.Eta;
                foreach (int i in _driven) ext[i] += _share * etaCl * cc.Ratio * tcl;
                ext[EngineId] -= tcl;
            }
            else
            {
                for (int j = 0; j < 5; j++) ext[j] += p.Row[j] * tk;
            }
        }
        return ext;
    }

    /// <summary>Constraint torques lambda from the step-k accelerations: lambda = -(C M^-1 C^T)^-1 C M^-1 tau.</summary>
    private double[] ExplicitConstraintTorques(BlockInputs b, int[] coords, List<FrictionPair> stuck, double[] ext)
    {
        int n = coords.Length;
        var rows = _rows;
        rows.Clear();
        foreach (var p in stuck) rows.Add(Restrict(p.Row, coords));
        Dense.NullSpace(_scratch, rows, n, out var kept);
        var lam = _scratch.Vector(stuck.Count);
        if (kept.Count == 0) return lam;
        var tau = _scratch.Vector(n);
        for (int a = 0; a < n; a++) tau[a] = b.Tau[coords[a]] + ext[coords[a]];
        int m = kept.Count;
        var cmc = _scratch.Matrix(m, m);
        var rhs = _scratch.Vector(m);
        for (int i = 0; i < m; i++)
        {
            var ri = rows[kept[i]];
            for (int a = 0; a < n; a++) rhs[i] -= ri[a] * tau[a] / b.Inertia[coords[a]];
            for (int j = 0; j < m; j++)
            {
                var rj = rows[kept[j]];
                double sum = 0;
                for (int a = 0; a < n; a++) sum += ri[a] * rj[a] / b.Inertia[coords[a]];
                cmc[i, j] = sum;
            }
        }
        var l = Dense.Solve(_scratch, cmc, rhs);
        for (int i = 0; i < m; i++) lam[kept[i]] = l[i];
        return lam;
    }

    private double[] Restrict(double[] row, int[] coords)
    {
        var r = _scratch.Vector(coords.Length);
        for (int a = 0; a < coords.Length; a++) r[a] = row[coords[a]];
        return r;
    }

    /// <summary>
    /// One linearly implicit solve of the block (§2.2.1 item 1, (I - theta dt J) dz = dt f) with the currently STUCK pairs as velocity
    /// constraints C x = 0, eliminated by a null-space basis N (x = N u). Unknowns z = (u, kappa'); q' is
    /// pre-solved (its equation does not involve the block) and enters through dFx/dq'.
    /// </summary>
    private BlockResult SolveOnce(BlockInputs b, int[] wheels, List<FrictionPair> all, ClutchContext? cc, ref long guard)
    {
        bool engineIn = cc != null && cc.Clutch.Stuck;
        var coords = Coords(wheels, engineIn);
        int n = coords.Length, w = wheels.Length;
        double dt = b.Dt, theta = b.Theta;
        var ext = ExternalTorques(all, cc);
        var stuck = _stuck;
        stuck.Clear();
        foreach (var p in all) if (p.Stuck && (!p.UsesEngine || engineIn)) stuck.Add(p);
        var rows = _rows;
        rows.Clear();
        foreach (var p in stuck) rows.Add(Restrict(p.Row, coords));
        var N = Dense.NullSpace(_scratch, rows, n, out var kept);
        int r = N.GetLength(1);

        var M = _scratch.Matrix(n, n);
        var xk = _scratch.Vector(n);
        var tau0 = _scratch.Vector(n);
        for (int a = 0; a < n; a++)
        {
            int id = coords[a];
            M[a, a] = b.Inertia[id];
            xk[a] = b.X[id];
            tau0[a] = b.Tau[id] + ext[id];
        }
        var Nt = Dense.T(_scratch, N);
        var A = Dense.Mul(_scratch, Dense.Mul(_scratch, Nt, M), N);
        var Ainv = Dense.Inverse(_scratch, A);
        var AinvNt = Dense.Mul(_scratch, Ainv, Nt);
        var uk = Dense.Mul(_scratch, Dense.Mul(_scratch, AinvNt, M), xk);  // mass-weighted projection (plastic impact if a constraint is new)
        var xProj = Dense.Mul(_scratch, N, uk);
        var fu = Dense.Mul(_scratch, AinvNt, tau0);

        double[] slopeX = _scratch.Vector(n);
        double[] slopeK = _scratch.Vector(w);
        for (int a = 0; a < n; a++) slopeX[a] = b.DTauDx[coords[a]];
        for (int j = 0; j < w; j++) slopeK[j] = b.DTauDk[wheels[j]];

        double[] z = [];
        for (int attempt = 0; attempt < 2; attempt++)
        {
            var dxx = _scratch.Matrix(n, n);
            var dxk = _scratch.Matrix(n, w);
            var dxq = _scratch.Matrix(n, w);
            for (int a = 0; a < n; a++) dxx[a, a] = slopeX[a];
            for (int j = 0; j < w; j++) { dxk[j, j] = slopeK[j]; dxq[j, j] = b.DTauDq[wheels[j]]; }
            var Juu = Dense.Mul(_scratch, Dense.Mul(_scratch, AinvNt, dxx), N);
            var Juk = Dense.Mul(_scratch, AinvNt, dxk);
            var Juq = Dense.Mul(_scratch, AinvNt, dxq);
            int dim = r + w;
            var J = _scratch.Matrix(dim, dim);
            var f = _scratch.Vector(dim);
            var dq = _scratch.Vector(w);
            for (int j = 0; j < w; j++) dq[j] = b.DQ[wheels[j]];
            var juqdq = Dense.Mul(_scratch, Juq, dq);
            for (int i = 0; i < r; i++)
            {
                f[i] = fu[i] + theta * juqdq[i];
                for (int k = 0; k < r; k++) J[i, k] = Juu[i, k];
                for (int j = 0; j < w; j++) J[i, r + j] = Juk[i, j];
            }
            for (int j = 0; j < w; j++)
            {
                int id = wheels[j];
                double av = Math.Abs(b.Vcx[id]);
                // tyres.md §4.7: sigma dkappa'/dt = Omega R_e - V_cx - |V_cx| kappa'
                f[r + j] = (xProj[j] * b.Re[id] - b.Vcx[id] - av * b.Kappa[id]) / b.SigmaK[id];
                for (int k = 0; k < r; k++) J[r + j, k] = b.Re[id] / b.SigmaK[id] * N[j, k];
                J[r + j, r + j] = -av / b.SigmaK[id];
            }
            var mat = _scratch.Matrix(dim, dim);
            var rhs = _scratch.Vector(dim);
            for (int i = 0; i < dim; i++)
            {
                rhs[i] = dt * f[i];
                for (int k = 0; k < dim; k++) mat[i, k] = (i == k ? 1.0 : 0.0) - theta * dt * J[i, k];
            }
            z = Dense.SolveFixedOrder(_scratch, mat, rhs, out double minPivot);
            if (minPivot >= b.PivotEps || attempt == 1) break;
            // Pivot guard: drop the positive-slope (unstable) terms for this step and count it.
            guard++;
            for (int a = 0; a < n; a++) slopeX[a] = Math.Min(slopeX[a], 0);
            for (int j = 0; j < w; j++) slopeK[j] = Math.Min(slopeK[j], 0);
        }

        var res = new BlockResult { X = _scratch.Copy(b.X), Kappa = _scratch.Copy(b.Kappa) };
        var uNew = _scratch.Vector(r);
        for (int i = 0; i < r; i++) uNew[i] = uk[i] + z[i];
        var xNew = Dense.Mul(_scratch, N, uNew);
        for (int a = 0; a < n; a++) res.X[coords[a]] = xNew[a];
        var dk = _scratch.Vector(w);
        for (int j = 0; j < w; j++) { dk[j] = z[r + j]; res.Kappa[wheels[j]] = b.Kappa[wheels[j]] + dk[j]; }

        // Constraint torques actually applied: C^T lambda = M (x_{k+1} - x_k)/dt - tau_lin.
        foreach (var p in all) if (p.Stuck) p.Lambda = 0;
        if (kept.Count > 0)
        {
            var resid = _scratch.Vector(n);
            for (int a = 0; a < n; a++)
            {
                double dx = xNew[a] - xk[a];
                double tl = tau0[a] + theta * slopeX[a] * dx;
                if (a < w) tl += theta * (slopeK[a] * dk[a] + b.DTauDq[wheels[a]] * b.DQ[wheels[a]]);
                resid[a] = M[a, a] * dx / dt - tl;
            }
            int m = kept.Count;
            var cmc = _scratch.Matrix(m, m);
            var rr = _scratch.Vector(m);
            for (int i = 0; i < m; i++)
            {
                var ri = rows[kept[i]];
                for (int a = 0; a < n; a++) rr[i] += ri[a] * resid[a] / M[a, a];
                for (int j = 0; j < m; j++)
                {
                    var rj = rows[kept[j]];
                    double sum = 0;
                    for (int a = 0; a < n; a++) sum += ri[a] * rj[a] / M[a, a];
                    cmc[i, j] = sum;
                }
            }
            var lam = Dense.Solve(_scratch, cmc, rr);
            for (int i = 0; i < m; i++) stuck[kept[i]].Lambda = lam[i];
        }

        if (cc != null)
        {
            if (engineIn)
            {
                res.ClutchTorque = -cc.Clutch.Lambda; // engine receives +lambda along the clutch row
            }
            else
            {
                double tcl = cc.Clutch.Cap * cc.Clutch.Dir;
                res.ClutchTorque = tcl;
                // 7d: engine semi-implicit (explicit for a 1-DOF) while the clutch slips.
                res.X[EngineId] = b.X[EngineId] + dt * (cc.EngineTorque - tcl) / b.Inertia[EngineId];
            }
        }
        return res;
    }
}
