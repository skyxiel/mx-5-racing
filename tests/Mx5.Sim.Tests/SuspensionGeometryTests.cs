using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using Mx5.Sim.Headless;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Road;
using Mx5.Sim.Tyres;
using Xunit;
using Xunit.Abstractions;
using static Mx5.Sim.Tests.WheelMassTests;

namespace Mx5.Sim.Tests;

/// <summary>
/// Wheels led by their suspension (PHYSICS_MODEL §7.20, ADR-324). The oracles do not use the model's own equations: every wheel is drawn
/// once more from its table, with the front wheels turned about their steering axis by trial, and Newton's laws are asked of every mass.
/// Load transfer, anti-dive, anti-lift and anti-squat are compared with calculations by hand.
/// </summary>
public class SuspensionGeometryTests(ITestOutputHelper output)
{
    private const double Deg = Math.PI / 180;
    private static readonly double G = Units.StandardGravity;
    private static SimSettings On => TestCar.Settings;
    private static readonly string[] Cases = ["low", "middle", "high"];
    /// <summary>The cars whose suspension geometry is known.</summary>
    private static readonly string[] Known = ["cup_2026", "road_nd2_club"];

    private static CarSpec Spec(string id, string geometryCase) { var s = WheelMassTests.Spec(id); return s with { Movement = s.Movement!.As(geometryCase) }; }

    /// <summary>+1 on the left, -1 on the right.</summary>
    private static double Side(int i) => i % 2 == 0 ? 1 : -1;
    private static double Slope(Func<double, double> f, double x, double h = 1e-5) => (f(x + h) - f(x - h)) / (2 * h);
    private static Vec3 Slope(Func<double, Vec3> f, double x, double h = 1e-5) => (f(x + h) - f(x - h)) / (2 * h);

    /// <summary>One wheel drawn in the body from the numbers of the car, for a steering wheel that is held.</summary>
    internal sealed class Drawn
    {
        private readonly CarSpec _s;
        private readonly int _i;
        private readonly double _steered;
        private readonly Vec3 _rest;
        /// <summary>From the centre to the road at rest. [m]</summary>
        public readonly double Radius;

        /// <param name="steered">Where the steering alone points this wheel, + = left. [rad]</param>
        public Drawn(CarSpec s, int i, double steered)
        {
            _s = s; _i = i;
            var t = s.TyreAt(i);
            Radius = t.UnloadedRadiusM - s.Corners[i].StaticLoadN / t.VerticalStiffnessNPerM;
            // At rest, with straight wheels, the lowest point stands where the car's data has the wheel.
            _rest = s.Corners[i].PositionB - Radius * Down(Axle(0), Vec3.UnitZ);
            _steered = steered;
        }

        public WheelPose Pose(double z)
        {
            var path = _i < 2 ? _s.Movement?.Front : _s.Movement?.Rear;
            if (path != null) { path.At(z, out var p); return p; }
            return new WheelPose { Out = -z * z / (_i < 2 ? _s.TrackFrontM : _s.TrackRearM) };      // not known: the roll centre stays on the road
        }

        /// <summary>Where it points, + = left.</summary>
        public double Heading(double z) => _steered - Side(_i) * (_s.ToeRad[_i] + Pose(z).ToeIn);

        public Vec3 Centre(double z) { var p = Pose(z); return _rest + new Vec3(p.Forward, Side(_i) * p.Out, z); }

        /// <summary>Its lowest point, in a car that stands level.</summary>
        public Vec3 Lowest(double z) => Centre(z) + Radius * Down(Axle(z), Vec3.UnitZ);

        /// <summary>Spin axis, pointing left. The top of a wheel with camber + leans outward; its axis then points up on the other side.</summary>
        public Vec3 Axle(double z)
        {
            double ahead = -Side(_i) * (_s.ToeRad[_i] + Pose(z).ToeIn), lean = -Side(_i) * (_s.StaticCamberRad[_i] + Pose(z).Camber);
            var straight = new Vec3(-Math.Sin(ahead) * Math.Cos(lean), Math.Cos(ahead) * Math.Cos(lean), Math.Sin(lean));
            if (_i > 1 || _steered == 0) return straight;
            // The steering axis leans back by the caster and inward by the kingpin inclination. Turn about it until the wheel points where it should.
            var k = new Vec3(-Math.Tan(_s.CasterRad), -Side(_i) * Math.Tan(_s.KingpinInclinationRad), 1).Normalized();
            Vec3 Turned(double a) => straight * Math.Cos(a) + k.Cross(straight) * Math.Sin(a) + k * (k.Dot(straight) * (1 - Math.Cos(a)));
            double lo = -1.3, hi = 1.3;
            for (int n = 0; n < 60; n++)
            {
                double mid = 0.5 * (lo + hi);
                var a = Turned(mid);
                if (Math.Atan2(-a.X, a.Y) < ahead + _steered) lo = mid; else hi = mid;
            }
            return Turned(0.5 * (lo + hi));
        }
    }

    /// <summary>From the centre of a round wheel towards the point that is nearest to a road with this normal.</summary>
    private static Vec3 Down(Vec3 axle, Vec3 normal) => (axle * axle.Dot(normal) - normal).Normalized();

    internal static double[] Steered(CarSpec s, double steerCmd) =>
        Vehicle.WheelAngles(s, steerCmd * s.RoadWheelLockRad).Select((a, i) => a + Side(i) * s.ToeRad[i]).ToArray();

    // --------------------------------------------------------------- the equations

    public static TheoryData<string> Sprung => SprungCars;

    /// <summary>
    /// From random states on leaning roads, with slipping tyres, brakes, steering up to the lock, outside forces and any amount of fuel: the
    /// accelerations of one substep must satisfy Newton's laws for each wheel along its way, for the whole car, and for its angular momentum
    /// about a fixed point. The parts' accelerations come from differencing their drawn paths. The load on each tyre must be that of a round
    /// wheel, and lean and heading those of the drawing. The road is read over each tyre's length here, which is right however the car lies.
    /// </summary>
    [Theory]
    [MemberData(nameof(Sprung))]
    public void EveryMassObeysNewton(string id) => Newton(id, false);

    /// <summary>The same on a kerb: the road then pushes square to itself through the centre of the wheel. How much, the tests of the patch and of kerbs say.</summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    [InlineData("gt3")]
    public void EveryMassObeysNewton_OnAKerb(string id) => Newton(id, true);

    private void Newton(string id, bool onKerb)
    {
        var rnd = new Random(20270102);
        double R(double a) => a * (2 * rnd.NextDouble() - 1);
        Vec3 V(double a) => new(R(a), R(a), R(a));
        double worstWheel = 0, worstForce = 0, worstMoment = 0, side = 0, lean = 0, twist = 0;
        int touching = 0, climbing = 0;
        for (int n = 0; n < 200; n++)
        {
            var s = NoAir(WheelMassTests.Spec(id));
            TyreSpec Calm(TyreSpec t) => t with { CarcassDampingRatioLong = 0 };                        // so that the force shown is the force on the car
            s = s with { Tyre = Calm(s.Tyre), TyreRear = s.TyreRear is null ? null : Calm(s.TyreRear), Movement = s.Movement?.As(Cases[n % 3]) };
            var v = new Vehicle(s, On);
            Assert.True(v.WheelsHaveMass);
            var tank = v.Fuel = Tank(50 * rnd.NextDouble());
            var plane = new Plane(onKerb || n % 3 == 0 ? Vec3.UnitZ : new Vec3(R(0.2), R(0.2), 1), onKerb ? 0 : R(0.5));
            v.Ground = new Read(onKerb ? new Kerb(R(1.6), 0.05, 0.15, 0.30) : plane, true);
            v.Reset(onKerb ? 0 : R(20), onKerb ? 0 : R(20), onKerb ? R(0.3) : R(3));
            v.State.OrientationEB = (v.State.OrientationEB * Quat.FromEuler(0, R(0.1), R(0.06))).Normalized();
            v.State.PositionE += new Vec3(0, 0, R(0.02));
            double speed = 20 + R(15);
            v.State.VelocityE = v.State.OrientationEB.ToMatrix() * new Vec3(speed, 0, 0) + V(3); v.State.AngularVelocityB = V(1.5);
            for (int i = 0; i < 4; i++)
            {
                v.State.WheelTravel[i] = R(0.045); v.State.WheelTravelRate[i] = R(1.5);
                v.State.WheelSpin[i] = speed / s.TyreAt(i).RollingRadiusM * (1 + R(0.1)); v.State.SlipKappa[i] = R(0.1); v.State.SlipQ[i] = R(0.1);
            }
            var b = v.State.Clone();
            var load = new TestLoads { ForceE = V(4000), MomentB = V(3000) };
            var u = new DriverInputs { SteerCmd = n % 4 == 0 ? 0 : R(1), Brake = n % 2 == 0 ? 0 : rnd.NextDouble() };
            v.StepSubstep(u, load, true);

            var wheel = Steered(s, u.SteerCmd).Select((a, i) => new Drawn(s, i, a)).ToArray();
            var rest = Steered(s, 0).Select((a, i) => new Drawn(s, i, a).Centre(0)).ToArray();
            var parts = new Parts(s, rest);
            var acceleration = (v.State.VelocityE - b.VelocityE) / v.Dt;
            var turn = (v.State.AngularVelocityB - b.AngularVelocityB) / v.Dt;
            var slide = Enumerable.Range(0, 4).Select(i => (v.State.WheelTravelRate[i] - b.WheelTravelRate[i]) / v.Dt).ToArray();

            // The car a moment later or earlier, if these accelerations stay what they are.
            const double H = 3e-5;
            Mat3 Turned(double t) => (b.OrientationEB * Quat.ExpPure(0.5 * (b.AngularVelocityB * t + turn * (0.5 * t * t)))).ToMatrix();
            Vec3 Origin(double t) => b.PositionE + b.VelocityE * t + acceleration * (0.5 * t * t);
            double Up(int i, double t) => b.WheelTravel[i] + b.WheelTravelRate[i] * t + 0.5 * slide[i] * t * t;
            Vec3 WheelAt(int i, double t) => Origin(t) + Turned(t) * wheel[i].Centre(Up(i, t));
            Vec3 BodyAt(double t) => Origin(t) + Turned(t) * parts.Body;
            Vec3 Acc(Func<double, Vec3> path) => (path(H) - 2 * path(0) + path(-H)) / (H * H);
            Vec3 Spin(double t) => Turned(t) * (parts.BodyInertia * (b.AngularVelocityB + turn * t));

            var R0 = Turned(0);
            var g = new Vec3(0, 0, -G);
            var force = load.ForceE + (s.MassKg + tank.ExtraMassKg) * g;
            var moment = b.PositionE.Cross(load.ForceE) + R0 * load.MomentB + BodyAt(0).Cross(parts.BodyKg * g) + Origin(0).Cross(tank.ExtraMassKg * g);
            var momentum = parts.BodyKg * Acc(BodyAt) + tank.ExtraMassKg * Acc(Origin);
            var angular = BodyAt(0).Cross(parts.BodyKg * Acc(BodyAt)) + (Spin(H) - Spin(-H)) / (2 * H) + Origin(0).Cross(tank.ExtraMassKg * Acc(Origin));
            for (int i = 0; i < 4; i++)
            {
                double z = b.WheelTravel[i];
                var t = s.TyreAt(i);
                var normal = onKerb ? v.Diag.GroundNormal[i] : plane.N;
                bool level = !onKerb || normal.Z == 1 && v.Diag.GroundHeight[i] < 1e-9;
                if (!level) climbing++;
                // How far the lowest point of the round wheel is above the road, now and a moment later.
                double Gap(double at)
                {
                    var low = WheelAt(i, at) + wheel[i].Radius * Down(Turned(at) * wheel[i].Axle(Up(i, at)), normal);
                    return (low - new Vec3(0, 0, plane.At(0, 0))).Dot(normal);
                }
                double squash = parts.Squash0[i] - Gap(0), rate = -Slope(Gap, 0);
                double push = squash > 0 ? Math.Max(0, t.VerticalStiffnessNPerM * squash + t.VerticalDampingNsPerM * rate) : 0;
                // On a slope s the cams of the unloaded tyre read s²/2 of the load at rest more (§7.16.3); on a level road it is exact.
                if (level) Assert.InRange(v.Diag.NormalLoad[i] - push, -0.02, 0.02 + 0.5 * (1 / (normal.Z * normal.Z) - 1) * s.Corners[i].StaticLoadN);
                push = v.Diag.NormalLoad[i];

                var axle = R0 * wheel[i].Axle(z);
                Assert.Equal(wheel[i].Heading(z), v.Diag.SteerAngle[i], 1e-9);
                Assert.Equal(-Side(i) * Math.Asin(axle.Dot(normal)), v.Diag.Camber[i], 1e-9);
                lean = Math.Max(lean, Math.Abs(v.Diag.Camber[i]));

                // What the road does to the tyre: along its normal, along the rolling direction and square to both, where the tyre meets it.
                var rolls = axle.Cross(normal).Normalized();
                var road = normal * push + rolls * v.Diag.Fx[i] + normal.Cross(rolls) * v.Diag.Fy[i];
                var acts = WheelAt(i, 0) + wheel[i].Radius * Down(axle, normal) + normal * (v.Diag.TyreSquash[i] - parts.Squash0[i]);
                if (push > 0) { touching++; side = Math.Max(side, Math.Abs(v.Diag.Fy[i])); twist = Math.Max(twist, Math.Abs(v.Diag.Mz[i])); }

                // One wheel: its mass times its acceleration along its way is what pushes it that way. As it moves, its carrier turns; the tyre's
                // twist, the sideways force at the road and the brake, which holds on to the carrier, push through that turn.
                var way = R0 * Slope(wheel[i].Centre, z);
                var turns = R0 * wheel[i].Axle(z).Cross(Slope(wheel[i].Axle, z));
                var acc = Acc(at => WheelAt(i, at));
                double pushed = road.Dot(way) + ((acts - WheelAt(i, 0)).Cross(road) + normal * v.Diag.Mz[i]).Dot(turns)
                    - v.Diag.BrakeTorque[i] * wheel[i].Pose(z).NoseDownSlope - v.Diag.SuspensionLoad[i];
                worstWheel = Math.Max(worstWheel, Math.Abs(parts.M[i] * (acc - g).Dot(way) - pushed));

                force += road;
                moment += acts.Cross(road) + normal * v.Diag.Mz[i] + WheelAt(i, 0).Cross(parts.M[i] * g);
                momentum += parts.M[i] * acc;
                angular += WheelAt(i, 0).Cross(parts.M[i] * acc);
            }
            worstForce = Math.Max(worstForce, (momentum - force).Length);
            worstMoment = Math.Max(worstMoment, (angular - moment).Length);
        }
        output.WriteLine($"{id}: 200 states, {touching} loaded tyres{(onKerb ? $", {climbing} wheels on the kerb" : "")} with up to {side:F0} N sideways, {twist:F0} N m of twist and {lean / Deg:F1} deg of lean; largest error: wheel {worstWheel:E1} N, whole car {worstForce:E1} N, turning {worstMoment:E1} N m");
        Assert.True(touching > 300 && side > 3000 && lean > 7 * Deg && (!onKerb || climbing > 60 && climbing < 400));
        Assert.True(worstWheel < 0.02 && worstForce < 0.2 && worstMoment < 2, "every mass follows Newton's laws");
    }

    // ------------------------------------------------------------- forces by hand

    /// <summary>
    /// T-VD-5 in a real turn. By hand, for a car that turns steadily: the side force of an axle times the height of its roll centre goes straight
    /// through the links, and only the rest rolls the body on springs, anti-roll bars and tyres. Each axle's load transfer, and the roll. The side
    /// force is taken from the tyres, because the car slows down a little and then it is not quite the share of the weight.
    /// A rear wheel then leans by what the body rolls and by what its table gives for the way it has moved (T-CAM-3).
    /// </summary>
    [Theory]
    [InlineData("cup_2026", "low")]
    [InlineData("cup_2026", "middle")]
    [InlineData("cup_2026", "high")]
    [InlineData("road_nd2_club", "low")]
    [InlineData("road_nd2_club", "middle")]
    [InlineData("road_nd2_club", "high")]
    public void InASteadyTurn_LoadTransferFollowsTheRollCentres(string id, string geometry)
    {
        var s = NoAir(Spec(id, geometry));
        s = s with { Drivetrain = s.Drivetrain with { LsdPreloadNm = 0, LsdLockingAccel = 0, LsdLockingDecel = 0 } };     // else it drives the inner rear wheel and brakes the outer one
        var v = new Vehicle(s, On);
        v.Reset(0, 0, 0, 20);
        for (int k = 0; k < 4 * 240; k++) v.Tick(new DriverInputs { SteerCmd = 0.33 * G * s.WheelbaseM / 400 / s.RoadWheelLockRad });
        double ay = (v.State.OrientationEB.ToMatrix().Transposed() * v.Diag.AccelerationE).Y, roll = v.State.OrientationEB.ToEuler().Roll;
        Assert.InRange(ay / G, 0.2, 0.4);
        double SideForce(int i) => v.Diag.Fy[i] * Math.Cos(v.Diag.SteerAngle[i]) + v.Diag.Fx[i] * Math.Sin(v.Diag.SteerAngle[i]);

        (double[] Shift, double Roll) ByHand(bool rollCentres)
        {
            double[] shift = new double[2];
            // Moment of the loads of one axle in a car that rolls by this much, and how far its suspension rolls.
            (double Moment, double Suspension) Axle(int a, double body)
            {
                var c = s.Corners[2 * a];
                double t = a == 0 ? s.TrackFrontM : s.TrackRearM, kt = s.TyreAt(2 * a).VerticalStiffnessNPerM;
                double springs = 0.5 * c.WheelRateNPerM * t * t + (a == 0 ? s.ArbFrontNPerM : s.ArbRearNPerM) * t * t, tyres = 0.5 * kt * t * t;
                double side = SideForce(2 * a) + SideForce(2 * a + 1), links = 0;
                if (rollCentres)
                {
                    var path = a == 0 ? s.Movement!.Front : s.Movement!.Rear;
                    path.At(0, out var p);
                    // The wheels weigh on the links too: their own inertia acts at their centres, whose way is not that of the foot.
                    links = side * path.RollCentreM(t, s.TyreAt(2 * a).UnloadedRadiusM - c.StaticLoadN / kt) - 2 * s.UnsprungMassKg[2 * a] * ay * 0.5 * t * p.OutSlope;
                }
                double suspension = (tyres * body - links) / (springs + tyres);
                return (tyres * (body - suspension), suspension);
            }
            double Missing(double body)
            {
                double sum = -s.MassKg * ay * s.CgHeightM;
                for (int a = 0; a < 2; a++)
                {
                    var (moment, suspension) = Axle(a, body);
                    double t = a == 0 ? s.TrackFrontM : s.TrackRearM, centre = rollCentres ? (a == 0 ? s.Movement!.Front : s.Movement!.Rear).RollCentreM(t, 0.295) : 0;
                    shift[a] = moment / t;
                    sum += moment - 2 * s.Corners[2 * a].StaticLoadN * (s.CgHeightM * body - centre * suspension);      // the weight moves sideways
                }
                return sum;
            }
            double lo = 0, hi = 0.2;
            for (int n = 0; n < 50; n++) { double mid = 0.5 * (lo + hi); if (Missing(mid) < 0) lo = mid; else hi = mid; }
            return ([shift[0], shift[1]], lo);
        }

        double[] seen = [0.5 * (v.Diag.NormalLoad[1] - v.Diag.NormalLoad[0]), 0.5 * (v.Diag.NormalLoad[3] - v.Diag.NormalLoad[2])];
        var (hand, rolled) = ByHand(true);
        var (without, far) = ByHand(false);
        output.WriteLine($"{id}, {geometry}, {ay / G:F3} g: front {seen[0]:F1} N (by hand {hand[0]:F1}, with roll centres on the road {without[0]:F1}), rear {seen[1]:F1} N ({hand[1]:F1}, {without[1]:F1}), roll {roll / Deg:F3} deg ({rolled / Deg:F3}, {far / Deg:F3})");
        Assert.InRange(seen.Sum() / hand.Sum(), 0.995, 1.005);
        for (int a = 0; a < 2; a++) Assert.InRange(seen[a] / hand[a], 0.98, 1.02);
        Assert.InRange(roll / rolled, 0.98, 1.02);
        Assert.True(without[0] / seen[0] > 1.04 && far / roll > 1.04, "and without them it would not fit");

        for (int i = 2; i < 4; i++)
        {
            s.Movement!.Rear.At(v.State.WheelTravel[i], out var p);
            Assert.Equal(s.StaticCamberRad[i] + p.Camber - Side(i) * roll, v.Diag.Camber[i], 0.02 * Deg);
            if (i == 3) output.WriteLine($"   rear right: {s.StaticCamberRad[i] / Deg:F2} deg at rest, {v.Diag.Camber[i] / Deg:F2} now: {roll / Deg:F2} from the roll, {p.Camber / Deg:F2} from {v.State.WheelTravel[i] * 1000:F1} mm up");
        }
    }

    /// <summary>
    /// Mazda gives 3.7 degrees of anti-dive at the front and 22.2 of anti-lift at the rear (RR-340): under braking the links carry tan(angle) of an
    /// axle's braking force, so much less reaches the front springs and so much more the rear ones. Under power it is the driving slope of the
    /// rear axle. Measured at constant speed, with a force at the centre of gravity that holds the car and a moment that keeps it level. The
    /// angles belong to 360 mm of ride height, and seen from the side the carrier swings about a point: in a car that stands lower the slopes
    /// are less by its turn per metre times that. Without the moment the car dives and squats, but less than without this geometry.
    /// </summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void AntiDiveAntiLiftAndAntiSquat_AreTheirAngles(string id)
    {
        double lower = 0.360 - WheelMassTests.Spec(id).Movement!.Front.RestHeightM;
        foreach (var (geometry, drive) in new[] { ("low", 0.1), ("middle", 0.2), ("high", 0.3) })
        {
            (double Front, double Rear, double Pitch, double Force) Run(CarSpec s, bool brake, bool level, double force)
            {
                s = NoAir(s);
                var v = new Vehicle(s, On) { AutoClutch = false };
                v.Reset(0, 0, 0, 20, brake ? 0 : 3);
                for (int k = 0; k < 4 * 240; k++)
                {
                    double hold = -v.Diag.Fx.Sum() + 20 * s.MassKg * (20 - v.State.VelocityE.X);
                    v.Tick(new DriverInputs { Brake = brake ? force : 0, Throttle = brake ? 0 : force }, new TestLoads { ForceE = new Vec3(hold, 0, 0), MomentB = new Vec3(0, level ? -4e6 * v.State.OrientationEB.ToEuler().Pitch - 1e5 * v.State.AngularVelocityB.Y : 0, 0) });
                }
                Assert.InRange(v.State.VelocityE.X, 19.9, 20.1);
                Assert.True(v.State.WheelTravelRate.Max(Math.Abs) < 1e-3);
                double More(int a) => Enumerable.Range(a, 2).Sum(i => v.Diag.SuspensionLoad[i] + s.UnsprungMassKg[i] * G - v.Diag.NormalLoad[i]) / (v.Diag.Fx[a] + v.Diag.Fx[a + 1]);
                return (brake ? More(0) : 0, More(2), v.State.OrientationEB.ToEuler().Pitch, v.Diag.Fx.Sum());
            }
            var s = Spec(id, geometry);
            // Leaning or toed wheels push sideways too, and rolling resistance brakes without holding on to the hub carrier: neither is the question here.
            s = s with { StaticCamberRad = [0, 0, 0, 0], ToeRad = [0, 0, 0, 0], Tyre = s.Tyre with { RollingResistanceCoeff = 0 } };
            var braking = Run(s, true, true, 0.05); var driving = Run(s, false, true, 0.4);
            double dive = Run(s, true, false, 0.25).Pitch, squat = Run(s, false, false, 1).Pitch;
            double dive0 = Run(s with { Movement = null }, true, false, 0.25).Pitch, squat0 = Run(s with { Movement = null }, false, false, 1).Pitch;
            output.WriteLine($"{id}, {geometry}: braking with {-braking.Force / s.MassKg / G:F2} g the links carry {Math.Atan(braking.Front) / Deg:F2} deg at the front, {Math.Atan(-braking.Rear) / Deg:F2} deg at the rear; braking five times as hard dips the nose {dive / Deg:F2} deg instead of {dive0 / Deg:F2}. Driving with {driving.Force / s.MassKg / G:F2} g: a slope of {-driving.Rear:F3} at the rear; full throttle in third lifts the nose {-squat / Deg:F2} deg instead of {-squat0 / Deg:F2}");
            double front = Math.Tan(3.7 * Deg), rear = Math.Tan(22.2 * Deg), frontTurn = 1 / 2.310, rearTurn = (rear - drive) / 0.295;
            Assert.Equal(front - frontTurn * lower, braking.Front, 0.004);
            Assert.Equal(rear - rearTurn * lower, -braking.Rear, 0.012);
            Assert.Equal(drive - rearTurn * lower, -driving.Rear, 0.008);
            Assert.True(dive > 0 && dive < 0.95 * dive0 && squat < 0 && squat > squat0, "it dives and squats less");
        }
    }

    /// <summary>A car held up in the air hangs its wheels on the dampers' stops: 50 and 64 mm down for the road car, not the 242 mm of its free springs.</summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void HeldInTheAir_TheWheelsHangOnTheirStops(string id)
    {
        var s = NoAir(WheelMassTests.Spec(id));
        var v = new Vehicle(s, On) { GroundHeightM = -100 };
        v.Reset(0, 0, 0);
        for (int k = 0; k < 3 * 240; k++) v.Tick(default, new TestLoads { ForceE = new Vec3(0, 0, s.MassKg * (G - 5 * v.State.VelocityE.Z)) });
        using var file = CarFile(id);
        for (int i = 0; i < 4; i++)
        {
            var c = s.Corners[i];
            double stop = Entry(file, "suspension.droop_from_rest_" + (i < 2 ? "front" : "rear"))!.Value.GetProperty("value").GetDouble() / 1000;
            double left = c.WheelRateNPerM * Math.Max(0, Free(i) - stop), want = stop + (left + s.UnsprungMassKg[i] * G) / 1e6;
            output.WriteLine($"{id}, wheel {i}: {-v.State.WheelTravel[i] * 1000:F1} mm down; stop at {stop * 1000:F0} mm, spring free at {Free(i) * 1000:F0} mm");
            Assert.Equal(want, -v.State.WheelTravel[i], 2e-4);
        }
        double Free(int i) => (s.Corners[i].StaticLoadN - s.UnsprungMassKg[i] * G) / s.Corners[i].WheelRateNPerM;
    }

    // ----------------------------------------------------------- steering and lean

    /// <summary>
    /// T-STG-3: a front wheel leans as it steers, the outer one inwards at the top because of the caster, both outwards a little because of the
    /// kingpin inclination. The formula of §7.5 holds for small angles; the drawn wheel, turned about its axis, holds for all.
    /// </summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    [InlineData("gt3")]
    public void AFrontWheelLeansAsItSteers(string id)
    {
        var s = WheelMassTests.Spec(id);
        double worst = 0;
        foreach (double cmd in new[] { -1, -0.5, -0.2, 0, 0.2, 0.5, 1.0 })
        {
            var v = new Vehicle(s, On);
            v.Reset(0, 0, 0);
            v.StepSubstep(new DriverInputs { SteerCmd = cmd }, default, true);
            double[] steered = Steered(s, cmd);
            for (int i = 0; i < 2; i++)
            {
                double formula = s.StaticCamberRad[i] + SteeringGeometry.CamberWithSteerRad(s.CasterRad, s.KingpinInclinationRad, steered[i], (int)-Side(i));
                Assert.Equal(-Side(i) * Math.Asin(new Drawn(s, i, steered[i]).Axle(0).Z), v.Diag.Camber[i], 1e-9);
                worst = Math.Max(worst, Math.Abs(formula - v.Diag.Camber[i]));
                if (Math.Abs(cmd) == 1) output.WriteLine($"{id}, {(i == 0 ? "left" : "right")} wheel steered {steered[i] / Deg:F1} deg: camber {v.Diag.Camber[i] / Deg:F2} deg (formula {formula / Deg:F2}), {s.StaticCamberRad[i] / Deg:F2} when straight");
            }
            if (cmd == 1) Assert.True(v.Diag.Camber[1] < s.StaticCamberRad[1] - 2 * Deg && v.Diag.Camber[0] > s.StaticCamberRad[0] + 2 * Deg, "steering left, the outer wheel leans in");
        }
        Assert.True(worst < 0.5 * Deg, $"the formula is {worst / Deg:F2} deg off");
    }

    /// <summary>
    /// T-CAM-1, T-CAM-2 (§7.20.4): a wheel whose top leans to the left pulls to the left, by camber stiffness x lean x load when it has no slip, and
    /// without a twist. Its grip over both directions falls with the square of the lean, and a part of the pull is left at the limit, so leaning
    /// into the turn helps up to a lean that can be written down.
    /// </summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void ALeaningTyre_PullsTheWayItLeans_AndGripsALittleLess(string id)
    {
        var t = WheelMassTests.Spec(id).Tyre;
        var tyre = new Mx5T1(t with { CarcassDampingRatioLong = 0 });
        var slippery = TyreSurface.Reference with { MuScale = 0.4 };
        TyreForces At(double load, double alpha, double lean, double kappa = 0, bool wet = false) =>
            tyre.Evaluate(load, kappa, Math.Tan(alpha), Math.Sin(lean), 30, 0, 0, 100, 250, wet ? slippery : TyreSurface.Reference);
        foreach (double load in new[] { 1500.0, 3000, 5500 })
        {
            double mu = tyre.PeakMuAt(load).MuY;
            // On a slippery road the share of the pull that is left at the limit is as much smaller as the grip.
            double Most(int side, bool wet) => Enumerable.Range(0, 1200).Max(k => side * At(load, 0.0005 * (k - 600), -2 * Deg, 0, wet).Fy);
            Assert.Equal(0.4 * (Most(1, false) - Most(-1, false)), Most(1, true) - Most(-1, true), 2e-4 * load);
            foreach (double lean in new[] { -6 * Deg, -2 * Deg, 3 * Deg })
            {
                var f = At(load, 0, lean);
                Assert.InRange(f.Fy / (-t.CamberStiffness * Math.Sin(lean) * load), 0.97, 1.02);
                Assert.Equal(0, f.Mz, 1e-9);
                double left = 0, right = 0;
                for (double a = -0.3; a <= 0.3; a += 0.0005) { double y = At(load, a, lean).Fy; left = Math.Max(left, y); right = Math.Max(right, -y); }
                Assert.Equal(mu * load / (1 + t.CamberMuLoss * Math.Pow(Math.Sin(lean), 2)), 0.5 * (left + right), 1e-4 * load);
                Assert.Equal(-t.CamberThrustAtPeak * t.CamberStiffness * Math.Sin(lean) * load, 0.5 * (left - right), 1e-4 * load);
                // A locked wheel sliding straight ahead is pushed against its motion, hardly sideways; the whole force stays within the grip.
                var locked = At(load, 0, lean, -1);
                Assert.True(Math.Abs(locked.Fy) < 0.02 * Math.Abs(locked.Fx));
            }
        }
        double MostTo(double lean) => Enumerable.Range(0, 400).Max(k => At(3000, 0.0005 * k, lean).Fy);
        double best = Enumerable.Range(0, 800).Select(k => -0.01 * k * Deg).MaxBy(MostTo), m = tyre.PeakMuAt(3000).MuY, share = t.CamberThrustAtPeak * t.CamberStiffness;
        output.WriteLine($"{id}: most force to the left with the top {-best / Deg:F2} deg to the left (by hand {share / (2 * m * t.CamberMuLoss) / Deg:F2}), {MostTo(best) / MostTo(0) - 1:P2} more than upright");
        Assert.Equal(share / (2 * m * t.CamberMuLoss), -best, 0.15 * Deg);
    }

    /// <summary>
    /// T-CAM-4 (KL-058): on the skidpad the car now has a best camber, and it is negative and moderate, whichever case the tables take. Before, every
    /// camber gave the same grip.
    /// </summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void TheBestSkidpadCamber_IsNegativeAndModerate(string id)
    {
        double[] camber = [0, -1, -2, -3, -4, -5, -6.5];
        var grip = new double[3, camber.Length];
        System.Threading.Tasks.Parallel.For(0, 3 * camber.Length, n =>
        {
            double c = camber[n % camber.Length] * Deg;
            grip[n / camber.Length, n % camber.Length] = TyreManoeuvres.Skidpad(Spec(id, Cases[n / camber.Length]) with { StaticCamberRad = [c, c, c, c] }, On, startMs: 14, rampMs2: 0.08, maxS: 120).MaxSteadyLatAccelG;
        });
        for (int g = 0; g < 3; g++)
        {
            var line = Enumerable.Range(0, camber.Length).Select(k => grip[g, k]).ToArray();
            int best = Array.IndexOf(line, line.Max());
            output.WriteLine($"{id}, {Cases[g]}: {string.Join(", ", camber.Zip(line, (c, y) => $"{c} deg {y:F3} g"))}");
            Assert.InRange(camber[best], -4, -1);
            Assert.True(line[best] > 1.004 * line[0] && line[best] > 1.01 * line[^1], "upright wheels and wheels leaning far in both grip less");
        }
    }

    /// <summary>With one front wheel leaning to the left the car drifts left, with the other it drifts right, and with both leaning in alike it runs straight.</summary>
    [Fact]
    public void ACarDriftsToTheSideItsWheelsLeanTo()
    {
        double Drift(double left, double right)
        {
            var s = WheelMassTests.Spec("road_nd2_club");
            var v = new Vehicle(s with { StaticCamberRad = [left * Deg, right * Deg, -Deg, -Deg], ToeRad = [0, 0, 0, 0] }, On) { AutoClutch = true };
            v.Reset(0, 0, 0, 25, 5);
            for (int k = 0; k < 3 * 240; k++) v.Tick(new DriverInputs { Throttle = 0.1 });
            return v.State.PositionE.Y;
        }
        double a = Drift(2, 0), b = Drift(0, 2), c = Drift(-2, -2);          // setup sign: top outward +
        output.WriteLine($"after 75 m: left wheel leaning left {a:F2} m, right wheel leaning right {b:F2} m, both leaning in {c:F4} m (+ = left)");
        Assert.True(a > 0.2 && b < -0.2 && Math.Abs(a + b) < 0.02 * a && Math.Abs(c) < 0.01);
    }

    // ------------------------------------------------------------------- the car as a whole

    /// <summary>
    /// With every case of the tables the car stands at its height and with its loads. Let down from 2 cm, its tyres are dragged a little sideways as the
    /// wheels move out. They stay pinched until the car rolls, which is worth about a tenth of a millimetre of height.
    /// </summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void AtRest_EveryCaseStandsTheSame(string id)
    {
        foreach (string geometry in Cases)
        {
            var s = Spec(id, geometry);
            var v = new Vehicle(s, On);
            v.Reset(0, 0, 0, 0, 0, 0.02);
            for (int k = 0; k < 6 * 240; k++) v.Tick(new DriverInputs { Brake = 1, Clutch = 1 });
            double load = Enumerable.Range(0, 4).Max(i => Math.Abs(v.Diag.NormalLoad[i] / s.Corners[i].StaticLoadN - 1)), travel = v.State.WheelTravel.Max(Math.Abs);
            output.WriteLine($"{id}, {geometry}: loads {load:P4} off, height {(v.State.PositionE.Z - s.CgHeightM) * 1000:F3} mm, wheels moved {travel * 1000:F3} mm");
            Assert.True(load < 1e-4 && Math.Abs(v.State.PositionE.Z - s.CgHeightM) < 2e-4 && travel < 3e-4);
        }
    }

    /// <summary>The right half of the suspension is the mirror image of the left: steering and leaning the other way gives the mirrored drive, to the last digits.</summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void ARightTurnIsTheMirrorOfALeftTurn(string id)
    {
        var s = WheelMassTests.Spec(id);
        s = s with { Corners = s.Corners.Select((c, i) => c with { PositionB = c.PositionB with { Y = Side(i) * 0.5 * (i < 2 ? s.TrackFrontM : s.TrackRearM) }, StaticLoadN = 0.5 * (s.Corners[i].StaticLoadN + s.Corners[i ^ 1].StaticLoadN) }).ToArray() };
        Vehicle Drive(double side)
        {
            var v = new Vehicle(s, On) { AutoClutch = true };
            v.Reset(0, 0, 0, 25, 3);
            for (int k = 0; k < 3 * 240; k++) v.Tick(new DriverInputs { SteerCmd = side * (k < 240 ? 0.12 : 0.05), Brake = k is > 200 and < 400 ? 0.3 : 0, Throttle = k > 420 ? 0.7 : 0 });
            return v;
        }
        var a = Drive(1); var b = Drive(-1);
        var (yaw, _, roll) = a.State.OrientationEB.ToEuler(); var (yaw2, _, roll2) = b.State.OrientationEB.ToEuler();
        output.WriteLine($"{id}: after 3 s at ({a.State.PositionE.X:F2}, {a.State.PositionE.Y:F2}) turned {yaw / Deg:F2} deg; mirrored ({b.State.PositionE.X:F2}, {b.State.PositionE.Y:F2}) {yaw2 / Deg:F2} deg");
        Assert.Equal(a.State.PositionE.X, b.State.PositionE.X, 1e-6); Assert.Equal(a.State.PositionE.Y, -b.State.PositionE.Y, 1e-6);
        Assert.Equal(yaw, -yaw2, 1e-7); Assert.Equal(roll, -roll2, 1e-7);
        for (int i = 0; i < 4; i++) { Assert.Equal(a.Diag.Camber[i], b.Diag.Camber[i ^ 1], 1e-7); Assert.Equal(a.State.WheelTravel[i], b.State.WheelTravel[i ^ 1], 1e-7); }
    }

    /// <summary>
    /// The first review of package 2.3 found that a road read at one point turned the Cup car more when it brakes in a turn near the limit than a
    /// round wheel would, by up to 3.3 degrees in 1.5 s. The wheels are round on every road now, so both readings agree.
    /// </summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void BrakingInATurn_OnePointReadsLikeARoundWheel(string id)
    {
        var s = WheelMassTests.Spec(id);
        foreach (var (brake, steer) in new[] { (0.5, 0.15), (0.3, 0.15), (0.5, 0.08) })
        {
            double[] turned = new double[2];
            foreach (bool round in new[] { false, true })
            {
                var v = new Vehicle(s, On) { AutoClutch = true, Ground = new Read(new Plane(Vec3.UnitZ, 0), round) };
                v.Reset(0, 0, 0, 30, TyreManoeuvres.GearFor(s, 30));
                double last = 0;
                for (int k = 0; k < 360; k++)
                {
                    v.Tick(new DriverInputs { Brake = brake, SteerCmd = steer });
                    double yaw = v.State.OrientationEB.ToEuler().Yaw;
                    turned[round ? 1 : 0] += Math.IEEERemainder(yaw - last, 2 * Math.PI); last = yaw;
                }
            }
            output.WriteLine($"{id}, brake {brake}, steering {steer}: turned {turned[0] / Deg:F2} deg read at one point, {turned[1] / Deg:F2} deg over the tyre's length");
            Assert.Equal(turned[1], turned[0], 0.3 * Deg);
        }
    }

    /// <summary>
    /// A road read at one point is the road of a round wheel, however the car lies on it: pitched, rolled, steered, on a slope, its wheels up or down.
    /// The model learns from the travel of the four wheels how the road lies under the car (§7.20.2). Here every wheel is drawn and set down so
    /// that the tyre has just the squash it has at rest, and it must then feel its load at rest. Seen from a car that is taken to stand level
    /// on the road the load would be wrong by what the second figure says.
    /// </summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    [InlineData("gt3")]
    public void OnePointIsTheRoadOfARoundWheel_HoweverTheCarLies(string id)
    {
        var s = NoAir(WheelMassTests.Spec(id));
        var rnd = new Random(5);
        double R(double a) => a * (2 * rnd.NextDouble() - 1);
        double worst = 0, level = 0;
        for (int n = 0; n < 100; n++)
        {
            var plane = new Plane(new Vec3(R(0.1), R(0.1), 1), 0);
            var v = new Vehicle(s, On) { Ground = new Read(plane, false) };
            v.Reset(0, 0, R(3));
            v.State.OrientationEB = (v.State.OrientationEB * Quat.FromEuler(0, R(0.08), R(0.08))).Normalized();
            var body = v.State.OrientationEB.ToMatrix();
            double steer = R(0.5);
            double[] steered = Steered(s, steer);
            for (int i = 0; i < 4; i++)
            {
                var wheel = new Drawn(s, i, steered[i]);
                double Above(double z, Vec3 road) => (v.State.PositionE + body * wheel.Centre(z) + wheel.Radius * Down(body * wheel.Axle(z), road) - new Vec3(0, 0, plane.At(0, 0))).Dot(plane.N);
                double lo = -0.4, hi = 0.4;
                for (int k = 0; k < 50; k++) { double mid = 0.5 * (lo + hi); if (Above(mid, plane.N) < 0) lo = mid; else hi = mid; }
                v.State.WheelTravel[i] = lo;
                level = Math.Max(level, Math.Abs(Above(lo, body * Vec3.UnitZ)) * s.TyreAt(i).VerticalStiffnessNPerM);
            }
            v.StepSubstep(new DriverInputs { SteerCmd = steer }, default, true);
            for (int i = 0; i < 4; i++) worst = Math.Max(worst, Math.Abs(v.Diag.NormalLoad[i] - s.Corners[i].StaticLoadN));
        }
        output.WriteLine($"{id}: 100 poses, loads at most {worst:F2} N from those at rest; in a car taken to stand level on the road {level:F0} N");
        Assert.True(worst < 1 && level > 200);
    }

    /// <summary>Braking late into a turn, over the limit and back: the same drive with a finer step, and with the coarser one of the other cars in a race.</summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void AFinerStep_GivesTheSameDrive(string id)
    {
        (double X, double Y, double Turned) Drive(int substeps)
        {
            var v = new Vehicle(WheelMassTests.Spec(id), On, SimInfo.TickRateHz, substeps) { AutoClutch = true };
            v.Reset(0, 0, 0, 30, 4);
            double turned = 0, last = 0;
            for (int k = 0; k < 2 * 240; k++)
            {
                v.Tick(new DriverInputs { Brake = k < 120 ? 0.5 : k < 240 ? 0.2 : 0, SteerCmd = k < 60 ? 0 : 0.1, Throttle = k > 300 ? 0.5 : 0 });
                double yaw = v.State.OrientationEB.ToEuler().Yaw;
                turned += Math.IEEERemainder(yaw - last, 2 * Math.PI); last = yaw;
            }
            return (v.State.PositionE.X, v.State.PositionE.Y, turned / Deg);
        }
        var fine = Drive(64);
        foreach (var (substeps, apart, turned) in new[] { (4, 0.03, 0.4), (8, 0.015, 0.2), (16, 0.01, 0.15) })
        {
            var d = Drive(substeps);
            double off = Math.Sqrt((d.X - fine.X) * (d.X - fine.X) + (d.Y - fine.Y) * (d.Y - fine.Y));
            output.WriteLine($"{id}, {substeps} substeps: {off * 1000:F0} mm and {d.Turned - fine.Turned:F3} deg from the finest after 2 s ({fine.Turned:F1} deg turned)");
            Assert.True(off < apart && Math.Abs(d.Turned - fine.Turned) < turned);
        }
    }

    /// <summary>
    /// T-NUM-6 with everything at once on a wavy road: steering, braking, lean, toe and the turn of the hub carriers. What the car loses is what
    /// brakes, tyres, dampers and air took. Read over the tyres' length the rest halves with the step; one point leaves a little more, because
    /// it takes the slope of the road from the wheels' travel (KL-324).
    /// </summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void EveryJouleIsAccountedFor(string id)
    {
        var s = WheelMassTests.Spec(id);
        (double Off, double Heat, double Lean) Run(int substeps, bool round)
        {
            var v = new Vehicle(s, On, SimInfo.TickRateHz, substeps) { Ground = new Read(new Waves(), round) };
            v.Reset(0, 0, 0, 30);
            double e0 = v.MechanicalEnergyJ(), work = 0, heat = 0, lean = 0;
            for (int k = 0; k < 3 * 240; k++)
                for (int n = 0; n < substeps; n++)
                {
                    v.StepSubstep(new DriverInputs { SteerCmd = k < 360 ? 0.06 : -0.05, Brake = k is > 120 and < 480 ? 0.25 : 0 }, default, n == 0);
                    work += v.Diag.NonConservativePowerW * v.Dt; heat += Math.Abs(v.Diag.NonConservativePowerW) * v.Dt; lean = Math.Max(lean, v.Diag.Camber.Max(Math.Abs));
                }
            return (v.MechanicalEnergyJ() - e0 - work, heat, lean);
        }
        foreach (bool round in new[] { true, false })
        {
            var r = new[] { 8, 16, 32 }.Select(n => Run(n, round)).ToArray();
            output.WriteLine($"{id}, {(round ? "over the length" : "at one point")}: {string.Join(", ", r.Select((x, k) => $"{x.Off:F1} J at 1/{1920 << k} s"))} of {r[0].Heat / 1000:F0} kJ unaccounted for; wheels leaning up to {r[0].Lean / Deg:F1} deg");
            Assert.True(r[0].Heat > 5e4 && Math.Abs(r[0].Off / r[0].Heat) < 1e-3);
            if (round) { Assert.InRange(r[0].Off / r[1].Off, 1.5, 2.6); Assert.InRange(r[1].Off / r[2].Off, 1.5, 2.6); }
        }
    }

    /// <summary>
    /// The same from one moment to the next, where a single force shows: from random states the car's energy changes by just the power that is counted.
    /// The brake and the twist of the tyre push the wheel along its way; over seconds that is lost in the rest, here it is a kilowatt. Two very small
    /// steps, one half the other, so that the error that grows with the step drops out. A level road: on a slope the cams read a few newtons more (§7.16.3).
    /// </summary>
    [Theory]
    [MemberData(nameof(Sprung))]
    public void EveryWattIsAccountedFor(string id)
    {
        var s = WheelMassTests.Spec(id);
        var rnd = new Random(20270103);
        double R(double a) => a * (2 * rnd.NextDouble() - 1);
        double worst = 0, carried = 0, power = 0;
        for (int n = 0; n < 100; n++)
        {
            VehicleState? start = null;
            var plane = new Plane(Vec3.UnitZ, 0);
            var u = new DriverInputs { SteerCmd = R(0.5), Brake = rnd.NextDouble() };
            double Missing(int substeps)
            {
                var v = new Vehicle(s, On, SimInfo.TickRateHz, substeps) { Ground = new Read(plane, true) };
                v.Reset(0, 0, 0, 25);
                if (start is null)
                {
                    v.State.LsdStuck = false;       // the rear wheels turn at different speeds
                    v.State.OrientationEB = (v.State.OrientationEB * Quat.FromEuler(0, R(0.05), R(0.05))).Normalized();
                    v.State.VelocityE = v.State.OrientationEB.ToMatrix() * new Vec3(25 + R(10), R(2), R(0.5)); v.State.AngularVelocityB = new Vec3(R(1), R(1), R(1));
                    for (int i = 0; i < 4; i++)
                    {
                        v.State.WheelTravel[i] = R(0.03); v.State.WheelTravelRate[i] = R(1.5);
                        v.State.WheelSpin[i] = 25 / s.TyreAt(i).RollingRadiusM * (1 + R(0.1)); v.State.SlipKappa[i] = R(0.1); v.State.SlipQ[i] = R(0.1);
                    }
                    start = v.State.Clone();
                }
                v.StepSubstep(u, default, true);    // turns the steering wheel, which the driver holds from here on
                v.State = start.Clone();
                double before = v.MechanicalEnergyJ();
                v.StepSubstep(u, default, true);
                for (int i = 0; i < 4; i++)
                {
                    var wheel = new Drawn(s, i, Steered(s, u.SteerCmd)[i]);
                    double z = start.WheelTravel[i], turn = (start.OrientationEB.ToMatrix() * wheel.Axle(z).Cross(Slope(wheel.Axle, z))).Dot(plane.N);
                    carried = Math.Max(carried, Math.Abs((v.Diag.Mz[i] * turn - v.Diag.BrakeTorque[i] * wheel.Pose(z).NoseDownSlope) * start.WheelTravelRate[i]));
                }
                power = Math.Max(power, Math.Abs(v.Diag.NonConservativePowerW));
                return (v.MechanicalEnergyJ() - before) / v.Dt - v.Diag.NonConservativePowerW;
            }
            double coarse = Missing(40_000);
            worst = Math.Max(worst, Math.Abs(2 * Missing(80_000) - coarse));
        }
        output.WriteLine($"{id}: 100 states, at most {worst:F2} W of up to {power / 1000:F0} kW unaccounted for; brake and twist push one wheel with up to {carried:F0} W");
        Assert.True(worst < 0.1 && power > 1e5 && (s.Movement is null || carried > 1000));
    }

    /// <summary>
    /// Between its two stops a wheel is pushed by its spring, which never pulls: once it is free, the wheel hangs loose until the damper's stop holds it.
    /// The energy kept in spring and stops is what the force gives back. With 50 mm more droop, as the rally kit has, the Cup car's spring is free
    /// long before the stop; on the road car the stop comes first; the GT3 has no droop figure and hangs where its spring is free.
    /// </summary>
    [Theory]
    [InlineData("cup_2026", 0)]
    [InlineData("cup_2026", 0.05)]
    [InlineData("road_nd2_club", 0)]
    [InlineData("gt3", 0)]
    public void AHangingWheel_IsPushedByItsSpringAndHeldByItsStop(string id, double moreDroop)
    {
        foreach (var corner in WheelMassTests.Spec(id).Corners)
        {
            var c = corner with { DroopFromRestM = corner.DroopFromRestM + moreDroop };
            double rest = (c.StaticLoadN - 35 * G) / c.WheelRateNPerM, stop = double.IsFinite(c.DroopFromRestM) ? -c.DroopFromRestM : -rest;
            double rate = double.IsFinite(c.DroopFromRestM) ? c.DroopStopRateNPerM : c.BumpStopRateNPerM, bump = c.BumpStopStartM - c.DesignCompressionM;
            for (int k = -200; k <= 150; k++)
            {
                double z = k * 0.001 + 0.0003, spring = Math.Max(0, c.WheelRateNPerM * (rest + z));
                double force = spring + (z < stop ? rate * (z - stop) : 0) + (z > bump ? c.BumpStopRateNPerM * (z - bump) : 0);
                Assert.Equal(force, c.HangingForce(z, rest), 1e-6);
                const double H = 1e-5;
                Assert.Equal(force, (c.HangingEnergy(z + H, rest) - c.HangingEnergy(z - H, rest)) / (2 * H), 1e-3);
            }
        }
    }

    // ------------------------------------------------------------------------ the data

    /// <summary>
    /// What stands in the table file is what the wheels do, for every case, axle and side; read straight from the files. Between the rows the way is
    /// smooth, and beyond them it goes straight on.
    /// </summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void TheTables_ReachTheRightWheels(string id)
    {
        using var car = CarFile(id);
        string Word(string key) => Entry(car, "suspension." + key)!.Value.GetProperty("value").ToString();
        double Number(string key) => Entry(car, "suspension." + key)!.Value.GetProperty("value").GetDouble();
        using var tables = JsonDocument.Parse(System.IO.File.ReadAllText(ParameterDatabase.FindRepoFile(Word("geometry"))));
        var standard = WheelMassTests.Spec(id);
        Assert.Equal(Word("geometry_case"), standard.Movement!.Case);
        foreach (string geometry in Cases)
            foreach (string axle in new[] { "front", "rear" })
            {
                var path = axle == "front" ? standard.Movement.As(geometry).Front : standard.Movement.As(geometry).Rear;
                var rows = tables.RootElement.GetProperty("tables").GetProperty(axle).GetProperty(geometry).EnumerateArray().Select(r => r.EnumerateArray().Select(x => x.GetDouble()).ToArray()).ToArray();
                double rest = Number("rest_height_" + axle);
                WheelPose At(double height) { path.At((rest - height) / 1000, out var p); return p; }
                var top = At(rows[0][0]);
                Assert.Equal(0, Math.Abs(At(rest).Out) + Math.Abs(At(rest).Forward) + Math.Abs(At(rest).Camber) + Math.Abs(At(rest).ToeIn), 1e-12);
                foreach (var r in rows)
                {
                    var p = At(r[0]);
                    Assert.Equal((r[1] - rows[0][1]) / 1000, p.Out - top.Out, 1e-12);
                    Assert.Equal((r[2] - rows[0][2]) / 1000, p.Forward - top.Forward, 1e-12);
                    Assert.Equal((r[3] - rows[0][3]) * Deg, p.Camber - top.Camber, 1e-12);
                    Assert.Equal((r[4] - rows[0][4]) * Deg, p.ToeIn - top.ToeIn, 1e-12);
                }
                double turned = 0;
                for (int k = 0; k < 2000; k++) turned += (rows[0][0] - rows[^1][0]) / 2000 / 1000 * At(rows[0][0] - (rows[0][0] - rows[^1][0]) * (k + 0.5) / 2000).NoseDownSlope;
                Assert.Equal((rows[^1][5] - rows[0][5]) * Deg, turned, 1e-6);
                foreach (double h in new[] { 455, 440.0, 439.9, 380, 361.3, 340, 300.1, 240, 225 })
                {
                    WheelPose lower = At(h - 0.01), higher = At(h + 0.01), p = At(h);
                    Assert.Equal((lower.Out - higher.Out) / 2e-5, p.OutSlope, 1e-4); Assert.Equal((lower.Forward - higher.Forward) / 2e-5, p.ForwardSlope, 1e-4);
                    Assert.Equal((lower.Camber - higher.Camber) / 2e-5, p.CamberSlope, 1e-4); Assert.Equal((lower.ToeIn - higher.ToeIn) / 2e-5, p.ToeInSlope, 1e-4);
                    if (h is 440 or 240) continue;      // there the curve ends and the straight line begins
                    Assert.Equal((lower.OutSlope - higher.OutSlope) / 2e-5, p.OutCurve, 1e-2); Assert.Equal((lower.ForwardSlope - higher.ForwardSlope) / 2e-5, p.ForwardCurve, 1e-2);
                }
                foreach (var (end, past) in new[] { (rows[0][0], 30.0), (rows[^1][0], -30.0) })
                {
                    WheelPose last = At(end), p = At(end + past);
                    Assert.Equal(last.OutSlope, p.OutSlope, 1e-12); Assert.Equal(last.ForwardSlope, p.ForwardSlope, 1e-12); Assert.Equal(last.CamberSlope, p.CamberSlope, 1e-12);
                    Assert.Equal(last.ToeInSlope, p.ToeInSlope, 1e-12); Assert.Equal(last.NoseDownSlope, p.NoseDownSlope, 1e-12); Assert.Equal(0, Math.Abs(p.OutCurve) + Math.Abs(p.ForwardCurve));
                }
                // Lower the car, and both wheels lean in at the top, the front ones pointing out a little.
                Assert.True(At(rest - 20).Camber < 0 && (axle == "rear" || At(rest - 20).ToeIn <= 0));
                // A car on longer springs starts higher up the same way.
                var raised = path.Raised(0.012);
                raised.At(0.020, out var a); path.At(0.008, out var b); path.At(-0.012, out var c);
                Assert.Equal(b.Out - c.Out, a.Out, 1e-12); Assert.Equal(b.Camber - c.Camber, a.Camber, 1e-12); Assert.Equal(b.OutSlope, a.OutSlope, 1e-12);
            }
        for (int i = 0; i < 4; i++)
        {
            string axle = i < 2 ? "front" : "rear";
            Assert.Equal(Number("droop_from_rest_" + axle) / 1000, standard.Corners[i].DroopFromRestM, 1e-12);
            Assert.Equal(Number("droop_stop_rate"), standard.Corners[i].DroopStopRateNPerM, 1e-6);
            Assert.Equal(Number("static_camber_" + axle) * Deg, standard.StaticCamberRad[i], 1e-12);
        }
    }

    /// <summary>The camber written down for the road car is what Mazda's manual gives at the height it stands at, and the tables change it as the manual does (RR-072, RR-380).</summary>
    [Fact]
    public void TheRoadCarsCamber_IsMazdas()
    {
        var s = WheelMassTests.Spec("road_nd2_club");
        foreach (var (axle, minutes) in new[] { (0, new[] { -30.0, -18, -7, 2, 8 }), (2, new[] { -83.0, -69, -57, -46, -37 }) })
            for (int k = 0; k < 5; k++)
            {
                var path = axle == 0 ? s.Movement!.Front : s.Movement!.Rear;
                path.At(path.RestHeightM - (0.354 + 0.009 * k), out var p);
                double camber = (s.StaticCamberRad[axle] + p.Camber) / Deg * 60;
                output.WriteLine($"{(axle == 0 ? "front" : "rear")} at {354 + 9 * k} mm: {camber:F1} minutes, Mazda {minutes[k]:F0}");
                Assert.Equal(minutes[k], camber, 1.0);
            }
    }

    /// <summary>Each end of the car stands at its own height in its own table. In today's files both heights are the same, so a mix-up would not show there.</summary>
    [Fact]
    public void TheRestHeights_BelongToTheirAxles()
    {
        var db = ParameterDatabase.Load(ParameterDatabase.FindRepoFile("config/vehicle/mx5_cup_2026.json"));
        ParameterEntry At(string axle, int mm) => db.Entry("suspension.rest_height_" + axle) with { Value = JsonDocument.Parse($"{mm}").RootElement };
        var s = CarSpec.FromDatabase(db.WithOverrides([At("front", 330), At("rear", 350)]), TestCar.Settings);
        Assert.Equal(0.330, s.Movement!.Front.RestHeightM, 1e-12);
        Assert.Equal(0.350, s.Movement.Rear.RestHeightM, 1e-12);
    }

    /// <summary>A car lowered in the garage stands that much lower in its tables, each end by its own amount.</summary>
    [Fact]
    public void ALoweredCar_StandsLowerInItsTables()
    {
        var s = WheelMassTests.Spec("road_nd2_club");
        var low = Garage.SuspensionSetup.ShiftWheels(s, (-0.020, -0.010));
        Assert.Equal(s.Movement!.Front.RestHeightM - 0.020, low.Movement!.Front.RestHeightM, 1e-12);
        Assert.Equal(s.Movement.Rear.RestHeightM - 0.010, low.Movement.Rear.RestHeightM, 1e-12);
    }

    /// <summary>What cannot be is refused: a table that is no table, a case that does not exist, a car that stands outside its table or hangs on its stops.</summary>
    [Fact]
    public void ImpossibleGeometry_IsRefused()
    {
        var s = WheelMassTests.Spec("cup_2026");
        Assert.Throws<FormatException>(() => s.Movement!.As("best"));
        Assert.Throws<FormatException>(() => s.Movement!.Raised(0.2, 0));
        Assert.Throws<FormatException>(() => new WheelPath([[0.44, 0, 0, 0, 0, 0], [0.42, 0, 0, 0, 0, 0], [0.41, 0, 0, 0, 0, 0], [0.38, 0, 0, 0, 0, 0]], 0.4));
        Assert.Throws<FormatException>(() => Garage.SuspensionSetup.ShiftWheels(s, (0.07, 0)));
    }

    /// <summary>The switch brings back the upright wheels of physics version 3; karts, whose wheels have no mass of their own, do not notice it.</summary>
    [Fact]
    public void TheSwitch_BringsBackUprightWheels()
    {
        ulong Drive(string id, bool geometry, out double lean)
        {
            var v = new Vehicle(WheelMassTests.Spec(id), On with { SuspensionGeometry = geometry }) { AutoClutch = true };
            v.Reset(0, 0, 0, 12, 2);
            lean = 0;
            for (int k = 0; k < 240; k++) { v.Tick(new DriverInputs { SteerCmd = 0.2, Throttle = 0.5 }); lean = Math.Max(lean, v.Diag.Camber.Max(Math.Abs)); }
            return v.State.Hash();
        }
        Assert.NotEqual(Drive("cup_2026", true, out double with), Drive("cup_2026", false, out double without));
        Assert.True(with > 3 * Deg && without == 0);
        foreach (string kart in new[] { "sr5", "dmax" }) Assert.Equal(Drive(kart, true, out _), Drive(kart, false, out _));
    }
}
