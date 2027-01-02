using System;
using System.Collections.Generic;
using System.Linq;
using System.Numerics;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Road;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// Wheels with their own mass on springy tyres (PHYSICS_MODEL §7.16, ADR-323). The oracles do not use the model's own equations: Newton's
/// laws for every single mass, the energies of the parts, and hand calculations of a corner (KL-057's list). Where an oracle has upright wheels
/// that go straight up and down, the test runs with the suspension's geometry switched off; <see cref="SuspensionGeometryTests"/> has their
/// counterparts with it. All other tests here run the model the game uses.
/// </summary>
public class WheelMassTests(ITestOutputHelper output)
{
    private static readonly double G = Units.StandardGravity;
    private static SimSettings On => TestCar.Settings;
    /// <summary>The model before physics version 3.</summary>
    private static SimSettings Off => On with { WheelMassModel = false, WheelSolveTheta = 1 };

    /// <summary>A flat road that may lean any way.</summary>
    internal sealed class Plane(Vec3 normal, double height) : IGround
    {
        public readonly Vec3 N = normal.Normalized();
        public double At(double x, double y) => height - (N.X * x + N.Y * y) / N.Z;
        public GroundSample Sample(double x, double y, ref int hint) => new(At(x, y), N, SurfaceId.Road, double.NaN, double.NaN);
    }

    /// <summary>Wheels that stand upright and go straight up and down: physics version 3.</summary>
    private static SimSettings Upright => On with { SuspensionGeometry = false };

    private static Vehicle Car(CarSpec spec, int substeps = SimInfo.SubstepsPerTick, bool grip = false, bool upright = false) =>
        new(spec, upright ? Upright : On, SimInfo.TickRateHz, substeps) { HorizontalTyreForces = grip };

    internal static CarSpec NoAir(CarSpec s) => s with { Aero = new AeroSpec() };
    internal static CarSpec NoDamping(CarSpec s) => s with
    {
        Corners = s.Corners.Select(c => c with { DampingBumpNsPerM = 0, DampingReboundNsPerM = 0, DampingBumpHighNsPerM = 0, DampingReboundHighNsPerM = 0 }).ToArray(),
        Tyre = s.Tyre with { VerticalDampingNsPerM = 0 },
        TyreRear = s.TyreRear is null ? null : s.TyreRear with { VerticalDampingNsPerM = 0 },
    };

    private static Mat3 PointMass(double m, Vec3 p) => new(
        m * (p.Y * p.Y + p.Z * p.Z), -m * p.X * p.Y, -m * p.X * p.Z, -m * p.X * p.Y, m * (p.X * p.X + p.Z * p.Z), -m * p.Y * p.Z,
        -m * p.X * p.Z, -m * p.Y * p.Z, m * (p.X * p.X + p.Y * p.Y));

    /// <summary>The car taken apart: four wheels and a body, each with its own mass and place at rest (body axes, from the car's centre of gravity).</summary>
    internal sealed class Parts
    {
        public readonly double[] M = new double[4], Squash0 = new double[4], Spring0 = new double[4];
        public readonly Vec3[] Wheel = new Vec3[4];
        public readonly double BodyKg;
        public readonly Vec3 Body;
        public readonly Mat3 BodyInertia;       // about its own centre of gravity

        /// <param name="centres">Where the wheels' centres are at rest. Null: upright above the points the car's data gives.</param>
        public Parts(CarSpec s, Vec3[]? centres = null)
        {
            var first = Vec3.Zero; var inertia = s.InertiaB;
            for (int i = 0; i < 4; i++)
            {
                var c = s.Corners[i]; var t = s.TyreAt(i);
                M[i] = s.UnsprungMassKg[i];
                Squash0[i] = c.StaticLoadN / t.VerticalStiffnessNPerM;
                Spring0[i] = (c.StaticLoadN - M[i] * G) / c.WheelRateNPerM;
                Wheel[i] = centres?[i] ?? new Vec3(c.PositionB.X, c.PositionB.Y, -s.CgHeightM + t.UnloadedRadiusM - Squash0[i]);
                first += M[i] * Wheel[i];
                inertia += PointMass(-M[i], Wheel[i]);
            }
            BodyKg = s.MassKg - M.Sum();
            Body = first * (-1 / BodyKg);
            BodyInertia = inertia + PointMass(-BodyKg, Body);
        }
    }

    public static TheoryData<string> SprungCars => new() { "cup_2026", "road_nd2_club", "caterham_420r", "mustang", "gt3", "single" };
    internal static readonly Garage.GarageService Shop = Garage.GarageService.LoadDefault();
    /// <summary>The parameters as they stand in a car's own file, past everything that loads them.</summary>
    internal static System.Text.Json.JsonDocument CarFile(string id) => System.Text.Json.JsonDocument.Parse(System.IO.File.ReadAllText(Shop.Bases.Single(b => b.Id == id).DatabasePath));
    internal static System.Text.Json.JsonElement? Entry(System.Text.Json.JsonDocument file, string key)
    {
        string[] k = key.Split('.');
        return file.RootElement.GetProperty("parameters").TryGetProperty(k[0], out var group) && group.TryGetProperty(k[1], out var e) ? e : null;
    }
    /// <summary>A garage car as it comes.</summary>
    internal static CarSpec Spec(string id) => Shop.Apply(Shop.DefaultSelection(id, Garage.GarageMode.Open)).Spec;
    /// <summary>A tank that stays as full as it is.</summary>
    internal static Powertrain.FuelTank Tank(double litres)
    {
        var tank = new Powertrain.FuelTank(Powertrain.FuelData.LoadDefault("cup")) { Rate = 0 };
        tank.Set(litres);
        return tank;
    }

    // --------------------------------------------------------------- the equations

    /// <summary>
    /// From random states on leaning roads, with random outside forces and any amount of fuel: the accelerations of one substep must satisfy
    /// Newton's laws for each wheel along its travel, for the whole car, and for its angular momentum about a fixed point. Accelerations of the
    /// parts come from differencing their paths, so nothing here shares the model's algebra. On a kerb, read over the tyres' length and with the
    /// car pitched by up to 10 degrees: what the road pushes with goes through the centre of the wheel, and beside the kerb a tyre is squashed
    /// by what is missing below a round wheel. A road that tells where its kerb is gives the same as one that is read over the length everywhere.
    /// </summary>
    [Theory]
    [MemberData(nameof(SprungCars))]
    public void EveryMassObeysNewton(string id) => Newton(id, false);

    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    [InlineData("gt3")]
    public void EveryMassObeysNewton_OnAKerb(string id) => Newton(id, true);

    private void Newton(string id, bool onKerb)
    {
        var spec = NoAir(Spec(id));
        var parts = new Parts(spec);
        var rnd = new Random(20270102);
        double R(double a) => a * (2 * rnd.NextDouble() - 1);
        Vec3 V(double a) => new(R(a), R(a), R(a));
        double worstWheel = 0, worstForce = 0, worstMoment = 0;
        int touching = 0, beside = 0;
        for (int n = 0; n < 200; n++)
        {
            var v = Car(spec, upright: true);
            Assert.True(v.WheelsHaveMass);
            var tank = v.Fuel = Tank(50 * rnd.NextDouble());                // carried where the car's centre of gravity is at rest
            var plane = onKerb ? new Plane(Vec3.UnitZ, 0) : new Plane(new Vec3(R(0.2), R(0.2), 1), R(0.5));
            var kerb = new Kerb(R(1.6), 0.05, 0.15, 0.30);
            v.Ground = onKerb ? new Read(kerb, true) : plane;
            v.Reset(onKerb ? 0 : R(20), onKerb ? 0 : R(20), onKerb ? R(0.3) : R(3));
            var s = v.State;
            s.OrientationEB = (s.OrientationEB * Quat.FromEuler(0, R(onKerb ? 0.17 : 0.03), R(0.03))).Normalized();
            s.PositionE += new Vec3(0, 0, R(0.02));
            s.VelocityE = V(5); s.AngularVelocityB = V(3);
            for (int i = 0; i < 4; i++) { s.WheelTravel[i] = R(0.03); s.WheelTravelRate[i] = R(1.5); }
            var before = s.Clone();
            var load = new TestLoads { ForceE = V(4000), MomentB = V(3000) };
            v.StepSubstep(default, load, true);
            if (onKerb)
            {
                var told = Car(spec, upright: true);
                told.Ground = kerb;
                told.Fuel = tank;
                told.Reset(0, 0, 0);
                told.State = before.Clone();
                told.StepSubstep(default, load, true);
                for (int i = 0; i < 4; i++)
                    if (v.Diag.GroundNormal[i].Z < 1 || v.Diag.GroundHeight[i] > 0.01) Assert.Equal(v.Diag.NormalLoad[i], told.Diag.NormalLoad[i], 6);
            }

            var a = (v.State.VelocityE - before.VelocityE) / v.Dt;
            var turn = (v.State.AngularVelocityB - before.AngularVelocityB) / v.Dt;
            var slide = Enumerable.Range(0, 4).Select(i => (v.State.WheelTravelRate[i] - before.WheelTravelRate[i]) / v.Dt).ToArray();

            // The car a moment later or earlier, if these accelerations stay what they are.
            const double H = 1e-4;
            Mat3 Turned(double t) => (before.OrientationEB * Quat.ExpPure(0.5 * (before.AngularVelocityB * t + turn * (0.5 * t * t)))).ToMatrix();
            Vec3 Origin(double t) => before.PositionE + before.VelocityE * t + a * (0.5 * t * t);
            Vec3 WheelAt(int i, double t) => Origin(t) + Turned(t) * (parts.Wheel[i] + new Vec3(0, 0, before.WheelTravel[i] + before.WheelTravelRate[i] * t + 0.5 * slide[i] * t * t));
            Vec3 BodyAt(double t) => Origin(t) + Turned(t) * parts.Body;
            Vec3 Acc(Func<double, Vec3> path) => (path(H) - 2 * path(0) + path(-H)) / (H * H);
            Vec3 Spin(double t) => Turned(t) * (parts.BodyInertia * (before.AngularVelocityB + turn * t));

            var R0 = Turned(0);
            var g = new Vec3(0, 0, -G);
            var force = load.ForceE + (spec.MassKg + tank.ExtraMassKg) * g;
            var moment = before.PositionE.Cross(load.ForceE) + R0 * load.MomentB;
            var momentum = parts.BodyKg * Acc(BodyAt);
            var angular = BodyAt(0).Cross(momentum) + (Spin(H) - Spin(-H)) / (2 * H);
            moment += BodyAt(0).Cross(parts.BodyKg * g) + Origin(0).Cross(tank.ExtraMassKg * g);
            momentum += tank.ExtraMassKg * Acc(Origin);
            angular += Origin(0).Cross(tank.ExtraMassKg * Acc(Origin));
            for (int i = 0; i < 4; i++)
            {
                // The road's push, where the tyre stands: below the wheel, on the plane.
                double z = before.WheelTravel[i], track = i < 2 ? spec.TrackFrontM : spec.TrackRearM, bend = (i % 2 == 0 ? -2 : 2) / track;
                var c = spec.Corners[i];
                var low = new Vec3(c.PositionB.X, c.PositionB.Y + 0.5 * bend * z * z, c.PositionB.Z + z);
                var at = before.PositionE + R0 * low;
                double gap = (at - new Vec3(at.X, at.Y, plane.At(at.X, at.Y))).Dot(plane.N), squash = parts.Squash0[i] - gap;
                var path = new Vec3(0, bend * z, 1);
                var speed = before.VelocityE + R0 * (before.AngularVelocityB.Cross(low) + path * before.WheelTravelRate[i]);
                var tyre = spec.TyreAt(i);
                double push = squash > 0 ? Math.Max(0, tyre.VerticalStiffnessNPerM * squash - tyre.VerticalDampingNsPerM * speed.Dot(plane.N)) : 0;
                Vec3 normal = plane.N, acts = at - plane.N * gap;
                if (onKerb)
                {
                    Vec3 Centre(double t)
                    {
                        double up = z + before.WheelTravelRate[i] * t;
                        return Origin(t) + Turned(t) * new Vec3(c.PositionB.X, c.PositionB.Y + 0.5 * bend * up * up, parts.Wheel[i].Z + up);
                    }
                    // The point of a circle, leaning with the car and turned by its toe, that is nearest to a road with normal n.
                    double toe = v.Diag.SteerAngle[i], rest = tyre.UnloadedRadiusM - parts.Squash0[i];
                    Vec3 Nearest(double t, Vec3 n)
                    {
                        var axle = Turned(t) * new Vec3(-Math.Sin(toe), Math.Cos(toe), 0);
                        return Centre(t) + rest * (axle * axle.Dot(n) - n).Normalized();
                    }
                    normal = v.Diag.GroundNormal[i];
                    acts = Nearest(0, normal);                              // seen from the side the road pushes through the wheel's centre
                    push = v.Diag.NormalLoad[i];                            // how much on the kerb itself: see the tests of the patch and of kerbs
                    if (normal.Z == 1 && v.Diag.GroundHeight[i] < 1e-9)
                    {
                        // Beside it: the circle's lowest point, whatever the pitch.
                        squash = parts.Squash0[i] - Nearest(0, Vec3.UnitZ).Z;
                        double rate = (Nearest(1e-5, Vec3.UnitZ).Z - Nearest(-1e-5, Vec3.UnitZ).Z) / 2e-5;
                        push = squash > 0 ? Math.Max(0, tyre.VerticalStiffnessNPerM * squash - tyre.VerticalDampingNsPerM * rate) : 0;
                        beside++;
                    }
                }
                Assert.Equal(push, v.Diag.NormalLoad[i], onKerb ? 3 : 6);
                if (push > 0) touching++;
                var road = normal * push;
                var acc = Acc(t => WheelAt(i, t));
                double along = spec.UnsprungMassKg[i] * (R0.Transposed() * (acc - g)).Z, wanted = (R0.Transposed() * road).Dot(path) - v.Diag.SuspensionLoad[i];
                worstWheel = Math.Max(worstWheel, Math.Abs(along - wanted));
                force += road;
                moment += acts.Cross(road) + WheelAt(i, 0).Cross(parts.M[i] * g);
                momentum += parts.M[i] * acc;
                angular += WheelAt(i, 0).Cross(parts.M[i] * acc);
            }
            worstForce = Math.Max(worstForce, (momentum - force).Length);
            worstMoment = Math.Max(worstMoment, (angular - moment).Length);
        }
        output.WriteLine($"{id}: 200 states, {touching} loaded tyres{(onKerb ? $", {800 - beside} wheels on the kerb" : "")}; largest error: wheel {worstWheel:E1} N, whole car {worstForce:E1} N, turning {worstMoment:E1} N m");
        Assert.True(touching > 300 && (!onKerb || beside > 400 && beside < 740));
        Assert.True(worstWheel < 0.05 && worstForce < 0.5 && worstMoment < 5, "every mass follows Newton's laws");
    }

    // --------------------------------------------------------------------- at rest

    public static TheoryData<string> AllSprung()
    {
        var d = new TheoryData<string>();
        foreach (var b in Shop.Bases) if (Spec(b.Id).HasWheelMass) d.Add(b.Id);
        return d;
    }

    /// <summary>KL-057: standing still, loads and ride height are those of the car without wheel mass, and each tyre is squashed by load / stiffness.</summary>
    [Theory]
    [MemberData(nameof(AllSprung))]
    public void AtRest_LoadsAndHeightAreUnchanged(string id)
    {
        var spec = Spec(id);
        var v = Car(spec, grip: true);
        v.Reset(0, 0, 0, 0, 0, 0.03);                                  // let it down from 3 cm
        for (int k = 0; k < 8 * 240; k++) v.Tick(new DriverInputs { Brake = 1, Clutch = 1 });
        // Where the geometry is known the wheels lean: then a little of the load reaches the links instead of the spring, and the tyres pull inwards (§7.20).
        bool known = spec.Movement != null;
        double height = v.State.PositionE.Z / spec.CgHeightM - 1, worst = 0, squash = 0, travel = 0;
        for (int i = 0; i < 4; i++)
        {
            worst = Math.Max(worst, Math.Abs(v.Diag.NormalLoad[i] / spec.Corners[i].StaticLoadN - 1));
            squash = Math.Max(squash, Math.Abs(v.Diag.TyreSquash[i] * spec.TyreAt(i).VerticalStiffnessNPerM / spec.Corners[i].StaticLoadN - 1));
            travel = Math.Max(travel, Math.Abs(v.State.WheelTravel[i]));
            Assert.Equal(spec.Corners[i].StaticLoadN - spec.UnsprungMassKg[i] * G, v.Diag.SuspensionLoad[i], (known ? 0.01 : 0.001) * spec.Corners[i].StaticLoadN);
        }
        output.WriteLine($"{id}: height {height:P4}, loads {worst:P4}, squash {squash:P4} off; front tyres {v.Diag.TyreSquash[0] * 1000:F1} mm, rear {v.Diag.TyreSquash[2] * 1000:F1} mm; wheels moved {travel * 1e6:F1} um");
        Assert.True(Math.Abs(height) < 1e-3 && worst < 1e-3 && squash < 1e-3 && travel < (known ? 1e-3 : 1e-4), "within 0.1 %");
    }

    /// <summary>Fuel is part of what the wheels carry: with a full or an empty tank the loads add up to the car's weight, and off the ground it all falls at g.</summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    [InlineData("gt3")]
    public void FuelWeighsOnTheWheels_AndFallsWithTheCar(string id)
    {
        var spec = NoAir(Spec(id));
        foreach (double litres in new[] { 0.0, 45 })
        {
            var tank = Tank(litres);
            var v = Car(spec); v.Fuel = tank;
            v.Reset(0, 0, 0);
            for (int k = 0; k < 6 * 240; k++) v.Tick(new DriverInputs { Brake = 1, Clutch = 1 });
            double weight = (spec.MassKg + tank.ExtraMassKg) * G, front = v.Diag.NormalLoad[0] + v.Diag.NormalLoad[1];
            Assert.Equal(1, v.Diag.NormalLoad.Sum() / weight, 5);
            Assert.Equal(spec.CgToRearAxleM / spec.WheelbaseM, front / weight, 3);      // the tank sits at the centre of gravity

            v.GroundHeightM = -1000;
            v.Reset(0, 0, 0, 0, 0, 1000);
            for (int k = 0; k < 120; k++) v.Tick(default);
            double momentum = (spec.MassKg + tank.ExtraMassKg) * v.State.VelocityE.Z;
            for (int i = 0; i < 4; i++) momentum += spec.UnsprungMassKg[i] * v.State.WheelTravelRate[i];
            output.WriteLine($"{id}, {litres} l: {v.Diag.NormalLoad.Sum():F1} N in the air, {tank.ExtraMassKg:F1} kg more than listed; falls at {momentum / -(spec.MassKg + tank.ExtraMassKg) / 0.5:F4} m/s2");
            Assert.All(v.Diag.NormalLoad, f => Assert.Equal(0, f));
            Assert.Equal(-weight * 0.5, momentum, 0.001 * weight);
        }
    }

    // --------------------------------------------------------------- one corner alone

    /// <summary>The same corner four times, equally far from the middle: a car that can bounce straight up and down.</summary>
    private static CarSpec FourTimes(CarSpec s, int corner, double halfWheelbase = 1.15)
    {
        var c = s.Corners[corner];
        double t = s.TrackFrontM, m = s.UnsprungMassKg[corner], mass = 4 * c.StaticLoadN / G, far = mass * halfWheelbase * halfWheelbase;
        return NoAir(s) with
        {
            MassKg = mass, InertiaB = Mat3.Diagonal(s.InertiaB.M00, far, far), CgToFrontAxleM = halfWheelbase, CgToRearAxleM = halfWheelbase, TrackFrontM = t, TrackRearM = t, ArbFrontNPerM = 0, ArbRearNPerM = 0,
            Corners = Enumerable.Range(0, 4).Select(i => c with { PositionB = new Vec3(i < 2 ? halfWheelbase : -halfWheelbase, i % 2 == 0 ? t / 2 : -t / 2, c.PositionB.Z) }).ToArray(),
            UnsprungMassKg = [m, m, m, m], Tyre = s.TyreAt(corner), TyreRear = null,
        };
    }

    /// <summary>One corner as the textbook has it: body and wheel, spring and damper between them, tyre below. Heights count from rest, + = up.</summary>
    private sealed record Quarter(double BodyKg, double WheelKg, double Kw, double Kt, double Cw, double Ct)
    {
        public static Quarter Of(CarSpec s, int i) => new(s.Corners[i].StaticLoadN / G - s.UnsprungMassKg[i], s.UnsprungMassKg[i], s.Corners[i].WheelRateNPerM,
            s.TyreAt(i).VerticalStiffnessNPerM, s.Corners[i].DampingBumpNsPerM, s.TyreAt(i).VerticalDampingNsPerM);

        /// <summary>The four roots of its equation of motion, fastest first: body (M1 p2 + C p + K) and wheel, coupled by the suspension.</summary>
        public Complex[] Roots()
        {
            double a = BodyKg, b = WheelKg, c = Cw, d = Cw + Ct, k = Kw, l = Kw + Kt;
            // (a p2 + c p + k)(b p2 + d p + l) - (c p + k)^2
            double[] q = [a * b, a * d + c * b, a * l + c * d + k * b - c * c, c * l + k * d - 2 * c * k, k * l - k * k];
            var z = Enumerable.Range(0, 4).Select(i => Complex.Pow(new Complex(0.4, 0.9), i) * 50).ToArray();
            for (int n = 0; n < 2000; n++)
                for (int i = 0; i < 4; i++)
                {
                    Complex p = q.Aggregate(Complex.Zero, (s, x) => s * z[i] + x) / q[0], r = Complex.One;
                    for (int j = 0; j < 4; j++) if (j != i) r *= z[i] - z[j];
                    z[i] -= p / r;
                }
            return z.OrderByDescending(x => x.Magnitude).ThenByDescending(x => x.Imaginary).ToArray();
        }

        /// <summary>How much of the mode with root p is in a movement; changes as exp(p t) in the textbook corner.</summary>
        public Complex Share(Complex p, double body, double wheel, double vBody, double vWheel)
        {
            Complex up = Cw * p + Kw, shape = (BodyKg * p * p + Cw * p + Kw) / up;      // wheel for a body movement of 1
            return (p * BodyKg + Cw - Cw * shape) * body + (shape * (p * WheelKg + Cw + Ct) - Cw) * wheel + BodyKg * vBody + shape * WheelKg * vWheel;
        }
    }

    private static (double Body, double Wheel, double VBody, double VWheel) Heave(Vehicle v) =>
        (v.State.PositionE.Z - v.Spec.CgHeightM, v.State.PositionE.Z - v.Spec.CgHeightM + v.State.WheelTravel[0], v.State.VelocityE.Z, v.State.VelocityE.Z + v.State.WheelTravelRate[0]);

    /// <summary>Lets the corner go from 2 mm off and reads the root of one of its modes from how the movement changes over some time.</summary>
    private static Complex MeasuredRoot(CarSpec car, Quarter q, Complex root, int substeps, double seconds)
    {
        var v = Car(car, substeps, upright: true);
        v.Reset(0, 0, 0);
        v.State.PositionE += new Vec3(0, 0, 0.001);
        for (int i = 0; i < 4; i++) v.State.WheelTravel[i] = 0.002;
        Complex Now() { var (b, w, vb, vw) = Heave(v); return q.Share(root, b, w, vb, vw); }
        var at = Now();
        double turns = 0;
        int n = (int)Math.Round(seconds / v.Dt);
        for (int k = 0; k < n; k++)
        {
            var was = Now();
            v.StepSubstep(default, default, k == 0);
            turns += (Now() / was).Phase;
        }
        return new Complex(Math.Log(Now().Magnitude / at.Magnitude), turns) / (n * v.Dt);
    }

    /// <summary>KL-057: body and wheel hop frequency of every corner against the hand formulas, within 2 %, at the game's step and a quarter of it.</summary>
    [Theory]
    [InlineData("cup_2026", 0, 8)]
    [InlineData("cup_2026", 2, 8)]
    [InlineData("cup_2026", 0, 32)]
    [InlineData("cup_2026", 2, 32)]
    [InlineData("road_nd2_club", 0, 8)]
    [InlineData("road_nd2_club", 2, 8)]
    public void Frequencies_MatchTheHandCalculation(string id, int corner, int substeps)
    {
        var car = NoDamping(FourTimes(Spec(id), corner));
        var q = Quarter.Of(car, 0);
        var roots = q.Roots();
        double ride = q.Kw * q.Kt / (q.Kw + q.Kt), hop = Math.Sqrt((q.Kw + q.Kt) / q.WheelKg) / (2 * Math.PI), body = Math.Sqrt(ride / q.BodyKg) / (2 * Math.PI);
        double hopSim = MeasuredRoot(car, q, roots[0], substeps, 2).Magnitude / (2 * Math.PI), bodySim = MeasuredRoot(car, q, roots[2], substeps, 2).Magnitude / (2 * Math.PI);
        output.WriteLine($"{id} corner {corner}, step 1/{240 * substeps} s: wheel hop {hopSim:F3} Hz, by hand {hop:F3} ({hopSim / hop - 1:P2}), exact {roots[0].Magnitude / 2 / Math.PI:F3}; body {bodySim:F4} Hz, by hand {body:F4} ({bodySim / body - 1:P2}), exact {roots[2].Magnitude / 2 / Math.PI:F4}");
        Assert.InRange(hopSim / hop, 0.98, 1.02);
        Assert.InRange(bodySim / body, 0.98, 1.02);
        Assert.InRange(hopSim / (roots[0].Magnitude / (2 * Math.PI)), 0.999, 1.001);      // the exact two-mass answer, closer
        Assert.InRange(bodySim / (roots[2].Magnitude / (2 * Math.PI)), 0.999, 1.001);
    }

    /// <summary>KL-057: how fast wheel hop dies away, against the hand formula within 10 % (the exact two-mass corner within 1 %).</summary>
    [Theory]
    [InlineData("cup_2026", 0)]
    [InlineData("cup_2026", 2)]
    [InlineData("road_nd2_club", 0)]
    [InlineData("road_nd2_club", 2)]
    public void WheelHopDamping_MatchesTheHandCalculation(string id, int corner)
    {
        // A straight damper, the same both ways and mild enough for a wheel that still swings: the formula holds for small damping only.
        var car = FourTimes(Spec(id), corner);
        double c = 0.15 * 2 * Math.Sqrt((car.Corners[0].WheelRateNPerM + car.Tyre.VerticalStiffnessNPerM) * car.UnsprungMassKg[0]);
        car = car with { Corners = car.Corners.Select(k => k with { DampingBumpNsPerM = c, DampingReboundNsPerM = c, DamperKneeBumpMs = double.PositiveInfinity, DamperKneeReboundMs = double.PositiveInfinity }).ToArray() };
        var q = Quarter.Of(car, 0);
        var root = q.Roots()[0];
        double hand = (q.Cw + q.Ct) / (2 * Math.Sqrt((q.Kw + q.Kt) * q.WheelKg)), exact = -root.Real / root.Magnitude;
        foreach (int substeps in new[] { 8, 32 })
        {
            var sim = MeasuredRoot(car, q, root, substeps, 0.25);
            double z = -sim.Real / sim.Magnitude;
            output.WriteLine($"{id} corner {corner}, step 1/{240 * substeps} s: wheel hop damping {z:F4}, by hand {hand:F4} ({z / hand - 1:P1}), exact {exact:F4} ({z / exact - 1:P2})");
            Assert.InRange(z / hand, 0.9, 1.1);
            Assert.InRange(z / exact, substeps == 8 ? 0.96 : 0.99, substeps == 8 ? 1.04 : 1.01);
        }
    }

    // ------------------------------------------------------------------ the whole car

    /// <summary>
    /// Small movements of the whole car (up, roll, pitch and four wheels) against the seven equations written down from the energies of
    /// its parts, with the anti-roll bars and the real spread of weight, solved on their own.
    /// </summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    [InlineData("gt3")]
    public void SmallMovements_MatchSevenEquationsFromTheEnergies(string id)
    {
        var s = NoDamping(NoAir(Spec(id)));
        // Unknowns: z, roll, pitch, s0..s3. A wheel's height is z + y roll - x pitch + s.
        var M = new double[7, 7]; var K = new double[7, 7];
        M[0, 0] = s.MassKg; M[1, 1] = s.InertiaB.M00; M[2, 2] = s.InertiaB.M11; M[1, 2] = M[2, 1] = s.InertiaB.M01;
        K[1, 1] = K[2, 2] = -s.MassKg * G * s.CgHeightM;                        // stands on points below its centre of gravity
        for (int i = 0; i < 4; i++)
        {
            double x = s.Corners[i].PositionB.X, y = s.Corners[i].PositionB.Y, m = s.UnsprungMassKg[i], k = s.TyreAt(i).VerticalStiffnessNPerM;
            double[] up = new double[7]; up[0] = 1; up[1] = y; up[2] = -x; up[3 + i] = 1;
            for (int a = 0; a < 7; a++) { M[a, 3 + i] += m * up[a]; if (a != 3 + i) M[3 + i, a] += m * up[a]; }
            for (int a = 0; a < 7; a++) for (int b = 0; b < 7; b++) K[a, b] += k * up[a] * up[b];
            K[3 + i, 3 + i] += s.Corners[i].WheelRateNPerM;
        }
        foreach (var (l, r, k) in new[] { (3, 4, s.ArbFrontNPerM), (5, 6, s.ArbRearNPerM) }) { K[l, l] += k; K[r, r] += k; K[l, r] -= k; K[r, l] -= k; }

        double[] start = [0.001, 0.0008, -0.0006, 0.001, -0.0015, 0.0012, 0.0007];
        double Error(int substeps)
        {
            var v = Car(s, substeps, upright: true);
            v.Reset(0, 0, 0);
            v.State.PositionE += new Vec3(0, 0, start[0]);
            v.State.OrientationEB = Quat.FromEuler(0, start[2], start[1]);
            for (int i = 0; i < 4; i++) v.State.WheelTravel[i] = start[3 + i];
            // The same start for the seven equations, by fourth-order steps.
            double[] q = (double[])start.Clone(), qd = new double[7];
            double h = v.Dt / Math.Max(1, 32 / substeps), sum = 0, size = 0;
            int per = (int)Math.Round(v.Dt / h);
            double[] Acc(double[] at)
            {
                var f = new double[7];
                for (int a = 0; a < 7; a++) for (int b = 0; b < 7; b++) f[a] -= K[a, b] * at[b];
                return Solve(M, f);
            }
            double[] Plus(double[] a, double[] b, double f) => a.Zip(b, (p, r) => p + f * r).ToArray();
            for (int n = 0; n < 240 * substeps; n++)
            {
                v.StepSubstep(default, default, n == 0);
                for (int j = 0; j < per; j++)
                {
                    var a1 = Acc(q); var a2 = Acc(Plus(q, qd, h / 2)); var a3 = Acc(Plus(Plus(q, qd, h / 2), a1, h * h / 4)); var a4 = Acc(Plus(Plus(q, qd, h), a2, h * h / 2));
                    for (int a = 0; a < 7; a++) { q[a] += h * qd[a] + h * h / 6 * (a1[a] + a2[a] + a3[a]); qd[a] += h / 6 * (a1[a] + 2 * a2[a] + 2 * a3[a] + a4[a]); }
                }
                var (_, pitch, roll) = v.State.OrientationEB.ToEuler();
                double[] now = [v.State.PositionE.Z - s.CgHeightM, roll, pitch, .. v.State.WheelTravel];
                for (int a = 0; a < 7; a++) { sum += (now[a] - q[a]) * (now[a] - q[a]); size += q[a] * q[a]; }
            }
            return Math.Sqrt(sum / size);
        }
        double e8 = Error(8), e16 = Error(16), e32 = Error(32);
        output.WriteLine($"{id}: 1 s of free movement against the seven equations: {e8:P2} apart at 1/1920 s, {e16:P2} at 1/3840 s, {e32:P2} at 1/7680 s");
        Assert.True(e8 < 0.05 && e32 < 0.015, "the same movement");
        Assert.True(e16 < 0.6 * e8 && e32 < 0.6 * e16, "and closer with a finer step");
    }

    private static double[] Solve(double[,] a, double[] b)
    {
        int n = b.Length; var m = (double[,])a.Clone(); var x = (double[])b.Clone();
        for (int k = 0; k < n; k++)
        {
            int p = Enumerable.Range(k, n - k).MaxBy(r => Math.Abs(m[r, k]));
            for (int c = 0; c < n; c++) (m[k, c], m[p, c]) = (m[p, c], m[k, c]);
            (x[k], x[p]) = (x[p], x[k]);
            for (int r = k + 1; r < n; r++)
            {
                double f = m[r, k] / m[k, k];
                for (int c = k; c < n; c++) m[r, c] -= f * m[k, c];
                x[r] -= f * x[k];
            }
        }
        for (int k = n - 1; k >= 0; k--) { for (int c = k + 1; c < n; c++) x[k] -= m[k, c] * x[c]; x[k] /= m[k, k]; }
        return x;
    }

    /// <summary>Tumbling through the air with swinging wheels: no outside force but gravity, so energy, momentum and angular momentum stay, the better the finer the step.</summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("single")]
    public void InTheAir_EnergyAndMomentumStay(string id)
    {
        var s = NoDamping(NoAir(Spec(id)));
        var parts = new Parts(s);
        (double Energy, double Spin, double Path) Run(int substeps)
        {
            var v = Car(s, substeps, upright: true);
            v.Reset(0, 0, 0);
            v.GroundHeightM = -1000;
            v.State.AngularVelocityB = new Vec3(1.5, -0.8, 1.1);
            v.State.VelocityE = new Vec3(8, 2, 3);
            (Vec3 P, Vec3 L, Vec3 At) Whole()
            {
                var st = v.State; var R = st.OrientationEB.ToMatrix();
                Vec3 Speed(Vec3 r, double slide) => st.VelocityE + R * (st.AngularVelocityB.Cross(r) + new Vec3(0, 0, slide));
                Vec3 p = parts.BodyKg * Speed(parts.Body, 0), x = parts.BodyKg * (st.PositionE + R * parts.Body), l = (st.PositionE + R * parts.Body).Cross(p) + R * (parts.BodyInertia * st.AngularVelocityB);
                for (int i = 0; i < 4; i++)
                {
                    var r = parts.Wheel[i] + new Vec3(0, 0, st.WheelTravel[i]); var q = parts.M[i] * Speed(r, st.WheelTravelRate[i]);
                    p += q; l += (st.PositionE + R * r).Cross(q); x += parts.M[i] * (st.PositionE + R * r);
                }
                var cg = x / s.MassKg;
                return (p, l - cg.Cross(p), cg);                                // angular momentum about the centre of gravity
            }
            var (p0, l0, x0) = Whole();
            double e0 = v.MechanicalEnergyJ(false), e = 0, T = 1.0, seen = 0;
            for (int n = 0; n < (int)Math.Round(T / v.Dt); n++)
            {
                v.StepSubstep(default, default, n == 0);
                e = Math.Max(e, Math.Abs(v.MechanicalEnergyJ(false) - e0));
                seen = Math.Max(seen, v.State.WheelTravel.Max(Math.Abs));
            }
            var (_, l1, x1) = Whole();
            Assert.True(seen > 0.8 * parts.Spring0.Min(), "the wheels did swing out");
            return (e / (0.5 * s.MassKg * v.State.VelocityE.Dot(v.State.VelocityE)), (l1 - l0).Length / l0.Length, (x1 - (x0 + p0 * (T / s.MassKg) + new Vec3(0, 0, -0.5 * G * T * T))).Length);
        }
        var a = Run(8); var b = Run(16); var c = Run(32);
        foreach (var (n, r) in new[] { (8, a), (16, b), (32, c) })
            output.WriteLine($"{id}, step 1/{240 * n} s, 1 s in the air: energy {r.Energy:E1} of the movement, angular momentum {r.Spin:E1}, path of the centre of gravity {r.Path * 1000:F2} mm off a parabola");
        Assert.True(a.Energy < 0.02 && a.Spin < 0.02 && a.Path < 0.02);
        Assert.True(c.Energy < 0.4 * a.Energy && c.Spin < 0.4 * a.Spin && c.Path < 0.4 * a.Path, "first order: a quarter of the step, about a quarter of the error");
    }

    // ---------------------------------------------------------------------- energy

    /// <summary>T-VD-7 for wheels with mass: a car rocking without any damping keeps its energy for a minute.</summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void RockingWithoutDamping_KeepsItsEnergy(string id)
    {
        var v = Car(NoDamping(NoAir(Spec(id))), upright: true);
        v.Reset(0, 0, 0);
        double rest = v.MechanicalEnergyJ(false);
        v.State.PositionE += new Vec3(0, 0, -0.005);
        v.State.AngularVelocityB = new Vec3(0.05, 0.03, 0);
        double start = v.MechanicalEnergyJ(false) - rest;
        var e = new List<double>();
        for (int k = 0; k < 60 * 240; k++) { v.Tick(default); e.Add(v.MechanicalEnergyJ(false) - rest); }
        double first = e.Take(480).Average(), last = e.TakeLast(480).Average();
        output.WriteLine($"{id}: energy of the movement {start:F4} J; mean of the first 2 s {first:F4} J, of the last 2 s of a minute {last:F4} J ({last / first - 1:E1}); never more than {e.Max(x => Math.Abs(x / start - 1)):P2} off");
        Assert.InRange(last / first, 0.999, 1.001);
        Assert.InRange(first / start, 0.99, 1.01);
    }

    /// <summary>
    /// A wheel is round, so how far the car is pitched must not change what its tyres feel of a flat road, and pitching far up and down without
    /// damping must not make energy. Read over the tyre's length that holds exactly; one point reads a pitched car a little too low (KL-323).
    /// </summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void APitchedCar_StandsOnRoundTyres(string id)
    {
        var s = NoDamping(NoAir(Spec(id)));
        s = s with { Corners = s.Corners.Select(c => c with { DroopFromRestM = double.PositiveInfinity }).ToArray() };      // without the hard stops, whose knocks cost the step some energy
        var flat = new Plane(Vec3.UnitZ, 0);
        foreach (double deg in new[] { -10, -5, 2, 5, 10.0 })
        {
            double[] load = new double[2], want = new double[2];
            foreach (bool detail in new[] { true, false })
            {
                var v = Car(s, upright: true);
                v.Ground = new Read(flat, detail);
                v.Reset(0, 0, 0);
                // Front wheels' centres at the height they have at rest, the car pitched about them.
                var centre = new Vec3(s.Corners[0].PositionB.X, 0, -s.CgHeightM + s.Tyre.UnloadedRadiusM - s.Corners[0].StaticLoadN / s.Tyre.VerticalStiffnessNPerM);
                v.State.OrientationEB = Quat.FromEuler(0, deg * Math.PI / 180, 0);
                v.State.PositionE = new Vec3(0, 0, s.CgHeightM + centre.Z) - v.State.OrientationEB.ToMatrix() * centre;
                v.StepSubstep(default, default, true);
                load[detail ? 0 : 1] = v.Diag.NormalLoad[0]; want[detail ? 0 : 1] = s.Corners[0].StaticLoadN;
            }
            double low = (s.Tyre.UnloadedRadiusM - s.Corners[0].StaticLoadN / s.Tyre.VerticalStiffnessNPerM) * (1 - Math.Cos(deg * Math.PI / 180));
            output.WriteLine($"{id}, pitched {deg} deg: {load[0]:F1} N over the length of the tyre, {load[1]:F1} N at one point, {want[0]:F1} N for a round wheel ({low * 1000:F2} mm)");
            Assert.Equal(want[0], load[0], 0.05);
            Assert.Equal(Math.Max(0, want[1] - s.Tyre.VerticalStiffnessNPerM * low), load[1], 0.05);
        }
        foreach (bool detail in new[] { true, false })
        {
            var v = Car(s, upright: true);
            v.Ground = new Read(flat, detail);
            v.Reset(0, 0, 0);
            double rest = v.MechanicalEnergyJ(false);
            v.State.AngularVelocityB = new Vec3(0, 1.9, 0);
            double start = v.MechanicalEnergyJ(false) - rest, far = 0, sum = 0; int n = 0;
            for (int k = 0; k < 20 * 240; k++)
            {
                v.Tick(default);
                far = Math.Max(far, Math.Abs(v.State.OrientationEB.ToEuler().Pitch));
                if (k >= 18 * 240) { sum += v.MechanicalEnergyJ(false) - rest; n++; }
            }
            output.WriteLine($"{id}, {(detail ? "over the length" : "at one point")}: pitching up to {far * 180 / Math.PI:F0} deg with {start:F0} J, {sum / n - start:F1} J more after 20 s");
            Assert.True(far > 0.1 && Math.Abs(sum / n / start - 1) < 0.005, "no energy from nowhere");
        }
    }

    /// <summary>A road with waves 3.1 m long under the wheels and a slow roll from side to side, smooth everywhere.</summary>
    internal sealed class Waves : IGround
    {
        public GroundSample Sample(double x, double y, ref int hint)
        {
            const double K1 = 2 * Math.PI / 3.1, K2 = 2 * Math.PI / 17;
            double b = K2 * x + 0.9 * y, slope = 0.010 * K1 * Math.Cos(K1 * x) + 0.020 * K2 * Math.Cos(b), across = 0.020 * 0.9 * Math.Cos(b);
            return new GroundSample(0.010 * Math.Sin(K1 * x) + 0.020 * Math.Sin(b), new Vec3(-slope, -across, 1).Normalized(), SurfaceId.Road, double.NaN, double.NaN);
        }
    }

    /// <summary>KL-057, T-NUM-6 on a wavy road: what the car loses in energy is what its dampers, tyres and air took, within 0.1 % at the game's step and the closer the finer.</summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void OnAWavyRoad_EveryJouleIsAccountedFor(string id)
    {
        (double Off, double Heat, double Least, double Travel) Run(int substeps)
        {
            var v = Car(Spec(id), substeps, grip: true, upright: true);
            v.Ground = new Waves();
            v.Reset(0, 0, 0, 25, 0);
            double e0 = v.MechanicalEnergyJ(), work = 0, heat = 0, least = 1e9, travel = 0;
            for (int k = 0; k < 4 * 240; k++)
                for (int n = 0; n < substeps; n++)
                {
                    v.StepSubstep(new DriverInputs { SteerCmd = 0.02 }, default, n == 0);
                    work += v.Diag.NonConservativePowerW * v.Dt; heat += Math.Abs(v.Diag.NonConservativePowerW) * v.Dt;
                    least = Math.Min(least, v.Diag.NormalLoad.Min()); travel = Math.Max(travel, v.State.WheelTravel.Max(Math.Abs));
                }
            return (v.MechanicalEnergyJ() - e0 - work, heat, least, travel);
        }
        var r = new[] { 8, 16, 32 }.Select(Run).ToArray();
        for (int i = 0; i < 3; i++) output.WriteLine($"{id}, step 1/{1920 << i} s: {r[i].Off:F2} J of {r[i].Heat:F0} J unaccounted for ({r[i].Off / r[i].Heat:P3}); wheels moved up to {r[i].Travel * 1000:F0} mm, lightest load {r[i].Least:F0} N");
        Assert.True(Math.Abs(r[0].Off / r[0].Heat) < 1e-3 && r[0].Travel > 0.01);
        Assert.InRange(r[1].Off / r[2].Off, 1.5, 2.5);
    }

    // ------------------------------------------------------------------- over a bump

    /// <summary>A step up in the road: a straight ramp, then level. The rear axle's wheels meet the same step at the same moment as the front's.</summary>
    private sealed class StepUp(double at, double wheelbase, double ramp, double height) : IGround
    {
        public (double H, double Slope) Of(double d) => d <= 0 ? (0, 0) : d >= ramp ? (height, 0) : (height * d / ramp, height / ramp);
        public GroundSample Sample(double x, double y, ref int hint)
        {
            var (h, slope) = x > at - 0.6 * wheelbase ? Of(x - at) : Of(x - at + wheelbase);        // the road is level under the middle of the car, where it is set down
            return new GroundSample(h, new Vec3(-slope, 0, 1).Normalized(), SurfaceId.Road, double.NaN, double.NaN);
        }
    }

    /// <summary>
    /// KL-057: 20 mm up within 65 mm of road at 20 m/s, hitting all four wheels at once, against a two-mass corner of the textbook kind solved
    /// with a far finer step: load over time, the peak, and the time in the air. 45 mm throws the wheels off the road. Load and contact agree with each
    /// other throughout.
    /// </summary>
    [Theory]
    [InlineData("cup_2026", 0, 0.020)]
    [InlineData("cup_2026", 2, 0.020)]
    [InlineData("road_nd2_club", 0, 0.020)]
    [InlineData("cup_2026", 0, 0.045)]
    [InlineData("road_nd2_club", 2, 0.045)]
    public void StepInTheRoad_MatchesATwoMassCorner(string id, int corner, double Height)
    {
        const double Half = 6, V0 = 20, Ramp = 0.065, T = 0.2;
        var car = FourTimes(Spec(id), corner, Half);
        double damper = 0.5 * (car.Corners[0].DampingBumpNsPerM + car.Corners[0].DampingReboundNsPerM);
        car = car with { Corners = car.Corners.Select(k => k with { DampingBumpNsPerM = damper, DampingReboundNsPerM = damper, DamperKneeBumpMs = double.PositiveInfinity, DamperKneeReboundMs = double.PositiveInfinity, BumpStopStartM = 9, DroopFromRestM = double.PositiveInfinity }).ToArray() };
        var q = Quarter.Of(car, 0);
        double rest = car.Corners[0].StaticLoadN, squash0 = rest / q.Kt, whole = q.BodyKg + q.WheelKg;

        // The textbook corner: heights of body and wheel, and its way along the road.
        var road = new StepUp(0, 1e9, Ramp, Height);
        double Load(double x, double zw, double vx, double vw, out double slope)
        {
            (double h, slope) = road.Of(x);
            double nz = 1 / Math.Sqrt(1 + slope * slope), squash = squash0 + nz * (h - zw);
            return squash > 0 ? Math.Max(0, q.Kt * squash + q.Ct * nz * (vx * slope - vw)) : 0;
        }
        double[] D(double[] s)          // x, body, wheel, and their speeds
        {
            double f = Load(s[0], s[2], s[3], s[5], out double slope), nz = 1 / Math.Sqrt(1 + slope * slope), spring = q.Kw * (s[2] - s[1]) + q.Cw * (s[5] - s[4]);
            return [s[3], s[4], s[5], -f * nz * slope / whole, spring / q.BodyKg, (f * nz - rest - spring) / q.WheelKg];
        }
        const double H = 1e-5;
        double[] at = [-V0 * 0.01, 0, 0, V0, 0, 0];
        var book = new List<double>();
        for (int n = 0; n <= (int)(T / H); n++)
        {
            book.Add(Load(at[0], at[2], at[3], at[5], out _));
            double[] P(double[] d, double f) => at.Zip(d, (a, b) => a + f * b).ToArray();
            var k1 = D(at); var k2 = D(P(k1, H / 2)); var k3 = D(P(k2, H / 2)); var k4 = D(P(k3, H));
            at = at.Select((a, i) => a + H / 6 * (k1[i] + 2 * k2[i] + 2 * k3[i] + k4[i])).ToArray();
        }
        double peak = book.Max(), air = book.Count(f => f <= 0) * H;
        if (Height > 0.04) Assert.True(air > 0.005, "the higher step throws the wheel off the road");

        foreach (int substeps in new[] { 8, 32 })
        {
            var v = Car(car, substeps, upright: true);
            v.Ground = new StepUp(Half, 2 * Half, Ramp, Height);
            v.Reset(-V0 * 0.01, 0, 0, V0);
            double most = 0, same = 0, off = 0, square = 0; int steps = (int)Math.Round(T / v.Dt);
            for (int n = 0; n < steps; n++)
            {
                v.StepSubstep(default, default, n == 0);
                double f = v.Diag.NormalLoad[0];
                for (int i = 0; i < 4; i++) { Assert.True(v.Diag.NormalLoad[i] >= 0); Assert.Equal(v.Diag.NormalLoad[i] > 0, v.Diag.Contact[i]); }
                most = Math.Max(most, f);
                if (f <= 0) off += v.Dt;
                double want = book[(int)Math.Round(n * v.Dt / H)];
                same = Math.Max(same, want);        // the textbook's peak as seen at the simulation's own moments: at 20 m/s a step is 10 mm of road, and the peak is a sharp point
                square += (f - want) * (f - want) / steps;
            }
            double rms = Math.Sqrt(square) / rest;
            output.WriteLine($"{id} corner {corner}, {Height * 1000:F0} mm, step 1/{240 * substeps} s: peak {most:F0} N against {same:F0} at the same moments ({most / same - 1:P2}) and {peak:F0} between them ({most / peak - 1:P2}), in the air {off * 1000:F1} ms against {air * 1000:F1}, load over time {rms:P1} of the resting load apart");
            Assert.InRange(most / same, 0.99, 1.01);
            Assert.InRange(most / peak, substeps == 8 ? 0.95 : 0.975, 1.01);
            Assert.True(Math.Abs(off - air) < (substeps == 8 ? 0.002 : 0.001) && rms < (substeps == 8 ? 0.03 : 0.01));
        }
    }

    // --------------------------------------------------------------- the whole range of the estimates

    private static readonly string[] Estimated = ["tyre.vertical_stiffness", "tyre.vertical_damping", "tyre.vertical_stiffness_pressure_gain", "tyre.radius_unloaded", "dimensions_mass.unsprung_mass_front", "dimensions_mass.unsprung_mass_rear"];

    /// <summary>The car with some estimated values at the low (0) or high (1) end of the range written in the car data.</summary>
    private static CarSpec AtEndOfRange(CarSpec s, string id, int end, params string[] keys)
    {
        using var file = CarFile(id);
        foreach (string key in keys)
        {
            if (Entry(file, key) is not { } e) { Assert.StartsWith("tyre_rear.", key); continue; }      // the same tyres all round
            Assert.Contains(e.GetProperty("status").GetString(), new[] { "ESTIMATED", "ASSUMED", "PUBLISHED-INCOMPLETE" });
            double x = e.GetProperty("range")[end].GetDouble(), use = e.GetProperty("value").GetDouble();
            Assert.True(e.GetProperty("range")[0].GetDouble() < use && use < e.GetProperty("range")[1].GetDouble(), key + " lies inside its range");
            s = key switch
            {
                "tyre.vertical_stiffness" => s with { Tyre = s.Tyre with { VerticalStiffnessNPerM = x } },
                "tyre.vertical_damping" => s with { Tyre = s.Tyre with { VerticalDampingNsPerM = x } },
                "tyre.vertical_stiffness_pressure_gain" => s with { Tyre = s.Tyre with { VerticalStiffnessPressureGain = x } },
                "tyre.radius_unloaded" => s with { Tyre = s.Tyre with { UnloadedRadiusM = x } },
                "tyre_rear.vertical_stiffness" => s with { TyreRear = s.TyreRear! with { VerticalStiffnessNPerM = x } },
                "tyre_rear.vertical_damping" => s with { TyreRear = s.TyreRear! with { VerticalDampingNsPerM = x } },
                "dimensions_mass.unsprung_mass_front" => s with { UnsprungMassKg = [x, x, s.UnsprungMassKg[2], s.UnsprungMassKg[3]] },
                _ => s with { UnsprungMassKg = [s.UnsprungMassKg[0], s.UnsprungMassKg[1], x, x] },
            };
        }
        s.Validate();
        return s;
    }

    /// <summary>ADR-290: with every estimate at either end of its range the car still stands at the same height with the same loads, hops as calculated, and takes a kerb at speed.</summary>
    [Theory]
    [InlineData("cup_2026", 0)]
    [InlineData("cup_2026", 1)]
    [InlineData("road_nd2_club", 0)]
    [InlineData("road_nd2_club", 1)]
    public void AtBothEndsOfEveryEstimate_TheCarStandsHopsAndTakesAKerb(string id, int end)
    {
        var all = Estimated.Where(k => id == "cup_2026" || k != "tyre.radius_unloaded").ToArray();      // the road tyre's radius comes from its size
        foreach (var keys in all.Select(k => new[] { k }).Append(all).Append(["tyre.vertical_stiffness"]))
        {
            // Last case: a hard tyre with light wheels, the quickest hop there is, or the opposite.
            var s = AtEndOfRange(Spec(id), id, end, keys);
            if (keys.Length == 1 && keys[0] == "tyre.vertical_stiffness") s = AtEndOfRange(s, id, 1 - end, Estimated[4], Estimated[5]);
            var v = Car(s, grip: true);
            v.Reset(0, 0, 0);
            for (int k = 0; k < 3 * 240; k++) v.Tick(new DriverInputs { Brake = 1, Clutch = 1 });
            for (int i = 0; i < 4; i++) Assert.InRange(v.Diag.NormalLoad[i] / s.Corners[i].StaticLoadN, 0.999, 1.001);
            Assert.InRange(v.State.PositionE.Z / s.CgHeightM, 0.999, 1.001);

            var one = NoDamping(FourTimes(s, 0)); var q = Quarter.Of(one, 0);
            double hop = MeasuredRoot(one, q, q.Roots()[0], 8, 1).Magnitude / (2 * Math.PI), hand = Math.Sqrt((q.Kw + q.Kt) / q.WheelKg) / (2 * Math.PI);
            Assert.InRange(hop / hand, 0.98, 1.02);

            double peak = 0;
            foreach (int substeps in new[] { 4, 8 })
            {
                var d = new Vehicle(s, On, SimInfo.TickRateHz, substeps) { AutoClutch = true, Ground = new Kerb(30, 0.05, 0.15, 0.30) };
                d.Reset(0, 0, 0, 30, 5);
                peak = 0;
                for (int k = 0; k < 3 * 240; k++) { d.Tick(new DriverInputs { Throttle = 0.2 }); peak = Math.Max(peak, d.Diag.NormalLoad.Max()); }
                var (_, pitch, roll) = d.State.OrientationEB.ToEuler();
                Assert.True(Math.Abs(pitch) < 0.05 && Math.Abs(roll) < 0.05 && Math.Abs(d.State.PositionE.Z - s.CgHeightM) < 0.05 && d.State.WheelTravel.All(z => Math.Abs(z) < 0.02), "the car has settled again");
            }
            output.WriteLine($"{id}, {(keys.Length > 1 ? "all" : string.Join("", keys))} {(end == 0 ? "low" : "high")}: hop {hop:F2} Hz (by hand {hand:F2}), kerb {peak / 1000:F1} kN");
        }
    }

    // ------------------------------------------------------------- the road over the tyre's length

    /// <summary>How high the road pushes the lowest point of a circle, found by trying the road every 0.05 mm: shares nothing with the model but the idea.</summary>
    internal static double OnCircle(Func<double, double> road, double radius, double centre)
    {
        double high = double.NegativeInfinity;
        for (double x = -0.8 * radius; x <= 0.8 * radius; x += 5e-5) high = Math.Max(high, road(centre + x) - (radius - Math.Sqrt(radius * radius - x * x)));
        return high;
    }

    /// <summary>§7.16.3: the tyre reads kerbs, edges and grooves as two circles rolling over them would, a tenth of the patch in from each of its ends.</summary>
    [Fact]
    public void ContactPatch_ReadsTheRoadLikeTwoCircles()
    {
        var tyre = Spec("cup_2026").Tyre;
        double load = Spec("cup_2026").Corners[0].StaticLoadN, length = 2 * Tyres.ContactPatch.HalfLengthM(load, tyre.ContactPressurePa, tyre.WidthM);
        var patch = Tyres.ContactPatch.For(tyre, load, On);
        Assert.Equal(0.8 * length, patch.CamSpacingM, 12);
        var road = new double[patch.Count];
        (double Height, double Slope) Read(Func<double, double> h) { for (int j = 0; j < road.Length; j++) road[j] = h(patch.OffsetM(j)); return patch.Read(road); }

        Assert.Equal((0.0, 0.0), Read(_ => 0));
        foreach (double s in new[] { 0.02, -0.15 })
        {
            // A plain slope is read as itself, and both circles stand on it as round wheels do.
            var (h, slope) = Read(x => 0.01 + s * x);
            Assert.Equal(s, slope, 9);
            Assert.Equal(0.01 + tyre.UnloadedRadiusM * (Math.Sqrt(1 + s * s) - 1), h, 9);
        }
        foreach (var (name, height, ramp, top) in new[] { ("kerb, 50 mm up within 150 mm", 0.05, 0.15, 0.30), ("edge, 25 mm up within 10 mm", 0.025, 0.01, 0.30), ("rib, 20 mm high and 40 mm long", 0.02, 0.01, 0.02), ("groove, 20 mm deep and 40 mm long", -0.02, 0.01, 0.02) })
        {
            double worst = 0, worstSlope = 0, most = 0, first = double.NaN, bend = Math.Abs(height) / ramp;
            for (double at = 0.6; at > -1.2; at -= 0.0037)
            {
                double Road(double x) { double d = x - at; return d <= 0 || d >= 2 * ramp + top ? 0 : d < ramp ? height * d / ramp : d < ramp + top ? height : height * (2 * ramp + top - d) / ramp; }
                var (h, slope) = Read(Road);
                double front = OnCircle(Road, tyre.UnloadedRadiusM, 0.5 * patch.CamSpacingM), rear = OnCircle(Road, tyre.UnloadedRadiusM, -0.5 * patch.CamSpacingM);
                worst = Math.Max(worst, Math.Abs(h - 0.5 * (front + rear)));
                worstSlope = Math.Max(worstSlope, Math.Abs(slope * patch.CamSpacingM - (front - rear)));
                most = Math.Max(most, Math.Abs(h));
                if (double.IsNaN(first) && h > 1e-4) first = at;
            }
            // First touch by hand: a circle meets a plain ramp where its foot is R tan(half the angle) ahead, and an edge where the corner is sqrt(2 R h - h^2) ahead.
            double R0 = tyre.UnloadedRadiusM, hand = 0.5 * patch.CamSpacingM + (ramp > 0.1 ? R0 * Math.Tan(0.5 * Math.Atan(bend)) : Math.Sqrt(2 * R0 * height - height * height) - ramp);
            output.WriteLine($"{name}: tyre {most * 1000:F1} mm up at most, first felt {first * 1000:F0} mm ahead of the wheel's centre (by hand {hand * 1000:F0}); within {worst * 1000:F2} mm of the exact circles (difference of the two within {worstSlope * 1000:F2} mm)");
            // Between two samples 10 mm apart a corner of the road is cut off by up to a quarter of step times bend; the longest edge here bends by 2.5.
            double cut = 0.25 * patch.StepM * Math.Min(bend, 2 * Math.Abs(height) / patch.StepM) + 1e-5;
            Assert.True(worst < cut && worstSlope < 2 * cut);
            if (height > 0) { Assert.InRange(most, (top > patch.CamSpacingM ? 0.999 : 0.94) * height, height + 1e-9); Assert.InRange(first, hand - 0.0037 - 0.5 * patch.StepM, hand + 0.001); }
            else Assert.True(most < 0.0015, "a groove shorter than the tyre is bridged");
        }
    }

    /// <summary>
    /// On a plain slope, hill or banking the whole tyre reads what one point reads. Set down square to the road, all but s²/2 of the load, because the circles are
    /// those of the tyre with no load on it. Driving, the car leans on its springs, so the one point is not quite below the wheel's centre (KL-323): millimetres after 60 m.
    /// </summary>
    [Fact]
    public void OnAPlainSlope_TheWholeTyreReadsWhatOnePointReads()
    {
        var s = Spec("cup_2026");
        var n = new Vec3(0.08, -0.05, 1).Normalized();
        (double[] SetDown, Vehicle After) Drive(bool overLength)
        {
            var v = Car(s, grip: true);
            v.Ground = new Read(new Plane(n, 0), overLength);
            v.Reset(0, 0, 0.3, 20, 3);
            v.StepSubstep(default, default, true);
            var first = (double[])v.Diag.NormalLoad.Clone();
            for (int k = 0; k < 3 * 240; k++) v.Tick(new DriverInputs { Throttle = 0.3, SteerCmd = 0.05 });
            return (first, v);
        }
        var (one, a) = Drive(false); var (whole, b) = Drive(true);
        for (int i = 0; i < 4; i++)
        {
            Assert.Equal(s.Corners[i].StaticLoadN, one[i], 6);
            Assert.InRange(whole[i] / one[i] - 1, 0, 0.5 * (1 / (n.Z * n.Z) - 1));
        }
        double apart = (a.State.PositionE - b.State.PositionE).Length, load = Enumerable.Range(0, 4).Max(i => Math.Abs(a.Diag.NormalLoad[i] - b.Diag.NormalLoad[i]));
        output.WriteLine($"set down square to a {Math.Sqrt(1 / (n.Z * n.Z) - 1):P1} slope: {one[0]:F1} N at one point, {whole[0]:F1} N over the length; after 3 s of driving {apart * 1000:F2} mm and {load:F1} N apart");
        Assert.True(apart < 5e-3 && load < 5);
    }

    /// <summary>A road that tyres read over their length everywhere, or at one point everywhere.</summary>
    internal sealed class Read(IGround road, bool overLength) : IGround
    {
        public GroundSample Sample(double x, double y, ref int hint) => road.Sample(x, y, ref hint);
        public bool HasDetail(double x, double y, double reachM, int hint) => overLength;
    }

    // --------------------------------------------------------------------- over a kerb

    /// <summary>
    /// The road says where it has something short to read, and the tyre asks far enough: an edge as tall as the circles can meet is felt from the first touch, by a
    /// pitched car as well, just as on a road that is read over the length everywhere.
    /// </summary>
    [Fact]
    public void ATallEdge_IsFeltFromTheFirstTouch()
    {
        var s = Spec("cup_2026");
        int felt = 0, level = 0;
        foreach (double deg in new[] { -12, 0, 12.0 })
            for (double at = 0.4; at < 1.8; at += 0.004)
            {
                var kerb = new Kerb(at, 0.11, 0.01, 0.30);
                var (told, everywhere) = (Car(s), Car(s));
                foreach (var v in new[] { told, everywhere })
                {
                    v.Reset(0, 0, 0);
                    v.Ground = v == told ? kerb : new Read(kerb, true);
                    v.State.OrientationEB = Quat.FromEuler(0, deg * Math.PI / 180, 0);
                    v.StepSubstep(default, default, true);
                }
                if (everywhere.Diag.GroundNormal[0].Z == 1 && everywhere.Diag.GroundHeight[0] < 0.05) { level++; continue; }
                felt++;
                Assert.Equal(everywhere.Diag.GroundNormal[0], told.Diag.GroundNormal[0]);
                Assert.Equal(everywhere.Diag.NormalLoad[0], told.Diag.NormalLoad[0]);
            }
        output.WriteLine($"{felt} places where the front left tyre touches the edge, {level} where it does not");
        Assert.True(felt > 200 && level > 200);
    }

    /// <summary>A kerb taken at speed: same answer with a finer step, load never below zero, load and contact agree, and no speed out of nowhere.</summary>
    [Theory]
    [InlineData("cup_2026", 0.15)]
    [InlineData("road_nd2_club", 0.15)]
    [InlineData("cup_2026", 0.03)]
    [InlineData("caterham_420r", 0.15)]
    public void AKerbAtSpeed_GivesTheSameAnswerWithAFinerStep(string id, double ramp)
    {
        var s = Spec(id);
        (double Peak, double Air, double Yaw, double Speed) Run(int substeps, bool detail = true)
        {
            var v = new Vehicle(s, On, SimInfo.TickRateHz, substeps) { Ground = new Kerb(30, 0.05, ramp, 0.30, detail) };
            v.Reset(0, 0, 0, 30, 0);
            double peak = 0, air = 0;
            for (int n = 0; n < 3 * 240 * substeps; n++)
            {
                v.StepSubstep(default, default, n % substeps == 0);
                for (int i = 0; i < 4; i++) { Assert.True(v.Diag.NormalLoad[i] >= 0); Assert.Equal(v.Diag.NormalLoad[i] > 0, v.Diag.Contact[i]); }
                peak = Math.Max(peak, v.Diag.NormalLoad[0]);
                if (!v.Diag.Contact[0]) air += v.Dt;
            }
            return (peak, air, v.State.OrientationEB.ToEuler().Yaw, v.State.VelocityE.Length);
        }
        var fine = Run(64);
        foreach (int n in new[] { 4, 8, 16 })
        {
            var r = Run(n);
            output.WriteLine($"{id}, 50 mm up within {ramp * 1000:F0} mm at 30 m/s, step 1/{240 * n} s: peak {r.Peak / 1000:F2} kN ({r.Peak / fine.Peak - 1:P1}), {r.Air * 1000:F1} ms in the air ({fine.Air * 1000:F1}), turned {r.Yaw * 180 / Math.PI:F3} deg ({fine.Yaw * 180 / Math.PI:F3}), speed {r.Speed:F3} m/s ({fine.Speed:F3})");
            Assert.InRange(r.Peak / fine.Peak, n >= 8 ? 0.93 : 0.85, n >= 8 ? 1.07 : 1.15);
            Assert.True(Math.Abs(r.Air - fine.Air) < (n >= 8 ? 0.006 : 0.012) && Math.Abs(r.Speed - fine.Speed) < 0.05 && r.Speed < 30);
        }
        var point = Run(64, false);
        output.WriteLine($"   read at one point only: {point.Peak / 1000:F2} kN, {point.Air * 1000:F1} ms, {point.Yaw * 180 / Math.PI:F3} deg, {point.Speed:F3} m/s");
    }

    /// <summary>
    /// What today's force feedback gets (package 2.6 builds on it): with the steering held still the torque at the rim does not shake by
    /// itself, parked, straight or in a bend, and the kick of a kerb dies out.
    /// </summary>
    [Theory]
    [InlineData("cup_2026")]
    [InlineData("road_nd2_club")]
    public void SteeringTorque_IsCalm_AndAKerbDiesOut(string id)
    {
        var s = Spec(id);
        foreach (var (name, speed, steer) in new[] { ("parked, wheel turned", 0.0, 0.17), ("straight, 30 m/s", 30.0, 0.0), ("bend, 25 m/s", 25.0, 0.035) })
        {
            var v = new Vehicle(s, On) { AutoClutch = true };
            v.Reset(0, 0, 0, speed, speed > 0 ? 4 : 0);
            double step = 0, before = 0;
            for (int k = 0; k < 4 * 240; k++)
            {
                v.Tick(new DriverInputs { SteerCmd = steer * Math.Min(1, k / 120.0), Throttle = speed > 0 ? Math.Clamp(0.25 + 0.5 * (speed - v.State.VelocityE.Length), 0, 1) : 0 });
                if (k >= 2 * 240) step = Math.Max(step, Math.Abs(v.SteeringWheelTorqueTickMeanNm - before));
                before = v.SteeringWheelTorqueTickMeanNm;
            }
            output.WriteLine($"{id}, {name}: {before:F3} N m, largest change from tick to tick {step:E1}");
            Assert.True(step < 0.002);
        }
        foreach (var (model, settings) in new[] { ("before", Off), ("now", On) })
        {
            var v = new Vehicle(s, settings) { Ground = new Kerb(3, 0.05, 0.15, 0.30) };
            v.Reset(0, 0, 0, 30, 0);
            double kick = 0, late = 0;
            for (int k = 0; k < 240; k++)
            {
                v.Tick(default);
                kick = Math.Max(kick, Math.Abs(v.SteeringWheelTorqueTickMeanNm));
                if (k > 200) late = Math.Max(late, Math.Abs(v.SteeringWheelTorqueTickMeanNm));
            }
            output.WriteLine($"{id}, 50 mm kerb at 30 m/s, {model}: kick {kick:F2} N m, {late:F3} N m left after 0.7 s");
            Assert.True(late < 0.1 * kick && late < 0.3);
        }
    }

    /// <summary>
    /// Every car with sprung wheels takes the bench's kerb at any speed and settles again, also at the race grid's longer step, which finds the same
    /// load within 3 %. So it does at the two corners of its estimates where wheels hop quickest and slowest, with the least damping in the tyres (ADR-290).
    /// </summary>
    [Theory]
    [MemberData(nameof(AllSprung))]
    public void EveryCar_TakesAKerbAtAnySpeed_AndSettles(string id)
    {
        CarSpec Corner(int stiff) => AtEndOfRange(AtEndOfRange(AtEndOfRange(Spec(id), id, stiff, "tyre.vertical_stiffness", "tyre_rear.vertical_stiffness"),
            id, 1 - stiff, Estimated[4], Estimated[5]), id, 0, "tyre.vertical_damping", "tyre_rear.vertical_damping");
        foreach (var (name, s) in new[] { ("as it comes", Spec(id)), ("stiff tyres, light wheels", Corner(1)), ("soft tyres, heavy wheels", Corner(0)) })
        {
            var line = new List<string>();
            foreach (double speed in new[] { 1.0, 8, 30, 65 })
            {
                double longer = 0;
                foreach (int substeps in new[] { 4, 8 })
                {
                    var v = new Vehicle(s, On, SimInfo.TickRateHz, substeps) { AutoClutch = true, Ground = new Kerb(Math.Max(speed, 3), 0.05, 0.15, 0.30) };
                    v.Reset(0, 0, 0, speed, 0);
                    double peak = 0;
                    for (int k = 0; k < 7 * 240; k++)
                        for (int n = 0; n < substeps; n++)
                        {
                            v.StepSubstep(new DriverInputs { Brake = k > 3 * 240 && k < 5 * 240 ? 0.3 : 0 }, default, n == 0);
                            peak = Math.Max(peak, v.Diag.NormalLoad[0]);
                        }
                    var (_, pitch, roll) = v.State.OrientationEB.ToEuler();
                    // At a walking pace some are still standing on the kerb at the end, so they may lean by it.
                    bool settled = v.State.VelocityE.Length <= speed && Math.Abs(pitch) < 0.06 && Math.Abs(roll) < (speed > 1 ? 0.01 : 0.05) && v.Diag.Contact.All(c => c) && v.State.WheelTravel.All(z => Math.Abs(z) < 0.06);
                    Assert.True(settled, $"{id} {name} at {speed} m/s, {substeps} substeps: speed {v.State.VelocityE.Length:F2} m/s, pitch {pitch:F3}, roll {roll:F3}, loads {string.Join(" ", v.Diag.NormalLoad.Select(f => f.ToString("F0")))} N, travel {string.Join(" ", v.State.WheelTravel.Select(z => z.ToString("F4")))}");
                    if (substeps == 4) { longer = peak; continue; }
                    line.Add($"{speed} m/s {peak / 1000:F1} kN ({longer / peak - 1:P1})");
                    Assert.InRange(longer / peak, 0.97, 1.03);
                }
            }
            output.WriteLine($"{id} {name}: {string.Join(", ", line)} (standing {s.Corners[0].StaticLoadN / 1000:F1} kN; in brackets: with 4 substeps)");
        }
    }

    /// <summary>A few ridges across the road, one after the other.</summary>
    private sealed class Ridges(double from) : IGround
    {
        private const double Every = 0.55, High = 0.02, Ramp = 0.06, Top = 0.10;
        public (double Height, double Slope) At(double x)
        {
            double d = x - from - Every * Math.Floor((x - from) / Every);
            return d < Ramp ? (High * d / Ramp, High / Ramp) : d < Ramp + Top ? (High, 0) : d < 2 * Ramp + Top ? (High * (2 * Ramp + Top - d) / Ramp, -High / Ramp) : (0, 0);
        }
        public GroundSample Sample(double x, double y, ref int hint)
        {
            var (h, slope) = At(x);
            return new GroundSample(h, new Vec3(-slope, 0, 1).Normalized(), SurfaceId.Road, double.NaN, double.NaN);
        }
        public bool HasDetail(double x, double y, double reachM, int hint) => true;
    }

    /// <summary>
    /// Each wheel reads the road the way it points and over the length of its own contact patch. A car set down level on ridges with its wheels turned: the
    /// load of every tyre against two circles of its own size, found by trying (<see cref="OnCircle"/>). Steered wheels that lean stand on another
    /// point of the road and a little higher: the drawn wheel says where.
    /// </summary>
    [Theory]
    [InlineData("gt3", true)]
    [InlineData("mustang", true)]
    [InlineData("single", true)]
    [InlineData("road_nd2_club", true)]
    [InlineData("gt3", false)]
    [InlineData("road_nd2_club", false)]
    public void EachWheel_ReadsTheRoadTheWayItPoints_OverItsOwnLength(string id, bool upright)
    {
        var s = Spec(id);
        var fine = (upright ? Upright : On) with { ContactPatchSampleStepM = 0.0002 };
        double worst = 0, straight = 0, front = 0, most = 0;
        for (int n = 0; n < 12; n++)
        {
            var v = new Vehicle(s, fine);
            v.Reset(0, 0, 0);
            var road = new Ridges(0.05 * n); v.Ground = road;
            double cmd = n % 2 == 0 ? 1 : -0.7;
            v.StepSubstep(new DriverInputs { SteerCmd = cmd }, default, true);
            for (int i = 0; i < 4; i++)
            {
                double x = s.Corners[i].PositionB.X, load = s.Corners[i].StaticLoadN, high = 0;
                if (!upright)
                {
                    var low = new SuspensionGeometryTests.Drawn(s, i, SuspensionGeometryTests.Steered(s, cmd)[i]).Lowest(0);
                    x = low.X; high = low.Z + s.CgHeightM;
                }
                double Load(double heading, TyreSpec patchOf, double patchLoad)
                {
                    var t = s.TyreAt(i);
                    double apart = 0.8 * patchLoad / (patchOf.ContactPressurePa * patchOf.WidthM);
                    double Along(double u) => road.At(x + u * Math.Cos(heading)).Height;
                    double ahead = OnCircle(Along, t.UnloadedRadiusM, 0.5 * apart), behind = OnCircle(Along, t.UnloadedRadiusM, -0.5 * apart);
                    double along = (ahead - behind) / apart, across = -Math.Sin(heading) * road.At(x).Slope;
                    return Math.Max(0, load + t.VerticalStiffnessNPerM * (0.5 * (ahead + behind) - high) / Math.Sqrt(1 + along * along + across * across));
                }
                double want = Load(v.Diag.SteerAngle[i], s.TyreAt(i), load);
                worst = Math.Max(worst, Math.Abs(v.Diag.NormalLoad[i] - want)); most = Math.Max(most, want);
                if (i < 2) straight = Math.Max(straight, Math.Abs(Load(0, s.TyreAt(i), load) - want));
                else front = Math.Max(front, Math.Abs(Load(v.Diag.SteerAngle[i], s.Tyre, s.Corners[0].StaticLoadN) - want));
            }
        }
        output.WriteLine($"{id}, {(upright ? "upright wheels" : "leaning wheels")}: up to {most:F0} N on ridges; within {worst:F1} N of the circles. A wheel that read straight ahead would be {straight:F0} N off, a rear wheel with the front's patch {front:F0} N");
        Assert.True(worst < 3 && straight > 100 && front > 30);
    }

    /// <summary>What is drawn and heard takes how near the body is to the road: suspension and tyre together, and how fast that changes.</summary>
    [Fact]
    public void Compression_IsTheBodysWayToTheRoad()
    {
        var s = Spec("cup_2026");
        var v = Car(s, grip: true);
        v.Reset(0, 0, 0, 0, 0, 0.02);
        v.State.AngularVelocityB = new Vec3(0.3, 0.2, 0);
        double most = 0, squash = 0, off = 0, offRate = 0; int touching = 0;
        for (int k = 0; k < 480 * 8; k++)
        {
            var b = v.State.Clone();
            v.StepSubstep(new DriverInputs { Brake = 1, Clutch = 1 }, default, k % 8 == 0);
            var R = b.OrientationEB.ToMatrix();
            for (int i = 0; i < 4; i++)
            {
                if (!v.Diag.Contact[i]) continue;
                var c = s.Corners[i];
                double down = -(b.PositionE + R * c.PositionB).Z, rate = -(b.VelocityE + R * b.AngularVelocityB.Cross(c.PositionB)).Z;
                off = Math.Max(off, Math.Abs(down - (v.Diag.Compression[i] - c.DesignCompressionM))); offRate = Math.Max(offRate, Math.Abs(rate - v.Diag.CompressionRate[i]));
                most = Math.Max(most, Math.Abs(down)); squash = Math.Max(squash, Math.Abs(down - v.Diag.WheelTravel[i])); touching++;
            }
        }
        output.WriteLine($"{touching} loaded tyres; the body up to {most * 1000:F1} mm nearer to the road or further off than at rest, up to {squash * 1000:F1} mm of it in the tyre; within {off * 1000:F2} mm and {offRate * 1000:F1} mm/s");
        Assert.True(touching > 10000 && squash > 0.005 && off < 5e-4 && offRate < 0.01);      // not exact, because the wheel does not go quite straight up (§7.20)
    }

    /// <summary>§7.19 with wheel mass: turning the wheels pushes the inner front wheel down and lifts the outer one, as it does without. Only the karts have such an arm today, and they have no wheel mass.</summary>
    [Fact]
    public void SteeringJacking_LoadsTheSameWheelsWithAndWithoutWheelMass()
    {
        var s = Spec("cup_2026") with { SteerJackingArmM = 0.02 };
        double[] More(SimSettings settings)
        {
            var v = new Vehicle(s, settings);
            v.Reset(0, 0, 0);
            for (int k = 0; k < 4 * 240; k++) v.Tick(new DriverInputs { SteerCmd = 0.6, Brake = 1, Clutch = 1 });
            return v.Diag.NormalLoad.Select((f, i) => f - s.Corners[i].StaticLoadN).ToArray();
        }
        double[] with = More(Upright), without = More(Off);
        output.WriteLine($"steering left, load more than at rest: with wheel mass {string.Join(" ", with.Select(f => f.ToString("F0")))} N, without {string.Join(" ", without.Select(f => f.ToString("F0")))} N");
        Assert.True(without[0] > 100 && without[1] < -100);
        for (int i = 0; i < 4; i++) Assert.InRange(with[i] / without[i], 0.7, 1);      // a little less, because the tyres give too
    }

    // ------------------------------------------------------------------------ the data

    /// <summary>
    /// What stands in a car's own file is what its wheels get, front and rear. Read straight from the file, because the other tests take what they
    /// expect from the loaded car: they would not notice a number that is never loaded, or that goes to the wrong axle.
    /// </summary>
    [Theory]
    [MemberData(nameof(AllSprung))]
    public void TheNumbersInACarsFile_ReachTheRightWheels(string id)
    {
        using var file = CarFile(id);
        var s = Spec(id);
        for (int i = 0; i < 4; i++)
        {
            double Number(string key) => Entry(file, key)!.Value.GetProperty("value").GetDouble();
            double Tyre(string key) => Number((i > 1 && Entry(file, "tyre_rear." + key) != null ? "tyre_rear." : "tyre.") + key);
            var t = s.TyreAt(i);
            Assert.Equal(Number("dimensions_mass.unsprung_mass_" + (i < 2 ? "front" : "rear")), s.UnsprungMassKg[i]);
            Assert.Equal(Tyre("vertical_stiffness"), t.VerticalStiffnessNPerM);
            Assert.Equal(Tyre("vertical_damping"), t.VerticalDampingNsPerM);
            Assert.Equal(Tyre("vertical_stiffness_pressure_gain"), t.VerticalStiffnessPressureGain);
            Assert.Equal(Tyre("radius_unloaded"), t.UnloadedRadiusM);
            Assert.Equal(Tyre("width"), t.WidthM);
            Assert.Equal(Tyre("contact_pressure"), t.ContactPressurePa);
        }
    }

    /// <summary>Numbers that cannot belong to one car are refused: wheels heavier than their load, wheels with more inertia than the car, a damper that pushes.</summary>
    [Fact]
    public void ImpossibleWheelWeights_AreRefused()
    {
        var s = Spec("cup_2026");
        s.Validate();
        Assert.Throws<FormatException>(() => (s with { UnsprungMassKg = [0, 35, 35, 35] }).Validate());
        Assert.Throws<FormatException>(() => (s with { UnsprungMassKg = [35, 35, 35, s.Corners[3].StaticLoadN / G + 1] }).Validate());
        Assert.Throws<FormatException>(() => (s with { UnsprungMassKg = [200, 200, 200, 200] }).Validate());
        Assert.Throws<FormatException>(() => (s with { Tyre = s.Tyre with { VerticalDampingNsPerM = -1 } }).Validate());
    }

    /// <summary>A lighter wheel or brake from the garage takes weight off the wheel it is on, and off the whole car.</summary>
    [Theory]
    [InlineData("wheels", "wheels.kogeki_17x8")]
    [InlineData("wheels", "wheels.evolver_17x8")]
    [InlineData("brake_front", "brakes.fm_little_big_brake_front")]
    public void LighterParts_TakeWeightOffTheirWheels(string slot, string part)
    {
        var selection = Shop.DefaultSelection("road_nd2_club", Garage.GarageMode.Open);
        var before = Shop.Apply(selection).Spec;
        var build = Shop.Apply(Shop.ToBuild(selection).WithComponent(slot, part));
        double[] less = before.UnsprungMassKg.Zip(build.Spec.UnsprungMassKg, (a, b) => a - b).ToArray();
        output.WriteLine($"{part}: {string.Join(" ", less.Select(x => x.ToString("F2")))} kg less at the wheels, {before.MassKg - build.Spec.MassKg:F2} kg less in all");
        Assert.True(less.All(x => x >= 0) && less[0] > 0.1);
        Assert.Equal(before.MassKg - build.Spec.MassKg, less.Sum(), 6);
        Assert.True(Car(build.Spec).WheelsHaveMass);
    }

    // -------------------------------------------------------------------- with and without

    /// <summary>Karts have no suspension to hang wheels from and their springs stand for tyre and frame (KL-270): they keep weightless wheels, as does every car with the switch off.</summary>
    [Fact]
    public void KartsAndTheSwitch_KeepTheSimpleModel()
    {
        foreach (var b in Shop.Bases)
        {
            var s = Spec(b.Id);
            bool kart = b.Id is "sr5" or "dmax";
            Assert.Equal(!kart, Car(s).WheelsHaveMass);
            var v = new Vehicle(s, On with { WheelMassModel = false });
            Assert.False(v.WheelsHaveMass);
            v.Reset(0, 0, 0, 20, 2);
            for (int k = 0; k < 240; k++) v.Tick(new DriverInputs { SteerCmd = 0.1, Throttle = 0.5 });
            Assert.All(v.State.WheelTravel, z => Assert.Equal(0, z));
        }
    }

    /// <summary>A kerb across the left wheels' way: up a ramp, level, and down again. Short enough for the tyre to read it over its length.</summary>
    internal sealed class Kerb(double at, double height, double ramp, double top, bool detail = true) : IGround
    {
        public double Height(double x)
        {
            double d = x - at;
            return d <= 0 || d >= 2 * ramp + top ? 0 : d < ramp ? height * d / ramp : d < ramp + top ? height : height * (2 * ramp + top - d) / ramp;
        }
        public GroundSample Sample(double x, double y, ref int hint)
        {
            double d = x - at, slope = y <= 0 || d <= 0 || d >= 2 * ramp + top ? 0 : d < ramp ? height / ramp : d < ramp + top ? 0 : -height / ramp;
            return new GroundSample(y > 0 ? Height(x) : 0, new Vec3(-slope, 0, 1).Normalized(), SurfaceId.Road, double.NaN, double.NaN);
        }
        public bool HasDetail(double x, double y, double reachM, int hint) => detail && y > 0 && x > at - reachM && x < at + 2 * ramp + top + reachM;
    }
}
