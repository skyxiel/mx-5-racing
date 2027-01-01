using System;
using System.Collections.Generic;
using Mx5.Sim.Parameters;
using Mx5.Sim.Powertrain;
using Mx5.Sim.Tyres;

namespace Mx5.Sim.Model;

/// <summary>
/// The stage-1 car: 6-DOF rigid body on four massless corner spring-dampers (PHYSICS_MODEL §4.3), tyre MX5-T1
/// with relaxation states, engine, SADEV gearbox + final drive + clutch + LSD, brakes, kinematic steering.
/// Integration (§2.2, ADR-026 as amended by ADR-030): semi-implicit Euler for the body; linearly implicit
/// per-block update for wheel spin and lagged slips (each undriven wheel one block; the driven wheels + engine one block);
/// stick/slip for brakes, clutch and LSD; penalty contact only.
/// </summary>
public sealed class Vehicle
{
    public CarSpec Spec { get; }
    public SimSettings Settings { get; }
    /// <summary>Front-axle tyre (and the only one when the spec has no rear tyre).</summary>
    public Mx5T1 Tyre { get; }
    /// <summary>Rear-axle tyre (PHYSICS_MODEL §7.2); the same instance as <see cref="Tyre"/> when both axles share one.</summary>
    public Mx5T1 TyreRear { get; }
    /// <summary>The tyre model of corner i (FL, FR, RL, RR).</summary>
    public Mx5T1 TyreAt(int i) => i < 2 ? Tyre : TyreRear;
    public EngineModel Engine { get; }

    public int SubstepsPerTick { get; }
    public double TickDtS { get; }
    /// <summary>Substep dt = tick / N. [s]</summary>
    public double Dt { get; }

    public VehicleState State { get; set; } = new();
    public StepDiagnostics Diag { get; } = new();

    /// <summary>Driver aid (not car physics): automatic clutch at low engine speed. Off unless set.</summary>
    /// <summary>Air drag left by a car close in front (<see cref="Race.Slipstream"/>); 1 = clean air.</summary>
    public double AirShare { get; set; } = 1;
    public bool AutoClutch { get; set; }
    /// <summary>The clutch works by itself: the driver aid, or a kart's centrifugal clutch, which has no pedal (ADR-270).</summary>
    private bool SelfClutch => AutoClutch || Spec.Drivetrain.CentrifugalClutch;
    /// <summary>Flat ground height z_g. [m]</summary>
    public double GroundHeightM
    {
        get => Ground is Road.FlatGround f ? f.HeightM : double.NaN;
        set => Ground = new Road.FlatGround(value);
    }

    /// <summary>Ground under the car (PHYSICS_MODEL §4.4): flat plane by default, or a <see cref="Road.RoadSurface"/>.</summary>
    public Road.IGround Ground { get; set; } = new Road.FlatGround(0);
    /// <summary>
    /// Ground surfaces (PHYSICS_MODEL §4.6): tyre modifiers and roughness per wheel. Null (default) = the reference
    /// surface everywhere, which runs the pre-surface code path unchanged.
    /// </summary>
    public Surface.SurfaceLayer? Surfaces { get; set; }
    /// <summary>Tyre temperature, pressure and wet road (PHYSICS_MODEL §7.17). Null: none of it, bit-identical to before.</summary>
    public TyreConditions? Conditions { get; set; }
    /// <summary>Fuel on board (PHYSICS_MODEL §7.18). Null: none of it, bit-identical to before.</summary>
    public FuelTank? Fuel { get; set; }
    /// <summary>Crumpled bodywork and what it does to the driving (ADR-240). Null: none of it, bit-identical to before.</summary>
    public Crash.CrashDamage? Damage { get; set; }
    /// <summary>The car with the fuel now on board. [kg]</summary>
    public double MassKg => Fuel is null ? Spec.MassKg : Spec.MassKg + Fuel.ExtraMassKg;
    /// <summary>Speed of each contact point along and across its wheel, last substep. [m/s]</summary>
    public double[] ContactVx { get; } = new double[4];
    public double[] ContactVy { get; } = new double[4];
    /// <summary>
    /// False = the PHYSICS_MODEL §4.3 rigid-body configuration (no tyre horizontal forces, wheels free). Test-only;
    /// the game never clears it.
    /// </summary>
    public bool HorizontalTyreForces { get; set; } = true;

    private const int EngineId = 4;

    // Work space of one substep, reused so that driving makes no garbage. Nothing here is state: each substep fills it again.
    private readonly Scratch _w = new();
    private readonly Vec3[] _p = new Vec3[4], _vP = new Vec3[4], _nG = new Vec3[4], _xw = new Vec3[4], _yw = new Vec3[4];
    private readonly TyreSurface[] _sfc = new TyreSurface[4];
    private readonly WheelKin[] _wk = new WheelKin[4];
    private readonly Pair[] _brakes = [new(), new(), new(), new()];
    private readonly Pair _lsd = new(), _clutch = new() { UsesEngine = true };
    private readonly ClutchContext _clutchContext;
    private readonly BlockInputs _blk = new();
    private readonly List<Pair> _pairs = [], _stuck = [];
    private readonly List<double[]> _rows = [];
    // Drive layout (ADR-150): which wheels the gearbox turns, and the others.
    private readonly int[][] _free;
    private readonly int[] _driven, _drivenAndEngine;
    /// <summary>Four-wheel drive only: front differential and centre coupling. The rear differential is <see cref="_lsd"/>.</summary>
    private readonly Pair _lsdFront = new(), _centre = new();
    private readonly bool _all;

    private readonly double[] _cornerMassKg = new double[4];

    public Vehicle(CarSpec spec, SimSettings settings, int tickRateHz = SimInfo.TickRateHz, int substepsPerTick = SimInfo.SubstepsPerTick)
    {
        if (tickRateHz < 1 || substepsPerTick < 1) throw new ArgumentException("Tick rate and substep count must be positive.");
        Spec = spec;
        Settings = settings;
        Tyre = new Mx5T1(spec.Tyre);
        TyreRear = spec.TyreRear is null ? Tyre : new Mx5T1(spec.TyreRear);
        Engine = new EngineModel(spec.Engine);
        SubstepsPerTick = substepsPerTick;
        TickDtS = 1.0 / tickRateHz;
        Dt = TickDtS / substepsPerTick;
        // §2.1: N dt must equal the tick period exactly.
        if (Dt * substepsPerTick != TickDtS)
            throw new ArgumentException($"N = {substepsPerTick} substeps of {Dt} s do not make the tick {TickDtS} s exactly.");
        GroundHeightM = settings.GroundHeightM;
        _clutchContext = new ClutchContext(_clutch);
        _all = spec.Drivetrain.Layout == DriveLayout.All;
        _driven = _all ? [0, 1, 2, 3] : spec.Drivetrain.Layout == DriveLayout.Front ? [0, 1] : [2, 3];
        _drivenAndEngine = [.. _driven, EngineId];
        _free = _all ? [] : spec.Drivetrain.Layout == DriveLayout.Front ? [[2], [3]] : [[0], [1]];
        for (int i = 0; i < 4; i++) _cornerMassKg[i] = spec.Corners[i].StaticLoadN / Units.StandardGravity;
    }

    /// <summary>The wheels the gearbox turns (ids FL 0, FR 1, RL 2, RR 3).</summary>
    public IReadOnlyList<int> DrivenWheels => _driven;
    /// <summary>Speed of the gearbox output seen by the final drive: the mean of the driven wheels. [rad/s]</summary>
    public double DrivenSpeed => MeanDriven(State.WheelSpin);

    private double MeanDriven(double[] w) => _all ? 0.25 * (w[0] + w[1] + w[2] + w[3]) : 0.5 * (w[_driven[0]] + w[_driven[1]]);

    public double SimTimeS => State.StepCount * Dt;

    private static int MainId(in Surface.SurfaceMix m)
    {
        int best = m.I0; double bw = m.W0;
        for (int j = 1; j < m.N; j++) if (m.W(j) > bw) { bw = m.W(j); best = m.Id(j); }
        return best;
    }

    /// <summary>
    /// Mechanical energy of the stored states (T-NUM-3/6/7, T-VD-7): body translation and rotation, gravity,
    /// corner springs and ARBs, wheel and engine spin. Tyre tread deflection is not included (KL). [J]
    /// </summary>
    public double MechanicalEnergyJ(bool includeEngine = true)
    {
        var s = State;
        var sp = Spec;
        double e = 0.5 * MassKg * s.VelocityE.Dot(s.VelocityE)
                   + 0.5 * s.AngularVelocityB.Dot(sp.InertiaB * s.AngularVelocityB)
                   + MassKg * Units.StandardGravity * s.PositionE.Z;
        var R = s.OrientationEB.ToMatrix();
        var delta = new double[4];
        for (int i = 0; i < 4; i++)
        {
            var p = s.PositionE + R * sp.Corners[i].PositionB;
            int hint = s.GroundHint[i];
            var gs = Ground.Sample(p.X, p.Y, ref hint);
            delta[i] = sp.Corners[i].DesignCompressionM + gs.Normal.Z * (gs.Height - p.Z);
            e += sp.Corners[i].SpringEnergy(delta[i]);
            e += 0.5 * sp.TyreAt(i).WheelSpinInertiaKgM2 * s.WheelSpin[i] * s.WheelSpin[i];
        }
        double df = delta[0] - delta[1], dr = delta[2] - delta[3];
        e += 0.5 * sp.ArbFrontNPerM * df * df + 0.5 * sp.ArbRearNPerM * dr * dr;
        if (includeEngine) e += 0.5 * sp.Engine.InertiaKgM2 * s.EngineSpeed * s.EngineSpeed;
        return e;
    }

    // ------------------------------------------------------------------ setup --

    /// <summary>
    /// Places the car at the design pose (corner compressions = delta_0) with the CG above ground point
    /// (x, y), heading yaw (ISO, + = left), moving forward at <paramref name="speedMs"/>
    /// (negative = backwards) in <paramref name="gear"/> (-1 = reverse, 0 = neutral).
    /// <paramref name="groundHint"/>: where on a road that crosses over itself (<see cref="Road.RoadSurface.Layered"/>).
    /// </summary>
    public void Reset(double xE, double yE, double yawRad, double speedMs = 0, int gear = 0, double heightOffsetM = 0, int groundHint = -1)
    {
        SteeringWheelTorqueTickMeanNm = 0;
        Diag.SteeringWheelTorqueNm = 0;
        Diag.KingpinMoment[0] = Diag.KingpinMoment[1] = 0;
        var s = new VehicleState
        {
            OrientationEB = Quat.FromAxisAngle(Vec3.UnitZ, yawRad),
            Gear = Math.Clamp(gear, DrivetrainSpec.Reverse, Spec.Drivetrain.GearCount),
        };
        int hint = groundHint;
        if (groundHint >= 0) Array.Fill(s.GroundHint, groundHint);
        var gs = Ground.Sample(xE, yE, ref hint);
        var n = gs.Normal;
        s.PositionE = new Vec3(xE, yE, gs.Height + Spec.CgHeightM + heightOffsetM);
        s.VelocityE = new Vec3(Math.Cos(yawRad), Math.Sin(yawRad), 0) * speedMs;
        if (n != Vec3.UnitZ)
        {
            // Sloped/banked road: body z along the road normal, body x in the vertical plane of the heading.
            double a = n.X * Math.Cos(yawRad) + n.Y * Math.Sin(yawRad), b = -n.X * Math.Sin(yawRad) + n.Y * Math.Cos(yawRad);
            s.OrientationEB = Quat.FromEuler(yawRad, Math.Atan2(a, n.Z), Math.Asin(Math.Clamp(-b, -1, 1)));
            s.PositionE = new Vec3(xE, yE, gs.Height + heightOffsetM) + n * Spec.CgHeightM;
            s.VelocityE = s.OrientationEB.ToMatrix() * Vec3.UnitX * speedMs;
        }
        double re = Spec.TyreAt(_driven[^1]).RollingRadiusM; // gear-to-road speed from the driven R_e (§7.2)
        for (int i = 0; i < 4; i++)
        {
            s.WheelSpin[i] = speedMs / Spec.TyreAt(i).RollingRadiusM;
            s.BrakeDir[i] = Math.Sign(s.WheelSpin[i]);
        }
        s.LsdStuck = true;
        s.FrontLsdStuck = s.CentreStuck = _all;
        // Rolling in the direction the gear drives (forward gears V > 0, reverse V < 0): engine turns with the wheels.
        if (s.Gear != 0 && s.Gear * speedMs > 0)
        {
            s.EngineSpeed = Spec.Drivetrain.OverallRatio(s.Gear) * speedMs / re;
            s.ClutchStuck = true;
        }
        else
        {
            s.EngineSpeed = Spec.Engine.IdleSpeedRadS;
            s.ClutchStuck = false;
            s.ClutchDir = s.Gear != 0 ? 1 : 0;
        }
        State = s;
        Conditions?.Reset();
    }

    // ------------------------------------------------------------------- tick --

    /// <summary>One outer tick: N substeps with the controls held (zero-order hold, §2.3).</summary>
    public void Tick(in DriverInputs inputs, in TestLoads testLoads = default)
    {
        double sum = 0;
        for (int k = 0; k < SubstepsPerTick; k++)
        {
            Substep(inputs, testLoads, k == 0);
            sum += Diag.SteeringWheelTorqueNm;
        }
        // Force feedback reads one value per tick: the substep mean, not the last substep (steering.md §4.3, anti-alias).
        SteeringWheelTorqueTickMeanNm = sum / SubstepsPerTick;
        Conditions?.Step(this, TickDtS);
        Fuel?.Step(this, TickDtS);
        Damage?.Step(TickDtS);
    }

    /// <summary>Mean over the last tick's substeps of <see cref="StepDiagnostics.SteeringWheelTorqueNm"/> (ISO, + = CCW). [N m]</summary>
    public double SteeringWheelTorqueTickMeanNm { get; private set; }

    /// <summary>One substep (§4.3 step_substep). Headless telemetry at the substep rate uses this; the game uses <see cref="Tick"/>.</summary>
    public void StepSubstep(in DriverInputs inputs, in TestLoads testLoads, bool firstSubstepOfTick) =>
        Substep(inputs, testLoads, firstSubstepOfTick);

    private sealed class Pair
    {
        public readonly double[] Row = new double[5];   // relative speed = Row . x (over ids 0..4)
        public double Cap;                      // static = kinetic capacity [N m]
        public bool Stuck;
        public int Dir;                         // motion direction while slipping
        public bool UsesEngine;
        public double Lambda;                   // friction torque along Row (stuck) or kinetic value (slipping)

        /// <summary>Ready for a new substep; the caller then fills Row.</summary>
        public void Set(double cap, bool stuck, int dir)
        {
            Cap = cap; Stuck = stuck; Dir = dir; Lambda = 0;
            Array.Clear(Row);
        }
    }

    private struct WheelKin
    {
        public double Vcx, Vcy, Vsx;
        public TyreForces F;
    }

    // ---------------------------------------------------------------- substep --

    private void Substep(in DriverInputs u, in TestLoads tl, bool firstSubstep)
    {
        var s = State;
        var sp = Spec;
        var dts = sp.Drivetrain;
        double dt = Dt, g = Units.StandardGravity, mass = MassKg, ie = sp.Engine.InertiaKgM2;
        _w.Reset();
        // Per-axle tyres (§7.2): radius, spin inertia and relaxation lengths per wheel.
        var reW = _w.Vector(4);
        var iwW = _w.Vector(4);
        for (int i = 0; i < 4; i++) { reW[i] = sp.TyreAt(i).RollingRadiusM; iwW[i] = sp.TyreAt(i).WheelSpinInertiaKgM2; }
        var d = Diag;

        // 0. Gear events, first substep only (§2.3).
        if (firstSubstep)
        {
            if (u.GearUp) RequestShift(s, +1);
            else if (u.GearDown) RequestShift(s, -1);
        }

        // 1. Kinematics.
        Mat3 R = s.OrientationEB.ToMatrix();
        Mat3 Rt = R.Transposed();
        Vec3 wB = s.AngularVelocityB;
        double steer = Math.Clamp(u.SteerCmd, -1, 1) * sp.RoadWheelLockRad;
        var wheelAngle = _w.Vector(4);
        WheelAngles(sp, steer, wheelAngle); // per-wheel road-wheel angles (PHYSICS_MODEL §7.4)
        var hurt = Damage is { Any: true, Effect: > 0 } ? Damage : null;
        if (hurt != null) for (int i = 0; i < 4; i++) wheelAngle[i] += hurt.ToeRad[i];
        Vec3[] P = _p, vP = _vP, nG = _nG;
        var delta = _w.Vector(4);
        var deltaDot = _w.Vector(4);
        var sfc = _sfc;
        for (int i = 0; i < 4; i++)
        {
            var r = sp.Corners[i].PositionB;
            P[i] = s.PositionE + R * r;
            vP[i] = s.VelocityE + R * wB.Cross(r);
            // §4.4: ground under the corner point; compression measured along the local normal.
            var gs = Ground.Sample(P[i].X, P[i].Y, ref s.GroundHint[i]);
            sfc[i] = TyreSurface.Reference;
            if (Surfaces != null)
            {
                // §4.6: surface under the corner; roughness adds to the height and tilts the normal (height-field gradient).
                var sc = Surfaces.Query(P[i].X, P[i].Y, gs, sp.TyreAt(i));
                sfc[i] = sc.Tyre;
                d.SurfaceMain[i] = MainId(sc.Mix);
                if (sc.HeightOffsetM != 0 || sc.DhDx != 0 || sc.DhDy != 0)
                {
                    double gx = -gs.Normal.X / gs.Normal.Z + sc.DhDx, gy = -gs.Normal.Y / gs.Normal.Z + sc.DhDy;
                    double nn = Math.Sqrt(gx * gx + gy * gy + 1);
                    gs = gs with { Height = gs.Height + sc.HeightOffsetM, Normal = new Vec3(-gx / nn, -gy / nn, 1 / nn) };
                }
            }
            if (Conditions != null) sfc[i] = Conditions.Apply(i, sfc[i], vP[i].Length, sp.TyreAt(i).RollingResistanceCoeff);
            if (hurt != null && hurt.Bend[i] > 0)
                sfc[i] = sfc[i] with { MuScale = sfc[i].MuScale * hurt.Grip[i], StiffnessScale = sfc[i].StiffnessScale * hurt.Grip[i], RollingResistanceExtra = sfc[i].RollingResistanceExtra + hurt.Drag[i] };
            d.SurfaceMuScale[i] = sfc[i].MuScale;
            nG[i] = gs.Normal;
            d.GroundHeight[i] = gs.Height; d.GroundNormal[i] = gs.Normal; d.Surface[i] = gs.Surface;
            delta[i] = sp.Corners[i].DesignCompressionM + gs.Normal.Z * (gs.Height - P[i].Z);
            deltaDot[i] = -vP[i].Dot(gs.Normal);
            // Steering pushes the inner front wheel down and lifts the outer one: how a kart takes the load off its inner rear
            // wheel, which it must to turn on a solid axle (§7.19). Skipped at zero, so every other car is unchanged bitwise.
            if (i < 2 && sp.SteerJackingArmM != 0) delta[i] += (i == 0 ? 1 : -1) * sp.SteerJackingArmM * Math.Sin(wheelAngle[i]);
        }

        // 3. Corner elements (§4.3 steps 3-4).
        var arb = _w.Vector(4);
        arb[0] = sp.ArbFrontNPerM * (delta[0] - delta[1]); arb[1] = -arb[0];
        arb[2] = sp.ArbRearNPerM * (delta[2] - delta[3]); arb[3] = -arb[2];
        var fn = _w.Vector(4);
        var fSpringCons = _w.Vector(4);
        for (int i = 0; i < 4; i++)
        {
            var c = sp.Corners[i];
            double fk = c.SpringForce(delta[i]);
            fSpringCons[i] = fk + arb[i];
            if (delta[i] <= 0) { fn[i] = 0; d.Contact[i] = false; }
            else
            {
                fn[i] = Math.Max(0, fk + c.DamperForce(deltaDot[i]) + arb[i]);
                d.Contact[i] = fn[i] > 0;
            }
            d.Compression[i] = delta[i]; d.CompressionRate[i] = deltaDot[i]; d.NormalLoad[i] = fn[i];
        }

        // Wheel frames and contact velocities; 4. tyres.
        var wk = _wk;
        Vec3[] xw = _xw, yw = _yw;
        for (int i = 0; i < 4; i++)
        {
            double st = wheelAngle[i];
            d.SteerAngle[i] = st;
            Vec3 hE = R * new Vec3(Math.Cos(st), Math.Sin(st), 0);
            var hz = hE - nG[i] * hE.Dot(nG[i]); // heading projected on the road tangent plane
            double hl = hz.Length;
            xw[i] = hl > 1e-9 ? hz / hl : Vec3.UnitX;
            yw[i] = nG[i].Cross(xw[i]); // y_W = z_W x x_W, z_W = road normal
            wk[i].Vcx = vP[i].Dot(xw[i]);
            wk[i].Vcy = vP[i].Dot(yw[i]);
            wk[i].Vsx = wk[i].Vcx - s.WheelSpin[i] * reW[i];
            ContactVx[i] = wk[i].Vcx; ContactVy[i] = wk[i].Vcy;
            wk[i].F = HorizontalTyreForces
                ? TyreAt(i).Evaluate(fn[i], s.SlipKappa[i], s.SlipQ[i], 0.0, wk[i].Vcx, wk[i].Vcy, wk[i].Vsx, s.WheelSpin[i], _cornerMassKg[i], sfc[i])
                : default;
            d.Fx[i] = wk[i].F.Fx; d.Fy[i] = wk[i].F.Fy; d.Mz[i] = wk[i].F.Mz; d.TyreLoadClamped[i] = wk[i].F.LoadClamped;
            double avx = Math.Abs(wk[i].Vcx);
            d.SlipRatio[i] = avx > 0.1 ? (s.WheelSpin[i] * reW[i] - wk[i].Vcx) / avx : double.NaN;
            d.SlipAngle[i] = avx > 0.1 ? Math.Atan2(-wk[i].Vcy, avx) : double.NaN;
        }
        // 4b. Steering-axis moments and rim torque from the front tyres (§4.5, steering.md §3.2-3.3).
        for (int i = 0; i < 2; i++)
            d.KingpinMoment[i] = SteeringTorque.KingpinMoment(wk[i].F.Mz, wk[i].F.Fx, wk[i].F.Fy, sp.MechanicalTrailM, sp.ScrubRadiusM, i == 0 ? 1 : -1);
        d.SteeringWheelTorqueNm = SteeringTorque.RimTorque(d.KingpinMoment[0], d.KingpinMoment[1], sp.SteeringRatio);

        // 5. Drivetrain and brakes: torques and capacities at step k.
        bool shifting = s.ShiftTimer > 0;
        bool pathOpen = s.Gear == 0 || shifting || s.Stalled;
        // Reverse: negative ratio. Every use below carries the sign: clutch row and relative speed w_e - N Omega_m, carrier
        // torque eta^s N T_cl (eta^s follows the sign of T_cl, not of N), LSD ramps (reverse drive loads the decel ramp, as
        // on the real cross-pin, differential.md §3).
        double ratio = s.Gear != 0 ? dts.OverallRatio(s.Gear) : 0.0;
        double eta = dts.Efficiency;
        double omegaE = s.EngineSpeed;
        double omegaM = MeanDriven(s.WheelSpin);
        double cEff = Math.Clamp(u.Clutch, 0, 1);
        if (SelfClutch && !pathOpen) cEff = Math.Max(cEff, AutoClutchCommand(omegaE));
        double clutchCap = (1 - cEff) * dts.ClutchCapacityNm;

        double uCmd = Math.Max(Math.Clamp(u.Throttle, 0, 1), Engine.IdleThrottle(omegaE));
        if (shifting && s.ShiftDirection < 0 && s.Gear > 0)
        {
            // Auto-blip (drivetrain.md §5.1): bang-bang toward the target gear's speed.
            double blip = omegaE < ratio * omegaM - dts.BlipBandRadS ? 1.0 : 0.0;
            uCmd = Math.Max(blip, Engine.IdleThrottle(omegaE));
        }
        // No auto-blip into reverse (selected at a standstill): ignition cut while it engages, as for N -> 1.
        bool cut = s.LimiterCut || (shifting && (s.ShiftDirection > 0 || s.Gear < 0)) || Fuel is { Empty: true };
        var (te, dTe) = s.Stalled ? (0.0, 0.0) : Engine.Torque(omegaE, s.ThrottleEff, cut);
        if (hurt != null && te > 0) { te *= hurt.PowerShare; dTe *= hurt.PowerShare; }
        d.EngineTorque = te;

        if (pathOpen) s.ClutchStuck = false;
        // Diff types (PHYSICS_MODEL §7.9): a spool is the locked limit, T_lock = +inf, so the pair never releases
        // (|lambda| / inf = 0 in the release check); open and 1-/2-way plate diffs are parameter sets of the same law.
        double onAxle = _all ? 0.5 * s.CarrierTorque : s.CarrierTorque;
        double tLock = dts.DiffType == DiffType.Spool ? double.PositiveInfinity : dts.LsdPreloadNm + dts.LsdLockingAccel * Math.Max(onAxle, 0) + dts.LsdLockingDecel * Math.Max(-onAxle, 0);

        // Friction pairs (fixed order).
        var brakes = _brakes;
        for (int i = 0; i < 4; i++)
        {
            d.EbdLimited[i] = false;
            double cap = Math.Clamp(u.Brake, 0, 1) * sp.BrakeTorqueMaxNm[i];
            // EBD (ADR-036.2, PHYSICS_MODEL §7.13a; behaviour ASSUMED, calibration UNKNOWN): a rear wheel's service-brake
            // torque is limited to what its tyre reacts at the front axle's lagged slip, R_e |F_x0,rear(kappa'_front, F_N)|,
            // so the rear never slips more than the front (steady state). kappa' is the low-passed slip (KL-047 F-2), not raw
            // wheel speed. Off below the cut-out speed (no wheel-speed signal near standstill).
            if (i >= 2 && sp.EbdEnabled && cap > 0 && fn[i] > 0 && Math.Abs(wk[i].Vcx) > sp.EbdCutoutSpeedMs)
            {
                double kf = 0.5 * (s.SlipKappa[0] + s.SlipKappa[1]);
                double fBrake = -TyreAt(i).PureForce(fn[i], kf, false, sfc[i]) * Math.Sign(wk[i].Vcx); // > 0 opposes motion
                double tEbd = reW[i] * Math.Max(0.0, fBrake);
                if (tEbd < cap) { cap = tEbd; d.EbdLimited[i] = true; }
            }
            // ABS (ADR-036.2 stage D; idealised slip regulator, behaviour ASSUMED, calibration UNKNOWN): the brake torque is
            // limited to what the tyre reacts at the target slip kappa_t = f kappa_peak (below the peak, where the force
            // still rises with slip, so the wheel settles there instead of locking). No valve cycling: an upper bound on
            // real ABS performance. Same wheel-speed cut-out as EBD.
            d.AbsLimited[i] = false;
            if (sp.AbsEnabled && cap > 0 && fn[i] > 0 && Math.Abs(wk[i].Vcx) > sp.EbdCutoutSpeedMs)
            {
                var ty = TyreAt(i);
                // The peak moves to much higher slip on loose ground, so the target follows it, up to the limit a real ABS
                // allows: it never lets a wheel near lock-up, which is why it stops longer than locked wheels on gravel.
                double kt = Math.Min(sp.AbsTargetSlipFraction * ty.PeakSlipRatioOn(sfc[i]), sp.AbsTargetSlipMax);
                double tAbs = reW[i] * Math.Abs(ty.PureForce(fn[i], kt, false, sfc[i]));
                // Past the peak the force falls with slip and the wheel would run on to lock-up, so the ABS lets go of it.
                double kRelease = kt / sp.AbsTargetSlipFraction, kNow = Math.Abs(s.SlipKappa[i]);
                if (kNow > kRelease) tAbs *= kRelease / kNow;
                if (tAbs < cap) { cap = tAbs; d.AbsLimited[i] = true; }
            }
            // Handbrake (PHYSICS_MODEL §7.13): its own hydraulic line on the rear calipers, added after the EBD and ABS
            // limits because it bypasses both valves. Skipped at zero so a car without one is unchanged bitwise.
            if (i >= 2 && sp.HandbrakeTorqueMaxNm != 0 && u.Handbrake != 0)
                cap += Math.Clamp(u.Handbrake, 0, 1) * sp.HandbrakeTorqueMaxNm;
            brakes[i].Set(cap, s.BrakeStuck[i], s.BrakeDir[i]);
            brakes[i].Row[i] = 1;
            if (!brakes[i].Stuck && s.WheelSpin[i] != 0) brakes[i].Dir = Math.Sign(s.WheelSpin[i]);
        }
        var lsd = _lsd;
        lsd.Set(tLock, s.LsdStuck, s.LsdDir);
        int dl = _driven[^2], dr = _driven[^1];      // the axle this differential is on: rear, or front with front-wheel drive
        lsd.Row[dl] = -0.5; lsd.Row[dr] = 0.5; // relative speed (Omega_RR - Omega_RL)/2; lambda = T_x (L1)
        double lsdRel = 0.5 * (s.WheelSpin[dr] - s.WheelSpin[dl]);
        if (!lsd.Stuck && lsdRel != 0) lsd.Dir = Math.Sign(lsdRel);
        var clutch = _clutch;
        clutch.Set(clutchCap, s.ClutchStuck, s.ClutchDir);
        clutch.Row[EngineId] = 1;
        double share = _all ? 0.25 : 0.5;
        foreach (int i in _driven) clutch.Row[i] = -share * ratio;
        if (_all)
        {
            // Front differential and centre coupling: the same friction law as the rear one. The centre sees the whole
            // gearbox torque, each axle half of it. A pulled handbrake frees the centre, as on rally cars (ASSUMED).
            double tc = Math.Abs(s.CarrierTorque);
            _lsdFront.Set(dts.FrontLsdPreloadNm + 0.5 * dts.FrontLsdLocking * tc, s.FrontLsdStuck, s.FrontLsdDir);
            _lsdFront.Row[0] = -0.5; _lsdFront.Row[1] = 0.5;
            double fr = 0.5 * (s.WheelSpin[1] - s.WheelSpin[0]);
            if (!_lsdFront.Stuck && fr != 0) _lsdFront.Dir = Math.Sign(fr);
            _centre.Set(u.Handbrake > 0.1 ? 0 : dts.CentrePreloadNm + dts.CentreLocking * tc, s.CentreStuck, s.CentreDir);
            _centre.Row[0] = _centre.Row[1] = -0.25; _centre.Row[2] = _centre.Row[3] = 0.25;
            double cr = 0.25 * (s.WheelSpin[2] + s.WheelSpin[3] - s.WheelSpin[0] - s.WheelSpin[1]);
            if (!_centre.Stuck && cr != 0) _centre.Dir = Math.Sign(cr);
        }
        double clutchRel = omegaE - ratio * omegaM;
        if (!clutch.Stuck && clutchRel != 0) clutch.Dir = Math.Sign(clutchRel);

        // Generalised torques at step k and their slopes, over ids 0..4.
        var blk = _blk;
        for (int i = 0; i < 4; i++)
        {
            blk.Inertia[i] = iwW[i]; blk.X[i] = s.WheelSpin[i]; blk.Re[i] = reW[i];
            blk.SigmaK[i] = sp.TyreAt(i).RelaxationLengthLongM;
        }
        blk.Inertia[EngineId] = ie; blk.X[EngineId] = omegaE;
        blk.Dt = dt; blk.PivotEps = Settings.ImplicitPivotEpsilon;
        for (int i = 0; i < 4; i++)
        {
            blk.Tau[i] = -reW[i] * wk[i].F.Fx + wk[i].F.My;
            blk.DTauDx[i] = -reW[i] * wk[i].F.DFxDOmega;
            blk.DTauDk[i] = -reW[i] * wk[i].F.DFxDKappa;
            blk.DTauDq[i] = -reW[i] * wk[i].F.DFxDQ;
            blk.Vcx[i] = wk[i].Vcx;
            blk.Kappa[i] = s.SlipKappa[i];
        }
        double etaS = te >= 0 ? eta : 1.0 / eta; // drivetrain.md §3.1 eta^s
        blk.Tau[EngineId] = te * etaS;            // used only when the engine is in the rear block (clutch stuck)
        blk.DTauDx[EngineId] = dTe * etaS;

        // q' (lagged tan alpha) is decoupled from the block: exact linearly implicit scalar update (tyres.md §4.7).
        var qNew = _w.Vector(4);
        for (int i = 0; i < 4; i++)
        {
            qNew[i] = Tyres.TyreLag.StepQ(s.SlipQ[i], dt, wk[i].Vcx, wk[i].Vcy, sp.TyreAt(i).RelaxationLengthLatM);
            blk.DQ[i] = qNew[i] - s.SlipQ[i];
        }

        // 7b/7c. Undriven wheels.
        var xNew = _w.Copy(blk.X);
        var kNew = _w.Copy(blk.Kappa);
        foreach (int[] one in _free)
        {
            int i = one[0];
            _pairs.Clear();
            _pairs.Add(brakes[i]);
            var res = SolveWithStickSlip(blk, one, null, ref s.PivotGuardCount);
            xNew[i] = res.X[i]; kNew[i] = res.Kappa[i];
        }

        // Driven block: the driven wheels (+ engine when the clutch is STUCK and the gear path is closed).
        double tCl;
        {
            _pairs.Clear();
            foreach (int i in _driven) _pairs.Add(brakes[i]);
            _pairs.Add(lsd);
            if (_all) { _pairs.Add(_lsdFront); _pairs.Add(_centre); }
            ClutchContext? cc = null;
            if (!pathOpen)
            {
                _pairs.Add(clutch);
                cc = _clutchContext;
                cc.EngineTorque = te; cc.Ratio = ratio; cc.EtaS = etaS; cc.Eta = eta;
            }
            var res = SolveWithStickSlip(blk, _driven, cc, ref s.PivotGuardCount);
            foreach (int i in _driven) { xNew[i] = res.X[i]; kNew[i] = res.Kappa[i]; }
            if (pathOpen)
            {
                tCl = 0;
                double teOpen = s.Stalled ? Engine.ClosedThrottle(omegaE).T : te;
                xNew[EngineId] = omegaE + dt * teOpen / ie; // D9, explicit (7d)
                if (s.Stalled) xNew[EngineId] = Math.Max(0.0, xNew[EngineId]);
            }
            else
            {
                xNew[EngineId] = res.X[EngineId];
                tCl = res.ClutchTorque;
            }
        }
        d.ClutchTorque = tCl;
        d.LsdTorque = lsd.Lambda;
        for (int i = 0; i < 4; i++) d.BrakeTorque[i] = brakes[i].Lambda;

        // 6a. Carcass damper force seen by the body (ADR-036.1): the damper term at the SOLVED tread rate,
        // c_xd sigma (kappa'_{k+1} - kappa'_k)/dt = start value + c_xd (R dOmega - |V_cx| dkappa'), instead of the
        // start-of-step value. The body speed is updated after the wheel block, so the start-of-step value carries a slip
        // speed jump of a dt every substep (first-order bias c_xd a dt; T-NUM-2 braking 0.009 % -> 0.21 % without this).
        // Zero in steady state like the damper itself; not applied when the force was scaled back to the friction limit.
        var fxBody = _w.Vector(4);
        for (int i = 0; i < 4; i++)
        {
            fxBody[i] = wk[i].F.Fx;
            if (wk[i].F.ScaledBack || fn[i] <= 0) continue;
            var ts = sp.TyreAt(i);
            double cxd = wk[i].F.DFxDOmega / ts.RollingRadiusM;
            fxBody[i] += wk[i].F.DFxDOmega * (xNew[i] - blk.X[i]) - cxd * Math.Abs(wk[i].Vcx) * (kNew[i] - blk.Kappa[i]);
        }

        // 6. Assemble body forces and moments (step k).
        var fE = new Vec3(0, 0, -mass * g) + tl.ForceE;
        var mB = tl.MomentB;
        bool anchor = tl.AnchorEnabled;
        if (anchor && !s.AnchorSet)
        {
            for (int i = 0; i < 4; i++) s.AnchorPoints[i] = new Vec3(P[i].X, P[i].Y, 0);
            s.AnchorSet = true;
        }
        if (!anchor) s.AnchorSet = false;
        double pNc = tl.ForceE.Dot(s.VelocityE) + tl.MomentB.Dot(wB);
        for (int i = 0; i < 4; i++)
        {
            var fi = nG[i] * fn[i] + xw[i] * fxBody[i] + yw[i] * wk[i].F.Fy;
            if (anchor)
            {
                var dxy = new Vec3(P[i].X - s.AnchorPoints[i].X, P[i].Y - s.AnchorPoints[i].Y, 0);
                var vxy = new Vec3(vP[i].X, vP[i].Y, 0);
                fi += -Settings.AnchorStiffnessNPerM * dxy - Settings.AnchorDampingNsPerM * vxy;
            }
            fE += fi;
            var mzE = nG[i] * wk[i].F.Mz;
            mB += sp.Corners[i].PositionB.Cross(Rt * fi) + Rt * mzE;
            // Non-conservative power at step k (T-NUM-6): everything except the corner springs/ARB.
            var fiNc = fi - nG[i] * (delta[i] > 0 ? fSpringCons[i] : 0);
            pNc += fiNc.Dot(vP[i]) + mzE.Dot(R * wB);
        }
        // Aero drag (PHYSICS_MODEL §7.7, ADR-034 item 3, KL-046): F = -1/2 rho CdA |v_x| v_x along x_B, no wind, no lift.
        // Applied at DragHeightAboveCgM above the CG (DB aero.drag_application_height); rho from the sim settings.
        d.AeroDragN = 0;
        if (sp.Aero.DragAreaM2 > 0)
        {
            var vB = Rt * s.VelocityE;
            var rD = new Vec3(0, 0, sp.Aero.DragHeightAboveCgM);
            var fD = new Vec3(DragForceN(sp.Aero.DragAreaM2, Settings.AirDensityKgM3, vB.X) * AirShare * (hurt?.AirDrag ?? 1), 0, 0);
            fE += R * fD;
            mB += rD.Cross(fD);
            pNc += fD.Dot(vB + wB.Cross(rD));
            d.AeroDragN = fD.X;
        }
        // Downforce of each axle (ADR-150): 1/2 rho CzA v_x^2 along -z_B at the axle, height of the CG. Null without wings.
        if (sp.Aero.LiftAreaFrontM2 != 0 || sp.Aero.LiftAreaRearM2 != 0)
        {
            double vx = (Rt * s.VelocityE).X, q = 0.5 * Settings.AirDensityKgM3 * vx * vx;
            double zf = -q * sp.Aero.LiftAreaFrontM2 * (hurt?.FrontLift ?? 1), zr = -q * sp.Aero.LiftAreaRearM2 * (hurt?.RearLift ?? 1);
            var fZ = new Vec3(0, 0, zf + zr);
            var mZ = new Vec3(0, sp.CgToRearAxleM * zr - sp.CgToFrontAxleM * zf, 0);
            fE += R * fZ;
            mB += mZ;
            pNc += (R * fZ).Dot(s.VelocityE) + mZ.Dot(wB);
        }
        d.AccelerationE = fE / mass;
        d.MomentB = mB;
        d.TestLoadsActive = tl.Active;
        d.TestAnchorActive = anchor;

        // Wheel/engine side power at step k: tyre reaction, rolling resistance, engine, friction pairs, efficiency loss.
        for (int i = 0; i < 4; i++) pNc += s.WheelSpin[i] * (-reW[i] * fxBody[i] + wk[i].F.My);
        pNc += WorkOfPairs(brakes, lsd, clutch, s, pathOpen, te, etaS, ratio, tCl, omegaE, omegaM, eta);

        // 7a. Semi-implicit Euler for the body.
        var vNew = s.VelocityE + dt * fE / mass;
        var iB = sp.InertiaB;
        var wNew = wB + dt * (iB.Inverse() * (mB - wB.Cross(iB * wB)));
        s.VelocityE = vNew;
        s.AngularVelocityB = wNew;
        s.PositionE += dt * vNew;
        s.OrientationEB = (s.OrientationEB * Quat.ExpPure(0.5 * dt * wNew)).Normalized();

        // Low-speed deflection limit (numerical treatment, see SimSettings).
        if (Settings.TyreLowSpeedDeflectionLimit)
        {
            for (int i = 0; i < 4; i++)
            {
                var (kl, ql) = TyreAt(i).LowSpeedDeflectionLimits(fn[i], wk[i].Vcx, sfc[i]);
                kNew[i] = Math.Clamp(kNew[i], -kl, kl);
                qNew[i] = Math.Clamp(qNew[i], -ql, ql);
            }
        }

        // 7b-d results.
        for (int i = 0; i < 4; i++)
        {
            s.WheelSpin[i] = xNew[i];
            s.SlipKappa[i] = kNew[i];
            s.SlipQ[i] = qNew[i];
            s.WheelAngle[i] = WrapAngle(s.WheelAngle[i] + dt * xNew[i]);
            s.BrakeStuck[i] = brakes[i].Stuck;
            s.BrakeDir[i] = brakes[i].Dir;
        }
        s.LsdStuck = lsd.Stuck; s.LsdDir = lsd.Dir;
        if (_all) { s.FrontLsdStuck = _lsdFront.Stuck; s.FrontLsdDir = _lsdFront.Dir; s.CentreStuck = _centre.Stuck; s.CentreDir = _centre.Dir; }
        if (!pathOpen) { s.ClutchStuck = clutch.Stuck; s.ClutchDir = clutch.Dir; }
        // Carrier torque for the LSD capacity; with the clutch stuck the driveline loss is already in T_e,eff.
        s.CarrierTorque = pathOpen ? 0 : (clutch.Stuck ? 1.0 : (tCl >= 0 ? eta : 1.0 / eta)) * ratio * tCl;
        s.EngineSpeed = xNew[EngineId];
        d.NonConservativePowerW = pNc;

        // 8. Post-step discrete events.
        s.ThrottleEff += (uCmd - s.ThrottleEff) * (1.0 - Math.Exp(-dt / sp.Engine.ThrottleTimeConstantS)); // E5 exact discrete form
        s.LimiterCut = omegaE >= sp.Engine.RevLimitRadS || (s.LimiterCut && omegaE > sp.Engine.RevLimitRadS - sp.Engine.LimiterHysteresisRadS); // E6
        if (!pathOpen && !s.Stalled && s.ClutchStuck && s.EngineSpeed < sp.Engine.StallSpeedRadS)
        {
            s.Stalled = true; // engine.md §4.4; engine then decouples (gear path treated as open)
            s.ClutchStuck = false;
        }
        if (s.Stalled && (u.Clutch >= 0.999 || s.Gear == 0))
        {
            s.Stalled = false; // restart (starter not modelled, ASSUMED instant)
            s.EngineSpeed = sp.Engine.IdleSpeedRadS;
        }
        d.ShiftShockEnergy = 0;
        if (s.ShiftTimer > 0)
        {
            s.ShiftTimer -= dt;
            if (s.ShiftTimer <= 1e-12)
            {
                s.ShiftTimer = 0;
                EngageGear(s, u.Clutch);
            }
        }
        s.StepCount++;
    }

    private double WorkOfPairs(Pair[] brakes, Pair lsd, Pair clutch, VehicleState s, bool pathOpen, double te, double etaS,
        double ratio, double tCl, double omegaE, double omegaM, double eta)
    {
        double p = 0;
        for (int i = 0; i < 4; i++) p += brakes[i].Lambda * s.WheelSpin[i];
        p += lsd.Lambda * 0.5 * (s.WheelSpin[_driven[^1]] - s.WheelSpin[_driven[^2]]);
        if (_all) p += _lsdFront.Lambda * 0.5 * (s.WheelSpin[1] - s.WheelSpin[0]) + _centre.Lambda * 0.25 * (s.WheelSpin[2] + s.WheelSpin[3] - s.WheelSpin[0] - s.WheelSpin[1]);
        if (pathOpen)
        {
            p += (s.Stalled ? Engine.ClosedThrottle(omegaE).T : te) * omegaE;
        }
        else if (clutch.Stuck)
        {
            p += te * etaS * omegaE; // engine power net of driveline loss (losses folded into T_e,eff)
        }
        else
        {
            double etaCl = tCl >= 0 ? eta : 1.0 / eta;
            p += te * omegaE - tCl * omegaE + etaCl * ratio * tCl * omegaM;
        }
        return p;
    }

    // ------------------------------------------------------------- gearbox ----

    /// <summary>
    /// One step of the sequence R(-1) - N(0) - 1 - ... - n. R is taken only from N and only when nearly stopped; otherwise
    /// the request is ignored (no gearbox damage model).
    /// </summary>
    private void RequestShift(VehicleState s, int dir)
    {
        int target = Math.Clamp(s.Gear + dir, DrivetrainSpec.Reverse, Spec.Drivetrain.GearCount);
        if (target == s.Gear) return;
        if (target == DrivetrainSpec.Reverse)
        {
            double forwardSpeedMs = (s.OrientationEB.ToMatrix() * Vec3.UnitX).Dot(s.VelocityE);
            // Negated so that a NaN speed also refuses.
            if (!(Math.Abs(forwardSpeedMs) < Spec.Drivetrain.ReverseSelectMaxSpeedMs)) return;
        }
        s.Gear = target;
        s.ShiftDirection = dir;
        s.ClutchStuck = false;
        s.ShiftTimer = target == 0 ? 0 : (dir > 0 ? Spec.Drivetrain.ShiftTimeUpS : Spec.Drivetrain.ShiftTimeDownS);
        if (target == 0) s.ShiftDirection = 0;
    }

    /// <summary>Dog engagement (drivetrain.md §5.2): plastic impact D10 when the clutch is engaged, energy D11 logged.</summary>
    private void EngageGear(VehicleState s, double clutchPedal)
    {
        s.ShiftDirection = 0;
        if (s.Gear == 0 || s.Stalled) return;
        double cEff = Math.Clamp(clutchPedal, 0, 1);
        if (SelfClutch) cEff = Math.Max(cEff, AutoClutchCommand(s.EngineSpeed));
        double n = Spec.Drivetrain.OverallRatio(s.Gear);
        double iD = 0, iE = Spec.Engine.InertiaKgM2;
        foreach (int i in _driven) iD += Spec.TyreAt(i).WheelSpinInertiaKgM2;
        double omegaM = MeanDriven(s.WheelSpin);
        if (cEff <= 0)
        {
            double om = (iD * omegaM + n * iE * s.EngineSpeed) / (iD + n * n * iE);
            double dw = s.EngineSpeed - n * omegaM;
            Diag.ShiftShockEnergy = 0.5 * (iE * iD / (iD + n * n * iE)) * dw * dw;
            foreach (int i in _driven) s.WheelSpin[i] += om - omegaM;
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
    public double AutoClutchCommand(double omegaE)
    {
        var c = Spec.Drivetrain;
        if (c.CentrifugalClutch) return 1.0 - Math.Clamp((omegaE - c.CentrifugalStartRadS) / (c.CentrifugalFullRadS - c.CentrifugalStartRadS), 0.0, 1.0);
        double lo = Spec.Engine.IdleSpeedRadS, hi = Settings.AutoClutchFullEngagementRadS;
        return 1.0 - Math.Clamp((omegaE - lo) / (hi - lo), 0.0, 1.0);
    }

    private static double WrapAngle(double a)
    {
        a = Math.IEEERemainder(a, 2 * Math.PI);
        return a <= -Math.PI ? a + 2 * Math.PI : a;
    }

    // ------------------------------------------------------ implicit blocks ---

    private sealed class BlockInputs
    {
        public double[] Inertia = new double[5];
        public double[] X = new double[5];       // speeds at step k
        public double[] Tau = new double[5];     // generalised torques at step k (tyre, engine)
        public double[] DTauDx = new double[5];  // diagonal slope
        public double[] DTauDk = new double[4];  // dTau_i / dkappa'_i
        public double[] DTauDq = new double[4];  // dTau_i / dq'_i
        public double[] DQ = new double[4];      // q' increment this step (already solved)
        public double[] Vcx = new double[4];
        public double[] Kappa = new double[4];
        public double[] Re = new double[4], SigmaK = new double[4];
        public double Dt, PivotEps;
    }

    private sealed class ClutchContext(Pair clutch)
    {
        public readonly Pair Clutch = clutch;
        public double EngineTorque, Ratio, EtaS, Eta;
    }

    private struct BlockResult
    {
        public double[] X;      // speeds, ids 0..4
        public double[] Kappa;
        public double ClutchTorque;
    }

    /// <summary>
    /// Solves one block with the stick/slip rules of §2.2.1 item 2: release checks for STUCK pairs from the step-k
    /// torques, one linearly implicit solve, then for SLIPPING pairs whose relative speed reversed, a re-solve with
    /// that pair constrained, kept only if the required torque is within capacity. The block's pairs are in _pairs, the clutch last.
    /// </summary>
    private BlockResult SolveWithStickSlip(BlockInputs b, int[] wheels, ClutchContext? cc, ref long guard)
    {
        var all = _pairs;
        // The locked block puts the gearbox loss on the engine torque (eta^s T_e), so its clutch multiplier is the torque
        // after losses. The plates carry the torque before them: that is what the rating is compared with (PM §7.12).
        double Held(Pair p, double lambda) => cc != null && ReferenceEquals(p, cc.Clutch) ? lambda - cc.EngineTorque * (1 - cc.EtaS) : lambda;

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
    private double[] ExternalTorques(List<Pair> all, ClutchContext? cc)
    {
        var ext = _w.Vector(5);
        foreach (var p in all)
        {
            if (p.Stuck) continue;
            double tk = -p.Cap * p.Dir;
            if (p.UsesEngine && cc != null)
            {
                // Slipping clutch: T_cl = Cap*Dir from engine to gearbox; carrier gets eta^s N T_cl split equally (D3, L1).
                double tcl = -tk;
                double etaCl = tcl >= 0 ? cc.Eta : 1.0 / cc.Eta;
                double share = _all ? 0.25 : 0.5;
                foreach (int i in _driven) ext[i] += share * etaCl * cc.Ratio * tcl;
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
    private double[] ExplicitConstraintTorques(BlockInputs b, int[] coords, List<Pair> stuck, double[] ext)
    {
        int n = coords.Length;
        var rows = _rows;
        rows.Clear();
        foreach (var p in stuck) rows.Add(Restrict(p.Row, coords));
        Dense.NullSpace(_w, rows, n, out var kept);
        var lam = _w.Vector(stuck.Count);
        if (kept.Count == 0) return lam;
        var tau = _w.Vector(n);
        for (int a = 0; a < n; a++) tau[a] = b.Tau[coords[a]] + ext[coords[a]];
        int m = kept.Count;
        var cmc = _w.Matrix(m, m);
        var rhs = _w.Vector(m);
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
        var l = Dense.Solve(_w, cmc, rhs);
        for (int i = 0; i < m; i++) lam[kept[i]] = l[i];
        return lam;
    }

    private double[] Restrict(double[] row, int[] coords)
    {
        var r = _w.Vector(coords.Length);
        for (int a = 0; a < coords.Length; a++) r[a] = row[coords[a]];
        return r;
    }

    /// <summary>
    /// One linearly implicit solve of the block (§2.2.1 item 1) with the currently STUCK pairs as velocity
    /// constraints C x = 0, eliminated by a null-space basis N (x = N u). Unknowns z = (u, kappa'); q' is
    /// pre-solved (its equation does not involve the block) and enters through dFx/dq'.
    /// </summary>
    private BlockResult SolveOnce(BlockInputs b, int[] wheels, List<Pair> all, ClutchContext? cc, ref long guard)
    {
        bool engineIn = cc != null && cc.Clutch.Stuck;
        var coords = Coords(wheels, engineIn);
        int n = coords.Length, w = wheels.Length;
        double dt = b.Dt;
        var ext = ExternalTorques(all, cc);
        var stuck = _stuck;
        stuck.Clear();
        foreach (var p in all) if (p.Stuck && (!p.UsesEngine || engineIn)) stuck.Add(p);
        var rows = _rows;
        rows.Clear();
        foreach (var p in stuck) rows.Add(Restrict(p.Row, coords));
        var N = Dense.NullSpace(_w, rows, n, out var kept);
        int r = N.GetLength(1);

        var M = _w.Matrix(n, n);
        var xk = _w.Vector(n);
        var tau0 = _w.Vector(n);
        for (int a = 0; a < n; a++)
        {
            int id = coords[a];
            M[a, a] = b.Inertia[id];
            xk[a] = b.X[id];
            tau0[a] = b.Tau[id] + ext[id];
        }
        var Nt = Dense.T(_w, N);
        var A = Dense.Mul(_w, Dense.Mul(_w, Nt, M), N);
        var Ainv = Dense.Inverse(_w, A);
        var AinvNt = Dense.Mul(_w, Ainv, Nt);
        var uk = Dense.Mul(_w, Dense.Mul(_w, AinvNt, M), xk);  // mass-weighted projection (plastic impact if a constraint is new)
        var xProj = Dense.Mul(_w, N, uk);
        var fu = Dense.Mul(_w, AinvNt, tau0);

        double[] slopeX = _w.Vector(n);
        double[] slopeK = _w.Vector(w);
        for (int a = 0; a < n; a++) slopeX[a] = b.DTauDx[coords[a]];
        for (int j = 0; j < w; j++) slopeK[j] = b.DTauDk[wheels[j]];

        double[] z = [];
        for (int attempt = 0; attempt < 2; attempt++)
        {
            var dxx = _w.Matrix(n, n);
            var dxk = _w.Matrix(n, w);
            var dxq = _w.Matrix(n, w);
            for (int a = 0; a < n; a++) dxx[a, a] = slopeX[a];
            for (int j = 0; j < w; j++) { dxk[j, j] = slopeK[j]; dxq[j, j] = b.DTauDq[wheels[j]]; }
            var Juu = Dense.Mul(_w, Dense.Mul(_w, AinvNt, dxx), N);
            var Juk = Dense.Mul(_w, AinvNt, dxk);
            var Juq = Dense.Mul(_w, AinvNt, dxq);
            int dim = r + w;
            var J = _w.Matrix(dim, dim);
            var f = _w.Vector(dim);
            var dq = _w.Vector(w);
            for (int j = 0; j < w; j++) dq[j] = b.DQ[wheels[j]];
            var juqdq = Dense.Mul(_w, Juq, dq);
            for (int i = 0; i < r; i++)
            {
                f[i] = fu[i] + juqdq[i];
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
            var mat = _w.Matrix(dim, dim);
            var rhs = _w.Vector(dim);
            for (int i = 0; i < dim; i++)
            {
                rhs[i] = dt * f[i];
                for (int k = 0; k < dim; k++) mat[i, k] = (i == k ? 1.0 : 0.0) - dt * J[i, k];
            }
            z = Dense.SolveFixedOrder(_w, mat, rhs, out double minPivot);
            if (minPivot >= b.PivotEps || attempt == 1) break;
            // Pivot guard: drop the positive-slope (unstable) terms for this step and count it.
            guard++;
            for (int a = 0; a < n; a++) slopeX[a] = Math.Min(slopeX[a], 0);
            for (int j = 0; j < w; j++) slopeK[j] = Math.Min(slopeK[j], 0);
        }

        var res = new BlockResult { X = _w.Copy(b.X), Kappa = _w.Copy(b.Kappa) };
        var uNew = _w.Vector(r);
        for (int i = 0; i < r; i++) uNew[i] = uk[i] + z[i];
        var xNew = Dense.Mul(_w, N, uNew);
        for (int a = 0; a < n; a++) res.X[coords[a]] = xNew[a];
        var dk = _w.Vector(w);
        for (int j = 0; j < w; j++) { dk[j] = z[r + j]; res.Kappa[wheels[j]] = b.Kappa[wheels[j]] + dk[j]; }

        // Constraint torques actually applied: C^T lambda = M (x_{k+1} - x_k)/dt - tau_lin.
        foreach (var p in all) if (p.Stuck) p.Lambda = 0;
        if (kept.Count > 0)
        {
            var resid = _w.Vector(n);
            for (int a = 0; a < n; a++)
            {
                double dx = xNew[a] - xk[a];
                double tl = tau0[a] + slopeX[a] * dx;
                if (a < w) tl += slopeK[a] * dk[a] + b.DTauDq[wheels[a]] * b.DQ[wheels[a]];
                resid[a] = M[a, a] * dx / dt - tl;
            }
            int m = kept.Count;
            var cmc = _w.Matrix(m, m);
            var rr = _w.Vector(m);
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
            var lam = Dense.Solve(_w, cmc, rr);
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

    /// <summary>Drag force along x_B (PHYSICS_MODEL §7.7): -1/2 rho CdA |v_x| v_x. [N]</summary>
    /// <summary>
    /// Road-wheel angle per corner FL, FR, RL, RR (PHYSICS_MODEL §7.4), + = steer left (ISO), from the reference angle δ_ref.
    /// Steering geometry (§7.5): the rack stops when the inner wheel reaches its lock, then Ackermann gives the two front
    /// angles (<see cref="SteeringGeometry"/>). Static toe: δ_i += s_i·τ_i with τ + = toe-in and s = +1 right, −1 left
    /// (a left wheel toed in points right). With A = 0, the inner stop not reached and zero toe the result is today's
    /// (front δ_ref, rear 0) bitwise.
    /// </summary>
    public static double[] WheelAngles(CarSpec sp, double deltaRef)
    {
        var d = new double[4];
        WheelAngles(sp, deltaRef, d);
        return d;
    }

    private static void WheelAngles(CarSpec sp, double deltaRef, double[] d)
    {
        deltaRef = SteeringGeometry.LimitReference(deltaRef, sp.AckermannFraction, sp.WheelbaseM, sp.KingpinTrackM, sp.InnerWheelLockRad);
        var (fl, fr) = SteeringGeometry.FrontAngles(deltaRef, sp.AckermannFraction, sp.WheelbaseM, sp.KingpinTrackM);
        d[0] = fl; d[1] = fr; d[2] = 0.0; d[3] = 0.0;
        var toe = sp.ToeRad;
        for (int i = 0; i < 4; i++)
            if (toe[i] != 0) d[i] += (i % 2 == 1 ? 1.0 : -1.0) * toe[i];
    }

    public static double DragForceN(double cdaM2, double rhoKgM3, double vxMs) => -0.5 * rhoKgM3 * cdaM2 * Math.Abs(vxMs) * vxMs;
}
