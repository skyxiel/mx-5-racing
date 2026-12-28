using System;
using System.Threading;
using System.Threading.Tasks;
using Godot;
using Mx5.Sim;
using Mx5.Sim.Model;
using Mx5.Sim.Race;

namespace Mx5Racing;

/// <summary>Runs <see cref="FastLap"/> beside the game: the computer's best lap in the player's car (ADR-069).</summary>
public partial class LapFinder : RefCounted
{
    public const int Laps = 14;
    private readonly CancellationTokenSource _stop = new();
    private Task<FastLap>? _task;
    private volatile int _done;
    private Vehicle? _car;

    public int LapsDone => _done;
    public int LapsAll => Laps;
    public bool Ready => _task is { IsCompleted: true };
    public string Error => _task?.Exception?.InnerException?.Message ?? "";

    /// <param name="sim">An adapter of its own with the car, the road and the weather set; nobody else may step it.</param>
    public void Begin(SimVehicleAdapter sim, string csv) => Begin(sim, csv, null);

    /// <summary>The same for one run from rest: a sprint. Metres along the circuit's own lap.</summary>
    public void BeginRun(SimVehicleAdapter sim, string csv, double startM, double lengthM, double backM) => Begin(sim, csv, new FastLap.Run(startM, lengthM, backM));

    /// <summary>The fastest run over a stage from A to B, from rest (ADR-094). The road is narrow, so it takes more tries than a circuit.</summary>
    /// <param name="roadCsv">The stage's own road: its first sample lies before the start line, at s below 0.</param>
    public void BeginStage(SimVehicleAdapter sim, string roadCsv, double finishM, double backM, double rescueS, int tries)
    {
        var (line, firstS) = RaceGrid.StageLine(roadCsv);
        Begin(sim, line, new FastLap.Run(-firstS, finishM, backM, StageWideM, rescueS), tries);
    }

    private void Begin(SimVehicleAdapter sim, string csv, FastLap.Run? run) => Begin(sim, RaceGrid.LineFor(csv), run, Laps);

    private void Begin(SimVehicleAdapter sim, RaceLine line, FastLap.Run? run, int laps)
    {
        _car = sim.Vehicle;
        _car.AutoClutch = true;
        var car = _car;
        _task = Task.Run(() => FastLap.Find(car, line, laps, (n, _) => _done = n, _stop.Token, run));
    }

    /// <summary>[m] past the edge on a stage: hairpins there are tighter than the car can turn on the road alone. ASSUMED.</summary>
    private const double StageWideM = 2.5;

    /// <summary>Times the car was put back on the stage in the best run; -1 before the end.</summary>
    public int Rescues => _task is { IsCompletedSuccessfully: true } ? _task.Result.Rescues : -1;

    /// <summary>Ends the search and waits for it, a few thousandths of a second.</summary>
    public void Stop()
    {
        _stop.Cancel();
        try { _task?.Wait(2000); } catch (AggregateException) { }
    }

    /// <summary>The lap as LapSession keeps a best lap (lap_time, s, t, ghost at 10 Hz), and for the line on the road: path, and pedals
    /// from -1 full brake to 1 full throttle. Empty when no clean lap was found.</summary>
    public Godot.Collections.Dictionary Result()
    {
        var d = new Godot.Collections.Dictionary();
        if (_task is not { IsCompletedSuccessfully: true } || !double.IsFinite(_task.Result.LapS)) return d;
        var points = _task.Result.Points;
        var sp = _car!.Spec;
        Godot.Collections.Array s = [], t = [], ghost = [], path = [], pedals = [];
        double nextS = 0, nextT = 0, nextP = 0;
        foreach (var p in points)
        {
            if (p.S >= nextS) { s.Add(Math.Round(p.S, 1)); t.Add(Math.Round(p.T, 3)); nextS = p.S + 5; }
            bool g = p.T >= nextT, l = p.S >= nextP;
            if (!g && !l) continue;
            var r = p.Q.ToMatrix();
            var at = SimVehicleAdapter.IsoToGodot(new Vec3(p.X, p.Y, p.Z) + r * new Vec3((sp.CgToFrontAxleM - sp.CgToRearAxleM) / 2, 0, -sp.CgHeightM));
            if (g)
            {
                var q = SimVehicleAdapter.IsoToGodot(r).GetRotationQuaternion();
                ghost.Add(new Godot.Collections.Array { Math.Round(at.X, 2), Math.Round(at.Y, 2), Math.Round(at.Z, 2), Math.Round(q.X, 4), Math.Round(q.Y, 4), Math.Round(q.Z, 4), Math.Round(q.W, 4) });
                nextT += 0.1;
            }
            if (l)
            {
                path.Add(new Godot.Collections.Array { Math.Round(at.X, 2), Math.Round(at.Y, 2), Math.Round(at.Z, 2) });
                pedals.Add(Math.Round(p.Brake > 0.05 ? -p.Brake : p.Throttle, 2));
                nextP = p.S + 3;
            }
        }
        d["lap_time"] = _task.Result.LapS; d["s"] = s; d["t"] = t; d["ghost"] = ghost; d["path"] = path; d["pedals"] = pedals;
        return d;
    }
}
