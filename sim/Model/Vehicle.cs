using System;
using System.Collections.Generic;
using Mx5.Sim.Parameters;
using Mx5.Sim.Powertrain;
using Mx5.Sim.Tyres;

namespace Mx5.Sim.Model;

/// <summary>
/// The car: a rigid body on four wheels that move with their own mass on springy tyres (PHYSICS_MODEL §7.16), led by the suspension's
/// geometry (§7.20), or on four massless corner spring-dampers (§4.3) where a car's data does not have what that needs; tyre MX5-T1
/// with relaxation states, engine, SADEV gearbox + final drive + clutch + LSD, brakes, kinematic steering.
/// This class holds the car together: its state, the order of one substep and the motion of the body. The parts are in their own
/// files (ADR-322): <see cref="GroundContact"/>, <see cref="SteeringModel"/>, <see cref="WheelsOnPaths"/>, <see cref="WheelMassModel"/> or <see cref="SuspensionModel"/>, <see cref="TyreModel"/>,
/// <see cref="BrakeModel"/>, <see cref="DrivetrainModel"/>, <see cref="AeroModel"/>, and <see cref="WheelSolver"/> for the wheel speeds.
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

    /// <summary>Air drag left by a car close in front (<see cref="Race.Slipstream"/>); 1 = clean air.</summary>
    public double AirShare { get; set; } = 1;
    /// <summary>Driver aid (not car physics): automatic clutch at low engine speed. Off unless set.</summary>
    public bool AutoClutch { get; set; }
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

    private readonly StepWork _w;
    private readonly DrivetrainModel _drivetrain;
    private readonly WheelSolver _solver;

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
        _w = new StepWork(spec, settings, Dt);
        _drivetrain = new DrivetrainModel(this);
        _solver = new WheelSolver(this, _w, _drivetrain.Driven);
    }

    /// <summary>The wheels move with their own mass on springy tyres (PHYSICS_MODEL §7.16); false: massless corners on rigid tyres.</summary>
    public bool WheelsHaveMass => _w.Wheels != null;
    /// <summary>The wheels the gearbox turns (ids FL 0, FR 1, RL 2, RR 3).</summary>
    public IReadOnlyList<int> DrivenWheels => _drivetrain.Driven;
    /// <summary>Speed of the gearbox output seen by the final drive: the mean of the driven wheels. [rad/s]</summary>
    public double DrivenSpeed => _drivetrain.MeanDriven(State.WheelSpin);

    public double SimTimeS => State.StepCount * Dt;

    /// <summary>
    /// Mechanical energy of the stored states (T-NUM-3/6/7, T-VD-7): body translation and rotation, gravity,
    /// corner springs and ARBs, wheel and engine spin, and the wheels' own motion on their tyres (§7.16). Tyre tread deflection is not
    /// included (KL). [J]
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
            if (!WheelsHaveMass)
            {
                var p = s.PositionE + R * sp.Corners[i].PositionB;
                int hint = s.GroundHint[i];
                var gs = Ground.Sample(p.X, p.Y, ref hint);
                delta[i] = sp.Corners[i].DesignCompressionM + gs.Normal.Z * (gs.Height - p.Z);
                e += sp.Corners[i].SpringEnergy(delta[i]);
            }
            e += 0.5 * sp.TyreAt(i).WheelSpinInertiaKgM2 * s.WheelSpin[i] * s.WheelSpin[i];
        }
        double df = delta[0] - delta[1], dr = delta[2] - delta[3];
        e += _w.Wheels?.ExtraEnergyJ(this, _w.WheelAngle) ?? 0.5 * sp.ArbFrontNPerM * df * df + 0.5 * sp.ArbRearNPerM * dr * dr;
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
        for (int i = 0; i < 4; i++)
        {
            s.WheelSpin[i] = speedMs / Spec.TyreAt(i).RollingRadiusM;
            s.BrakeDir[i] = Math.Sign(s.WheelSpin[i]);
        }
        _drivetrain.Reset(s, speedMs);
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

    // ---------------------------------------------------------------- substep --

    /// <summary>
    /// The order matters: each part reads what the ones before it left in <see cref="StepWork"/>, and all of them see the state at
    /// the start of the substep until step 7.
    /// </summary>
    private void Substep(in DriverInputs u, in TestLoads tl, bool firstSubstep)
    {
        var s = State;
        var w = _w;

        // 0. Gear events, first substep only (§2.3).
        if (firstSubstep)
        {
            if (u.GearUp) _drivetrain.RequestShift(s, +1);
            else if (u.GearDown) _drivetrain.RequestShift(s, -1);
        }

        // 1-3. Where the body is, the wheels' angles, the road under them and the load on each.
        w.MassKg = MassKg;
        w.R = s.OrientationEB.ToMatrix();
        w.Rt = w.R.Transposed();
        w.RatesB = s.AngularVelocityB;
        w.Hurt = Damage is { Any: true, Effect: > 0 } ? Damage : null;
        w.SuspensionLossW = 0;
        SteeringModel.Turn(Spec, u.SteerCmd, w);
        w.Wheels?.Place(s, w);
        GroundContact.Find(this, w);
        if (w.Wheels is null) SuspensionModel.Loads(Spec, w, Diag);
        else w.Wheels.Loads(this, w, Diag);

        // 4. Tyre forces, and what they do to the steering wheel.
        TyreModel.Forces(this, w);
        SteeringModel.Feedback(Spec, w, Diag);

        // 5. Brakes, engine and gearbox: torques and capacities; then the new wheel and engine speeds.
        TyreModel.StepLateralSlip(this, w);
        BrakeModel.Prepare(this, u, w);
        _solver.Begin(s, w);
        _drivetrain.Prepare(s, u, w, _solver.Inputs);
        _drivetrain.Solve(_solver, s, w);
        TyreModel.ForceOnBody(this, w);

        // 6. Everything that acts on the body.
        w.ForceE = new Vec3(0, 0, -w.MassKg * Units.StandardGravity) + tl.ForceE;
        w.MomentB = tl.MomentB;
        w.PowerNc = tl.ForceE.Dot(s.VelocityE) + tl.MomentB.Dot(w.RatesB) - w.SuspensionLossW;
        AddWheelForces(s, w, tl.AnchorEnabled);
        if (w.Wheels != null) w.PowerNc += w.Wheels.Carry(w);
        AeroModel.Add(this, w);
        Diag.AccelerationE = w.ForceE / w.MassKg;
        Diag.MomentB = w.MomentB;
        Diag.TestLoadsActive = tl.Active;
        Diag.TestAnchorActive = tl.AnchorEnabled;
        // Wheel/engine side power at step k: tyre reaction, rolling resistance, engine, friction pairs, efficiency loss.
        for (int i = 0; i < 4; i++) w.PowerNc += s.WheelSpin[i] * (-w.RollingRadius[i] * w.FxBody[i] + w.Wheel[i].F.My);
        w.PowerNc += _drivetrain.Power(s, w);
        Diag.NonConservativePowerW = w.PowerNc;

        // 7. New state.
        MoveBody(s, w);
        if (Settings.TyreLowSpeedDeflectionLimit) TyreModel.LimitSlipAtLowSpeed(this, w);
        for (int i = 0; i < 4; i++)
        {
            s.WheelSpin[i] = w.SpinNew[i];
            s.SlipKappa[i] = w.KappaNew[i];
            s.SlipQ[i] = w.QNew[i];
            s.WheelAngle[i] = WrapAngle(s.WheelAngle[i] + Dt * w.SpinNew[i]);
            s.BrakeStuck[i] = w.Brakes[i].Stuck;
            s.BrakeDir[i] = w.Brakes[i].Dir;
        }
        _drivetrain.Store(s, w);

        // 8. Discrete events.
        _drivetrain.Events(s, u, Dt);
        s.StepCount++;
    }

    /// <summary>Load and tyre force of each wheel on the body, and the test anchor.</summary>
    private void AddWheelForces(VehicleState s, StepWork w, bool anchor)
    {
        Vec3[] P = w.P, vP = w.VP, nG = w.Normal;
        if (anchor && !s.AnchorSet)
        {
            for (int i = 0; i < 4; i++) s.AnchorPoints[i] = new Vec3(P[i].X, P[i].Y, 0);
            s.AnchorSet = true;
        }
        if (!anchor) s.AnchorSet = false;
        for (int i = 0; i < 4; i++)
        {
            ref readonly var f = ref w.Wheel[i].F;
            var fi = nG[i] * w.Load[i] + w.Xw[i] * w.FxBody[i] + w.Yw[i] * f.Fy;
            if (anchor)
            {
                var dxy = new Vec3(P[i].X - s.AnchorPoints[i].X, P[i].Y - s.AnchorPoints[i].Y, 0);
                var vxy = new Vec3(vP[i].X, vP[i].Y, 0);
                fi += -Settings.AnchorStiffnessNPerM * dxy - Settings.AnchorDampingNsPerM * vxy;
            }
            w.ForceE += fi;
            var mzE = nG[i] * f.Mz;
            w.ContactForceB[i] = w.Rt * fi;
            w.MomentB += w.Arm[i].Cross(w.ContactForceB[i]) + w.Rt * mzE;
            // Non-conservative power at step k (T-NUM-6): everything except the corner springs/ARB, or the springs of the tyres.
            var fiNc = fi - nG[i] * (w.Delta[i] > 0 ? w.SpringLoad[i] : 0);
            w.PowerNc += fiNc.Dot(vP[i]) + mzE.Dot(w.R * w.RatesB);
        }
    }

    /// <summary>7a. Semi-implicit Euler for the body, and for wheels with their own mass.</summary>
    private void MoveBody(VehicleState s, StepWork w)
    {
        double dt = Dt;
        if (w.Wheels != null) w.Wheels.Move(s, w);
        else
        {
            var wB = w.RatesB;
            var iB = Spec.InertiaB;
            s.VelocityE += dt * w.ForceE / w.MassKg;
            s.AngularVelocityB = wB + dt * (iB.Inverse() * (w.MomentB - wB.Cross(iB * wB)));
        }
        s.PositionE += dt * s.VelocityE;
        s.OrientationEB = (s.OrientationEB * Quat.ExpPure(0.5 * dt * s.AngularVelocityB)).Normalized();
    }

    private static double WrapAngle(double a)
    {
        a = Math.IEEERemainder(a, 2 * Math.PI);
        return a <= -Math.PI ? a + 2 * Math.PI : a;
    }

    /// <summary>Road-wheel angle per corner FL, FR, RL, RR for a reference angle: see <see cref="SteeringModel.WheelAngles"/>.</summary>
    public static double[] WheelAngles(CarSpec sp, double deltaRef)
    {
        var d = new double[4];
        SteeringModel.WheelAngles(sp, deltaRef, d);
        return d;
    }

    /// <summary>Drag force along x_B (PHYSICS_MODEL §7.7): -1/2 rho CdA |v_x| v_x. [N]</summary>
    public static double DragForceN(double cdaM2, double rhoKgM3, double vxMs) => AeroModel.DragForceN(cdaM2, rhoKgM3, vxMs);
}
