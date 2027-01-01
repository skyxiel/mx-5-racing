using System;
using System.Threading.Tasks;
using Godot;
using Mx5.Sim;
using Mx5.Sim.Race;

namespace Mx5Racing;

/// <summary>
/// The driving line on the road and the tips behind it (ADR-180): joins <see cref="DrivingCoach"/> to the player's car.
/// The line itself is one strip of <see cref="Rows"/> rows, moved along in front of the car by its shader.
/// </summary>
public partial class DrivingLine : MeshInstance3D
{
    public const int Rows = 160;                             // ROWS in driving_line.gdshader
    private const double RowM = 2, FirstM = 3, HalfWidthM = 0.27;

    public enum Show { Off, Full, Brakes }
    /// <summary>0 off, 1 the whole line, 2 only where the car has to slow down.</summary>
    public int Mode { get; set; }
    /// <summary>The circuit and the racing line are worked out.</summary>
    public bool Ready => _coach != null;

    private SimVehicleAdapter _sim = null!;
    private ValeWorld? _vale;
    private string _key = "";
    private Task<RaceLine>? _task;
    private RaceLine? _line;
    private DrivingCoach? _coach;
    private object? _car;
    private double _grip = 1, _firstS, _finishS = -1;
    private float _roadY;
    private int _hint = -1, _tick;
    private float[] _height = [];
    private ShaderMaterial _mat = null!;
    private readonly Vector4[] _at = new Vector4[Rows], _look = new Vector4[Rows];
    private readonly float[] _pedals = new float[Rows];
    private float[] _shown = [];                             // per lap sample, so a colour stays with its place on the road
    private CoachResult? _result;

    /// <param name="finishS">Above 0, for a road from A to B: where it ends. [m]</param>
    /// <param name="roadY">How far the drawn road lies above the road file's heights; on the Vale map the map says. [m]</param>
    public void Begin(SimVehicleAdapter sim, string csv, double finishS, float roadY, Node3D? vale)
    {
        _sim = sim; _roadY = roadY; _vale = vale as ValeWorld; _finishS = finishS;
        CastShadow = ShadowCastingSetting.Off;
        Mesh = Strip();
        // The rows are moved by the shader, so the engine cannot know where the mesh is.
        CustomAabb = new Aabb(new Vector3(-700, -200, -700), new Vector3(1400, 400, 1400));
        _mat = new ShaderMaterial { Shader = GD.Load<Shader>("res://godot/assets/track/driving_line.gdshader") };
        MaterialOverride = _mat;
        Visible = false;
        if (finishS > 0) _task = Task.Run(() => { var (line, first) = RaceGrid.StageLine(csv); _firstS = first; return line; });
        else if (RaceGrid.HasLine(csv)) _line = RaceGrid.LineFor(csv);
        else { _key = csv; _task = Task.Run(() => RaceGrid.MakeLine(csv)); }
    }

    private static ArrayMesh Strip()
    {
        var v = new Vector3[Rows * 2]; var uv = new Vector2[Rows * 2]; var ix = new int[(Rows - 1) * 6];
        for (int k = 0; k < Rows; k++)
        {
            uv[2 * k] = new Vector2(-1, k); uv[2 * k + 1] = new Vector2(1, k);
            v[2 * k] = new Vector3(-1, 0, k); v[2 * k + 1] = new Vector3(1, 0, k);
            if (k == Rows - 1) break;
            int[] q = [2 * k, 2 * k + 1, 2 * k + 3, 2 * k, 2 * k + 3, 2 * k + 2];
            q.CopyTo(ix, 6 * k);
        }
        var a = new Godot.Collections.Array();
        a.Resize((int)Mesh.ArrayType.Max);
        a[(int)Mesh.ArrayType.Vertex] = v; a[(int)Mesh.ArrayType.TexUV] = uv; a[(int)Mesh.ArrayType.Index] = ix;
        var m = new ArrayMesh();
        m.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, a);
        return m;
    }

    public void SetColours(Color go, Color lift, Color stop)
    {
        _mat.SetShaderParameter("go", go); _mat.SetShaderParameter("lift", lift); _mat.SetShaderParameter("stop", stop);
    }

    /// <summary>Waits for the racing line, for tests and pictures.</summary>
    public void Finish() { _task?.Wait(); Refresh(); }

    /// <summary>A few times a second: the line once it is found, and the plan again after a change of car, tyres or weather.
    /// True when the corners may be other ones now.</summary>
    public bool Refresh()
    {
        if (_line == null)
        {
            if (_task is not { IsCompleted: true }) return false;
            if (!_task.IsCompletedSuccessfully) { GD.PushError("DrivingLine: " + _task.Exception?.InnerException?.Message); _task = null; return false; }
            _line = _task.Result;
            if (_key != "") RaceGrid.KeepLine(_key, _line);
        }
        double grip = _sim.Vehicle.Conditions is { } c ? PitStrategy.Grip(c, new TyreSet("", c.Compound(0).Id, c.Compound(2).Id), c.WorstWorn, c.LineWetness) : 1;
        if (_coach == null || !ReferenceEquals(_car, _sim.Vehicle))
        {
            int last = _finishS > 0 ? (int)Math.Min(Math.Ceiling((_finishS - _firstS) / _line.StepM), _line.Count - 2) : -1;
            _car = _sim.Vehicle; _grip = grip;
            _coach = new DrivingCoach(_sim.Vehicle, _line, grip, last);
            _shown = new float[_line.Count];
            Array.Fill(_shown, 1);
            if (_height.Length != _line.Count) { _height = new float[_line.Count]; Array.Fill(_height, float.NaN); }
            _result = null; _mine.Clear();
            return true;
        }
        if (Math.Abs(grip - _grip) < 0.03) return false;
        _grip = grip;
        int was = _coach.Corners.Count;
        _coach.SetGrip(grip);
        if (_coach.Corners.Count != was) { _coach.Clear(); _result = null; _mine.Clear(); }
        return _coach.Corners.Count != was;
    }

    // ---------------------------------------------------------------------- the line --

    private Vector3 Point(int i)
    {
        var (x, y) = _line!.At(i, _line.Offset[i]);
        if (float.IsNaN(_height[i]))
        {
            var p = SimVehicleAdapter.IsoToGodot(new Vec3(x, y, _line.HeightAt(i, _line.Offset[i])));
            _height[i] = _vale == null ? p.Y + _roadY : _sim.GroundHeightAt(p) + _vale.DrawnLift(p);
        }
        return new Vector3((float)-y, _height[i] + 0.03f, (float)-x);
    }

    /// <summary>Once per picture: lays the line over the road ahead, in the colours that fit the car's speed now.</summary>
    public void Draw(Vector3 car, double speed, double delta)
    {
        if (_coach == null || Mode == 0) { Visible = false; return; }
        int here = _line!.Nearest(-car.Z, -car.X, ref _hint);
        double off = Off(car, here);
        bool near = off < _line.HalfL[here] + 12 && -off < _line.HalfR[here] + 12 && Driven(here);
        Visible = near;
        if (!near) { _hint = -1; return; }                   // look everywhere again: the lap may pass close to itself
        int first = here + (int)(FirstM / _line.StepM);
        _coach.Ahead(first, speed, _pedals);
        float blend = 1 - (float)Math.Exp(-delta / 0.12);
        var origin = new Vector3(Mathf.Round(car.X), Mathf.Round(car.Y), Mathf.Round(car.Z));
        Position = origin;
        for (int k = 0; k < Rows; k++)
        {
            int i = _line.Mod(first + k);
            _shown[i] += (_pedals[k] - _shown[i]) * blend;
            var p = Point(i) - origin;
            float w = (float)HalfWidthM;
            float fade = Math.Min(Math.Min(k / 3f, (Rows - 1 - k) / 25f), 1);
            float strong = Mode == 2 ? Mathf.SmoothStep(0.25f, -0.15f, _shown[i]) : 1;
            if (!Driven(i)) fade = 0;
            _at[k] = new Vector4(p.X, p.Y, p.Z, (float)(i * _line.StepM));
            if (k > 0 && _at[k].W < _at[k - 1].W) _at[k].W = _at[k - 1].W + (float)_line.StepM;   // over the start line
            // Left in the sim is (-sin, cos); in Godot (-y, -x).
            _look[k] = new Vector4((float)-_line.Ny[i] * w, (float)-_line.Nx[i] * w, _shown[i], 0.80f * fade * strong);
        }
        _mat.SetShaderParameter("at", _at);
        _mat.SetShaderParameter("look", _look);
    }

    private bool Driven(int i) => _coach!.Closed || i <= _finishS / _line!.StepM - _firstS / _line.StepM;

    private double Off(Vector3 p, int i) => (-p.Z - _line!.X[i]) * _line.Nx[i] + (-p.X - _line.Y[i]) * _line.Ny[i];

    /// <summary>Share of the line ahead that is red, and the distance to the first red: for tests. [m]</summary>
    public Vector2 RedAhead()
    {
        int n = 0, first = -1;
        for (int k = 0; k < Rows; k++) if (_pedals[k] < -0.3f) { n++; if (first < 0) first = k; }
        return new Vector2((float)n / Rows, first < 0 ? -1 : (float)(FirstM + first * _line!.StepM));
    }

    /// <summary>How far the middle of a row lies above the drawn road: for tests. [m]</summary>
    public Vector3 RowAt(int k) => Position + new Vector3(_at[k].X, _at[k].Y, _at[k].Z);

    // ---------------------------------------------------------------------- the tips --

    private int _place = -1;

    /// <summary>Every physics tick. True when a corner has just been finished: <see cref="Result"/> has it.</summary>
    public bool Record(Vector3 car, double time, double speed, double throttle, double brake)
    {
        if (_coach == null || ++_tick % 4 != 0) return false;
        int i = _line!.Nearest(-car.Z, -car.X, ref _place);
        double off = Off(car, i);
        if (Math.Abs(off) > 40) { _place = -1; _coach.Clear(); return false; }
        if (_coach.Record(i, off, time, speed, throttle, brake) is not { } r) return false;
        _result = r;
        _mine[r.Corner] = Driven(_coach.Corners[r.Corner]);
        return true;
    }

    private readonly System.Collections.Generic.Dictionary<int, float[]> _mine = [];   // the speeds of the last time through each corner

    private float[] Driven(CoachCorner c)
    {
        var v = new float[_line!.Mod(c.To - c.From) + 1];
        for (int k = 0; k < v.Length; k++) v[k] = (float)_coach!.DrivenMs(_line.Mod(c.From + k));
        return v;
    }

    /// <summary>The car was put somewhere else.</summary>
    public void Moved() { _place = _hint = -1; _coach?.Clear(); }

    public Godot.Collections.Dictionary Result() => _result is not { } r ? [] : new()
    {
        ["corner"] = r.Corner, ["time"] = r.TimeS, ["lost"] = r.LostS, ["fault"] = r.Fault.ToString(), ["amount"] = r.Amount,
        ["slowest"] = r.SlowestMs, ["plan_slowest"] = r.PlanSlowestMs, ["wide"] = r.WideM,
    };

    public double PlanLapS => _coach?.PlanLapS ?? -1;

    /// <summary>One row per corner: distances along the lap [m], side (+1 left), and the plan's slowest speed, gear and time.</summary>
    public Godot.Collections.Array<Godot.Collections.Dictionary> Corners()
    {
        var a = new Godot.Collections.Array<Godot.Collections.Dictionary>();
        if (_coach == null) return a;
        foreach (var c in _coach.Corners)
            a.Add(new Godot.Collections.Dictionary { ["from"] = S(c.From), ["apex"] = S(c.Apex), ["to"] = S(c.To), ["side"] = c.Side, ["speed"] = c.ApexMs, ["gear"] = c.Gear, ["plan"] = _coach.PlanTime(c.From, c.To) });
        return a;
    }

    private double S(int i) => _firstS + i * _line!.StepM;

    /// <summary>[corner, metres to where the plan starts to slow, metres to its slowest point]; corner -1 = none left.</summary>
    public Vector3 Next(Vector3 car)
    {
        if (_coach == null || _place < 0) return new Vector3(-1, 0, 0);
        int k = _coach.NextCorner(_place);
        if (k < 0) return new Vector3(-1, 0, 0);
        var c = _coach.Corners[k];
        double to = (_coach.Closed ? _line!.Mod(c.Apex - _place) : c.Apex - _place) * _line!.StepM, slowing = _line.Mod(c.Apex - c.From) * _line.StepM;
        return new Vector3(k, (float)Math.Max(to - slowing, 0), (float)to);
    }

    /// <summary>For the review: the lap's outline (east, south) at every second sample, and the corner each belongs to.</summary>
    public Godot.Collections.Dictionary Map()
    {
        if (_coach == null) return [];
        int n = (_coach.Closed ? _line!.Count : (int)((_finishS - _firstS) / _line!.StepM)) / 2;
        var p = new Vector2[n]; var of = new int[n];
        for (int k = 0; k < n; k++)
        {
            int i = 2 * k;
            p[k] = new Vector2((float)_line.X[i], (float)-_line.Y[i]);
            of[k] = -1;
            for (int c = 0; c < _coach.Corners.Count; c++)
                if (_line.Mod(i - _coach.Corners[c].From) < _line.Mod(_coach.Corners[c].To - _coach.Corners[c].From)) of[k] = c;
        }
        return new() { ["points"] = p, ["corner"] = of };
    }

    /// <summary>Speeds through a corner, every sample: the plan's and the player's last time (empty = not driven yet). [m/s]</summary>
    public Godot.Collections.Dictionary Speeds(int corner)
    {
        if (_coach == null || corner < 0 || corner >= _coach.Corners.Count) return [];
        var c = _coach.Corners[corner];
        int n = _line!.Mod(c.To - c.From) + 1;
        var plan = new float[n];
        for (int k = 0; k < n; k++) plan[k] = (float)_coach.PlannedMs(_line.Mod(c.From + k));
        float[] mine = _mine.TryGetValue(corner, out var m) && m.Length == n ? m : [];
        return new() { ["plan"] = plan, ["mine"] = mine, ["apex"] = (float)_line.Mod(c.Apex - c.From) / (n - 1) };
    }

    /// <summary>Puts the car on the line before a corner, rolling at the speed of the plan. lead = seconds until the brakes.</summary>
    public void RollUpTo(int corner, double lead)
    {
        if (_coach == null || corner < 0 || corner >= _coach.Corners.Count) return;
        int i = _coach.Corners[corner].From;
        for (double t = 0; t < lead; i = _line!.Mod(i - 1)) t += _line!.StepM / Math.Max(_coach.PlannedMs(i), 3);
        FastLap.Place(_sim.Vehicle, _line!, i, 0.95 * _coach.PlannedMs(i));
        Moved();
    }
}
