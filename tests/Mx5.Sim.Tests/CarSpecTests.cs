using System;
using System.IO;
using System.Linq;
using Mx5.Sim;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>T-UNIT-1 and the CarSpec loader (PHYSICS_MODEL §1.2, §4.3 "Checks").</summary>
public class CarSpecTests(ITestOutputHelper output)
{
    /// <summary>The only stage-1 test value since ADR-032: the reverse ratio (SADEV value UNKNOWN).</summary>
    private static readonly string[] ReverseOnly = ["transmission.reverse_gear_ratio"];
    private static string DbPath => ParameterDatabase.FindRepoFile(Path.Combine("config", "vehicle", "mx5_cup_2026.json"));
    private static string TvPath => ParameterDatabase.FindRepoFile(Path.Combine("config", "vehicle", "stage1_test_values.json"));

    [Theory]
    [InlineData(100.0, "km/h", 27.7777777777778)]
    [InlineData(6000.0, "rpm", 628.318530717959)]
    [InlineData(1.0, "in", 0.0254)]
    [InlineData(1.0, "lbf*ft", 1.3558179483314004)]
    [InlineData(1.0, "lbf/in", 175.126835246)]
    [InlineData(1.0, "psi", 6894.75729317)]
    [InlineData(1.0, "mph", 0.44704)]
    [InlineData(1.0, "lb", 0.45359237)]
    [InlineData(1.0, "hp", 745.69987158227)]
    [InlineData(1.0, "PS", 735.49875)]
    [InlineData(1.0, "bar", 1e5)]
    [InlineData(1.0, "kPa", 1e3)]
    [InlineData(1.0, "kW", 1e3)]
    [InlineData(180.0, "deg", Math.PI)]
    [InlineData(25.0, "degC", 298.15)]
    [InlineData(1.0, "mm", 1e-3)]
    public void SpotValues(double value, string unit, double expectedSi)
    {
        double si = Units.ToSi(value, unit, "test");
        output.WriteLine($"{value} {unit} = {si:R} SI (expected {expectedSi:R})");
        Assert.True(Math.Abs(si - expectedSi) <= 1e-9 * Math.Abs(expectedSi), $"{si} vs {expectedSi}");
    }

    [Fact]
    public void EveryUnitRoundTrips()
    {
        double worst = 0;
        foreach (var u in Units.AllUnits.Where(u => u != "text"))
        {
            double v = u == "teeth" ? 17 : 123.456;
            double back = Units.FromSi(Units.ToSi(v, u, "t"), u);
            worst = Math.Max(worst, Math.Abs(back - v) / v);
        }
        output.WriteLine($"worst relative round-trip error over {Units.AllUnits.Count() - 1} units: {worst:E2}");
        Assert.True(worst < 1e-12);
    }

    [Theory]
    [InlineData("lbf-ft")]
    [InlineData("Nm")]
    [InlineData("RPM")]
    public void MisspeltUnitRejected(string unit)
    {
        var ex = Assert.Throws<FormatException>(() => Units.ToSi(1, unit, "engine.some_torque"));
        output.WriteLine(ex.Message);
        Assert.Contains("engine.some_torque", ex.Message);
    }

    [Fact]
    public void LoadsDatabaseWithTestValues()
    {
        var spec = CarSpec.LoadDefault();
        output.WriteLine($"source: {spec.Source}");
        output.WriteLine($"mass {spec.MassKg:F2} kg (2475 lb), a {spec.CgToFrontAxleM:F4} m, b {spec.CgToRearAxleM:F4} m, h {spec.CgHeightM} m");
        output.WriteLine($"wheel rate F {spec.Corners[0].WheelRateNPerM:F0} N/m, R {spec.Corners[2].WheelRateNPerM:F0} N/m; delta0 F {spec.Corners[0].DesignCompressionM * 1000:F1} mm, R {spec.Corners[2].DesignCompressionM * 1000:F1} mm");
        output.WriteLine($"damping F bump/reb {spec.Corners[0].DampingBumpNsPerM:F0}/{spec.Corners[0].DampingReboundNsPerM:F0} N s/m");
        output.WriteLine($"overall ratios {string.Join(", ", Enumerable.Range(1, 6).Select(g => spec.Drivetrain.OverallRatio(g).ToString("F4")))}; eta {spec.Drivetrain.Efficiency:F4}");
        output.WriteLine($"lock {spec.RoadWheelLockRad * Units.RadToDeg:F1} deg; test values used: {string.Join(", ", spec.TestValuesUsed)}");
        Assert.Equal(2475 * Units.LbToKg, spec.MassKg, 9);
        Assert.Equal(500 * Units.LbfPerInToNPerM * 0.67 * 0.67, spec.Corners[0].WheelRateNPerM, 6); // MR_f = 0.67 (ESTIMATED, ADR-032)
        Assert.Equal(300 * Units.LbfPerInToNPerM * 0.81, spec.Corners[2].WheelRateNPerM, 6); // MR_r = 0.9
        Assert.Equal(8.2868, spec.Drivetrain.OverallRatio(1), 3);
        Assert.Equal(0.98 * 0.98 * 0.96, spec.Drivetrain.Efficiency, 12);
        Assert.Equal(ReverseOnly, spec.TestValuesUsed); // the rest were replaced (ADR-032)
        // Per-axle damping (ADR-032): rebound/bump ratio differs front and rear.
        spec = TestCar.Plain;
        Assert.Equal(0.85 / 0.80, spec.Corners[0].DampingReboundNsPerM / spec.Corners[0].DampingBumpNsPerM, 9);
        Assert.Equal(1.00 / 1.10, spec.Corners[2].DampingReboundNsPerM / spec.Corners[2].DampingBumpNsPerM, 9);
        Assert.Equal(100.0, spec.Engine.IdleControllerBandRadS, 12); // from sim_settings.json
        // Static loads sum to m g.
        double sum = spec.Corners.Sum(c => c.StaticLoadN);
        Assert.Equal(spec.MassKg * Units.StandardGravity, sum, 6);
    }

    [Fact]
    public void RefusesUnknownValuesAndNamesThem()
    {
        // Since ADR-032 the database holds every value the stage-1 model reads, so set two back to UNKNOWN in a copy.
        var json = System.Text.Json.Nodes.JsonNode.Parse(File.ReadAllText(DbPath))!;
        foreach (var (g, k) in new[] { ("suspension", "motion_ratio_front"), ("brakes", "brake_torque_max_front_per_wheel") })
        {
            json["parameters"]![g]![k]!["value"] = null;
            json["parameters"]![g]![k]!["status"] = "UNKNOWN";
        }
        string tmpDb = Path.Combine(Path.GetTempPath(), $"mx5_db_{Guid.NewGuid():N}.json");
        string tmpTv = Path.Combine(Path.GetTempPath(), $"mx5_tv_{Guid.NewGuid():N}.json");
        File.WriteAllText(tmpDb, json.ToJsonString());
        File.WriteAllText(tmpTv, """{"values": {"suspension.motion_ratio_front": {"value": 0.7, "unit": "none", "status": "TEST-VALUE", "basis": "unit test"}}}""");
        try
        {
            var ex = Assert.Throws<MissingParametersException>(() => CarSpec.FromDatabase(ParameterDatabase.Load(tmpDb), TestCar.Settings));
            output.WriteLine(ex.Message);
            Assert.Contains("suspension.motion_ratio_front", ex.Names);
            Assert.Contains("brakes.brake_torque_max_front_per_wheel", ex.Names);
            Assert.Equal(2, ex.Names.Count);
            // A marked test value fills an UNKNOWN entry and is reported as used.
            var ex2 = Assert.Throws<MissingParametersException>(() => CarSpec.FromDatabase(ParameterDatabase.Load(tmpDb, tmpTv), TestCar.Settings));
            Assert.Equal(["brakes.brake_torque_max_front_per_wheel"], ex2.Names);
        }
        finally { File.Delete(tmpDb); File.Delete(tmpTv); }
    }

    [Fact]
    public void RepositoryDatabaseNeedsNoTestValues()
    {
        var spec = CarSpec.FromDatabase(ParameterDatabase.Load(DbPath), TestCar.Settings); // no test-value overlay
        Assert.Empty(spec.TestValuesUsed);
        Assert.Equal(ReverseOnly, CarSpec.LoadDefault().TestValuesUsed);
    }

    [Fact]
    public void TestValueMayNotOverrideKnownValue()
    {
        string tmp = Path.Combine(Path.GetTempPath(), $"mx5_tv_{Guid.NewGuid():N}.json");
        File.WriteAllText(tmp, """{"values": {"engine.rev_limit": {"value": 9000, "unit": "rpm", "status": "TEST-VALUE", "basis": "x"}}}""");
        try
        {
            var ex = Assert.Throws<FormatException>(() => ParameterDatabase.Load(DbPath, tmp));
            output.WriteLine(ex.Message);
        }
        finally { File.Delete(tmp); }
    }

    [Fact]
    public void TestValueMustBeMarked()
    {
        string tmp = Path.Combine(Path.GetTempPath(), $"mx5_tv_{Guid.NewGuid():N}.json");
        File.WriteAllText(tmp, """{"values": {"tyre.wheel_mass": {"value": 1.0, "unit": "kg", "status": "ASSUMED", "basis": "x"}}}""");
        try
        {
            var ex = Assert.Throws<FormatException>(() => ParameterDatabase.Load(DbPath, tmp));
            output.WriteLine(ex.Message);
        }
        finally { File.Delete(tmp); }
        Assert.True(File.Exists(TvPath));
    }

    [Fact]
    public void WrongDimensionTestValueRejected()
    {
        string tmp = Path.Combine(Path.GetTempPath(), $"mx5_tv_{Guid.NewGuid():N}.json");
        File.WriteAllText(tmp, """{"values": {"tyre.wheel_mass": {"value": 1.0, "unit": "lbf/in", "status": "TEST-VALUE", "basis": "x"}}}""");
        try
        {
            var ex = Assert.Throws<FormatException>(() => ParameterDatabase.Load(DbPath, tmp));
            output.WriteLine(ex.Message);
        }
        finally { File.Delete(tmp); }
    }
}
