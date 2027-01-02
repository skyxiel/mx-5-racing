using System;

namespace Mx5.Sim.Model;

/// <summary>Driver controls after B2 (PHYSICS_MODEL §3.2). ISO sign: SteerCmd + = left.</summary>
public struct DriverInputs
{
    /// <summary>[-1, 1], + = full lock LEFT (ISO).</summary>
    public double SteerCmd;
    /// <summary>Pedal travel [0, 1].</summary>
    public double Throttle, Brake, Clutch;
    /// <summary>Edge events, consumed on the first substep of the tick (§2.3).</summary>
    public bool GearUp, GearDown;
    /// <summary>Handbrake lever [0, 1] (PHYSICS_MODEL §7.13): rear wheels only; 0 on a car without one (HandbrakeTorqueMaxNm = 0).</summary>
    public double Handbrake;
}

/// <summary>Headless-only test inputs (ADR-028, §4.3). Never set by the game; flagged in telemetry when active.</summary>
public struct TestLoads
{
    /// <summary>External force at the CG, earth frame. [N]</summary>
    public Vec3 ForceE;
    /// <summary>External moment, body frame. [N m]</summary>
    public Vec3 MomentB;
    /// <summary>Horizontal anchor spring-damper at each corner.</summary>
    public bool AnchorEnabled;

    public readonly bool Active => AnchorEnabled || ForceE != Vec3.Zero || MomentB != Vec3.Zero;
}

/// <summary>
/// Complete simulation state (PHYSICS_MODEL §3.1, §2.6: everything needed for bit-identical continuation).
/// Wheel arrays are FL, FR, RL, RR.
/// </summary>
public sealed class VehicleState
{
    public long StepCount;
    public Vec3 PositionE;
    public Quat OrientationEB = Quat.Identity;
    public Vec3 VelocityE;
    public Vec3 AngularVelocityB;

    /// <summary>
    /// Wheels with their own mass (§7.16): how far each has moved up in the body from rest, and how fast. All 0 for other cars. [m], [m/s]
    /// </summary>
    public double[] WheelTravel = new double[4];
    public double[] WheelTravelRate = new double[4];

    /// <summary>Wheel spin Omega_i, + rolling forward. [rad/s]</summary>
    public double[] WheelSpin = new double[4];
    /// <summary>Lagged slip ratio kappa'_i and lagged tan(alpha) q'_i (tyres.md §4.7). [-]</summary>
    public double[] SlipKappa = new double[4];
    public double[] SlipQ = new double[4];
    /// <summary>Wheel rotation angle, wrapped to (-pi, pi]. [rad]</summary>
    public double[] WheelAngle = new double[4];

    /// <summary>Engine speed. [rad/s]</summary>
    public double EngineSpeed;
    /// <summary>Effective throttle after the first-order lag (engine.md E5). [-]</summary>
    public double ThrottleEff;
    public bool LimiterCut;
    public bool Stalled;

    /// <summary>Selected gear -1 = reverse, 0 = neutral, 1..6. During a shift this is already the target gear.</summary>
    public int Gear;
    /// <summary>Remaining shift time; > 0 means the gear path is open (drivetrain.md §5.1). [s]</summary>
    public double ShiftTimer;
    /// <summary>+1 upshift, -1 downshift, 0 none.</summary>
    public int ShiftDirection;

    /// <summary>Friction pairs: STUCK flag and motion direction (+1/-1, 0 unknown) (§2.2.1 item 2).</summary>
    public bool[] BrakeStuck = new bool[4];
    public int[] BrakeDir = new int[4];
    public bool ClutchStuck;
    public int ClutchDir;
    public bool LsdStuck;
    public int LsdDir;
    /// <summary>Four-wheel drive only: front differential and centre coupling (ADR-150).</summary>
    public bool FrontLsdStuck, CentreStuck;
    public int FrontLsdDir, CentreDir;
    /// <summary>Carrier torque of the previous substep, for the LSD capacity (differential.md §3.2). [N m]</summary>
    public double CarrierTorque;

    /// <summary>Times the implicit-block pivot guard fired (§2.2.1 item 1).</summary>
    public long PivotGuardCount;

    /// <summary>Test anchor rest points (horizontal), set when the anchor is first enabled.</summary>
    public bool AnchorSet;
    public Vec3[] AnchorPoints = new Vec3[4];
    /// <summary>Road search hints per wheel (speed only; not part of the physical state or the hash). −1 = none.</summary>
    public int[] GroundHint = [-1, -1, -1, -1];

    public VehicleState Clone()
    {
        var c = (VehicleState)MemberwiseClone();
        c.WheelTravel = (double[])WheelTravel.Clone();
        c.WheelTravelRate = (double[])WheelTravelRate.Clone();
        c.WheelSpin = (double[])WheelSpin.Clone();
        c.SlipKappa = (double[])SlipKappa.Clone();
        c.SlipQ = (double[])SlipQ.Clone();
        c.WheelAngle = (double[])WheelAngle.Clone();
        c.BrakeStuck = (bool[])BrakeStuck.Clone();
        c.BrakeDir = (int[])BrakeDir.Clone();
        c.AnchorPoints = (Vec3[])AnchorPoints.Clone();
        c.GroundHint = (int[])GroundHint.Clone();
        return c;
    }

    /// <summary>64-bit FNV-1a hash over the raw bits of the full state (T-NUM-4 repeatability).</summary>
    public ulong Hash()
    {
        ulong h = 14695981039346656037UL;
        void Add(ulong v) { for (int i = 0; i < 8; i++) { h ^= (v >> (8 * i)) & 0xFF; h *= 1099511628211UL; } }
        void D(double d) => Add((ulong)BitConverter.DoubleToInt64Bits(d));
        void V(Vec3 v) { D(v.X); D(v.Y); D(v.Z); }
        Add((ulong)StepCount);
        V(PositionE); D(OrientationEB.W); D(OrientationEB.X); D(OrientationEB.Y); D(OrientationEB.Z);
        V(VelocityE); V(AngularVelocityB);
        for (int i = 0; i < 4; i++)
        {
            D(WheelSpin[i]); D(SlipKappa[i]); D(SlipQ[i]); D(WheelAngle[i]);
            Add(BrakeStuck[i] ? 1UL : 0UL); Add((ulong)(long)BrakeDir[i]); V(AnchorPoints[i]);
        }
        D(EngineSpeed); D(ThrottleEff); Add(LimiterCut ? 1UL : 0UL); Add(Stalled ? 1UL : 0UL);
        Add((ulong)(long)Gear); D(ShiftTimer); Add((ulong)(long)ShiftDirection);
        Add(ClutchStuck ? 1UL : 0UL); Add((ulong)(long)ClutchDir); Add(LsdStuck ? 1UL : 0UL); Add((ulong)(long)LsdDir);
        // Only four-wheel-drive cars add these, so the hashes of the others stay what they were.
        if (FrontLsdStuck || CentreStuck || FrontLsdDir != 0 || CentreDir != 0) { Add(FrontLsdStuck ? 1UL : 0UL); Add((ulong)(long)FrontLsdDir); Add(CentreStuck ? 1UL : 0UL); Add((ulong)(long)CentreDir); }
        // The same for wheels with their own mass.
        for (int i = 0; i < 4; i++)
            if (WheelTravel[i] != 0 || WheelTravelRate[i] != 0) { Add((ulong)i); D(WheelTravel[i]); D(WheelTravelRate[i]); }
        D(CarrierTorque); Add((ulong)PivotGuardCount); Add(AnchorSet ? 1UL : 0UL);
        return h;
    }
}

/// <summary>Per-substep diagnostics of the last substep (snapshot / telemetry, §4.3 "Snapshot").</summary>
public sealed class StepDiagnostics
{
    public double[] Compression = new double[4];       // delta_i [m]
    public double[] CompressionRate = new double[4];   // delta_dot_i [m/s]
    public double[] NormalLoad = new double[4];        // F_N,i [N]
    public bool[] Contact = new bool[4];
    // What each wheel does between body and road (§7.16). Without wheel mass: the corner's own movement and load, and a squash of 0.
    public double[] WheelTravel = new double[4];       // up in the body from rest [m]
    public double[] WheelTravelRate = new double[4];   // [m/s]
    public double[] TyreSquash = new double[4];        // how far the tyre is pressed in [m]
    public double[] SuspensionLoad = new double[4];    // spring, stops, damper and anti-roll bar on the body [N]
    public double[] ContactPatchLength = new double[4]; // at the present load [m]
    public double[] GroundHeight = new double[4];      // road height under each corner point [m]
    public Vec3[] GroundNormal = new Vec3[4];          // unit road normal, earth frame
    public int[] Surface = new int[4];                 // Road.SurfaceId
    public int[] SurfaceMain = new int[4];             // Surface.SurfaceTable index with the largest weight (0 without a surface layer)
    public double[] SurfaceMuScale = new double[4];    // blended tyre mu scale under each wheel (1 without a surface layer)
    public double[] Fx = new double[4], Fy = new double[4], Mz = new double[4]; // tyre, wheel frame
    public double[] SlipRatio = new double[4];         // steady-state kappa (telemetry oracle; NaN when |vcx| < 0.1)
    public double[] SlipAngle = new double[4];         // steady-state alpha [rad]
    public double[] SteerAngle = new double[4];        // road-wheel angle [rad]
    public double[] Camber = new double[4];            // of the wheel to the road, top outward + (§7.20); 0 where the model has no lean [rad]
    public double[] KingpinMoment = new double[2];     // M_k FL, FR about the steering axes, ISO + = steers left [N m]
    public double SteeringWheelTorqueNm;               // T_sw from the tyres at the car's steering wheel, + = CCW [N m]
    public double[] BrakeTorque = new double[4];       // friction torque actually applied (signed, on the wheel) [N m]
    public bool[] TyreLoadClamped = new bool[4];
    public bool[] EbdLimited = new bool[4];            // EBD capped this rear brake this substep (ADR-036.2)
    public bool[] AbsLimited = new bool[4];            // ABS capped this brake this substep (ADR-036.2, stage D)
    /// <summary>F_E / m: of the whole car's centre of gravity, wheels included. What is fixed to the body, such as the driver, is moved otherwise over a kerb (§7.16.2). [m/s^2]</summary>
    public Vec3 AccelerationE;
    public Vec3 MomentB;                                // [N m]
    /// <summary>Aero drag along x_B, + forward (PHYSICS_MODEL §7.7). [N]</summary>
    public double AeroDragN;
    public double EngineTorque;                         // T_e [N m]
    public double ClutchTorque;                         // T_cl engine -> gearbox [N m]
    public double LsdTorque;                            // T_x [N m]
    public double ShiftShockEnergy;                     // last dog engagement D11 [J]
    public double NonConservativePowerW;                // for the energy bookkeeping test (T-NUM-6)
    public bool TestLoadsActive, TestAnchorActive;
}
