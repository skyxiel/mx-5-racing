using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Mx5.Sim.Garage;
using Mx5.Sim.Headless;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Surface;
using Mx5.Sim.Tyres;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Tyre compounds as a trade-off: grip on asphalt, grip on loose ground, and how gently each lets go.</summary>
public class TyreCompoundTests(ITestOutputHelper output)
{
    private const string Road = "road_nd2_club";
    private static readonly string[] New = ["touring_all_season", "drift_street", "autocross_soft", "gravel_rally"];
    private static readonly string[] Old = ["oe_road_summer", "tw200", "r_compound", "winter_dry"];
    private static readonly GarageService G = GarageService.LoadDefault();
    private static readonly SurfaceTable Table = SurfaceTable.LoadDefault();
    private const double Fn = TyreReference.ProjectReferenceLoadN;

    private static CarSpec Car(string tyre) => G.Apply(G.DefaultSelection(Road, GarageMode.Open).With("tyre", tyre)).Spec;
    private static Mx5T1 Tyre(string tyre) => new(Car(tyre).Tyre);
    private static TyreSurface On(string surface) => Table[Table.IndexOf(surface)].Tyre;
    private static double Deg(double d) => Math.Tan(d * Math.PI / 180);

    /// <summary>Share of the peak side force left at twice the peak slip angle: 1 = lets go gently.</summary>
    private static double Kept(Mx5T1 t, double slip) => t.PureForce(Fn, slip, true) / (t.PeakMuAt(Fn).MuY * Fn);

    [Fact]
    public void AsphaltGrip_Order()
    {
        double Y(string t) => Tyre(t).PeakMuAt(Fn).MuY;
        string[] order = ["autocross_soft", "r_compound", "tw200", "oe_road_summer", "touring_all_season", "drift_street", "gravel_rally"];
        foreach (var t in order) output.WriteLine($"{t}: mu_y {Y(t):F3}");
        for (int i = 1; i < order.Length; i++) Assert.True(Y(order[i - 1]) > Y(order[i]), $"{order[i - 1]} > {order[i]}");
    }

    [Theory]
    [InlineData("gravel")] [InlineData("dirt")] [InlineData("mud")] [InlineData("grass")]
    public void LooseGrip_Order_AtEverySlip(string surface)
    {
        var sf = On(surface);
        foreach (bool lat in new[] { true, false })
            foreach (double s in new[] { 0.02, 0.1, 0.3, 0.6, 1.0 })
            {
                double F(string t) => Tyre(t).PureForce(Fn, s, lat, sf);
                double road = F("oe_road_summer");
                output.WriteLine($"{surface} {(lat ? "lateral" : "longitudinal")} slip {s}: road {road:F0} N; " + string.Join(", ", New.Select(t => $"{t} x{F(t) / road:F3}")));
                Assert.InRange(F("gravel_rally") / road, 1.10, 1.20);
                Assert.True(F("autocross_soft") / road < 0.95);
            }
        // No difference is claimed for these two, at the peak. Past it, on grass only, the tyre's own asphalt fall-off still
        // applies (surfaces.json gives grass none), so there they keep up to 12 % more force than the road tyre.
        foreach (string t in new[] { "drift_street", "touring_all_season" })
        {
            Assert.InRange(Tyre(t).PeakMuAt(Fn, sf).MuY / Tyre("oe_road_summer").PeakMuAt(Fn, sf).MuY, 0.95, 1.05);
            Assert.InRange(Tyre(t).PeakMuAt(Fn, sf).MuX / Tyre("oe_road_summer").PeakMuAt(Fn, sf).MuX, 0.95, 1.05);
        }
    }

    [Fact]
    public void Breakaway_Gentleness_Order()
    {
        double At20(string t) => Kept(Tyre(t), Deg(20));
        double PeakDeg(string t) => Car(t).Tyre.SlipAngleAtPeakRad * 180 / Math.PI;
        foreach (var t in Old.Concat(New)) output.WriteLine($"{t}: peak at {PeakDeg(t):F2} deg; side force kept at 20 deg {At20(t):P1}");
        Assert.True(At20("drift_street") > At20("touring_all_season"));
        Assert.True(At20("touring_all_season") > At20("oe_road_summer"));
        Assert.True(At20("oe_road_summer") > At20("autocross_soft"));
        Assert.True(PeakDeg("gravel_rally") > PeakDeg("touring_all_season") && PeakDeg("touring_all_season") > PeakDeg("oe_road_summer"));
        double K(string t) => Tyre(t).CorneringStiffness(Fn);
        Assert.True(K("autocross_soft") > K("oe_road_summer") && K("oe_road_summer") > K("touring_all_season") && K("touring_all_season") > K("gravel_rally"));
    }

    [Fact]
    public void EveryTyre_KeepsASinglePeak_OnEverySurfaceAndBlend()
    {
        foreach (var t in Old.Concat(New)) Table.ValidateAgainst(Tyre(t));
    }

    [Fact]
    public void LooseFactors_AreIdentity_ForExistingTyres_AndOnSealedGround()
    {
        foreach (string id in Old)
        {
            var s = Car(id).Tyre;
            Assert.Equal((1.0, 1.0), (s.LooseGripScale, s.LoosePeakSlipScale));
            for (int i = 0; i < Table.Count; i++) // bit-identical to a surface that knows nothing of looseness
                Assert.Equal(Tyre(id).Evaluate(Fn, 0.05, 0.07, 0, 20, -1.4, -1, 66, 280, Table[i].Tyre with { Looseness = 0 }),
                    Tyre(id).Evaluate(Fn, 0.05, 0.07, 0, 20, -1.4, -1, 66, 280, Table[i].Tyre));
        }
        foreach (string id in New)
        {
            var plain = new Mx5T1(Car(id).Tyre with { LooseGripScale = 1, LoosePeakSlipScale = 1 });
            foreach (string sealedGround in new[] { "asphalt", "concrete" })
                Assert.Equal(plain.Evaluate(Fn, 0.05, 0.07, 0, 20, -1.4, -1, 66, 280, On(sealedGround)),
                    Tyre(id).Evaluate(Fn, 0.05, 0.07, 0, 20, -1.4, -1, 66, 280, On(sealedGround)));
        }
    }

    [Fact]
    public void LooseFactors_BlendSmoothly_AcrossAnAsphaltGravelEdge()
    {
        var t = Tyre("gravel_rally"); var s = t.Spec; double prev = double.NaN;
        for (int k = 0; k <= 1000; k++)
        {
            var sf = Table.BlendTyre(SurfaceMix.Pair(0, Table.IndexOf("gravel"), k / 1000.0), s.SlidingRatioX, s.SlidingRatioY);
            double f = t.Evaluate(Fn, 0, 0.1, 0, 20, -2, 0, 66, 280, sf).Fy;
            if (k > 0) Assert.True(Math.Abs(f - prev) < 0.01 * Fn, $"jump at {k}: {prev} -> {f}");
            prev = f;
        }
    }

    [Fact]
    public void GravelTyre_OnTheRearOnly_LeavesTheFrontAlone()
    {
        var b = Car("oe_road_summer");
        var r = G.Apply(G.DefaultSelection(Road, GarageMode.Open).With("tyre_rear", "gravel_rally")).Spec;
        Assert.Equal(b.Tyre, r.Tyre);
        Assert.Equal(Car("gravel_rally").Tyre, r.TyreRear);
    }

    // ------------------------------------------------------------------ whole car

    /// <summary>Straight stop from <paramref name="v0"/> on one surface without roughness; ABS as in the car, or off (locks). [m]</summary>
    private static double StopM(CarSpec spec, string surface, double v0, bool abs)
    {
        var v = new Vehicle(spec with { AbsEnabled = abs }, TestCar.Settings) { AutoClutch = false };
        v.Surfaces = SurfaceLayer.Uniform(Smooth, surface);
        v.Reset(0, 0, 0, v0, TyreManoeuvres.GearFor(spec, v0));
        for (int k = 0; k < 30 * SimInfo.TickRateHz && v.State.VelocityE.X >= 0.1; k++)
            v.Tick(new DriverInputs { Brake = Math.Clamp((k + 1) * v.TickDtS / 0.05, 0, 1), Clutch = 1 });
        return v.State.PositionE.X;
    }

    /// <summary>Highest one-second mean path acceleration across the direction of travel [g] in a slow steering ramp on one surface
    /// without roughness. Taken from the turning of the velocity vector, not the yaw rate, so a spin does not count as cornering.</summary>
    private static double RampSteerG(CarSpec spec, string surface, double speed)
    {
        var v = new Vehicle(spec, TestCar.Settings) { AutoClutch = false };
        v.Surfaces = SurfaceLayer.Uniform(Smooth, surface);
        v.Reset(0, 0, 0, speed, TyreManoeuvres.GearFor(spec, speed));
        var ay = new List<double>(); double course = 0;
        for (int k = 0; k < 15 * SimInfo.TickRateHz; k++)
        {
            var s = v.State; double sp = Math.Sqrt(s.VelocityE.X * s.VelocityE.X + s.VelocityE.Y * s.VelocityE.Y);
            v.Tick(new DriverInputs { SteerCmd = Math.Min(1, k * v.TickDtS / 12), Throttle = Math.Clamp(0.1 + 0.5 * (speed - sp), 0, 0.5) });
            double c = Math.Atan2(v.State.VelocityE.Y, v.State.VelocityE.X);
            ay.Add(sp * Math.IEEERemainder(c - course, 2 * Math.PI) / v.TickDtS / Units.StandardGravity);
            course = c;
        }
        int n = SimInfo.TickRateHz; double sum = ay.Take(n).Sum(), best = sum;
        for (int i = n; i < ay.Count; i++) { sum += ay[i] - ay[i - n]; best = Math.Max(best, sum); }
        return best / n;
    }

    private static readonly SurfaceTable Smooth =
        new(Enumerable.Range(0, Table.Count).Select(i => Table[i] with { RoughnessRmsM = 0 }).ToList(), Table.TransitionWidthM);

    [Fact]
    public void WholeCar_StoppingOrder_SwapsBetweenAsphaltAndGravel()
    {
        double A(string t) => StopM(Car(t), "asphalt", 26.8224, true);
        // Wheels locked on gravel: the ABS holds a slip chosen for asphalt, far below the gravel peak, so an ABS stop there
        // measures the ABS target (about four times the locked distance), not the tyre.
        double L(string t) => StopM(Car(t), "gravel", 16.6667, false);
        var a = new[] { "autocross_soft", "oe_road_summer", "gravel_rally" }.ToDictionary(t => t, A);
        var l = a.Keys.ToDictionary(t => t, L);
        foreach (string t in a.Keys) output.WriteLine($"{t}: asphalt 60-0 mph {a[t]:F1} m; gravel 60-0 km/h, locked {l[t]:F1} m");
        Assert.True(a["autocross_soft"] < a["oe_road_summer"] && a["oe_road_summer"] < a["gravel_rally"]);
        Assert.True(l["gravel_rally"] < l["oe_road_summer"] && l["oe_road_summer"] < l["autocross_soft"]);
    }

    /// <summary>The comparison table (skidpad, 60-0 mph, gravel). About 2 minutes, so it runs only with MX5_TYRE_TABLE=1.</summary>
    [Fact]
    public void ComparisonTable()
    {
        if (Environment.GetEnvironmentVariable("MX5_TYRE_TABLE") != "1") { output.WriteLine("skipped: set MX5_TYRE_TABLE=1"); return; }
        output.WriteLine("tyre | skidpad g | 60-0 mph m | peak slip deg | force kept at 20 deg | gravel ramp-steer g | gravel 60-0 km/h m (ABS) | (locked)");
        foreach (string id in Old.Concat(New))
        {
            var c = Car(id); var t = new Mx5T1(c.Tyre);
            output.WriteLine($"{id} | {TyreManoeuvres.Skidpad(c, TestCar.Settings, startMs: 13, rampMs2: 0.025, maxS: 400).MaxSteadyLatAccelG:F3} | {TyreManoeuvres.Stop(c, TestCar.Settings).DistanceM:F1} | "
                + $"{c.Tyre.SlipAngleAtPeakRad * 180 / Math.PI:F1} | {Kept(t, Deg(20)):P0} | {RampSteerG(c, "gravel", 13):F3} | {StopM(c, "gravel", 16.6667, true):F1} | {StopM(c, "gravel", 16.6667, false):F1}");
        }
    }
}
