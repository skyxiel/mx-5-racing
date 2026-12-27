using System;
using System.Linq;
using System.Threading;
using Mx5.Sim.Garage;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Backend of the Mods screen: part states, readable reasons, calculated figures, test drives, ready-made builds.</summary>
public class ModsScreenTests(ITestOutputHelper output)
{
    private static readonly GarageService G = GarageService.LoadDefault();
    private static GarageSelection Road => G.DefaultSelection("road_nd2_club", GarageMode.Open);

    [Theory]
    [InlineData("cup_2026", GarageMode.Cup)]
    [InlineData("cup_2026", GarageMode.Open)]
    [InlineData("road_nd2_club", GarageMode.Open)]
    public void Catalogue_StatesAgreeWithTheRules(string b, GarageMode mode)
    {
        var sel = G.DefaultSelection(b, mode);
        var t = System.Diagnostics.Stopwatch.StartNew();
        var items = G.CatalogueFor(sel);
        output.WriteLine($"{b}/{mode}: {items.Count} parts in {t.ElapsedMilliseconds} ms: {string.Join(", ", items.GroupBy(i => i.State).Select(x => $"{x.Count()} {x.Key}"))}");
        Assert.All(items, i =>
        {
            var errors = G.Check(G.Fit(sel, i.Slot.Id, i.Option.Id));
            Assert.Equal(i.State is "fitted" or "available", errors.Count == 0);
            Assert.Equal(i.State is "blocked" or "locked", i.Reasons.Count > 0);
            Assert.All(i.Reasons, r => Assert.DoesNotContain("'", r)); // no raw ids for the player
        });
        Assert.Empty(ModificationTests.BitDiff(G.Apply(sel).Spec, G.Apply(G.DefaultSelection(b, mode)).Spec));
    }

    [Fact]
    public void FitThenRefitTheStandardPart_IsStockAgain()
    {
        var fitted = G.Fit(Road, "springs", "suspension.koni_gts");
        Assert.NotEqual(G.SetupId(Road), G.SetupId(fitted));
        var standard = G.Categories.Single(c => c.Id == "springs").DefaultFor("road_nd2_club")!;
        Assert.Equal(G.SetupId(Road), G.SetupId(G.Fit(fitted, "springs", standard.Id)));
    }

    [Fact]
    public void QuickFigures_MatchKnownValues_AndMoveTheRightWay()
    {
        var a = BuildAnalyzer.Quick(G.Apply(Road).Spec).ToDictionary(f => f.Id, f => f.Value);
        Assert.All(a, kv => Assert.True(double.IsFinite(kv.Value), kv.Key));
        Assert.InRange(a["power"], 178, 184);   // 181 hp published (RR-005)
        Assert.InRange(a["torque"], 204, 205.5); // 151 lb-ft
        Assert.Equal(7500, a["rev_limit"], 0);
        var turbo = BuildAnalyzer.Quick(G.Apply(G.Fit(G.Fit(Road, "engine", "engine.bbr_turbo_stage1_class"), "ecu", "stock")).Spec).ToDictionary(f => f.Id, f => f.Value);
        Assert.Equal(254, turbo["power"], 0); Assert.Equal(301, turbo["torque"], 0); Assert.Equal(7000, turbo["rev_limit"], 0);
        var stiff = BuildAnalyzer.Quick(G.Apply(G.Fit(Road, "springs", "suspension.koni_gts")).Spec).ToDictionary(f => f.Id, f => f.Value);
        Assert.True(stiff["freq_front"] > a["freq_front"] && stiff["roll_total"] > a["roll_total"] && stiff["power"] == a["power"]);
    }

    [Fact]
    public void ReadyMadeBuilds_AreLegal_AndTestDrivesAreSensible()
    {
        var settings = SimSettings.LoadDefault();
        foreach (var id in new[] { "road_stock", "road_fast", "cup_spec", "race_open", "drift_starter" })
        {
            var sel = G.Preset(id).Selection;
            Assert.Empty(G.Check(sel));
            var t = System.Diagnostics.Stopwatch.StartNew();
            var d = BuildAnalyzer.TestDrive(G.Apply(sel).Spec, settings).ToDictionary(f => f.Id, f => f.Value);
            output.WriteLine($"{id}: {string.Join(", ", d.Select(kv => $"{kv.Key} {kv.Value:F2}"))} ({t.Elapsed.TotalSeconds:F1} s)");
            Assert.InRange(d["t_100"], 4, 9); Assert.InRange(d["d_100"], 30, 50); Assert.InRange(d["lateral_g"], 0.8, 1.3);
        }
    }

    [Fact]
    public void TestDrive_CanBeCancelled()
    {
        using var c = new CancellationTokenSource(); c.Cancel();
        Assert.Throws<OperationCanceledException>(() => BuildAnalyzer.TestDrive(G.Apply(Road).Spec, SimSettings.LoadDefault(), null, c.Token));
    }
}
