using System;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Model;

/// <summary>
/// Engine, clutch, gearbox and differentials on the car (PHYSICS_MODEL §7.9-7.12, docs/research/drivetrain.md, engine.md,
/// differential.md): torques and capacities of the substep, gear changes, limiter and stall. The engine's torque maps are in
/// <see cref="Powertrain.EngineModel"/>; speeds are found by <see cref="WheelSolver"/>.
/// </summary>
internal sealed class DrivetrainModel
{
    private const int EngineId = WheelSolver.EngineId;

    private readonly Vehicle _car;
    private readonly DrivetrainSpec _spec;
    private readonly bool _all;
    /// <summary>Wheels turned by the gearbox, and each of the others (ADR-150).</summary>
    public readonly int[] Driven;
    public readonly int[][] Free;

    /// <summary>The differential of the driven axle; with four-wheel drive the rear one, next to the front one and the centre coupling.</summary>
    private readonly FrictionPair _lsd = new(), _lsdFront = new(), _centre = new();
    private readonly FrictionPair _clutch = new() { UsesEngine = true };
    private readonly ClutchContext _clutchContext;

    // Of the current substep only.
    private bool _pathOpen;
    private double _ratio, _omegaE, _omegaM, _throttleCmd, _engineTorque, _etaS, _clutchTorque;

    public DrivetrainModel(Vehicle car)
    {
        _car = car;
        _spec = car.Spec.Drivetrain;
        _all = _spec.Layout == DriveLayout.All;
        Driven = _all ? [0, 1, 2, 3] : _spec.Layout == DriveLayout.Front ? [0, 1] : [2, 3];
        Free = _all ? [] : _spec.Layout == DriveLayout.Front ? [[2], [3]] : [[0], [1]];
        _clutchContext = new ClutchContext(_clutch);
    }

    /// <summary>The clutch works by itself: the driver aid, or a kart's centrifugal clutch, which has no pedal (ADR-270).</summary>
    private bool SelfClutch => _car.AutoClutch || _spec.CentrifugalClutch;

    public double MeanDriven(double[] w) => _all ? 0.25 * (w[0] + w[1] + w[2] + w[3]) : 0.5 * (w[Driven[0]] + w[Driven[1]]);

    /// <summary>Engine, clutch and differentials of a car placed at <paramref name="speedMs"/> in the state's gear.</summary>
    public void Reset(VehicleState s, double speedMs)
    {
        s.LsdStuck = true;
        s.FrontLsdStuck = s.CentreStuck = _all;
        // Rolling in the direction the gear drives (forward gears V > 0, reverse V < 0): engine turns with the wheels.
        if (s.Gear != 0 && s.Gear * speedMs > 0)
        {
            double re = _car.Spec.TyreAt(Driven[^1]).RollingRadiusM; // gear-to-road speed from the driven R_e (§7.2)
            s.EngineSpeed = _spec.OverallRatio(s.Gear) * speedMs / re;
            s.ClutchStuck = true;
        }
        else
        {
            s.EngineSpeed = _car.Spec.Engine.IdleSpeedRadS;
            s.ClutchStuck = false;
            s.ClutchDir = s.Gear != 0 ? 1 : 0;
        }
    }

    // ---------------------------------------------------------------- substep --

    /// <summary>Torques and capacities at the start of the substep.</summary>
    public void Prepare(VehicleState s, in DriverInputs u, StepWork w, BlockInputs blk)
    {
        var engine = _car.Engine;
        bool shifting = s.ShiftTimer > 0;
        _pathOpen = s.Gear == 0 || shifting || s.Stalled;
        // Reverse: negative ratio. Every use below carries the sign: clutch row and relative speed w_e - N Omega_m, carrier
        // torque eta^s N T_cl (eta^s follows the sign of T_cl, not of N), LSD ramps (reverse drive loads the decel ramp, as
        // on the real cross-pin, differential.md §3).
        double ratio = _ratio = s.Gear != 0 ? _spec.OverallRatio(s.Gear) : 0.0;
        double eta = _spec.Efficiency;
        double omegaE = _omegaE = s.EngineSpeed;
        double omegaM = _omegaM = MeanDriven(s.WheelSpin);
        double cEff = Math.Clamp(u.Clutch, 0, 1);
        if (SelfClutch && !_pathOpen) cEff = Math.Max(cEff, AutoClutchCommand(omegaE));
        double clutchCap = (1 - cEff) * _spec.ClutchCapacityNm;

        _throttleCmd = Math.Max(Math.Clamp(u.Throttle, 0, 1), engine.IdleThrottle(omegaE));
        if (shifting && s.ShiftDirection < 0 && s.Gear > 0)
        {
            // Auto-blip (drivetrain.md §5.1): bang-bang toward the target gear's speed.
            double blip = omegaE < ratio * omegaM - _spec.BlipBandRadS ? 1.0 : 0.0;
            _throttleCmd = Math.Max(blip, engine.IdleThrottle(omegaE));
        }
        // No auto-blip into reverse (selected at a standstill): ignition cut while it engages, as for N -> 1.
        bool cut = s.LimiterCut || (shifting && (s.ShiftDirection > 0 || s.Gear < 0)) || _car.Fuel is { Empty: true };
        var (te, dTe) = s.Stalled ? (0.0, 0.0) : engine.Torque(omegaE, s.ThrottleEff, cut);
        if (w.Hurt != null && te > 0) { te *= w.Hurt.PowerShare; dTe *= w.Hurt.PowerShare; }
        _engineTorque = _car.Diag.EngineTorque = te;

        if (_pathOpen) s.ClutchStuck = false;
        // Diff types (PHYSICS_MODEL §7.9): a spool is the locked limit, T_lock = +inf, so the pair never releases
        // (|lambda| / inf = 0 in the release check); open and 1-/2-way plate diffs are parameter sets of the same law.
        double onAxle = _all ? 0.5 * s.CarrierTorque : s.CarrierTorque;
        double tLock = _spec.DiffType == DiffType.Spool ? double.PositiveInfinity : _spec.LsdPreloadNm + _spec.LsdLockingAccel * Math.Max(onAxle, 0) + _spec.LsdLockingDecel * Math.Max(-onAxle, 0);

        _lsd.Set(tLock, s.LsdStuck, s.LsdDir);
        int dl = Driven[^2], dr = Driven[^1];        // the axle this differential is on: rear, or front with front-wheel drive
        _lsd.Row[dl] = -0.5; _lsd.Row[dr] = 0.5; // relative speed (Omega_RR - Omega_RL)/2; lambda = T_x (L1)
        double lsdRel = 0.5 * (s.WheelSpin[dr] - s.WheelSpin[dl]);
        if (!_lsd.Stuck && lsdRel != 0) _lsd.Dir = Math.Sign(lsdRel);
        _clutch.Set(clutchCap, s.ClutchStuck, s.ClutchDir);
        _clutch.Row[EngineId] = 1;
        double share = _all ? 0.25 : 0.5;
        foreach (int i in Driven) _clutch.Row[i] = -share * ratio;
        if (_all)
        {
            // Front differential and centre coupling: the same friction law as the rear one. The centre sees the whole
            // gearbox torque, each axle half of it. A pulled handbrake frees the centre, as on rally cars (ASSUMED).
            double tc = Math.Abs(s.CarrierTorque);
            _lsdFront.Set(_spec.FrontLsdPreloadNm + 0.5 * _spec.FrontLsdLocking * tc, s.FrontLsdStuck, s.FrontLsdDir);
            _lsdFront.Row[0] = -0.5; _lsdFront.Row[1] = 0.5;
            double fr = 0.5 * (s.WheelSpin[1] - s.WheelSpin[0]);
            if (!_lsdFront.Stuck && fr != 0) _lsdFront.Dir = Math.Sign(fr);
            _centre.Set(u.Handbrake > 0.1 ? 0 : _spec.CentrePreloadNm + _spec.CentreLocking * tc, s.CentreStuck, s.CentreDir);
            _centre.Row[0] = _centre.Row[1] = -0.25; _centre.Row[2] = _centre.Row[3] = 0.25;
            double cr = 0.25 * (s.WheelSpin[2] + s.WheelSpin[3] - s.WheelSpin[0] - s.WheelSpin[1]);
            if (!_centre.Stuck && cr != 0) _centre.Dir = Math.Sign(cr);
        }
        double clutchRel = omegaE - ratio * omegaM;
        if (!_clutch.Stuck && clutchRel != 0) _clutch.Dir = Math.Sign(clutchRel);

        _etaS = te >= 0 ? eta : 1.0 / eta;       // drivetrain.md §3.1 eta^s
        blk.X[EngineId] = omegaE;
        blk.Tau[EngineId] = te * _etaS;          // used only when the engine is in the driven block (clutch stuck)
        blk.DTauDx[EngineId] = dTe * _etaS;
    }

    /// <summary>New spin of all wheels and the engine: each free wheel for itself, then the driven wheels (+ engine when the
    /// clutch is STUCK and the gear path is closed).</summary>
    public void Solve(WheelSolver solver, VehicleState s, StepWork w)
    {
        var d = _car.Diag;
        double[] xNew = w.SpinNew, kNew = w.KappaNew;
        var pairs = solver.Pairs;
        foreach (int[] one in Free)
        {
            int i = one[0];
            pairs.Clear();
            pairs.Add(w.Brakes[i]);
            var res = solver.Solve(one, null, ref s.PivotGuardCount);
            xNew[i] = res.X[i]; kNew[i] = res.Kappa[i];
        }

        pairs.Clear();
        foreach (int i in Driven) pairs.Add(w.Brakes[i]);
        pairs.Add(_lsd);
        if (_all) { pairs.Add(_lsdFront); pairs.Add(_centre); }
        ClutchContext? cc = null;
        if (!_pathOpen)
        {
            pairs.Add(_clutch);
            cc = _clutchContext;
            cc.EngineTorque = _engineTorque; cc.Ratio = _ratio; cc.EtaS = _etaS; cc.Eta = _spec.Efficiency;
        }
        var driven = solver.Solve(Driven, cc, ref s.PivotGuardCount);
        foreach (int i in Driven) { xNew[i] = driven.X[i]; kNew[i] = driven.Kappa[i]; }
        if (_pathOpen)
        {
            _clutchTorque = 0;
            xNew[EngineId] = _omegaE + w.Dt * FreeEngineTorque(s) / _car.Spec.Engine.InertiaKgM2; // D9, explicit (7d)
            if (s.Stalled) xNew[EngineId] = Math.Max(0.0, xNew[EngineId]);
        }
        else
        {
            xNew[EngineId] = driven.X[EngineId];
            _clutchTorque = driven.ClutchTorque;
        }
        d.ClutchTorque = _clutchTorque;
        d.LsdTorque = _lsd.Lambda;
        for (int i = 0; i < 4; i++) d.BrakeTorque[i] = w.Brakes[i].Lambda;
    }

    private double FreeEngineTorque(VehicleState s) => s.Stalled ? _car.Engine.ClosedThrottle(_omegaE).T : _engineTorque;

    /// <summary>Power of the friction pairs, the engine and the driveline loss at the start of the substep (T-NUM-6). [W]</summary>
    public double Power(VehicleState s, StepWork w)
    {
        double p = 0;
        for (int i = 0; i < 4; i++) p += w.Brakes[i].Lambda * s.WheelSpin[i];
        p += _lsd.Lambda * 0.5 * (s.WheelSpin[Driven[^1]] - s.WheelSpin[Driven[^2]]);
        if (_all) p += _lsdFront.Lambda * 0.5 * (s.WheelSpin[1] - s.WheelSpin[0]) + _centre.Lambda * 0.25 * (s.WheelSpin[2] + s.WheelSpin[3] - s.WheelSpin[0] - s.WheelSpin[1]);
        if (_pathOpen)
        {
            p += FreeEngineTorque(s) * _omegaE;
        }
        else if (_clutch.Stuck)
        {
            p += _engineTorque * _etaS * _omegaE; // engine power net of driveline loss (losses folded into T_e,eff)
        }
        else
        {
            p += _engineTorque * _omegaE - _clutchTorque * _omegaE + EtaClutch * _ratio * _clutchTorque * _omegaM;
        }
        return p;
    }

    private double EtaClutch => _clutchTorque >= 0 ? _spec.Efficiency : 1.0 / _spec.Efficiency;

    /// <summary>Writes the solved speeds and what sticks into the state.</summary>
    public void Store(VehicleState s, StepWork w)
    {
        s.LsdStuck = _lsd.Stuck; s.LsdDir = _lsd.Dir;
        if (_all) { s.FrontLsdStuck = _lsdFront.Stuck; s.FrontLsdDir = _lsdFront.Dir; s.CentreStuck = _centre.Stuck; s.CentreDir = _centre.Dir; }
        if (!_pathOpen) { s.ClutchStuck = _clutch.Stuck; s.ClutchDir = _clutch.Dir; }
        // Carrier torque for the LSD capacity; with the clutch stuck the driveline loss is already in T_e,eff.
        s.CarrierTorque = _pathOpen ? 0 : (_clutch.Stuck ? 1.0 : EtaClutch) * _ratio * _clutchTorque;
        s.EngineSpeed = w.SpinNew[EngineId];
    }

    /// <summary>Discrete events after the substep: throttle lag, limiter, stall, restart, end of a gear change.</summary>
    public void Events(VehicleState s, in DriverInputs u, double dt)
    {
        var e = _car.Spec.Engine;
        s.ThrottleEff += (_throttleCmd - s.ThrottleEff) * (1.0 - Math.Exp(-dt / e.ThrottleTimeConstantS)); // E5 exact discrete form
        s.LimiterCut = _omegaE >= e.RevLimitRadS || (s.LimiterCut && _omegaE > e.RevLimitRadS - e.LimiterHysteresisRadS); // E6
        if (!_pathOpen && !s.Stalled && s.ClutchStuck && s.EngineSpeed < e.StallSpeedRadS)
        {
            s.Stalled = true; // engine.md §4.4; engine then decouples (gear path treated as open)
            s.ClutchStuck = false;
        }
        if (s.Stalled && (u.Clutch >= 0.999 || s.Gear == 0))
        {
            s.Stalled = false; // restart (starter not modelled, ASSUMED instant)
            s.EngineSpeed = e.IdleSpeedRadS;
        }
        _car.Diag.ShiftShockEnergy = 0;
        if (s.ShiftTimer > 0)
        {
            s.ShiftTimer -= dt;
            if (s.ShiftTimer <= 1e-12)
            {
                s.ShiftTimer = 0;
                EngageGear(s, u.Clutch);
            }
        }
    }

    // ------------------------------------------------------------- gearbox ----

    /// <summary>
    /// One step of the sequence R(-1) - N(0) - 1 - ... - n. R is taken only from N and only when nearly stopped; otherwise
    /// the request is ignored (no gearbox damage model).
    /// </summary>
    public void RequestShift(VehicleState s, int dir)
    {
        int target = Math.Clamp(s.Gear + dir, DrivetrainSpec.Reverse, _spec.GearCount);
        if (target == s.Gear) return;
        if (target == DrivetrainSpec.Reverse)
        {
            double forwardSpeedMs = (s.OrientationEB.ToMatrix() * Vec3.UnitX).Dot(s.VelocityE);
            // Negated so that a NaN speed also refuses.
            if (!(Math.Abs(forwardSpeedMs) < _spec.ReverseSelectMaxSpeedMs)) return;
        }
        s.Gear = target;
        s.ShiftDirection = dir;
        s.ClutchStuck = false;
        s.ShiftTimer = target == 0 ? 0 : (dir > 0 ? _spec.ShiftTimeUpS : _spec.ShiftTimeDownS);
        if (target == 0) s.ShiftDirection = 0;
    }

    /// <summary>Dog engagement (drivetrain.md §5.2): plastic impact D10 when the clutch is engaged, energy D11 logged.</summary>
    private void EngageGear(VehicleState s, double clutchPedal)
    {
        s.ShiftDirection = 0;
        if (s.Gear == 0 || s.Stalled) return;
        double cEff = Math.Clamp(clutchPedal, 0, 1);
        if (SelfClutch) cEff = Math.Max(cEff, AutoClutchCommand(s.EngineSpeed));
        double n = _spec.OverallRatio(s.Gear);
        double iD = 0, iE = _car.Spec.Engine.InertiaKgM2;
        foreach (int i in Driven) iD += _car.Spec.TyreAt(i).WheelSpinInertiaKgM2;
        double omegaM = MeanDriven(s.WheelSpin);
        if (cEff <= 0)
        {
            double om = (iD * omegaM + n * iE * s.EngineSpeed) / (iD + n * n * iE);
            double dw = s.EngineSpeed - n * omegaM;
            _car.Diag.ShiftShockEnergy = 0.5 * (iE * iD / (iD + n * n * iE)) * dw * dw;
            foreach (int i in Driven) s.WheelSpin[i] += om - omegaM;
            s.EngineSpeed = n * om;
            s.ClutchStuck = true;
        }
        else
        {
            s.ClutchStuck = false;
            s.ClutchDir = Math.Sign(s.EngineSpeed - n * omegaM);
        }
    }

    /// <summary>Auto-clutch command (driver aid): 1 at idle speed falling to 0 at the full-engagement speed.</summary>
    private double AutoClutchCommand(double omegaE)
    {
        var c = _spec;
        if (c.CentrifugalClutch) return 1.0 - Math.Clamp((omegaE - c.CentrifugalStartRadS) / (c.CentrifugalFullRadS - c.CentrifugalStartRadS), 0.0, 1.0);
        double lo = _car.Spec.Engine.IdleSpeedRadS, hi = _car.Settings.AutoClutchFullEngagementRadS;
        return 1.0 - Math.Clamp((omegaE - lo) / (hi - lo), 0.0, 1.0);
    }
}
