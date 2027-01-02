using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using Mx5.Sim;
using Mx5.Sim.Headless;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;

// Usage: dotnet run --project tools/Mx5.Sim.Runner -- <scenario.json> [-o out.csv]
// Loads config/vehicle/mx5_cup_2026.json + stage1_test_values.json and config/sim/sim_settings.json from the repo.
// A scenario with a "road_test" block (road_test_reference.md §5) runs the launch sweep instead and writes the best run's
// trace plus the M2 hand-calc traces to the CSV (columns: series,t_s,x_m,v_ms,rpm,gear).
if (args.Length > 0 && args[0] == "bench") return RunBench(args[1..]);
if (args.Length < 1 || args[0] is "-h" or "--help")
{
    Console.WriteLine("Usage: Mx5.Sim.Runner <scenario.json> [-o telemetry.csv]");
    Console.WriteLine("       Mx5.Sim.Runner bench [car ids] [--write]   (--write: into docs/VALIDATION_RESULTS.md)");
    return 2;
}
string scenarioPath = Path.GetFullPath(args[0]);
string outPath = Path.ChangeExtension(scenarioPath, ".csv");
for (int i = 1; i < args.Length - 1; i++) if (args[i] == "-o") outPath = Path.GetFullPath(args[i + 1]);

try
{
    var sc = Scenario.Load(scenarioPath);
    string start = Path.GetDirectoryName(scenarioPath)!;
    if (sc.RoadTest != null) return RunRoadTest(sc, start, outPath);
    var spec = CarSpec.LoadDefault(start);
    var settings = SimSettings.LoadDefault(start);
    var v = new Vehicle(spec, settings, sc.TickRateHz, sc.Substeps);
    var sw = Stopwatch.StartNew();
    using (var tw = TelemetryWriter.ToFile(outPath))
        ScenarioRunner.Run(sc, v, tw);
    sw.Stop();
    var s = v.State;
    Console.WriteLine($"Scenario '{sc.Name}': {sc.DurationS} s simulated in {sw.Elapsed.TotalSeconds:F2} s wall ({s.StepCount} substeps).");
    Console.WriteLine($"Final: x {s.PositionE.X:F3} m, y {s.PositionE.Y:F3} m, speed {s.VelocityE.Length:F3} m/s, gear {s.Gear}, engine {s.EngineSpeed * Units.RadSToRpm:F0} rpm, pivot guard {s.PivotGuardCount}.");
    Console.WriteLine($"Test values in use (not data): {string.Join(", ", spec.TestValuesUsed)}");
    Console.WriteLine($"Telemetry: {outPath}");
    return 0;
}
catch (MissingParametersException e)
{
    Console.Error.WriteLine(e.Message);
    return 3;
}

static int RunBench(string[] a)
{
    string start = Environment.CurrentDirectory;
    bool write = a.Contains("--write");
    var only = a.Where(x => !x.StartsWith('-')).ToArray();
    if (write && only.Length > 0) { Console.Error.WriteLine("--write needs every car: leave out the car ids."); return 2; }
    var sw = Stopwatch.StartNew();
    var cars = Bench.Run(start, only);
    var cfgPath = Mx5.Sim.Parameters.ParameterDatabase.FindRepoFile("config/sim/bench.json", start);
    var tables = BenchReport.Markdown(cars, BenchConfig.Load(cfgPath), Bench.PhysicsVersion(start));
    if (write)
    {
        var doc = Path.Combine(Path.GetDirectoryName(Path.GetDirectoryName(Path.GetDirectoryName(cfgPath)))!, "docs", "VALIDATION_RESULTS.md");
        BenchReport.Write(doc, tables);
        Console.WriteLine($"Written: {doc}");
    }
    else Console.WriteLine(tables);
    Console.Error.WriteLine($"{cars.Count} cars in {sw.Elapsed.TotalSeconds:F0} s.");
    return 0;
}

static int RunRoadTest(Scenario sc, string start, string outPath)
{
    var rt = sc.RoadTest!;
    var spec = RoadTestSuite.SpecFor(rt.Base, start);
    var settings = SimSettings.LoadDefault(start);
    var sw = Stopwatch.StartNew();
    var res = RoadTestSuite.Run(sc, spec, settings);
    var ci = CultureInfo.InvariantCulture;
    Console.WriteLine($"{rt.CheckId} '{sc.Name}' base {rt.Base}: {res.Runs.Count + res.ShiftSensitivity.Count} runs in {sw.Elapsed.TotalSeconds:F1} s wall. Times: no rollout / with {rt.RolloutM} m rollout.");
    void Print(RoadTestRun r)
    {
        var line = $"  {r.Label,-22} shift {r.ShiftUpRpm,5:F0}";
        foreach (double v in rt.TimeToSpeedMs) line += $" | {v:F2} m/s {r.TimeToSpeed(v):F3} / {r.TimeToSpeedWithRollout(v, rt.RolloutM):F3} s";
        foreach (double x in rt.TimeToDistanceM) line += $" | {x:F1} m {r.TimeToDistance(x):F3} / {r.TimeToDistanceWithRollout(x, rt.RolloutM):F3} s, trap {r.TrapSpeed(x, rt.TrapWindowM):F2} m/s";
        if (rt.TimeToSpeedMs.Count == 0 && rt.TimeToDistanceM.Count == 0) line += $" | final {r.FinalSpeed:F2} m/s at {r.FinalT:F1} s, x {r.FinalX:F1} m";
        line += $" | clutch {r.ClutchEnergyJ / 1000:F0} kJ{(r.Stalled ? " STALLED" : "")}";
        Console.WriteLine(line);
    }
    foreach (var r in res.Runs) Print(r);
    Console.WriteLine($"Best: {res.Best.Label}. Shift-point sensitivity at the best launch:");
    foreach (var r in res.ShiftSensitivity) Print(r);
    Console.WriteLine($"Test values in use (not data): {string.Join(", ", spec.TestValuesUsed)}");

    using var w = new StreamWriter(outPath, false, new UTF8Encoding(false));
    w.WriteLine($"# {rt.CheckId} {sc.Name}, base {rt.Base}; t = 0 at clutch release (no rollout). M2 = point-mass hand calc, same inputs (no aero); M2_note43 = no rotating inertia, CdA 0.7, Crr 0.015.");
    w.WriteLine("series,t_s,x_m,v_ms,rpm,gear");
    void Trace(string name, RoadTestRun r) { foreach (var p in r.Samples) w.WriteLine(string.Create(ci, $"{name},{p.T:R},{p.X:R},{p.V:R},{p.Rpm:F1},{p.Gear}")); }
    Trace("sim_best", res.Best);
    foreach (var r in res.ShiftSensitivity) Trace($"sim_best_shift{r.ShiftUpRpm:F0}", r);
    foreach (var r in res.Runs.Where(r => !r.LaunchRpm.HasValue)) Trace("sim_auto_clutch", r);
    if (res.Best.LaunchRpm.HasValue && rt.BrakeRampS == null)
    {
        double tEnd = res.Best.FinalT;
        foreach (var (name, hc) in new[] { ("M2", PointMassLaunch.FromSpec(spec)), ("M2_note43", PointMassLaunch.FromSpec(spec, false, 0.7, 0.015)) })
        {
            hc.ShiftRpm = rt.ShiftUpRpm;
            var tr = hc.Run(res.Best.LaunchRpm.Value, tEnd);
            for (int i = 0; i < tr.Trace.Count; i += 4)
            {
                var p = tr.Trace[i];
                w.WriteLine(string.Create(ci, $"{name},{p.T:R},{p.X:R},{p.V:R},,{p.Gear}"));
            }
        }
    }
    Console.WriteLine($"Traces: {outPath}");
    return 0;
}
