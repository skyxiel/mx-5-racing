using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Compare;

/// <summary>
/// One line of the comparison. NaN = not in the recordings; Needs then says what to drive. Apart, where given, is the average
/// distance from moment to moment: two averages can agree while the cars do different things, so it decides the verdict.
/// </summary>
public sealed record CompareRow(string Id, string Group, string Label, string Unit, int Decimals, double Theirs, double Ours, string Needs = "", double Apart = double.NaN)
{
    public bool Known => double.IsFinite(Theirs) && double.IsFinite(Ours);
    /// <summary>Ours against theirs, in percent of theirs.</summary>
    public double OffPercent => Known && Math.Abs(Theirs) > 1e-9 ? 100 * (Ours - Theirs) / Math.Abs(Theirs) : double.NaN;
    /// <summary>"same" within 3 %, "close" within 10 %, else "off"; "missing" without a value.</summary>
    public string Verdict => !double.IsFinite(OffPercent) ? "missing" : Size <= 3 ? "same" : Size <= 10 ? "close" : "off";
    private double Size => double.IsFinite(Apart) ? 100 * Apart / Math.Abs(Theirs) : Math.Abs(OffPercent);
}

public sealed record CompareResult(string Car, string Version, IReadOnlyList<string> Tracks, double DrivenS, IReadOnlyList<CompareRow> Rows);

/// <summary>Our car next to the car in one or more iRacing recordings.</summary>
public static class CarComparison
{
    public static CompareResult Run(IReadOnlyList<string> paths, CarSpec spec, SimSettings settings, Action<double, string>? progress = null, CancellationToken ct = default)
    {
        if (paths.Count == 0) throw new ArgumentException("Choose at least one recording.");
        progress?.Invoke(0.05, "Reading the recordings");
        var files = paths.Select(p => new IbtFile(p)).ToList();
        if (files.Select(f => f.Car).Distinct().Count() > 1) throw new FormatException("These recordings are of different cars. Choose recordings of one car.");
        var logs = new List<DriveLog>();
        foreach (var f in files) { ct.ThrowIfCancellationRequested(); logs.Add(DriveLog.From(f)); }
        var theirs = DriveLog.Join(logs);
        if (!theirs.Valid.Any(x => x)) throw new FormatException("There is no driving in these recordings.");
        progress?.Invoke(0.3, "Driving our car through the same tests");
        var ours = OurCarRuns.Drive(spec, settings, ct);
        progress?.Invoke(0.8, "Driving our car with your steering and pedals");
        var same = SameInputs.Run(theirs, spec, settings);
        ct.ThrowIfCancellationRequested();
        var rows = Card(files[^1], spec).Concat(Measured(theirs, ours)).Concat(Same(same)).ToList();
        progress?.Invoke(1, "Done");
        return new CompareResult(files[^1].Car, files[^1].Text("DriverCarVersion"), files.Select(f => f.Track).Distinct().ToList(), theirs.Valid.Count(x => x) * theirs.Dt, rows);
    }

    /// <summary>Two logs measured by the same code, on the bins that both have.</summary>
    public static IEnumerable<CompareRow> Measured(DriveLog theirs, DriveLog ours)
    {
        foreach (var m in CarFigures.All)
        {
            var (a, b) = (m.Of(theirs), m.Of(ours));
            var shared = a.Keys.Intersect(b.Keys).ToList();
            double Mean(IReadOnlyDictionary<int, double> d) => shared.Count > 0 ? shared.Average(k => d[k]) : double.NaN;
            yield return new CompareRow(m.Id, m.Group, m.Label, m.Unit, m.Decimals, Mean(a), Mean(b), m.Needs);
        }
    }

    /// <summary>What the recording states about the car itself.</summary>
    private static IEnumerable<CompareRow> Card(IbtFile f, CarSpec s)
    {
        var w = f.CornerWeightsN();
        double total = w.Length == 4 ? w.Sum() : double.NaN;
        yield return new("mass", "Weight", "Weight with driver and fuel", "kg", 0, total / Units.StandardGravity, s.MassKg, "a recording that lists the setup");
        yield return new("front", "Weight", "Weight on the front wheels", "%", 1, w.Length == 4 ? 100 * (w[0] + w[2]) / total : double.NaN,
            100 * s.CgToRearAxleM / (s.CgToFrontAxleM + s.CgToRearAxleM), "a recording that lists the setup");
        yield return new("limit", "Gearbox", "Rev limit", "rpm", 0, f.Number("DriverCarRedLine"), s.Engine.RevLimitRadS * Units.RadSToRpm);
        yield return new("gears", "Gearbox", "Forward gears", "", 0, f.Number("DriverCarGearNumForward"), s.Drivetrain.GearCount);
    }

    private static IEnumerable<CompareRow> Same(SameInputs.Result r)
    {
        const string group = "Your steering and pedals in both cars", needs = "driving on flat ground that starts straight";
        bool any = r.Stretches > 0;
        yield return new("same_turn", group, "How fast the car turns", "deg/s", 1, any && r.TurnTheirs > 0 ? r.TurnTheirs : double.NaN, r.TurnOurs, needs, r.TurnApart);
        yield return new("same_speed", group, "Speed gained or lost in 4 seconds", "mph", 1, any ? r.SpeedTheirs / Units.MphToMs : double.NaN, r.SpeedOurs / Units.MphToMs, needs, r.SpeedApart / Units.MphToMs);
    }
}
