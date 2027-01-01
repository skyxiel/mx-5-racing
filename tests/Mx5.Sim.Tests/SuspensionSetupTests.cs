using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Road;
using Mx5.Sim.Surface;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Ride height (PHYSICS_MODEL §7.6) and bilinear dampers with click maps (§7.8). Every test prints what it measures.</summary>
public class SuspensionSetupTests(ITestOutputHelper output)
{
    private const string Cup = "cup_2026";
    private static readonly HashSet<string> Caps = new(SimCapabilities.Implemented) { "ride_height_v1", "damper_bilinear_v1" };
    private static readonly Lazy<GarageService> Service = new(() => GarageService.Load(GarageService.LoadDefault().GarageDirectory, SimSettings.LoadDefault(), Caps));
    private static GarageService G => Service.Value;
    private static CarSpec Stock => TestCar.Spec;
    private static ParameterDatabase Db => ParameterDatabase.Load(ParameterDatabase.FindRepoFile(System.IO.Path.Combine("config", "vehicle", "mx5_cup_2026.json")));
    private static GarageResult Fit(params (string Param, string Option)[] options) =>
        G.Apply(options.Aggregate(G.DefaultSelection(Cup, GarageMode.Open), (s, o) => s.With(o.Param, o.Option)));

    // ================================================================ 7.6 ride height

    [Fact]
    public void TModSusp2_RideHeight_MovesCgBySprungShare_AndBumpStopWithTheGap()
    {
        double unsprung = Stock.UnsprungMassKg.Sum(), share = (Stock.MassKg - unsprung) / Stock.MassKg;
        foreach (var (f, r) in new[] { ("-0.375", "-0.375"), ("+0.250", "+0.250"), ("-0.375", "baseline"), ("baseline", "+0.125") })
        {
            var s = Fit(("ride_height_front", f), ("ride_height_rear", r)).Spec;
            double df = (f == "baseline" ? 0 : double.Parse(f, CultureInfo.InvariantCulture)) * Units.InToM;
            double dr = (r == "baseline" ? 0 : double.Parse(r, CultureInfo.InvariantCulture)) * Units.InToM;
            double expected = share * (df + (dr - df) * Stock.CgToFrontAxleM / Stock.WheelbaseM);
            output.WriteLine($"front {f} rear {r} in: CG height {Stock.CgHeightM:F5} -> {s.CgHeightM:F5} m ({1000 * (s.CgHeightM - Stock.CgHeightM):F2} mm, theory {1000 * expected:F2}); bump-stop start {1000 * (s.Corners[0].BumpStopStartM - Stock.Corners[0].BumpStopStartM):F2}/{1000 * (s.Corners[2].BumpStopStartM - Stock.Corners[2].BumpStopStartM):F2} mm");
            Assert.Equal(expected, s.CgHeightM - Stock.CgHeightM, 12);
            for (int i = 0; i < 4; i++)
            {
                Assert.Equal(i < 2 ? df : dr, s.Corners[i].BumpStopStartM - Stock.Corners[i].BumpStopStartM, 12);
                Assert.Equal(Stock.Corners[i].StaticLoadN, s.Corners[i].StaticLoadN, 9);
                Assert.Equal(Stock.Corners[i].DesignCompressionM, s.Corners[i].DesignCompressionM, 12);
                Assert.Equal(-s.CgHeightM, s.Corners[i].PositionB.Z);
                Assert.Equal(Stock.Corners[i].DampingBumpNsPerM, s.Corners[i].DampingBumpNsPerM);
            }
        }
    }

    [Fact]
    public void RideHeight_BumpStopContact_StartsLaterByTheRaise()
    {
        var up = Fit(("ride_height_front", "+0.250"), ("ride_height_rear", "+0.250")).Spec;
        double dz = 0.25 * Units.InToM;
        for (int i = 0; i < 4; i += 2)
        {
            var (a, b) = (Stock.Corners[i], up.Corners[i]);
            double at = a.BumpStopStartM + 0.5 * dz; // stock is on the stop, the raised car is not yet
            double after = 0.004;
            double fa = a.SpringForce(a.BumpStopStartM + after) - a.WheelRateNPerM * (a.BumpStopStartM + after);
            double fb = b.SpringForce(b.BumpStopStartM + after) - b.WheelRateNPerM * (b.BumpStopStartM + after);
            output.WriteLine($"corner {i}: at {1000 * at:F1} mm stock {a.SpringForce(at):F0} N, raised {b.SpringForce(at):F0} N; stop force 4 mm in: {fa:F1} / {fb:F1} N");
            Assert.True(a.SpringForce(at) > b.SpringForce(at));
            Assert.Equal(b.WheelRateNPerM * at, b.SpringForce(at), 9);
            Assert.Equal(fa, fb, 6);
        }
    }

    [Fact]
    public void RideHeight_CupMinimum_IsEnforced()
    {
        var cup = G.DefaultSelection(Cup, GarageMode.Cup);
        var ok = G.Apply(cup.With("ride_height_front", "-0.375").With("ride_height_rear", "-0.375"));
        output.WriteLine($"4 in in Cup mode: accepted, {ok.SetupId}");
        Assert.Throws<GarageRuleException>(() => G.Apply(cup.With("ride_height_front", "-0.625")));
        var db = Db;
        var ex = Assert.Throws<FormatException>((Action)(() => SuspensionSetup.CheckRideHeight(db, (-0.376 * Units.InToM, 0), GarageMode.Cup)));
        output.WriteLine(ex.Message);
        SuspensionSetup.CheckRideHeight(db, (-0.376 * Units.InToM, 0), GarageMode.Open);
    }

    [Fact]
    public void RideHeight_Settles_AtTheDesignPose()
    {
        var s = Fit(("ride_height_front", "-0.375"), ("ride_height_rear", "+0.125")).Spec;
        var v = TestCar.Make(s); v.Reset(0, 0, 0, 0, 0);
        for (int k = 0; k < 480; k++) v.Tick(new DriverInputs { Brake = 0.3 });
        output.WriteLine($"after 2 s: z {v.State.PositionE.Z:F6} m (CG {s.CgHeightM:F6}), loads {string.Join("/", v.Diag.NormalLoad.Select(x => x.ToString("F1", CultureInfo.InvariantCulture)))} N");
        Assert.Equal(s.CgHeightM, v.State.PositionE.Z, 5);
        for (int i = 0; i < 4; i++) Assert.Equal(s.Corners[i].StaticLoadN, v.Diag.NormalLoad[i], 0);
    }

    // ================================================================ 7.8 bilinear damper

    [Fact]
    public void TDmp1_Curve_IsContinuousAtTheKnee_AndPassesTheDynoPoints()
    {
        var s = Fit(("damper_curve", "typical")).Spec;
        var db = Db;
        foreach (var (axle, i) in new[] { ("front", 0), ("rear", 2) })
        {
            var c = s.Corners[i];
            double mr = db.Scalar($"suspension.motion_ratio_{axle}");
            output.WriteLine($"{axle}: bump c1 {c.DampingBumpNsPerM:F0} c2 {c.DampingBumpHighNsPerM:F0} N s/m knee {1000 * c.DamperKneeBumpMs:F1} mm/s; rebound c1 {c.DampingReboundNsPerM:F0} c2 {c.DampingReboundHighNsPerM:F0} knee {1000 * c.DamperKneeReboundMs:F1} (stock linear {Stock.Corners[i].DampingBumpNsPerM:F0}/{Stock.Corners[i].DampingReboundNsPerM:F0})");
            foreach (double knee in new[] { c.DamperKneeBumpMs, -c.DamperKneeReboundMs })
                Assert.Equal(c.DamperForce(knee * (1 - 1e-9)), c.DamperForce(knee * (1 + 1e-9)), 3);
            foreach (var row in db.Rows($"suspension.damper_fv_{axle}_typical"))
            {
                double f = c.DamperForce(row[0] / mr) / mr;
                output.WriteLine($"  shaft {row[0]:F4} m/s: dyno {row[1]:F1} N, model {f:F1} N");
                Assert.InRange(Math.Abs(f - row[1]), 0, 0.02 * Math.Abs(row[1]) + 1e-9); // the plot was read to about 10 lbf (44 N)
            }
        }
    }

    [Fact]
    public void Damper_InfiniteKnee_IsTheLinearDamper_Bitwise()
    {
        foreach (var c in TestCar.Plain.Corners)
            foreach (double v in new[] { -2.0, -0.3, -1e-9, 0, 1e-9, 0.07, 1.9 })
                Assert.Equal(BitConverter.DoubleToInt64Bits((v > 0 ? c.DampingBumpNsPerM : c.DampingReboundNsPerM) * v), BitConverter.DoubleToInt64Bits(c.DamperForce(v)));
    }

    [Fact]
    public void TDmp2_KerbStrike_PeakLoad_IsLowerThanWithTheLinearDamper()
    {
        double Peak(CarSpec s, string name)
        {
            var v = TestCar.Make(s); v.AutoClutch = true; v.Ground = new BumpGround(20, 0.6, 0.03); v.Reset(0, 0, 0, 20, 4);
            double f = 0, r = 0;
            for (int k = 0; k < 2 * 240; k++)
            {
                v.Tick(new DriverInputs { Throttle = 0.1 });
                f = Math.Max(f, v.Diag.NormalLoad[0]); r = Math.Max(r, v.Diag.NormalLoad[2]);
            }
            output.WriteLine($"{name}: 30 mm x 0.6 m bump at 20 m/s, peak load front {f:F0} N, rear {r:F0} N");
            return Math.Max(f, r);
        }
        double linear = Peak(Fit(("damper_curve", "linear")).Spec, "linear"), curve = Peak(Stock, "Penske curve");
        Assert.True(curve < linear);
    }

    [Fact]
    public void TDmp3_Clicks_AreMonotonic_AndTouchOneAdjusterOnly()
    {
        var mid = Fit(("damper_curve", "typical")).Spec;
        foreach (var (param, corner, sign) in new[] { ("damper_compression_front", 0, 1), ("damper_rebound_front", 0, -1), ("damper_compression_rear", 2, 1), ("damper_rebound_rear", 2, -1) })
        {
            double[] speeds = [0.02, 0.05, 0.1, 0.3];
            var last = new double[speeds.Length];
            for (int n = -12; n <= 0; n++)
            {
                var c = (n == -6 ? mid : Fit((param, n.ToString(CultureInfo.InvariantCulture))).Spec).Corners;
                var f = speeds.Select(v => Math.Abs(c[corner].DamperForce(sign * v))).ToArray();
                if (n is -12 or -6 or 0) output.WriteLine($"{param} {n}: |F| at 20/50/100/300 mm/s wheel {string.Join(" / ", f.Select(x => x.ToString("F0", CultureInfo.InvariantCulture)))} N");
                for (int j = 0; j < f.Length; j++) Assert.True(f[j] > last[j], $"{param} {n}: not harder at {speeds[j]}");
                last = f;
                foreach (double v in speeds)
                {
                    Assert.Equal(mid.Corners[corner].DamperForce(-sign * v), c[corner].DamperForce(-sign * v));
                    Assert.Equal(mid.Corners[2 - corner].DamperForce(v), c[2 - corner].DamperForce(v));
                }
            }
        }
    }

    private sealed class BumpGround(double at, double length, double height) : IGround
    {
        public GroundSample Sample(double x, double y, ref int hint)
        {
            double u = (x - at) / length;
            if (u <= 0 || u >= 1) return new(0, Vec3.UnitZ, SurfaceId.Road, double.NaN, double.NaN);
            double slope = height * Math.PI / length * Math.Sin(2 * Math.PI * u);
            double n = Math.Sqrt(1 + slope * slope);
            return new(height * Math.Pow(Math.Sin(Math.PI * u), 2), new Vec3(-slope / n, 0, 1 / n), SurfaceId.Road, double.NaN, double.NaN);
        }
    }
}
