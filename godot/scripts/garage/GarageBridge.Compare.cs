using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Godot;
using Mx5.Sim.Compare;
using Mx5.Sim.Garage;
using Mx5.Sim.Parameters;
using GArray = Godot.Collections.Array;
using GDict = Godot.Collections.Dictionary;

namespace Mx5Racing;

/// <summary>Our MX-5 next to the one in the player's own iRacing recordings (ADR-210). The work is in <c>sim/Compare/</c>; the files are only read.</summary>
public partial class GarageBridge
{
    private sealed class CompareJob { public double Progress; public string Stage = ""; public string Error = ""; public CompareResult? Result; public CancellationTokenSource Cancel = new(); }
    private static CompareJob? _compare;

    /// <summary>The folder iRacing writes to. Windows may keep Documents in OneDrive, or have both, so the one with recordings wins.</summary>
    public string RecordingsFolder()
    {
        string home = System.Environment.GetFolderPath(System.Environment.SpecialFolder.UserProfile);
        string[] documents = [OS.GetSystemDir(OS.SystemDir.Documents), Path.Combine(home, "Documents"), Path.Combine(home, "OneDrive", "Documents")];
        var folders = documents.Select(d => Path.GetFullPath(Path.Combine(d, "iRacing", "telemetry"))).ToList();
        return folders.FirstOrDefault(f => Directory.Exists(f) && Directory.EnumerateFiles(f, "*.ibt").Any()) ?? folders[0];
    }

    /// <summary>The newest recordings in a folder: path, car, track, minutes, date, and whether it is the MX-5 Cup car.</summary>
    public GArray Recordings(string folder, int most)
    {
        var a = new GArray();
        if (!Directory.Exists(folder)) return a;
        foreach (var f in new DirectoryInfo(folder).EnumerateFiles("*.ibt").OrderByDescending(f => f.LastWriteTimeUtc).Take(most))
            try
            {
                var r = new IbtFile(f.FullName);
                bool old = r.Car.Contains("Legacy") || r.Car.Contains("2010") || r.Car.Contains("Roadster");
                a.Add(new GDict
                {
                    ["path"] = f.FullName, ["car"] = r.Car, ["track"] = r.Track, ["minutes"] = r.Rows / 60.0 / r.TickRateHz,
                    ["date"] = f.LastWriteTime.ToString("d MMM yyyy HH:mm"), ["mx5"] = r.Car.Contains("MX-5") && !old,
                });
            }
            catch (Exception e) when (e is FormatException or IOException or UnauthorizedAccessException) { }   // not finished, or not a recording
        return a;
    }

    /// <summary>Starts the comparison in the background; an earlier one is stopped. Returns why not, or "".</summary>
    public string StartCompare(string[] paths, GDict sel)
    {
        CarSpec spec;
        try { spec = Svc.Apply(ToSelection(sel)).Spec; } catch (GarageRuleException e) { return e.Message; }
        StopCompare();
        var job = _compare = new CompareJob();
        var settings = SimSettings.LoadDefault(DataPaths.Root);
        Task.Run(() =>
        {
            try { job.Result = CarComparison.Run(paths, spec, settings, (p, s) => { job.Progress = p; job.Stage = s; }, job.Cancel.Token); }
            catch (OperationCanceledException) { job.Error = "Stopped."; }
            catch (Exception e) { job.Error = e.Message; }
        });
        return "";
    }

    public void StopCompare() => _compare?.Cancel.Cancel();
    public void ForgetCompare() { StopCompare(); _compare = null; }

    /// <summary>{"state": none | running | failed | done, ...}; done carries the rows.</summary>
    public GDict CompareStatus()
    {
        if (_compare is not { } j) return new GDict { ["state"] = "none" };
        if (j.Result is not { } r) return new GDict { ["state"] = j.Error != "" ? "failed" : "running", ["error"] = j.Error, ["progress"] = j.Progress, ["stage"] = j.Stage };
        var rows = new GArray();
        foreach (var x in r.Rows)
            rows.Add(new GDict
            {
                ["group"] = x.Group, ["label"] = x.Label, ["unit"] = x.Unit, ["decimals"] = x.Decimals, ["theirs"] = x.Theirs, ["ours"] = x.Ours,
                ["off"] = x.OffPercent, ["verdict"] = x.Verdict, ["needs"] = x.Needs,
            });
        return new GDict { ["state"] = "done", ["car"] = r.Car, ["version"] = r.Version, ["tracks"] = string.Join(", ", r.Tracks), ["minutes"] = r.DrivenS / 60, ["rows"] = rows };
    }
}
