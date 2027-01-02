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
    /// <param name="timedS">Above 0: a race over this time instead of laps. [s]</param>
    public bool Prepare(string csv, int laps, int seed, double timedS = 0)
    {
        try
        {
            _line = LineFor(csv);
            Read(seed);
            var c = _cfg.GetProperty("car_contact");
            var (first, gap) = GridOf(csv);
            _field = new RaceField(_line, laps, 1.0 / SimInfo.TickRateHz, seed)
            {
                FirstM = first, GapM = gap,
                Restitution = c.GetProperty("restitution").GetDouble(), Friction = c.GetProperty("friction").GetDouble(),
                Walls = k => _cars[k].AfterRaceTick(),
                TimedS = timedS, Pits = PitPath.Load(_line, Path.ChangeExtension(DataPaths.At(csv), ".json")),
            };
            return true;
        }
        catch (Exception e) { LoadError = e.Message; GD.PushError("RaceGrid: " + e.Message); return false; }
    }

    /// <summary>The track's own grid ("grid" in its json: a kart grid is tighter), or the usual one.</summary>
    private static (double First, double Gap) GridOf(string csv)
    {
        var json = Path.ChangeExtension(DataPaths.At(csv), ".json");
        if (File.Exists(json))
        {
            using var doc = JsonDocument.Parse(File.ReadAllText(json));
            if (doc.RootElement.TryGetProperty("grid", out var g))
                return (g.GetProperty("first_m").GetDouble() + g.GetProperty("car_half_len_m").GetDouble(), g.GetProperty("gap_m").GetDouble());
        }
        return (8.1, 8.0);
    }

    /// <summary>One run along a road from A to B instead of laps (touge, ADR-130). The finish and the end of the road are in metres after the start line.</summary>
    public bool PrepareRoad(string csv, double finishM, double endM, int seed)
    {
        try
        {
            _line = RoadFor(csv);
            Read(seed);
            _road = (finishM, endM - 12, seed);
            _field = NewRun();
            return true;
        }
        catch (Exception e) { LoadError = e.Message; GD.PushError("RaceGrid: " + e.Message); return false; }
    }

    private (double FinishM, double StopM, int Seed) _road;

    private RaceField NewRun() => new(_line!, 1, 1.0 / SimInfo.TickRateHz, _road.Seed++)
    {
        Restitution = _cfg.GetProperty("car_contact").GetProperty("restitution").GetDouble(), Friction = _cfg.GetProperty("car_contact").GetProperty("friction").GetDouble(),
        Walls = k => _cars[k].AfterRaceTick(), FinishM = _road.FinishM, StopM = _road.StopM,
    };

    /// <summary>The same cars and drivers for another run on the road, with the player in front or behind.</summary>
    public void Again(bool playerFirst)
    {
        var was = _field!.Entries;
        _field = NewRun();
        for (int k = 0; k < was.Count; k++)
        {
            var e = was[k];
            e.Driver.Cap = double.PositiveInfinity;
            _field.Entries.Add(new RaceEntry
            {
                Name = e.Name, CarName = e.CarName, Human = e.Human, HalfLen = e.HalfLen, HalfWid = e.HalfWid, Driver = e.Driver,
                Sets = e.Sets, On = e.On, Patience = e.Patience, PaceOff = e.PaceOff, Slot = k == _slot == playerFirst ? 0 : 1,
            });
        }
    }

    /// <summary>Metres car k has driven since the start line.</summary>
    public double DistanceOf(int k) => _field!.Entries[k].Distance;
    /// <summary>Time car k took, with its penalties; -1 = not there yet. [s]</summary>
    public double RunTimeOf(int k) => _field!.Entries[k].Finished ? _field.Entries[k].RaceTimeS : -1;
    public double PenaltyOf(int k) => _field!.Entries[k].PenaltyS;

    private static RaceLine RoadFor(string csv)
    {
        string key = DataPaths.At(csv) + "|road";
        if (Lines.TryGetValue(key, out var l)) return l;
        var (c, firstS) = RoadColumns(csv);
        return Lines[key] = OpenRoad.Close(c[1], c[2], c[3], c[4], c[5], (int)Math.Round(-firstS / ((c[0][^1] - firstS) / (c[0].Length - 1))));
    }

    public static RaceLine LineFor(string csv)
    {
        string path = DataPaths.At(csv);
        return Lines.TryGetValue(path, out var l) ? l : Lines[path] = LoadLine(path);
    }

    private void Read(int seed)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(Path.Combine(DataPaths.Root, "config/race/ai.json")));
        _cfg = doc.RootElement.Clone();
        _rnd = new Random(seed);
    }

    private static readonly Dictionary<string, Puddles> Waters = [];
    public static Puddles PuddlesFor(string csv)
    {
        string path = DataPaths.At(csv);
        return Waters.TryGetValue(path, out var w) ? w : Waters[path] = new Puddles(LineFor(csv));
    }

    /// <summary>For the road's shader: per puddle its middle along the lap [m], half length, middle left of the centre line, half width; then the depths [mm].</summary>
    public static float[] PuddleRows(string csv)
    {
        var all = PuddlesFor(csv).All;
        return [.. all.SelectMany(p => new[] { (float)p.S, (float)p.HalfLengthM, (float)p.Off, (float)p.HalfWidthM }), .. all.SelectMany(p => new[] { (float)(p.DepthM * 1000), 0f, 0f, 0f })];
    }
    public static double LengthOf(string csv) => LineFor(csv).LengthM;

    /// <summary>Metres left of the centre line where the racing line runs, per lap sample: for the road's shader.</summary>
    public static float[] LineOffsets(string csv) => [.. LineFor(csv).Offset.Select(o => (float)o)];

    private static RaceLine LoadLine(string csv)
    {
        var inv = System.Globalization.CultureInfo.InvariantCulture;
        bool banked = File.ReadLines(csv).First().EndsWith(",bowl_m");
        var rows = File.ReadLines(csv).Where(l => l.Length > 0 && (char.IsDigit(l[0]) || l[0] == '-'))
            .Select(l => l.Split(',').Take(banked ? 8 : 7).Select(t => double.Parse(t, inv)).ToArray()).ToArray();
        double[] C(int k) => [.. rows.Select(r => r[k])];
        return new RaceLine(C(1), C(2), C(3), C(4), C(5), banked ? C(7) : null);
    }

    /// <summary>A road from A to B, closed by an imaginary way back, and the distance of its first sample from the start line.</summary>
    public static (RaceLine Line, double FirstS) StageLine(string csv)
    {
        var (c, firstS) = RoadColumns(csv);
        return (OpenRoad.Close(c[1], c[2], c[3], c[4], c[5]), firstS);
    }

    /// <summary>s, x, y, z, width left, width right of a road file, and its first s.</summary>
    private static (double[][] Columns, double FirstS) RoadColumns(string csv)
    {
        var inv = System.Globalization.CultureInfo.InvariantCulture;
        var rows = File.ReadLines(DataPaths.At(csv)).Where(l => l.Length > 0 && (char.IsDigit(l[0]) || l[0] == '-'))
            .Select(l => l.Split(',').Take(6).Select(t => double.Parse(t, inv)).ToArray()).ToArray();
        return ([.. Enumerable.Range(0, 6).Select(k => rows.Select(r => r[k]).ToArray())], rows[0][0]);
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
    /// <param name="tyreSets">From GarageBridge.TyreSets: what the car can take in the pits. It starts on the best one for the road.</param>
    public void Add(SimVehicleAdapter sim, string name, string carName, string level, double talent, Godot.Collections.Array<Godot.Collections.Dictionary> tyreSets)
    {
        var v = sim.Vehicle;
        bool human = level == "";
        double pace = 0.9, slip = 1, gap = 0.3, middle = 0.9;
        if (!human)
        {
            (middle, double spread, slip, gap) = LevelOf(level);
            pace = Math.Min(middle + talent * spread, level is "custom" or "adaptive" ? Skill.MostPace : 1);
            v.AutoClutch = true;
        }
        List<TyreSet> sets = [];
        foreach (var t in tyreSets)
        {
            using var _ = t;
            sets.Add(new TyreSet(t["id"].AsString(), t["front"].AsString(), t["rear"].AsString(), t["dry_front"].AsDouble(), t["dry_rear"].AsDouble()));
        }
        TyreSet? on = sets.Count > 0 ? sets[0] : null;
        if (on != null && v.Conditions is { } c)
        {
            on = PitStrategy.Best(c, sets, c.LineWetness);
            if (on != sets[0]) c.Fit(on.Front, on.Rear, on.DryFront, on.DryRear);
        }
        var (hl, hw) = sim.BodyHalfSize();
        _field!.Entries.Add(new RaceEntry
        {
            Name = name, CarName = carName, Human = human, HalfLen = hl, HalfWid = hw,
            Driver = new RaceDriver(v, _line!, pace) { SlipUse = slip, GapS = gap, Path = _field.Pits, Style = _style.For(name) }, PaceOff = pace - middle,
            Sets = sets, On = on, Patience = 4 * _rnd.NextDouble(),
        });
        var grip = RaceField.GripNow(_field.Entries[^1]);
        if (grip != (1, 1)) _field.Entries[^1].Driver.SetGrip(grip.Grip, grip.Off);
        if (human) _player = _slot = _cars.Count;
        _cars.Add(sim);
        _grip.Add(grip);
        var at = sim.Pose();
        _was.Add(at); _now.Add(at);
    }

    private readonly List<(double On, double Off)> _grip = [];
    private int _next;

    /// <summary>Slowest corner in driver k's plan. [m/s]</summary>
    public double SlowestPlanned(int k) => Enumerable.Range(0, _line!.Count).Min(_field!.Entries[k].Driver.PlannedSpeed);

    /// <summary>One driver per call looks at the road and its tyres, and plans the lap again if the grip changed by 2 % or more.</summary>
    public void Regrip()
    {
        if (_field == null || _cars.Count == 0) return;
        _next = (_next + 1) % _cars.Count;
        var e = _field.Entries[_next];
        var now = RaceField.GripNow(e);
        if (Math.Abs(now.Grip - _grip[_next].On) < 0.02 && Math.Abs(now.Off - _grip[_next].Off) < 0.05) return;
        _grip[_next] = now;
        e.Driver.SetGrip(now.Grip, now.Off);
    }

    /// <summary>Where the player's car belongs on the grid: [ground point, Godot yaw].</summary>
    public Godot.Collections.Array PlayerPlace() => PlaceOf(_field!.GridPlace(_field.SlotOf(_player)));

    private Godot.Collections.Array PlaceOf((int Index, double Off) place)
    {
        var (i, off) = place;
        var (x, y) = _line!.At(i, off);
        return [SimVehicleAdapter.IsoToGodot(new Vec3(x, y, _line.HeightAt(i, off))), (float)Math.Atan2(-_line.Nx[i], _line.Ny[i])];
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
    public float ThrottleOf(int k) => (float)_cars[k].Vehicle.State.ThrottleEff;
    public float BrakeOf(int k) => (float)_field!.Entries[k].Braking;

    // ------------------------------------------------------------ what the screens show --

    public double TimeS => _field!.TimeS;
    public int LightsOn => _field!.LightsOn;
    public bool Racing => _field!.State != RaceField.Phase.Lights;
    public bool Over => _field!.State == RaceField.Phase.Finished;
    public int Laps => _field!.LapCount;
    /// <summary>Time left in a race over time [s]; -1 in a race over laps.</summary>
    public double LeftS => _field!.TimedS > 0 ? _field.LeftS : -1;
    public double LapM => _line!.LengthM;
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
            double gap = e.Finished && first.Finished ? e.RaceTimeS - first.RaceTimeS : behind / Math.Max(first.Finished ? 30 : first.Car.State.VelocityE.Length, 12);
            rows.Add(new Godot.Collections.Dictionary { ["index"] = k, ["name"] = e.Name, ["car"] = e.CarName, ["player"] = k == _slot, ["laps"] = e.Laps, ["distance"] = e.Distance,
                ["gap"] = gap, ["laps_down"] = e.Finished && first.Finished ? first.Laps >= f.LapCount && e.Laps < f.LapCount ? f.LapCount - e.Laps : 0 : (int)(behind / _line!.LengthM),
                ["last"] = e.LastLapS, ["best"] = e.BestLapS, ["skill"] = k == _player ? PlayerSkill : ShownSkill(e.Driver.Pace), ["finish"] = e.Finished ? e.RaceTimeS : -1.0, ["penalty"] = e.PenaltyS, ["cuts"] = e.Cuts, ["contacts"] = e.Contacts,
                ["pits"] = k == _player ? PlayerInPits : e.Driver.Pit is RaceDriver.PitPhase.Lane or RaceDriver.PitPhase.Work or RaceDriver.PitPhase.Leave, ["stops"] = e.Stops, ["tyres"] = e.On?.Id ?? "" });
        }
        return rows;
    }

    public double PlayerPenalty => _field!.Entries[_slot].PenaltyS;
    public int PlayerCuts => _field!.Entries[_slot].Cuts;
    public static int FreeCuts() => RaceField.FreeCuts;
    /// <summary>Too fast in the pit lane: seconds on the race time.</summary>
    public void PitSpeeding() => _field!.PitSpeeding(_slot);

    // ------------------------------------------------------------ flags and stewards (ADR-071) --

    /// <summary>What the player is shown, and what the marshal at lap sample i holds out: a <see cref="RaceFlag"/>.</summary>
    public int PlayerFlag => ShownFlag >= 0 ? ShownFlag : (int)_field!.Entries[_slot].Flag;
    public int FlagAt(int i, bool starter) => ShownFlag >= 0 ? ShownFlag : (int)_field!.FlagAt(i, starter);
    public int RulingCount => _field!.Rulings.Count;
    /// <summary>[why: "cut", "contact" or "pitspeed", name, is it the player, seconds (0 = warning), was the player hit, name of the car hit, cuts so far]</summary>
    public Godot.Collections.Array RulingAt(int i)
    {
        var r = _field!.Rulings[i];
        return [r.Why.ToString().ToLowerInvariant(), _field.Entries[r.Car].Name, r.Car == _slot, r.Seconds, r.Other == _slot, r.Other >= 0 ? _field.Entries[r.Other].Name : "", _field.Entries[r.Car].Cuts];
    }
    public bool Stopped => _field!.State == RaceField.Phase.Red;
    public bool RestartDue => _field!.RestartDue;
    /// <summary>Self-test and screenshots: stop the race.</summary>
    public bool ThrowRed() => _field!.ThrowRed();
    /// <summary>Screenshots: car k stands still.</summary>
    public void Hold(int k) => _field!.Entries[k].Car.State.VelocityE = Vec3.Zero;
    /// <summary>Everyone to the grid for a new start; the player's car has to stand on <see cref="PlayerRestartPlace"/> already.</summary>
    public void Restart() { _field!.Restart(); Keep(); Keep(); }
    public Godot.Collections.Array PlayerRestartPlace() => PlaceOf(_field!.RestartPlace(_player));
    /// <summary>Drag the player saves behind another car, 0..1.</summary>
    public double PlayerTow => 1 - _field!.Entries[_slot].Car.AirShare;
    /// <summary>Is rival k within r metres of p?</summary>
    public bool Near(int k, Vector3 p, float r) => _cars[k].Pose().P.DistanceSquaredTo(p) < r * r;
    public SimVehicleAdapter Sim(int k) => _cars[k];

    public bool PlayerInPits { get; set; }

    /// <summary>The player's tyres after a stop.</summary>
    public void PlayerFitted(string id)
    {
        var e = _field!.Entries[_slot];
        e.On = e.Sets.Find(s => s.Id == id) ?? e.On; e.Stops++;
    }

    /// <summary>About how long the race takes at the player's present grip. [s]</summary>
    public double ExpectedS => _field!.TimedS > 0 ? _field.TimedS : _field.LapCount * _field.Entries[Math.Max(_slot, 0)].Driver.LapTimeAt(1);
    /// <summary>Id of the tyres worth a stop now for the player, "" for none. Plans laps: a few times a minute, not per frame.</summary>
    public string PlayerShouldFit() => _player < 0 ? "" : _field!.WorthAStop(_field.Entries[_player])?.Id ?? "";

    /// <summary>Laps the player still has to drive.</summary>
    public double PlayerToGo => Math.Max(_field!.LapCount - _field.Entries[_slot].Distance / _line!.LengthM, 0);
    /// <summary>Litres in driver k's tank, and stops it made for fuel.</summary>
    public double FuelOf(int k) => _field!.Entries[k].Car.Fuel?.LevelL ?? 0;
    public int FuelStopsOf(int k) => _field!.Entries[k].FuelStops;

    public string TyresOf(int k) => _field!.Entries[k].On?.Id ?? "";
    /// <summary>Driver k stands in its pit box.</summary>
    public bool AtWork(int k) => _field!.Entries[k].Driver.Pit == RaceDriver.PitPhase.Work;
    public int Restarts => _field!.Restarts;
    public int StopsOf(int k) => _field!.Entries[k].Stops;
    /// <summary>Self-test: send driver k in at the next chance.</summary>
    public void CallIn(int k) => _field!.Entries[k].Driver.CallIn(k * _field.Pits!.Boxes / _field.Entries.Count, _field.TyreWorkS);

    /// <summary>Self-test and screenshots: let the computer drive the player's place too.</summary>
    public void DrivePlayer(string level)
    {
        var e = _field!.Entries[_player];
        e.Human = false;
        e.Driver = new RaceDriver(e.Car, _line!, LevelOf(level).Pace) { Path = _field.Pits };
        e.Driver.Placed();
        if (!Racing) e.Driver.OnGrid();
        _grip[_player] = RaceField.GripNow(e);
        e.Driver.SetGrip(_grip[_player].On, _grip[_player].Off);
        _player = -1;
        Keep(); Keep();
    }
}
