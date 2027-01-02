using Mx5.Sim.Parameters;
using Mx5.Sim.Tyres;

namespace Mx5.Sim.Model;

/// <summary>Motion of one wheel's contact point in the wheel frame, and the force its tyre makes.</summary>
internal struct WheelKin
{
    /// <summary>Contact velocity along and across the wheel, and the slip speed along it. [m/s]</summary>
    public double Vcx, Vcy, Vsx;
    public TyreForces F;
}

/// <summary>
/// What the parts of the car (ground contact, steering, suspension, tyres, brakes, drivetrain, aero) hand to each other within
/// one substep. Nothing here is state: every part fills its own values again in each substep, in the order of <see cref="Vehicle"/>'s
/// substep, and only reads the others'. Wheel arrays are FL, FR, RL, RR; reused, so that driving makes no garbage.
/// </summary>
internal sealed class StepWork
{
    // Fixed for the car.
    public readonly double Dt;
    public readonly double[] RollingRadius = new double[4], SpinInertia = new double[4];
    /// <summary>Mass resting on each corner at standstill. [kg]</summary>
    public readonly double[] CornerMassKg = new double[4];

    // The body, set by Vehicle.
    public double MassKg;
    /// <summary>Body to earth, and back.</summary>
    public Mat3 R, Rt;
    /// <summary>Turning rates of the body, body frame. [rad/s]</summary>
    public Vec3 RatesB;
    /// <summary>The crash damage when it changes the driving, else null.</summary>
    public Crash.CrashDamage? Hurt;
    /// <summary>Set for a car whose wheels have their own mass (§7.16); null: massless corners.</summary>
    public readonly WheelMassModel? Wheels;
    /// <summary>They also lean and toe as they move and steer (§7.20): <see cref="Axle"/> and <see cref="Heading"/> hold.</summary>
    public readonly bool WheelsLean;

    // Steering.
    /// <summary>Road-wheel angle as the steering and the static toe set it. [rad]</summary>
    public readonly double[] WheelAngle = new double[4];
    /// <summary>The same with the toe that comes and goes with the wheel's travel. [rad]</summary>
    public readonly double[] Heading = new double[4];
    /// <summary>Spin axis of each wheel, pointing left, body frame.</summary>
    public readonly Vec3[] Axle = new Vec3[4];

    // Ground contact: corner points and their velocity (earth frame), road normal, surface as the tyre sees it.
    public readonly Vec3[] P = new Vec3[4], VP = new Vec3[4], Normal = new Vec3[4];
    public readonly TyreSurface[] Surface = new TyreSurface[4];
    /// <summary>The same points in the body frame: where the road pushes on the car. [m]</summary>
    public readonly Vec3[] Arm = new Vec3[4];

    // Suspension: what the spring that carries the load on the road is pressed in by, and how fast. That is the suspension itself, or the
    // tyre when the wheels have their own mass.
    public readonly double[] Delta = new double[4], DeltaDot = new double[4];
    /// <summary>Load on the road, and its part from springs and anti-roll bars. [N]</summary>
    public readonly double[] Load = new double[4], SpringLoad = new double[4];
    /// <summary>Power that the dampers between wheels with their own mass and the body turn into heat. [W]</summary>
    public double SuspensionLossW;

    // Tyres: wheel directions on the road (earth frame), forces, and the force along the wheel that the body feels.
    public readonly Vec3[] Xw = new Vec3[4], Yw = new Vec3[4];
    public readonly WheelKin[] Wheel = new WheelKin[4];
    public readonly double[] FxBody = new double[4];
    /// <summary>Everything the road does to each wheel, body frame. [N]</summary>
    public readonly Vec3[] ContactForceB = new Vec3[4];

    // Brakes.
    public readonly FrictionPair[] Brakes = [new(), new(), new(), new()];

    // End of the substep: spin of the wheels and (index 4) the engine, and the lagged slips.
    public readonly double[] SpinNew = new double[5], KappaNew = new double[4], QNew = new double[4];

    // Sum of everything acting on the body, and the power of all forces but springs and gravity (T-NUM-6).
    public Vec3 ForceE, MomentB;
    public double PowerNc;

    public StepWork(CarSpec spec, SimSettings settings, double dt)
    {
        Dt = dt;
        bool mass = settings.WheelMassModel && spec.HasWheelMass;
        WheelsLean = mass && settings.SuspensionGeometry;
        Wheels = WheelsLean ? new WheelsOnPaths(spec, settings) : mass ? new WheelMassModel(spec, settings) : null;
        for (int i = 0; i < 4; i++)
        {
            RollingRadius[i] = spec.TyreAt(i).RollingRadiusM;
            SpinInertia[i] = spec.TyreAt(i).WheelSpinInertiaKgM2;
            CornerMassKg[i] = spec.Corners[i].StaticLoadN / Units.StandardGravity;
        }
    }
}
