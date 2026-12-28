using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using Godot;
using Mx5.Sim;
using Mx5.Sim.Race;
using Mx5.Sim.Road;

namespace Mx5Racing;

/// <summary>A race in the drive scene (ADR-062): joins <see cref="RaceField"/> to the rivals' adapters and to the player's car.</summary>
public partial class RaceGrid : Node
{
    /// <summary>Rivals run the same physics as the player with half the inner steps; lap times agree to a hundredth.</summary>
    public const int RivalSubsteps = 4;

    public static int RivalSteps() => RivalSubsteps;

    private RaceField? _field;
    private RaceLine? _line;
    private readonly List<SimVehicleAdapter> _cars = [];
    private readonly List<(Vector3 P, Quaternion Q)> _was = [], _now = [];
    private JsonElement _cfg;
    private Random _rnd = new(1);
    private int _player = -1, _slot = -1;     // _slot stays when the computer drives the player's place
    private static readonly Dictionary<string, RaceLine> Lines = [];

    public string LoadError { get; private set; } = "";
    public int Count => _cars.Count;
    public int Player => _player;

    /// <summary>The racing line of a circuit; slow the first time (about a second), so call it while loading.</summary>
    public bool Prepare(string csv, int laps, int seed)
    {
        try
        {
            string path = DataPaths.At(csv);
            if (!Lines.TryGetValue(path, out _line)) Lines[path] = _line = LoadLine(path);
            using var doc = JsonDocument.Parse(File.ReadAllText(Path.Combine(DataPaths.Root, "config/race/ai.json")));
            _cfg = doc.RootElement.Clone();
            var c = _cfg.GetProperty("car_contact");
            _rnd = new Random(seed);
            _field = new RaceField(_line, laps, 1.0 / SimInfo.TickRateHz, seed)
            {
                Restitution = c.GetProperty("restitution").GetDouble(), Friction = c.GetProperty("friction").GetDouble(),
                Walls = k => { if (_cars[k].Obstacles != null) _cars[k].ResolveObstacles(); },
            };
            return true;
        }
        catch (Exception e) { LoadError = e.Message; GD.PushError("RaceGrid: " + e.Message); return false; }
    }

    private static RaceLine LoadLine(string csv)
    {
        var inv = System.Globalization.CultureInfo.InvariantCulture;
        var rows = File.ReadLines(csv).Where(l => l.Length > 0 && (char.IsDigit(l[0]) || l[0] == '-'))
            .Select(l => l.Split(',').Take(6).Select(t => double.Parse(t, inv)).ToArray()).ToArray();
        double[] C(int k) => [.. rows.Select(r => r[k])];
        return new RaceLine(C(1), C(2), C(3), C(4), C(5));
    }

    /// <summary>[id, title] of the difficulty levels.</summary>
    public static Godot.Collections.Array Levels()
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(Path.Combine(DataPaths.Root, "config/race/ai.json")));
        var a = new Godot.Collections.Array();
        foreach (var l in doc.RootElement.GetProperty("levels").EnumerateObject()) a.Add(new Godot.Collections.Array { l.Name, l.Value.GetProperty("title").GetString()! });
        return a;
    }

    /// <summary>Invented drivers, in a fixed order, so a series meets the same people again.</summary>
    public static string[] Names()
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(Path.Combine(DataPaths.Root, "config/race/ai.json")));
        return [.. doc.RootElement.GetProperty("names").EnumerateArray().Select(n => n.GetString()!)];
    }

    /// <summary>Next grid place to the player (<paramref name="level"/> "") or a rival. <paramref name="talent"/> -1..1 moves its pace within the level.</summary>
    public void Add(SimVehicleAdapter sim, string name, string carName, string level, double talent)
    {
        var v = sim.Vehicle;
        bool human = level == "";
        double pace = 0.9, slip = 1, gap = 0.3;
        if (!human)
        {
            var l = _cfg.GetProperty("levels").GetProperty(level);
            pace = l.GetProperty("pace").GetDouble() + talent * l.GetProperty("spread").GetDouble();
            slip = l.GetProperty("slip").GetDouble(); gap = l.GetProperty("gap_s").GetDouble();
            v.AutoClutch = true;
        }
        double grip = GripNow(v);
        var (hl, hw) = sim.BodyHalfSize();
        _field!.Entries.Add(new RaceEntry
        {
            Name = name, CarName = carName, Human = human, HalfLen = hl, HalfWid = hw,
            Driver = new RaceDriver(v, _line!, pace, grip) { SlipUse = slip, GapS = gap },
        });
        if (human) _player = _slot = _cars.Count;
        _cars.Add(sim);
        _grip.Add(grip);
        var at = sim.Pose();
        _was.Add(at); _now.Add(at);
    }

    private readonly List<double> _grip = [];
    private int _next;

    /// <summary>Share of the dry grip on new tyres that the road and the wear leave.</summary>
    private static double GripNow(Mx5.Sim.Model.Vehicle v) => v.Conditions is not { } c ? 1
        : Math.Min(c.WetFactor(0, 30) * Math.Min(c.WearGrip(0), c.WearGrip(1)), c.WetFactor(2, 30) * Math.Min(c.WearGrip(2), c.WearGrip(3)));

    /// <summary>Slowest corner in driver k's plan. [m/s]</summary>
    public double SlowestPlanned(int k) => Enumerable.Range(0, _line!.Count).Min(_field!.Entries[k].Driver.PlannedSpeed);

    /// <summary>One driver per call looks at the road and its tyres, and plans the lap again if the grip changed by 2 % or more.</summary>
    public void Regrip()
    {
        if (_field == null || _cars.Count == 0) return;
        _next = (_next + 1) % _cars.Count;
        double now = GripNow(_cars[_next].Vehicle);
        if (Math.Abs(now - _grip[_next]) < 0.02) return;
        _grip[_next] = now;
        _field.Entries[_next].Driver.SetGrip(now);
    }

    /// <summary>Where the player's car belongs on the grid: [ground point, Godot yaw].</summary>
    public Godot.Collections.Array PlayerPlace()
    {
        var (i, off) = _field!.GridPlace(_player);
        var (x, y) = _line!.At(i, off);
        return [SimVehicleAdapter.IsoToGodot(new Vec3(x, y, _line.Z[i])), (float)Math.Atan2(-_line.Nx[i], _line.Ny[i])];
    }

    /// <summary>After the player's car stands on its place.</summary>
    public void ToGrid()
    {
        _field!.ToGrid();
        Keep(); Keep();
    }

    public void PlayerMoved() => _field!.Moved(_field.Entries[_player]);

    /// <summary>The garage builds a new Vehicle for the player.</summary>
    public void PlayerCarChanged() { if (_player >= 0) _field!.Entries[_player].Driver.Car = _cars[_player].Vehicle; }

    public void Step()
    {
        _field!.Step();
        Keep();
    }

    private void Keep()
    {
        for (int k = 0; k < _cars.Count; k++)
        {
            _was[k] = _now[k];
            if (k != _player) _now[k] = _cars[k].Pose();
        }
    }

    /// <summary>Fills rival k's VehicleState for drawing, between its last two ticks.</summary>
    public void Draw(int k, GodotObject state, float alpha)
    {
        using var _ = state;       // see FillState
        _cars[k].Fill(state);
        bool jumped = _was[k].P.DistanceSquaredTo(_now[k].P) > 9;
        state.Set("position", jumped ? _now[k].P : _was[k].P.Lerp(_now[k].P, alpha));
        state.Set("orientation", jumped ? _now[k].Q : _was[k].Q.Slerp(_now[k].Q, alpha));
    }

    public Vector3 PositionOf(int k) => _cars[k].Pose().P;
    public float BrakeOf(int k) => (float)_field!.Entries[k].Braking;

    // ------------------------------------------------------------ what the screens show --

    public double TimeS => _field!.TimeS;
    public int LightsOn => _field!.LightsOn;
    public bool Racing => _field!.State != RaceField.Phase.Lights;
    public bool Over => _field!.State == RaceField.Phase.Finished;
    public int Laps => _field!.LapCount;
    public bool PlayerFinished => _field!.Entries[_player].Finished;
    public int[] Order() => _field!.Order();
    /// <summary>Hardest touch the player had [m/s], and how many.</summary>
    public int PlayerContacts => _field!.Entries[_slot].Contacts;

    /// <summary>One row per car in race order: index, name, car, player, laps, distance [m], gap [s] to the leader, last, best, finish time (-1 = none).</summary>
    public Godot.Collections.Array<Godot.Collections.Dictionary> Table()
    {
        var f = _field!;
        var o = f.Order();
        var first = f.Entries[o[0]];
        var rows = new Godot.Collections.Array<Godot.Collections.Dictionary>();
        foreach (int k in o)
        {
            var e = f.Entries[k];
            double behind = first.Distance - e.Distance;
            double gap = e.Finished && first.Finished ? e.FinishS - first.FinishS : behind / Math.Max(first.Finished ? 30 : first.Car.State.VelocityE.Length, 12);
            rows.Add(new Godot.Collections.Dictionary { ["index"] = k, ["name"] = e.Name, ["car"] = e.CarName, ["player"] = k == _slot, ["laps"] = e.Laps, ["distance"] = e.Distance,
                ["gap"] = gap, ["laps_down"] = e.Finished && first.Finished ? first.Laps >= f.LapCount && e.Laps < f.LapCount ? f.LapCount - e.Laps : 0 : (int)(behind / _line!.LengthM),
                ["last"] = e.LastLapS, ["best"] = e.BestLapS, ["finish"] = e.FinishS, ["contacts"] = e.Contacts });
        }
        return rows;
    }

    /// <summary>Self-test and screenshots: let the computer drive the player's place too.</summary>
    public void DrivePlayer(string level)
    {
        var e = _field!.Entries[_player];
        e.Human = false;
        e.Driver = new RaceDriver(e.Car, _line!, _cfg.GetProperty("levels").GetProperty(level).GetProperty("pace").GetDouble());
        e.Driver.Placed();
        _player = -1;
        Keep(); Keep();
    }
}
