using System;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Model;

/// <summary>
/// Wheels led by their suspension (PHYSICS_MODEL §7.20, ADR-324). The forces are those of <see cref="WheelMassModel"/>; what is new is the
/// way a wheel takes in the body (<see cref="WheelPath"/>): outward and forward as it rises, while its hub carrier leans, toes and turns
/// with it. That gives the roll centres, anti-dive, anti-lift and anti-squat without a term of their own: a force of the road pushes a wheel
/// along its way, and the links carry the rest straight into the body. A front wheel steers about an axis that leans back and inward, so it
/// leans as it steers. The wheel is round on every road. Cars whose geometry is not known get <see cref="WheelPath.Straight"/>.
/// </summary>
internal sealed class WheelsOnPaths : WheelMassModel
{
    /// <summary>One wheel in the body at the start of the substep. "Per metre" is per metre of travel with the steering wheel held.</summary>
    private struct Led
    {
        /// <summary>Centre of the wheel, its way per metre, and how that bends.</summary>
        public Vec3 Centre, Way, Bend;
        /// <summary>Spin axis, pointing left, and the way from the road up to the centre.</summary>
        public Vec3 Axle, Up;
        /// <summary>Turn of the hub carrier per metre, without the part about the spin axis; and that part (top forward +).</summary>
        public Vec3 Turn;
        public double NoseDown;
        /// <summary>Where the wheel points, + = left; and its travel speed. [rad, m/s]</summary>
        public double Heading, Rate;
    }

    private readonly WheelPath[] _path = new WheelPath[4];
    private readonly Vec3[] _restCentre = new Vec3[4];
    /// <summary>Steering axes of the front wheels, upward.</summary>
    private readonly Vec3[] _kingpin = new Vec3[2];
    private readonly Mat3 _bodyInertia;
    private readonly double _perLength, _perTrack;

    private readonly Led[] _led = new Led[4];
    private readonly double[] _couple = new double[4];

    public WheelsOnPaths(CarSpec spec, SimSettings settings) : base(spec, settings)
    {
        double back = Math.Tan(spec.CasterRad), inward = Math.Tan(spec.KingpinInclinationRad);
        _kingpin[0] = new Vec3(-back, -inward, 1).Normalized();
        _kingpin[1] = new Vec3(-back, inward, 1).Normalized();
        _perLength = 0.5 / spec.WheelbaseM;
        _perTrack = 1 / (spec.TrackFrontM + spec.TrackRearM);
        _path[0] = _path[1] = spec.Movement?.Front ?? WheelPath.Straight(spec.TrackFrontM);
        _path[2] = _path[3] = spec.Movement?.Rear ?? WheelPath.Straight(spec.TrackRearM);
        _bodyInertia = spec.InertiaB;
        for (int i = 0; i < 4; i++)
        {
            // At rest the foot of each wheel stands where the car's data puts it, so the centre is beside it by the lean.
            var c = spec.Corners[i];
            Lead(ref _led[i], i, 0, 0, Side(i) * -spec.ToeRad[i], Vec3.UnitZ);
            _restCentre[i] = c.PositionB + _restRadius[i] * _led[i].Up;
            _bodyInertia += PointMass(-_massKg[i], _restCentre[i]);
            // What the road pushes along the wheel's way at rest, less the wheel's weight, is what the spring holds.
            _springAtRest[i] = (c.StaticLoadN * FootWay(_led[i], -_restRadius[i] * _led[i].Up).Z - _massKg[i] * Units.StandardGravity) / c.WheelRateNPerM;
        }
    }

    /// <summary>+1 on the left, -1 on the right.</summary>
    private static double Side(int i) => i % 2 == 0 ? 1 : -1;

    /// <summary>Way per metre of a point of the hub carrier that is at <paramref name="fromCentre"/> from the wheel's centre.</summary>
    private static Vec3 FootWay(in Led m, Vec3 fromCentre) => m.Way + m.Turn.Cross(fromCentre);

    // ----------------------------------------------------------- where the wheel is

    public override void Place(VehicleState s, StepWork w)
    {
        Place(s, w.WheelAngle);
        for (int i = 0; i < 4; i++) { w.Axle[i] = _led[i].Axle; w.Heading[i] = _led[i].Heading; }
    }

    private void Place(VehicleState s, double[] angle)
    {
        // Which way the road lies, as the wheels themselves feel it: the plane through the four points they stand on. Unlike the slope
        // of the road under one wheel it has no steps where two pieces of road meet, so the foot of a wheel never jumps.
        double[] z = s.WheelTravel;
        double left = z[0] - z[3], right = z[1] - z[2];
        var road = new Vec3(-(left + right) * _perLength, (right - left) * _perTrack, 1);
        for (int i = 0; i < 4; i++) Lead(ref _led[i], i, z[i], s.WheelTravelRate[i], angle[i], road);
    }

    private void Lead(ref Led m, int i, double travel, double rate, double angle, Vec3 road)
    {
        _path[i].At(travel, out var p);
        double side = Side(i);
        m.Centre = _restCentre[i] + new Vec3(p.Forward, side * p.Out, travel);
        m.Way = new Vec3(p.ForwardSlope, side * p.OutSlope, 1);
        m.Bend = new Vec3(p.ForwardCurve, side * p.OutCurve, 0);
        m.NoseDown = p.NoseDownSlope;
        m.Rate = rate;

        // Heading + = left, lean + = top to the right. Toe-in turns a left wheel to the right; camber + leans its top to the left.
        double toe = -side * p.ToeIn, dToe = -side * p.ToeInSlope;
        double lean = -side * (_spec.StaticCamberRad[i] + p.Camber), dLean = -side * p.CamberSlope;
        var (sl, cl) = Math.SinCos(lean);
        m.Heading = angle + toe;
        var (sh, ch) = Math.SinCos(m.Heading);
        if (i < 2)
        {
            // The table holds for straight wheels. From there the wheel turns about its steering axis, which keeps the angle between
            // that and the spin axis: one equation for the lean, and its change per metre for the change of the lean.
            var k = _kingpin[i];
            var (s0, c0) = Math.SinCos(toe - side * _spec.ToeRad[i]);
            double across = k.Y * c0 - k.X * s0, kept = across * cl + k.Z * sl;
            double dKept = -(k.X * c0 + k.Y * s0) * cl * dToe + (k.Z * cl - across * sl) * dLean;
            across = k.Y * ch - k.X * sh;
            double size = across * across + k.Z * k.Z, root = Math.Sqrt(size - kept * kept);
            sl = (k.Z * kept - across * root) / size; cl = (across * kept + k.Z * root) / size;
            dLean = (dKept + (k.X * ch + k.Y * sh) * cl * dToe) / root;
        }
        m.Axle = new Vec3(-sh * cl, ch * cl, sl);
        var change = new Vec3(-ch * cl * dToe + sh * sl * dLean, -sh * cl * dToe - ch * sl * dLean, cl * dLean);
        m.Turn = m.Axle.Cross(change);
        m.Up = Upright(m.Axle, road);
    }

    /// <summary>From the lowest point of a round wheel to its centre, on a road with this normal.</summary>
    private static Vec3 Upright(Vec3 axle, Vec3 normal)
    {
        var up = normal - axle * axle.Dot(normal);
        return up / Math.Max(up.Length, 0.05);      // at least 0.05: a wheel lying flat has no lowest point
    }

    /// <summary>The lowest point of the round wheel, still without the tyre's squash beyond that at rest.</summary>
    public override Vec3 Bottom(VehicleState s, int i) => _led[i].Centre - _restRadius[i] * _led[i].Up;

    public override Vec3 Slide(VehicleState s, int i) => FootWay(_led[i], -_restRadius[i] * _led[i].Up) * _led[i].Rate;

    protected override Vec3 Axle(int i, double angle) => _led[i].Axle;

    protected override Vec3 TurningB(StepWork w, int i) => w.RatesB + _led[i].Turn * _led[i].Rate;

    /// <summary>From <see cref="Bottom"/> to the lowest point on a road with this normal.</summary>
    protected override Vec3 Round(int i, Vec3 normalB, double angle) => _restRadius[i] * (_led[i].Up - Upright(_led[i].Axle, normalB));

    // ------------------------------------------------------------------ the forces

    /// <summary>
    /// The hub carrier turns as the wheel rises. So the twist of the tyre on the road pushes the wheel along its way, and so does the brake,
    /// which holds on to the carrier. The drive shafts come from the body and do not.
    /// </summary>
    public override double Carry(StepWork w)
    {
        double power = 0;
        for (int i = 0; i < 4; i++)
        {
            ref readonly var m = ref _led[i];
            _couple[i] = w.Wheel[i].F.Mz * (w.Rt * w.Normal[i]).Dot(m.Turn) - w.Brakes[i].Lambda * m.NoseDown;
            power += _couple[i] * m.Rate;
        }
        return power;
    }

    // ----------------------------------------------------------------- the motion

    /// <summary>
    /// Body and wheels together, semi-implicit Euler (§7.20.3). Newton along the way of each wheel gives its travel from the accelerations
    /// of O and of the body's turning; that goes into the balance of forces and of moments of the whole car, and O is eliminated next.
    /// </summary>
    public override void Move(VehicleState s, StepWork w)
    {
        double[] z = s.WheelTravel, vz = s.WheelTravelRate;
        double M = w.MassKg;
        var turning = w.RatesB;
        var g = w.Rt * new Vec3(0, 0, -Units.StandardGravity);
        var force = w.Rt * w.ForceE;
        var moment = w.MomentB;

        // Sums over the wheels: how far they have moved the centre of gravity (S), the inertia, and the three blocks of the equations.
        var S = Vec3.Zero;
        var J = _bodyInertia;
        Mat3 linear = Mat3.Diagonal(M, M, M), mixed = default, angular = default;
        Span<double> along = stackalloc double[4];
        for (int i = 0; i < 4; i++)
        {
            ref readonly var m = ref _led[i];
            double kg = _massKg[i], e2 = m.Way.Dot(m.Way);
            Vec3 r = m.Centre, e = m.Way, arm = r.Cross(e), f = w.ContactForceB[i];
            var spin = turning.Cross(turning.Cross(r));
            along[i] = f.Dot(e) + (w.Arm[i] - r).Cross(f).Dot(m.Turn) + _couple[i] - _suspension[i]
                       + kg * (e.Dot(g - spin) - e.Dot(m.Bend) * vz[i] * vz[i]);
            var coriolis = kg * (2 * vz[i] * turning.Cross(e) + vz[i] * vz[i] * m.Bend);
            S += kg * (r - _restCentre[i]);
            J += PointMass(kg, r);
            force -= coriolis + e * (along[i] / e2);
            moment -= r.Cross(coriolis) + arm * (along[i] / e2);
            linear += Outer(e, e, -kg / e2);
            mixed += Outer(e, arm, -kg / e2);
            angular += Outer(arm, arm, -kg / e2);
        }
        force -= turning.Cross(turning.Cross(S));
        moment += S.Cross(g) - turning.Cross(J * turning);
        mixed += new Mat3(0, S.Z, -S.Y, -S.Z, 0, S.X, S.Y, -S.X, 0);        // minus S x
        angular += J;

        var inverse = linear.Inverse();
        var back = mixed.Transposed() * inverse;
        var turn = (angular - back * mixed).Inverse() * (moment - back * force);
        var move = inverse * (force - mixed * turn);

        double dt = w.Dt;
        s.VelocityE += dt * (w.R * move);
        s.AngularVelocityB += dt * turn;
        for (int i = 0; i < 4; i++)
        {
            ref readonly var m = ref _led[i];
            vz[i] += dt * ((along[i] / _massKg[i] - m.Way.Dot(move) - m.Centre.Cross(m.Way).Dot(turn)) / m.Way.Dot(m.Way));
            z[i] += dt * vz[i];
        }
    }

    private static Mat3 Outer(Vec3 a, Vec3 b, double k) => new(
        k * a.X * b.X, k * a.X * b.Y, k * a.X * b.Z,
        k * a.Y * b.X, k * a.Y * b.Y, k * a.Y * b.Z,
        k * a.Z * b.X, k * a.Z * b.Y, k * a.Z * b.Z);

    // ------------------------------------------------------------------ bookkeeping

    public override double ExtraEnergyJ(Vehicle car, double[] wheelAngle)
    {
        var s = car.State;
        Place(s, wheelAngle);
        var R = s.OrientationEB.ToMatrix();
        var Rt = R.Transposed();
        var v = Rt * s.VelocityE;
        var turning = s.AngularVelocityB;
        double[] z = s.WheelTravel, vz = s.WheelTravelRate;
        double e = 0;
        var S = Vec3.Zero;
        for (int i = 0; i < 4; i++)
        {
            ref readonly var m = ref _led[i];
            double kg = _massKg[i];
            // Whole speed of the wheel, less that of the same mass at its place of rest, which the body already has.
            Vec3 now = v + turning.Cross(m.Centre) + m.Way * vz[i], counted = v + turning.Cross(_restCentre[i]);
            e += 0.5 * kg * (now.Dot(now) - counted.Dot(counted));
            S += kg * (m.Centre - _restCentre[i]);
            e += _spec.Corners[i].HangingEnergy(z[i], _springAtRest[i]) + TyreEnergyJ(car, R, Rt, wheelAngle[i], i);
        }
        double df = z[0] - z[1], dr = z[2] - z[3];
        return e + Units.StandardGravity * (R * S).Z + 0.5 * _spec.ArbFrontNPerM * df * df + 0.5 * _spec.ArbRearNPerM * dr * dr;
    }
}
