using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Mx5.Sim;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// Modification architecture stage 1 (ADR-034; docs/MODIFICATION_ARCHITECTURE.md §10, §13; PHYSICS_MODEL §7.1):
/// T-MOD-MASS-1…4, T-MOD-STOCK-1…3, T-MIG-1/2, T-MOD-GATE-1.
/// </summary>
public class ModificationTests(ITestOutputHelper output)
{
    private const string Cup = "cup_2026", Road = "road_nd2_club";
    private static GarageService? _garage;
    private static GarageService G => _garage ??= GarageService.LoadDefault();
    private static ParameterDatabase CupDb() => ParameterDatabase.Load(
        ParameterDatabase.FindRepoFile(Path.Combine("config", "vehicle", "mx5_cup_2026.json")),
        ParameterDatabase.FindRepoFile(Path.Combine("config", "vehicle", "stage1_test_values.json")));

    // ---------------------------------------------------------------- helpers

    /// <summary>Every leaf of an object graph; doubles as their 64-bit pattern so the comparison is bitwise (−0 ≠ +0).</summary>
    internal static SortedDictionary<string, object?> Bits(object root)
    {
        var d = new SortedDictionary<string, object?>(StringComparer.Ordinal);
        void Walk(object? v, string path)
        {
            switch (v)
            {
                case double x: d[path] = BitConverter.DoubleToInt64Bits(x); return;
                case null or int or bool or string or Enum: d[path] = v; return;
                case IEnumerable list:
                    int i = 0;
                    foreach (var x in list) Walk(x, $"{path}[{i++}]");
                    d[path + ".Count"] = i;
                    return;
            }
            foreach (var p in v.GetType().GetProperties(BindingFlags.Public | BindingFlags.Instance))
            {
                if (p.GetIndexParameters().Length > 0 || p.Name == "EqualityContract") continue;
                Walk(p.GetValue(v), path.Length == 0 ? p.Name : $"{path}.{p.Name}");
            }
        }
        Walk(root, "");
        return d;
    }

    internal static List<string> BitDiff(object a, object b, params string[] ignore)
    {
        var la = Bits(a); var lb = Bits(b);
        return la.Keys.Union(lb.Keys).Where(k => !ignore.Contains(k))
            .Where(k => !la.TryGetValue(k, out var x) || !lb.TryGetValue(k, out var y) || !Equals(x, y)).ToList();
    }

    private static MassItem Item(string name, double kg, Vec3? pos, string cls = "sprung", string? corner = null) =>
        new(name, kg, kg, "kg", cls, corner, pos, "ASSUMED", "ASSUMED", "test", [kg, kg], null);

    private static Vec3 CgV(MassProperties p) => new(-p.CgToFrontAxleM, p.CgLateralOffsetM, p.CgHeightM);

    // ---------------------------------------------------------------- T-MOD-MASS

    [Fact]
    public void TModMass1_AddedItem_MassCgAndInertia()
    {
        var db = CupDb();
        var b = CarSpecAssembler.BaseMassProperties(db);
        double L = db.Scalar("dimensions_mass.wheelbase_max"), tf = db.Scalar("dimensions_mass.track_front_max"), tr = db.Scalar("dimensions_mass.track_rear_max");
        double dm = 20.0; var r = new Vec3(-1.9, 0.3, 0.6);
        var c = MassComposer.Compose(b, L, tf, tr, [Item("box", dm, r)]);
        var r0 = CgV(b);
        double M = b.MassKg + dm;
        var rcg = (r0 * b.MassKg + r * dm) / M;
        // Hand parallel-axis tensor, element by element.
        Mat3 Pa(double m, Vec3 d) => new(
            m * (d.Y * d.Y + d.Z * d.Z), -m * d.X * d.Y, -m * d.X * d.Z,
            -m * d.X * d.Y, m * (d.X * d.X + d.Z * d.Z), -m * d.Y * d.Z,
            -m * d.X * d.Z, -m * d.Y * d.Z, m * (d.X * d.X + d.Y * d.Y));
        var expect = b.InertiaCg + Pa(b.MassKg, r0 - rcg) + Pa(dm, r - rcg);
        output.WriteLine($"base m {b.MassKg:R} a {b.CgToFrontAxleM:R} y {b.CgLateralOffsetM:R} h {b.CgHeightM:R}");
        output.WriteLine($"+{dm} kg at {r}: M {c.MassKg:R} (expect {M:R}); r_cg {CgV(c)} (expect {rcg})");
        output.WriteLine($"I_cg {c.InertiaCg}\n  expect {expect}");
        Assert.Equal(M, c.MassKg); // exact
        Assert.True((CgV(c) - rcg).Length < 1e-12);
        double scale = Math.Abs(expect.M00) + Math.Abs(expect.M11) + Math.Abs(expect.M22);
        foreach (var (x, y) in Elems(c.InertiaCg).Zip(Elems(expect))) Assert.True(Math.Abs(x - y) <= 1e-9 * scale, $"{x} vs {y}");
        // Unknown position: mass only.
        var u = MassComposer.Compose(b, L, tf, tr, [Item("fuel", 10, null)]);
        output.WriteLine($"+10 kg, position UNKNOWN: M {u.MassKg:R}, CG and I unchanged: {CgV(u) == r0 && u.InertiaCg == b.InertiaCg}");
        Assert.Equal(b.MassKg + 10, u.MassKg);
        Assert.Equal(r0, CgV(u));
        Assert.Equal(b.InertiaCg, u.InertiaCg);
    }

    private static IEnumerable<double> Elems(Mat3 m) => [m.M00, m.M01, m.M02, m.M10, m.M11, m.M12, m.M20, m.M21, m.M22];

    [Fact]
    public void TModMass2_MovedItem_FrontFractionCornerLoadsAndIzz()
    {
        var db = CupDb();
        var settings = SimSettings.LoadDefault();
        var b = CarSpecAssembler.BaseMassProperties(db);
        double L = db.Scalar("dimensions_mass.wheelbase_max"), tf = db.Scalar("dimensions_mass.track_front_max"), tr = db.Scalar("dimensions_mass.track_rear_max");
        double dm = 25, dx = -0.8;
        var r1 = new Vec3(-0.5, 0, 0.4); var r2 = r1 + new Vec3(dx, 0, 0);
        var c1 = MassComposer.Compose(b, L, tf, tr, [Item("x", dm, r1)]);
        var c2 = MassComposer.Compose(b, L, tf, tr, [Item("x", dm, r2)]);
        double ff1 = 1 - c1.CgToFrontAxleM / L, ff2 = 1 - c2.CgToFrontAxleM / L;
        double dffExpect = dm * dx / (c1.MassKg * L);
        output.WriteLine($"item {dm} kg moved {dx} m: front fraction {ff1:R} -> {ff2:R}, change {ff2 - ff1:E6} (expect {dffExpect:E6})");
        Assert.Equal(dffExpect, ff2 - ff1, 12);
        // I_zz about the CG changes by dm (d2² − d1²) with d the item's planar distance from the composed CG, plus the base's own shift.
        double Izz(MassProperties c, Vec3 r) { var d0 = CgV(b) - CgV(c); var d = r - CgV(c); return b.InertiaCg.M22 + b.MassKg * (d0.X * d0.X + d0.Y * d0.Y) + dm * (d.X * d.X + d.Y * d.Y); }
        output.WriteLine($"Izz {c1.InertiaCg.M22:R} -> {c2.InertiaCg.M22:R}; hand {Izz(c1, r1):R} -> {Izz(c2, r2):R}");
        Assert.Equal(Izz(c1, r1), c1.InertiaCg.M22, 9);
        Assert.Equal(Izz(c2, r2), c2.InertiaCg.M22, 9);
        // Static corner loads against the oracle M g b / (2L) per front corner (y_cg = 0).
        var s = CarSpecAssembler.Assemble(db, settings, c2);
        double g = Units.StandardGravity;
        double fExpect = c2.MassKg * g * (L - c2.CgToFrontAxleM) / (2 * L), rExpect = c2.MassKg * g * c2.CgToFrontAxleM / (2 * L);
        output.WriteLine($"corner loads FL {s.Corners[0].StaticLoadN:F3} (oracle {fExpect:F3}) RL {s.Corners[2].StaticLoadN:F3} (oracle {rExpect:F3}) N");
        Assert.Equal(fExpect, s.Corners[0].StaticLoadN, 6);
        Assert.Equal(rExpect, s.Corners[2].StaticLoadN, 6);
        Assert.Equal(c2.MassKg * g, s.Corners.Sum(k => k.StaticLoadN), 6);
    }

    [Fact]
    public void TModMass3_LateralItem_CrossWeight_AndRemovalRoundTrip()
    {
        var db = CupDb();
        var settings = SimSettings.LoadDefault();
        var b = CarSpecAssembler.BaseMassProperties(db);
        double L = db.Scalar("dimensions_mass.wheelbase_max"), tf = db.Scalar("dimensions_mass.track_front_max"), tr = db.Scalar("dimensions_mass.track_rear_max");
        var c = MassComposer.Compose(b, L, tf, tr, [Item("driver-side box", 40, new Vec3(-1.2, 0.45, 0.35))]);
        var s = CarSpecAssembler.Assemble(db, settings, c);
        double W = c.MassKg * Units.StandardGravity, a = c.CgToFrontAxleM, y = c.CgLateralOffsetM;
        double front = W * (L - a) / L, rear = W * a / L;
        double rf = front * (0.5 - y / tf), lr = rear * (0.5 + y / tr);
        double cross = (s.Corners[1].StaticLoadN + s.Corners[2].StaticLoadN) / s.Corners.Sum(k => k.StaticLoadN);
        output.WriteLine($"y_cg {y:F5} m; cross weight (RF+LR)/total {cross:F6}; hand {(rf + lr) / W:F6}");
        Assert.Equal((rf + lr) / W, cross, 12);
        Assert.True(y > 0);
        // Round trip in the garage: a build with the RF roof, then roof removed = base bitwise.
        var stock = G.Apply(G.DefaultSelection(Road, GarageMode.Open)).Spec;
        var withRoof = G.ToBuild(G.DefaultSelection(Road, GarageMode.Open)).WithComponent("roof", "chassis.roof_rf");
        var back = G.Apply(withRoof.WithoutComponent("roof")).Spec;
        var diff = BitDiff(stock, back);
        output.WriteLine($"road + RF roof (M {G.Apply(withRoof).Spec.MassKg:F2} kg) then removed: {diff.Count} leaves differ from the base");
        Assert.Empty(diff);
    }

    [Fact]
    public void TModMass4_Refusals()
    {
        var db = CupDb();
        var b = CarSpecAssembler.BaseMassProperties(db);
        double L = db.Scalar("dimensions_mass.wheelbase_max"), tf = db.Scalar("dimensions_mass.track_front_max"), tr = db.Scalar("dimensions_mass.track_rear_max");
        var cases = new (string Label, MassItem[] Items)[]
        {
            ("M <= 0", [Item("anti-car", -b.MassKg - 1, new Vec3(-1, 0, 0.4))]),
            ("CG outside the wheelbase", [Item("tow bar", 3000, new Vec3(-6, 0, 0.4))]),
            ("CG outside the track", [Item("outrigger", 1500, new Vec3(-1.1, 3, 0.4))]),
            ("inertia not PD", [Item("negative far mass", -200, new Vec3(-1.1, 0, 3.0)), Item("balance", 0, new Vec3(-1.1, 0, 0.4))]),
        };
        foreach (var (label, items) in cases)
        {
            var ex = Record.Exception(() => MassComposer.Compose(b, L, tf, tr, items));
            output.WriteLine($"{label}: {(ex == null ? "ACCEPTED" : "refused: " + ex.Message)}");
            Assert.IsType<FormatException>(ex);
        }
        var I = new Mat3(100, 0, 0, 0, 100, 0, 0, 0, 500); // fails Ixx + Iyy >= Izz
        var errs = MassComposer.Check(b with { InertiaCg = I }, L, tf, tr);
        output.WriteLine($"triangle inequality: {string.Join(" ", errs)}");
        Assert.NotEmpty(errs);
    }

    // ---------------------------------------------------------------- T-MOD-STOCK

    private static ulong DriveHash(CarSpec spec, int seconds = 20)
    {
        var v = TestCar.Make(spec); v.AutoClutch = true; v.Reset(0, 0, 0, 0, 1);
        for (int k = 0; k < seconds * SimInfo.TickRateHz; k++)
        {
            double t = k / (double)SimInfo.TickRateHz;
            v.Tick(new DriverInputs { Throttle = t < 12 ? 0.8 : 0, Brake = t >= 14 ? 0.5 : 0, SteerCmd = 0.15 * Math.Sin(0.6 * t), GearUp = k % 720 == 600 });
        }
        return v.State.Hash();
    }

    [Fact]
    public void TModStock1_StockBuild_IsBitwiseTodaysCarSpec()
    {
        var today = CarSpec.LoadDefault();
        foreach (var mode in new[] { GarageMode.Cup, GarageMode.Open })
        {
            var r = G.Apply(new Build(Cup, mode));
            var diff = BitDiff(today, r.Spec);
            output.WriteLine($"{mode}: {Bits(today).Count} leaves compared bitwise, {diff.Count} differ; id {r.SetupId}");
            Assert.Empty(diff);
        }
        var road = G.Apply(new Build(Road, GarageMode.Open)).Spec;
        var roadDirect = CarSpec.FromDatabase(ParameterDatabase.Load(G.Bases.Single(x => x.Id == Road).DatabasePath), SimSettings.LoadDefault());
        var rd = BitDiff(roadDirect, road);
        output.WriteLine($"road base: {rd.Count} leaves differ from CarSpec.FromDatabase(road DB)");
        Assert.Empty(rd);
    }

    [Fact]
    public void TModStock2_ThousandRandomBuilds_ThenStock_IsBitIdentical()
    {
        var today = CarSpec.LoadDefault();
        string stockId = G.SetupId(new Build(Cup, GarageMode.Cup));
        ulong hashBefore = DriveHash(G.Apply(new Build(Cup, GarageMode.Cup)).Spec);
        var rng = new Random(20261220);
        int applied = 0, refused = 0;
        var seenIds = new HashSet<string>();
        for (int n = 0; n < 1000; n++)
        {
            string bid = rng.Next(2) == 0 ? Cup : Road;
            var mode = bid == Road || rng.Next(2) == 0 ? GarageMode.Open : GarageMode.Cup;
            var sel = G.DefaultSelection(bid, mode);
            foreach (var cat in G.CategoriesFor(sel))
                if (rng.Next(3) == 0) sel = sel.With(cat.Id, cat.Options[rng.Next(cat.Options.Count)].Id);
            foreach (var (p, def) in G.ContinuousSetupFor(sel))
                if (rng.Next(3) == 0) sel = sel.With(p.Id, Math.Round(p.Min + rng.NextDouble() * (p.Max - p.Min), 1).ToString(CultureInfo.InvariantCulture));
            if (G.Check(sel).Count > 0) { refused++; continue; }
            var r = G.Apply(sel);
            Assert.True(double.IsFinite(r.Spec.MassKg));
            seenIds.Add(r.SetupId);
            applied++;
        }
        var stock = G.Apply(new Build(Cup, GarageMode.Cup));
        var diff = BitDiff(today, stock.Spec);
        ulong hashAfter = DriveHash(stock.Spec);
        output.WriteLine($"1000 random builds (seed 20261220): {applied} applied ({seenIds.Count} distinct ids), {refused} refused by the rules");
        output.WriteLine($"stock after: {diff.Count} leaves differ; id {stock.SetupId} (before {stockId}); 20 s drive hash {hashAfter:X16} (before {hashBefore:X16})");
        Assert.True(applied > 300);
        Assert.Empty(diff);
        Assert.Equal(stockId, stock.SetupId);
        Assert.Equal(hashBefore, hashAfter);
    }

    [Fact]
    public void TModStock3_AddThenRemoveComponent_IsBitwiseTheBuild()
    {
        int checkedPairs = 0;
        foreach (var bse in G.Bases)
        {
            var baseBuild = G.ToBuild(G.DefaultSelection(bse.Id, GarageMode.Open));
            foreach (var cat in G.CategoriesFor(bse.Id, GarageMode.Open).Where(c => !c.IsSetup))
                foreach (var o in cat.Options.Where(o => !o.IsDefaultOn(bse.Id) && o.Component != null))
                {
                    // Start from a build with one other part fitted, so the base is not the trivial case.
                    var other = G.CategoriesFor(bse.Id, GarageMode.Open).FirstOrDefault(c => !c.IsSetup && c.Id != cat.Id && c.Options.Any(x => !x.IsDefaultOn(bse.Id)));
                    var start = other == null ? baseBuild : baseBuild.WithComponent(other.Id, other.Options.First(x => !x.IsDefaultOn(bse.Id)).Component!.Id);
                    if (G.Check(start).Count > 0) start = baseBuild;
                    var before = G.Apply(start);
                    var plus = start.WithComponent(cat.Id, o.Component!.Id);
                    if (G.Check(plus).Count > 0) continue;
                    var after = G.Apply(plus.WithoutComponent(cat.Id));
                    var diff = BitDiff(before.Spec, after.Spec);
                    output.WriteLine($"{bse.Id}: {start} + {cat.Id}={o.Component.Id} - {cat.Id}: {diff.Count} differ; id {before.SetupId} / {after.SetupId}");
                    Assert.Empty(diff);
                    Assert.Equal(before.SetupId, after.SetupId);
                    checkedPairs++;
                }
        }
        Assert.True(checkedPairs > 10);
    }

    // ---------------------------------------------------------------- T-MIG

    private static string Sha(string s) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(s))).ToLowerInvariant();

    /// <summary>The ADR-033 setup-id algorithm (unchanged code copied from the pre-migration GarageService) over the
    /// pre-migration option files kept in Fixtures/garage_adr033, under the current base header.</summary>
    private sealed class LegacyGarage
    {
        public readonly Dictionary<(string Cat, string Id), (string Hash, string[] Bases, string[] DefaultOn)> Options = new();

        public LegacyGarage(string dir)
        {
            foreach (var f in Directory.GetFiles(Path.Combine(dir, "tyres"), "*.json").Order(StringComparer.Ordinal))
                Add(JsonDocument.Parse(File.ReadAllText(f)).RootElement, "tyre");
            foreach (var f in Directory.GetFiles(Path.Combine(dir, "parts"), "*.json").Order(StringComparer.Ordinal))
            {
                var r = JsonDocument.Parse(File.ReadAllText(f)).RootElement;
                foreach (var o in r.GetProperty("options").EnumerateArray()) Add(o, r.GetProperty("category").GetString()!);
            }
        }

        private void Add(JsonElement o, string cat)
        {
            string id = o.GetProperty("id").GetString()!;
            string? refBase = o.TryGetProperty("reference_base", out var rb) && rb.ValueKind == JsonValueKind.String ? rb.GetString() : null;
            var sb = new StringBuilder();
            sb.Append(CultureInfo.InvariantCulture, $"{cat}|{id}|{refBase}\n");
            if (o.TryGetProperty("entries", out var es))
                foreach (var e in es.EnumerateArray())
                {
                    int? col = e.TryGetProperty("column", out var c) && c.ValueKind == JsonValueKind.Number ? c.GetInt32() : null;
                    sb.Append(CultureInfo.InvariantCulture, $"{e.GetProperty("key").GetString()}|{e.GetProperty("op").GetString()}|{e.GetProperty("value").GetDouble():R}|{col}|{e.GetProperty("unit").GetString()}\n");
                }
            Options[(cat, id)] = (Sha(sb.ToString()), Arr(o, "bases"), Arr(o, "default_on"));
        }

        private static string[] Arr(JsonElement o, string n) =>
            o.TryGetProperty(n, out var a) ? a.EnumerateArray().Select(x => x.GetString()!).ToArray() : [];

        public string SetupId(GarageBase b, IReadOnlyDictionary<string, string> options)
        {
            var sb = new StringBuilder("mx5-garage-setup/1\n");
            sb.Append(CultureInfo.InvariantCulture, $"base={b.Id};schema={b.SchemaVersion};definition={b.DefinitionVersion}\n");
            foreach (var (cat, id) in options.OrderBy(kv => kv.Key, StringComparer.Ordinal))
            {
                var o = Options[(cat, id)];
                if (o.DefaultOn.Contains(b.Id)) continue;
                sb.Append(CultureInfo.InvariantCulture, $"{cat}={id}:{o.Hash}\n");
            }
            return $"{b.Id}-{Sha(sb.ToString())[..12]}";
        }
    }

    private static string FixtureDir() => Path.Combine(Path.GetDirectoryName(ParameterDatabase.FindRepoFile(Path.Combine("tests", "Mx5.Sim.Tests", "ModificationTests.cs")))!, "Fixtures", "garage_adr033");

    [Fact]
    public void TMig1_SetupIds_OfEveryAdr033OptionAndPreset_AreUnchanged_ExceptRfRoof()
    {
        var legacy = new LegacyGarage(FixtureDir());
        int same = 0;
        var changed = new List<string>();
        foreach (var ((cat, id), o) in legacy.Options.OrderBy(k => k.Key.Cat).ThenBy(k => k.Key.Id))
            foreach (string bid in o.Bases)
            {
                var b = G.Bases.Single(x => x.Id == bid);
                var sel = G.DefaultSelection(bid, GarageMode.Open).With(cat, id);
                string oldId = legacy.SetupId(b, sel.Options), newId = G.SetupId(sel);
                output.WriteLine($"{bid} {cat}={id}: legacy {oldId} new {newId} {(oldId == newId ? "same" : "CHANGED")}");
                if (oldId == newId) same++; else changed.Add($"{bid} {cat}={id}");
            }
        foreach (var f in Directory.GetFiles(Path.Combine(FixtureDir(), "presets"), "*.json").Order(StringComparer.Ordinal))
        {
            var r = JsonDocument.Parse(File.ReadAllText(f)).RootElement;
            string pid = r.GetProperty("id").GetString()!;
            var b = G.Bases.Single(x => x.Id == r.GetProperty("base").GetString());
            var opts = r.GetProperty("options").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!);
            string oldId = legacy.SetupId(b, opts), newId = G.SetupId(G.Preset(pid).Selection);
            output.WriteLine($"preset {pid}: legacy {oldId} new {newId}");
            if (oldId == newId) same++; else changed.Add("preset " + pid);
        }
        output.WriteLine($"{same} ids unchanged; changed: [{string.Join(", ", changed)}]");
        // ADR-037 P-7 (2026-12-24, TEST_RESULTS): the R-compound and 200TW components changed content (reference base and mu
        // ratios), so their ids and the road_track_day preset id change by design. Every other id is unchanged.
        Assert.Equal(["cup_2026 tyre=r_compound", "cup_2026 tyre=tw200", "preset road_track_day", "road_nd2_club roof=rf",
                      "road_nd2_club tyre=r_compound", "road_nd2_club tyre=tw200"], changed.Order(StringComparer.Ordinal).ToArray());
    }

    [Fact]
    public void TMig2_SavedSetupsAndPresets_RebuildTheSameCarSpec()
    {
        string tmp = Path.Combine(Path.GetTempPath(), $"mx5-mig2-{Guid.NewGuid():N}.json");
        try
        {
            int n = 0;
            foreach (var p in G.Presets)
            {
                if (!File.Exists(Path.Combine(FixtureDir(), "presets", p.Id + ".json"))) continue; // made after the migration
                // The pre-migration preset (options keyed by the ADR-033 category ids) and the migrated build give the same car.
                var fixture = JsonDocument.Parse(File.ReadAllText(Path.Combine(FixtureDir(), "presets", p.Id + ".json"))).RootElement;
                var oldSel = new GarageSelection(fixture.GetProperty("base").GetString()!, fixture.GetProperty("mode").GetString() == "cup" ? GarageMode.Cup : GarageMode.Open,
                    fixture.GetProperty("options").EnumerateObject().ToDictionary(x => x.Name, x => x.Value.GetString()!));
                var a = G.Apply(oldSel);
                var viaBuild = G.Apply(G.ToBuild(p.Selection));
                GarageSetupStore.Save(tmp, "mig-" + p.Id, oldSel, G);
                var saved = GarageSetupStore.LoadAll(tmp).Single(s => s.Name == "mig-" + p.Id);
                var c = G.Apply(G.ToSelection(G.ToBuild(saved.Selection)));
                var d1 = BitDiff(a.Spec, viaBuild.Spec); var d2 = BitDiff(a.Spec, c.Spec);
                output.WriteLine($"{p.Id}: fixture preset vs migrated build {d1.Count} differ; saved → build → car {d2.Count} differ; id {a.SetupId} / saved {saved.SetupIdWhenSaved}");
                Assert.Empty(d1); Assert.Empty(d2);
                Assert.Equal(a.SetupId, saved.SetupIdWhenSaved);
                n++;
            }
            Assert.Equal(4, n);
        }
        finally { if (File.Exists(tmp)) File.Delete(tmp); }
    }

    // ---------------------------------------------------------------- T-MOD-GATE

    [Fact]
    public void TModGate1_MissingCapability_ListedNotOffered_CheckRefuses()
    {
        var gated = GarageService.Load(G.GarageDirectory, SimSettings.LoadDefault(), new HashSet<string> { "mass_composition_v1" });
        var open = G.DefaultSelection(Cup, GarageMode.Open);
        var comp = gated.Components.Single(c => c.Id == "differential.spool");
        bool offered = gated.CategoriesFor(open).Any(c => c.Options.Any(o => o.Component?.Id == comp.Id));
        var errs = gated.Check(gated.ToBuild(open).WithComponent("differential", comp.Id));
        output.WriteLine($"capabilities {{mass_composition_v1}}: '{comp.Id}' listed {gated.Components.Contains(comp)}; offered {offered}; needs [{string.Join(", ", comp.ModelRequirements)}]");
        output.WriteLine($"  Check: {string.Join(" | ", errs)}");
        Assert.False(offered);
        Assert.Contains(errs, e => e.Contains("diff_types_v1") && e.Contains("not built"));
        // The same file with the capability present is offered.
        var all = GarageService.Load(G.GarageDirectory, SimSettings.LoadDefault(), new HashSet<string>(SimCapabilities.Implemented) { "diff_types_v1" });
        bool offeredAll = all.CategoriesFor(open).Any(c => c.Options.Any(o => o.Component?.Id == comp.Id));
        output.WriteLine($"capabilities + diff_types_v1: offered {offeredAll}; Check [{string.Join(" | ", all.Check(all.ToBuild(open).WithComponent("differential", comp.Id)))}]");
        Assert.True(offeredAll);
        // Gated setup parameters: a value for a model not built is refused with the reason.
        var camber = gated.Check(gated.ToBuild(G.DefaultSelection(Cup, GarageMode.Cup)).WithSetup("alignment_camber_front", "-2.0"));
        output.WriteLine($"camber setup without camber_v1: {string.Join(" | ", camber)}");
        Assert.Contains(camber, e => e.Contains("camber_v1"));
    }
}
