using System;
using Mx5.Sim.Parameters;
using Mx5.Sim.Tyres;

namespace Mx5.Sim.Model;

/// <summary>
/// Wheels with their own mass (PHYSICS_MODEL §7.16, ADR-323). Each wheel slides up and down in the body, with the suspension
/// (spring, stops, damper, anti-roll bar) above it and the spring and damper of its tyre below it. Takes the place of
/// <see cref="SuspensionModel"/> and of the body's own step in <see cref="Vehicle"/> for every car whose data allows it
/// (<see cref="CarSpec.HasWheelMass"/>). At rest the car stands exactly as it does without wheel mass: same height, same loads.
/// <para>
/// O is the car's centre of gravity at rest, a point fixed in the body; position and speed of the car are those of O. Vectors are in
/// body axes unless they end in E. Travel counts from rest, + = the wheel moves up towards the body.
/// </para>
/// <para>
/// Here the wheels stand upright in the body and slide straight up and down, as in physics version 3. <see cref="WheelsOnPaths"/> leads
/// them the way a suspension does, and replaces where a wheel is and how it moves; the forces are the same.
/// </para>
/// </summary>
internal class WheelMassModel
{
    protected readonly CarSpec _spec;
    protected readonly double[] _massKg = new double[4];
    protected readonly double[] _springAtRest = new double[4], _squashAtRest = new double[4];
    /// <summary>From the wheel's centre to the road at rest. [m]</summary>
    protected readonly double[] _restRadius = new double[4];
    private readonly double[] _centreZ = new double[4], _curve = new double[4];
    private readonly ContactPatch[] _patch = new ContactPatch[4];
    private readonly double[] _road;
    private readonly double _unsprungKg, _qx, _qy;
    private readonly Mat3 _inertiaWithoutWheels;

    // Within one substep: which tyres read the road over their length, and what Loads leaves for Move.
    private readonly bool[] _overLength = new bool[4];
    protected readonly double[] _suspension = new double[4];

    public WheelMassModel(CarSpec spec, SimSettings settings)
    {
        _spec = spec;
        _inertiaWithoutWheels = spec.InertiaB;
        int samples = 0;
        for (int i = 0; i < 4; i++)
        {
            var c = spec.Corners[i];
            var t = spec.TyreAt(i);
            double m = spec.UnsprungMassKg[i];
            _massKg[i] = m;
            _unsprungKg += m;
            _squashAtRest[i] = c.StaticLoadN / t.VerticalStiffnessNPerM;
            _springAtRest[i] = (c.StaticLoadN - m * Units.StandardGravity) / c.WheelRateNPerM;
            _restRadius[i] = t.UnloadedRadiusM - _squashAtRest[i];
            _centreZ[i] = c.PositionB.Z + t.UnloadedRadiusM - _squashAtRest[i];
            // The wheel's path bends so that the roll centre stays where it is in the body: on the road, under the middle of the car.
            _curve[i] = (i % 2 == 0 ? -2 : 2) / (i < 2 ? spec.TrackFrontM : spec.TrackRearM);
            _qx += m * c.PositionB.Y;
            _qy -= m * c.PositionB.X;
            _inertiaWithoutWheels += PointMass(-m, CentreAt(i, 0));
            _patch[i] = i % 2 == 0 ? ContactPatch.For(t, c.StaticLoadN, settings) : _patch[i - 1];
            samples = Math.Max(samples, _patch[i].Count);
        }
        _road = new double[samples];
    }

    /// <summary>Throws when the numbers cannot belong to one car: a wheel heavier than the load it stands with, or wheels with more inertia than the whole car.</summary>
    public static void Check(CarSpec spec)
    {
        double body = spec.MassKg;
        var first = Vec3.Zero;
        var inertia = spec.InertiaB;
        for (int i = 0; i < 4; i++)
        {
            var c = spec.Corners[i];
            var t = spec.TyreAt(i);
            double m = spec.UnsprungMassKg[i];
            if (!(m > 0 && m * Units.StandardGravity < c.StaticLoadN)) throw new FormatException($"Unsprung mass of wheel {i}: {m} kg must be above 0 and weigh less than the {c.StaticLoadN:F0} N it stands with.");
            if (!(t.VerticalDampingNsPerM >= 0 && t.VerticalStiffnessPressureGain >= 0)) throw new FormatException("tyre.vertical_damping and tyre.vertical_stiffness_pressure_gain must not be negative.");
            var centre = new Vec3(c.PositionB.X, c.PositionB.Y, c.PositionB.Z + t.UnloadedRadiusM - c.StaticLoadN / t.VerticalStiffnessNPerM);
            body -= m; first += m * centre; inertia += PointMass(-m, centre);
        }
        var I = inertia + PointMass(-body, first * (-1 / body));        // the body's own, about its own centre of gravity
        double two = I.M00 * I.M11 - I.M01 * I.M10;
        double three = I.M00 * (I.M11 * I.M22 - I.M12 * I.M21) - I.M01 * (I.M10 * I.M22 - I.M12 * I.M20) + I.M02 * (I.M10 * I.M21 - I.M11 * I.M20);
        if (!(body > 0 && I.M00 > 0 && two > 0 && three > 0)) throw new FormatException("The wheels have more inertia than the whole car: check dimensions_mass.unsprung_mass_* against the car's yaw, pitch and roll inertia.");
    }

    /// <summary>Inertia of a point mass about O.</summary>
    internal static Mat3 PointMass(double m, Vec3 p) => new(
        m * (p.Y * p.Y + p.Z * p.Z), -m * p.X * p.Y, -m * p.X * p.Z,
        -m * p.X * p.Y, m * (p.X * p.X + p.Z * p.Z), -m * p.Y * p.Z,
        -m * p.X * p.Z, -m * p.Y * p.Z, m * (p.X * p.X + p.Y * p.Y));

    private Vec3 CentreAt(int i, double travel) => new(_spec.Corners[i].PositionB.X, _spec.Corners[i].PositionB.Y, _centreZ[i] + travel);

    // ----------------------------------------------------------- where the wheel is

    /// <summary>First thing in a substep, once the wheels' steering angles are known: where each wheel is in the body. Here the travel says it all.</summary>
    public virtual void Place(VehicleState s, StepWork w) { }

    /// <summary>The point of the wheel that is on the road at rest, and how it moves in the body. </summary>
    public virtual Vec3 Bottom(VehicleState s, int i)
    {
        double z = s.WheelTravel[i];
        var c = _spec.Corners[i].PositionB;
        return new Vec3(c.X, c.Y + 0.5 * _curve[i] * z * z, c.Z + z);
    }

    public virtual Vec3 Slide(VehicleState s, int i) => new Vec3(0, _curve[i] * s.WheelTravel[i], 1) * s.WheelTravelRate[i];

    /// <summary>The wheel's spin axis, pointing left. </summary>
    protected virtual Vec3 Axle(int i, double angle) => new(-Math.Sin(angle), Math.Cos(angle), 0);

    /// <summary>How fast the part that carries the wheel turns. [rad/s]</summary>
    protected virtual Vec3 TurningB(StepWork w, int i) => w.RatesB;

    /// <summary>
    /// A wheel is round: whichever way the car is pitched or the road climbs, it meets the road square to the road below its centre. This is
    /// the way there, in body axes, from <see cref="Bottom"/>: here the point that is lowest when the car stands level.
    /// </summary>
    protected virtual Vec3 Round(int i, Vec3 normalB, double angle)
    {
        double c = Math.Cos(angle), s = Math.Sin(angle), along = normalB.X * c + normalB.Y * s;
        double perUnit = _restRadius[i] / Math.Max(Math.Sqrt(along * along + normalB.Z * normalB.Z), 0.05);      // at least 0.05: a wheel lying flat has no lowest point
        return new Vec3(-perUnit * along * c, -perUnit * along * s, _restRadius[i] - perUnit * normalB.Z);
    }

    /// <summary>The road as the tyre reads it over its length, where there is something short to read; else the road at one point.</summary>
    public Road.GroundSample Road(Vehicle car, StepWork w, int i, ref int hint) => Road(car, w.R, w.Rt, w.P[i], w.WheelAngle[i], i, ref hint);

    private Road.GroundSample Road(Vehicle car, in Mat3 R, in Mat3 Rt, Vec3 at, double angle, int i, ref int hint)
    {
        var patch = _patch[i];
        var point = car.Ground.Sample(at.X, at.Y, ref hint);
        _overLength[i] = false;
        // In a leaning car the wheel's centre is not straight above the point asked for.
        if (!car.Ground.HasDetail(at.X, at.Y, patch.ReachM + _restRadius[i] * (Math.Abs(R.M20) + Math.Abs(R.M21)), hint)) return point;
        var axle = R * Axle(i, angle);
        double level = Math.Sqrt(axle.X * axle.X + axle.Y * axle.Y);
        if (level < 0.05) return point;        // the car lies on its side
        _overLength[i] = true;
        // The cams stand upright below the wheel's centre, one behind the other on a level line, whichever way the car is pitched.
        var low = at + R * Round(i, Rt * Vec3.UnitZ, angle);
        var ahead = new Vec3(axle.Y / level, -axle.X / level, 0);
        int h = hint;
        for (int j = 0; j < patch.Count; j++)
        {
            double x = patch.OffsetM(j);
            var sample = car.Ground.Sample(low.X + ahead.X * x, low.Y + ahead.Y * x, ref h);
            _road[j] = sample.Height - low.Z;
            if (j == patch.Count / 2) point = sample;
        }
        var (height, slope) = patch.Read(_road.AsSpan(0, patch.Count));
        // Across the wheel the road keeps the slope it has under the middle; along the wheel it has the slope between the cams.
        var under = point.Normal;
        var n = new Vec3(ahead.X, ahead.Y, slope).Cross(new Vec3(-ahead.Y, ahead.X, (under.X * ahead.Y - under.Y * ahead.X) / under.Z)).Normalized();
        // As a plane with this slope that squashes a round wheel as much as the cams are lifted, given by its height at the point asked for.
        return point with { Height = at.Z + height + n.Dot(R * Round(i, Rt * n, angle)) / n.Z, Normal = n };
    }

    // ------------------------------------------------------------------ the forces

    /// <summary>Load on the road from the squash of each tyre, and the force of each suspension. Moves the contact points to the road.</summary>
    public void Loads(Vehicle car, StepWork w, StepDiagnostics d)
    {
        var s = car.State;
        double[] z = s.WheelTravel, vz = s.WheelTravelRate;
        double rollF = _spec.ArbFrontNPerM * (z[0] - z[1]), rollR = _spec.ArbRearNPerM * (z[2] - z[3]);
        for (int i = 0; i < 4; i++)
        {
            var c = _spec.Corners[i];
            var t = _spec.TyreAt(i);
            var n = w.Normal[i];
            double toRoad = n.Z * (d.GroundHeight[i] - w.P[i].Z);
            if (_overLength[i])
            {
                // The road pushes through the wheel's centre, also where it climbs.
                var round = w.R * Round(i, w.Rt * n, w.WheelAngle[i]);
                toRoad -= n.Dot(round);
                MoveContact(w, i, round);
            }
            double squash = _squashAtRest[i] + toRoad, rate = -w.VP[i].Dot(n);
            if (i < 2 && _spec.SteerJackingArmM != 0) squash += (i == 0 ? 1 : -1) * _spec.SteerJackingArmM * Math.Sin(w.WheelAngle[i]);   // §7.19
            double load = 0, spring = 0;
            if (squash > 0)
            {
                double k = t.VerticalStiffnessNPerM * (car.Conditions?.VerticalStiffnessScale(i, t.VerticalStiffnessPressureGain) ?? 1);
                spring = k * squash;
                load = Math.Max(0, spring + t.VerticalDampingNsPerM * rate);
                // The forces act where the tyre meets the road, which is nearer to the wheel the more the tyre is squashed.
                MoveContact(w, i, n * toRoad);
            }
            double arb = i switch { 0 => rollF, 1 => -rollF, 2 => rollR, _ => -rollR }, damper = c.DamperForce(vz[i]);
            _suspension[i] = c.HangingForce(z[i], _springAtRest[i]) + damper + arb;
            w.Delta[i] = squash; w.DeltaDot[i] = rate; w.Load[i] = load; w.SpringLoad[i] = spring;
            w.SuspensionLossW += damper * vz[i];

            d.Contact[i] = load > 0;
            d.NormalLoad[i] = load;
            // Body against road, as the cars without wheel mass report it: what is drawn and heard.
            d.Compression[i] = c.DesignCompressionM + z[i] + Math.Max(squash, 0) - _squashAtRest[i];
            d.CompressionRate[i] = vz[i] + (squash > 0 ? rate : 0);
            d.WheelTravel[i] = z[i]; d.WheelTravelRate[i] = vz[i];
            d.TyreSquash[i] = Math.Max(squash, 0); d.SuspensionLoad[i] = _suspension[i];
        }
    }

    private void MoveContact(StepWork w, int i, Vec3 byE)
    {
        w.P[i] += byE;
        w.VP[i] += (w.R * TurningB(w, i)).Cross(byE);
        w.Arm[i] += w.Rt * byE;
    }

    /// <summary>
    /// Once the tyres and the brakes are known: what else pushes a wheel along its way, left for <see cref="Move"/>. Returns its power, which
    /// is not in that of the road's forces. Here there is nothing else. [W]
    /// </summary>
    public virtual double Carry(StepWork w) => 0;

    // ----------------------------------------------------------------- the motion

    /// <summary>
    /// Body and wheels together, semi-implicit Euler (§7.16.2). The unknowns are the accelerations of O, of the body's turning and of the
    /// four travels; the travels are eliminated first, then O, which leaves three equations for the turning.
    /// </summary>
    public virtual void Move(VehicleState s, StepWork w)
    {
        double[] z = s.WheelTravel, vz = s.WheelTravelRate;
        double M = w.MassKg, body = M - _unsprungKg;
        double wx = w.RatesB.X, wy = w.RatesB.Y, wz = w.RatesB.Z, w2 = wx * wx + wy * wy + wz * wz;
        var g = w.Rt * new Vec3(0, 0, -Units.StandardGravity);
        var f = w.Rt * w.ForceE;

        // Sums over the wheels: first moment of their travel (S) and its rate, J, and what each pushes along its travel.
        double S = 0, dS = 0, fz = f.Z, rx = 0, ry = 0, rz = 0;
        double jxx = 0, jyy = 0, jzz = 0, jxy = 0, jxz = 0, jyz = 0, bxx = 0, bxz = 0, byz = 0;
        Span<double> push = stackalloc double[4];
        for (int i = 0; i < 4; i++)
        {
            double m = _massKg[i], x = _spec.Corners[i].PositionB.X, y = _spec.Corners[i].PositionB.Y, c = _centreZ[i] + z[i];
            S += m * z[i]; dS += m * vz[i];
            jxx += m * (y * y + c * c); jyy += m * (x * x + c * c); jzz += m * (x * x + y * y);
            jxy -= m * x * y; jxz -= m * x * c; jyz -= m * y * c;
            bxx += m * c * c; bxz -= m * x * c; byz -= m * y * c;
            // Part of the road force that the links carry straight into the body, as the path of the wheel is not quite the body's z.
            var road = w.ContactForceB[i];
            double onBody = _suspension[i] - _curve[i] * z[i] * road.Y;
            double turn = wx * x + wy * y, centrifugal = wz * (turn + wz * c) - c * w2;
            push[i] = road.Z + m * g.Z - onBody - m * centrifugal;
            fz += -road.Z - m * g.Z + onBody + m * (wz * (turn + wz * _centreZ[i]) - _centreZ[i] * w2);
            // Turning moment about O: minus the reaction of the wheel's push, minus its Coriolis force.
            double coriolis = 2 * m * vz[i];
            rx -= push[i] * y + coriolis * c * wx;
            ry += push[i] * x - coriolis * c * wy;
            rz += coriolis * turn;
        }

        var J = _inertiaWithoutWheels + new Mat3(jxx, jxy, jxz, jxy, jyy, jyz, jxz, jyz, jzz);
        var rates = new Vec3(wx, wy, wz);
        var r = w.MomentB - rates.Cross(J * rates) + new Vec3(rx - S * g.Y, ry + S * g.X, rz);
        double ax = f.X - S * wx * wz - 2 * dS * wy, ay = f.Y - S * wy * wz + 2 * dS * wx;
        r += new Vec3(S / M * ay + _qx * fz / body, -S / M * ax + _qy * fz / body, 0);

        double o = S * S / M;
        var A = _inertiaWithoutWheels + new Mat3(
            bxx - o - _qx * _qx / body, -_qx * _qy / body, bxz,
            -_qx * _qy / body, bxx - o - _qy * _qy / body, byz,
            bxz, byz, jzz);
        var turning = A.Inverse() * r;
        double az = (fz + _qx * turning.X + _qy * turning.Y) / body;
        var acc = new Vec3((ax - S * turning.Y) / M, (ay + S * turning.X) / M, az);

        double dt = w.Dt;
        s.VelocityE += dt * (w.R * acc);
        s.AngularVelocityB += dt * turning;
        for (int i = 0; i < 4; i++)
        {
            var c = _spec.Corners[i].PositionB;
            vz[i] += dt * (push[i] / _massKg[i] - (az + turning.X * c.Y - turning.Y * c.X));
            z[i] += dt * vz[i];
        }
    }

    // ------------------------------------------------------------------ bookkeeping

    /// <summary>What the wheels' own motion, the suspension and the tyres' springs add to the energy of a car without wheel mass. [J]</summary>
    public virtual double ExtraEnergyJ(Vehicle car, double[] wheelAngle)
    {
        var s = car.State;
        var R = s.OrientationEB.ToMatrix();
        var Rt = R.Transposed();
        var v = Rt * s.VelocityE;
        var rates = s.AngularVelocityB;
        double[] z = s.WheelTravel, vz = s.WheelTravelRate;
        double e = 0, S = 0, dS = 0;
        for (int i = 0; i < 4; i++)
        {
            double m = _massKg[i];
            var c = _spec.Corners[i];
            S += m * z[i]; dS += m * vz[i];
            e += 0.5 * rates.Dot((PointMass(m, CentreAt(i, z[i])) + PointMass(-m, CentreAt(i, 0))) * rates);
            e += m * vz[i] * (rates.X * c.PositionB.Y - rates.Y * c.PositionB.X) + 0.5 * m * vz[i] * vz[i];
            e += c.HangingEnergy(z[i], _springAtRest[i]);
            e += TyreEnergyJ(car, R, Rt, wheelAngle[i], i);
        }
        e += v.Dot(rates.Cross(new Vec3(0, 0, S))) + v.Z * dS + S * Units.StandardGravity * R.M22;
        double df = z[0] - z[1], dr = z[2] - z[3];
        return e + 0.5 * _spec.ArbFrontNPerM * df * df + 0.5 * _spec.ArbRearNPerM * dr * dr;
    }

    /// <summary>What the spring of a tyre holds. [J]</summary>
    protected double TyreEnergyJ(Vehicle car, in Mat3 R, in Mat3 Rt, double angle, int i)
    {
        var s = car.State;
        var p = s.PositionE + R * Bottom(s, i);
        int hint = s.GroundHint[i];
        var ground = Road(car, R, Rt, p, angle, i, ref hint);
        var n = ground.Normal;
        double squash = Math.Max(0, _squashAtRest[i] + n.Z * (ground.Height - p.Z) - (_overLength[i] ? n.Dot(R * Round(i, Rt * n, angle)) : 0));
        return 0.5 * _spec.TyreAt(i).VerticalStiffnessNPerM * squash * squash;
    }
}
