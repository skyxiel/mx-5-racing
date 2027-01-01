using System;
using System.Diagnostics;
using Godot;
using Mx5.Sim;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Road;

namespace Mx5Racing;

/// <summary>
/// Thin adapter between Godot and the C# physics library in <c>sim/</c> (ADR-030).
///
/// The ONLY place where ISO 8855 (x forward, y left, z up; doubles) meets Godot (X right, Y up, -Z forward;
/// floats). Axis map M (PHYSICS_MODEL §1.3, C19): (x_g, y_g, z_g) = (-y_iso, z_iso, -x_iso); rotations
/// R_g = M R Mᵀ. Steering sign flip (C20): VehicleControls.steering +1 = clockwise (right) → ISO steer_cmd = −steering.
/// The adapter does no dynamics: it copies controls in, calls <see cref="Vehicle.Tick"/>, copies state out.
///
/// Called from GDScript (drive_test.gd) once per Godot physics tick; Godot's physics rate must equal
/// <see cref="TickRateHz"/> (set in project.godot).
/// </summary>
public partial class SimVehicleAdapter : Node
{
    /// <summary>Auto clutch (driver aid, PHYSICS_MODEL §4.3 engine/gearbox): on by default from config/sim/sim_settings.json.</summary>
    [Export] public bool AutoClutch { get; set; } = true;

    private Vehicle? _vehicle;
    private readonly double[] _spinAngle = new double[4];
    private readonly double[] _travel = new double[4];

    /// <summary>GDScript property names, made once: a plain string would make a new StringName on every tick.</summary>
    private static class Names
    {
        public static readonly StringName Steering = "steering", Throttle = "throttle", Brake = "brake", Clutch = "clutch", Handbrake = "handbrake",
            Position = "position", Orientation = "orientation", Velocity = "velocity", Speed = "speed", EngineRpm = "engine_rpm", Gear = "gear",
            WheelSpinAngle = "wheel_spin_angle", SuspensionTravel = "suspension_travel", SteeringAngle = "steering_angle", SimTime = "sim_time";
    }

    public Vehicle Vehicle => _vehicle ?? throw new InvalidOperationException("SimVehicleAdapter.Setup() not called");
    public int TickRateHz => SimInfo.TickRateHz;
    /// <summary>Number of TEST-VALUE parameters in use (shown on the HUD banner).</summary>
    public int TestValueCount => Vehicle.Spec.TestValuesUsed.Length;
    public string LoadError { get; private set; } = "";
    public double WheelbaseM => Vehicle.Spec.WheelbaseM;
    public double SteerLockRad => Vehicle.Spec.RoadWheelLockRad;
    /// <summary>The car's steering-wheel lock each side, δ_H,lock (DB steering.steering_wheel_lock_each_side, ASSUMED). [deg]</summary>
    public double SteeringWheelLockDeg => Vehicle.Spec.SteeringWheelLockRad * 180 / Math.PI;

    /// <summary>Force feedback to drive after each tick (null = none, e.g. the self-test's extra cars).</summary>
    public Ffb.ForceFeedback? Ffb { get; set; }
    private readonly Mx5.Sim.Ffb.SteerSmoother _steerSmoother = new();
    /// <summary>
    /// True when the steering comes from a real wheel (profile "wheel"): VehicleControls.steering is then the rim
    /// position as a fraction of the wheel's half rotation, and is mapped 1:1 in angle to the car's steering wheel:
    ///   rim angle θ = s · rotation/2,  steer_cmd = −clamp(θ / δ_H,lock, −1, 1)   (steering.md §9, KL-013).
    /// False (keyboard, pad): steer_cmd = −s, full input = full lock.
    /// </summary>
    public bool WheelMapping { get; set; }
    /// <summary>Wheel rotation lock to lock used by <see cref="WheelMapping"/> (from the FFB settings when present). [deg]</summary>
    public double WheelRotationDeg { get; set; } = 900;
    /// <summary>Last ISO steer_cmd given to the sim (−1..1, + = left).</summary>
    public double LastSteerCmd { get; private set; }

    public override void _Ready() => Setup();

    // >>> ui-menus (godot-developer, 2026-12-19): adapter accessors for the garage and HUD (flagged; no dynamics change)
    private string _groundKind = "", _groundPath = "";

    /// <summary>The car's rev limit (DB engine.rev_limit) for the HUD's rpm scale and shift lights. [rev/min]</summary>
    public double RevLimitRpm => Vehicle.Spec.Engine.RevLimitRadS * Units.RadSToRpm;

    /// <summary>Garage: replaces the Vehicle with one built from <paramref name="spec"/> (the sim has no live part swap,
    /// docs/GARAGE.md) and re-attaches the same ground and surfaces. The car must be reset afterwards (ResetCar).</summary>
    public bool UseSpec(CarSpec spec)
    {
        try
        {
            var settings = _vehicle?.Settings ?? SimSettings.LoadDefault(DataPaths.Root);
            _vehicle = new Vehicle(spec, settings, SimInfo.TickRateHz, Substeps) { Fuel = _tank };
            _vehicle.AutoClutch = AutoClutch;
            _table = null; // re-check the surface table against the new tyre
            MakeConditions();
            FitDamage();
            return _groundKind switch
            {
                "field" => UseHeightfield(_groundPath),
                "road" => UseRoad(_groundPath),
                _ => true,
            };
        }
        catch (Exception e)
        {
            LoadError = e.Message;
            GD.PushError("SimVehicleAdapter.UseSpec: " + e.Message);
            return false;
        }
    }
    // <<< ui-menus

    /// <summary>Inner physics steps per tick. Rivals in a race use fewer (ADR-062). Set before Setup.</summary>
    public int Substeps { get; set; } = SimInfo.SubstepsPerTick;

    /// <summary>Loads CarSpec and settings from the repo (idempotent). Returns false and sets <see cref="LoadError"/> on failure.</summary>
    public bool Setup()
    {
        if (_vehicle != null) return true;
        try
        {
            string root = DataPaths.Root;
            var settings = SimSettings.LoadDefault(root);
            _vehicle = new Vehicle(CarSpec.LoadDefault(root), settings, SimInfo.TickRateHz, Substeps);
            AutoClutch = settings.AutoClutchEnabledDefault;
            _vehicle.AutoClutch = AutoClutch;
            return true;
        }
        catch (Exception e)
        {
            LoadError = e.Message;
            GD.PushError("SimVehicleAdapter: " + e.Message);
            return false;
        }
    }

    // ---------------------------------------------------------------- axes --

    public static Vector3 IsoToGodot(Vec3 v) => new((float)-v.Y, (float)v.Z, (float)-v.X);
    public static Vec3 GodotToIso(Vector3 v) => new(-v.Z, -v.X, v.Y);

    /// <summary>R_g = M R Mᵀ, built column by column: column j of R_g is M·R·(Mᵀ e_j).</summary>
    public static Basis IsoToGodot(Mat3 r)
    {
        Vector3 Col(Vector3 eg) => IsoToGodot(r * GodotToIso(eg));
        return new Basis(Col(Vector3.Right), Col(Vector3.Up), Col(Vector3.Back));
    }

    // ---------------------------------------------------------------- road --

    private RoadSurface? _road;
    private HeightfieldGround? _field;
    private static readonly System.Collections.Generic.Dictionary<string, HeightfieldGround> FieldCache = new();

    /// <summary>Loads (once per path, shared by every adapter and the world builder) a drive-surface heightfield
    /// (<c>track/terrain/*_ground.json</c>, written by tools/track/build_vale_pg.py from the road data file).</summary>
    public static HeightfieldGround LoadHeightfield(string jsonPath)
    {
        string abs = DataPaths.At(jsonPath);
        lock (FieldCache)
        {
            if (!FieldCache.TryGetValue(abs, out var g)) FieldCache[abs] = g = HeightfieldGround.Load(abs);
            return g;
        }
    }

    /// <summary>Drive on a drive-surface heightfield (open map with a road network: Vale Proving Ground). The sim reads the
    /// heightfield bicubically (C1); the road meshes are built from the same heightfield, never read by the sim.</summary>
    public bool UseHeightfield(string jsonPath)
    {
        try
        {
            _field = LoadHeightfield(jsonPath);
            _road = null;
            _groundKind = "field"; _groundPath = jsonPath;   // ui-menus: for UseSpec
            Vehicle.Ground = _field;
            Vehicle.Surfaces = LoadSurfaceMap(jsonPath);
            _surfacesOff = null;
            return true;
        }
        catch (Exception e)
        {
            LoadError = e.Message;
            GD.PushError("SimVehicleAdapter.UseHeightfield: " + e.Message);
            return false;
        }
    }

    /// <summary>Ground height under a Godot-frame point (its Y ignored), in Godot Y; NaN when no heightfield is in use.</summary>
    public double FieldHeightAt(Vector3 p) => _field == null ? double.NaN : _field.HeightAt(-p.Z, -p.X);

    /// <summary>Raw surface id under a Godot-frame point (0 asphalt, 1 grass, 2 kerb, 3 concrete, 4 dirt); −1 without a heightfield.</summary>
    public int FieldSurfaceAt(Vector3 p) => _field == null ? -1 : _field.RawSurfaceAt(-p.Z, -p.X);

    /// <summary>Drive on the road surface from a track data file (res:// path of the .csv; the .json beside it).
    /// The SAME file the road mesh is built from: the sim never reads the mesh (PHYSICS_MODEL §4.4).</summary>
    public bool UseRoad(string csvPath)
    {
        try
        {
            _road = RoadSurface.Load(DataPaths.At(csvPath));
            _field = null;
            _groundKind = "road"; _groundPath = csvPath;     // ui-menus: for UseSpec
            Vehicle.Ground = _road;
            Vehicle.Surfaces = RoadSurfaces(_road, DataPaths.At(csvPath));
            _surfacesOff = null;
            return true;
        }
        catch (Exception e)
        {
            LoadError = e.Message;
            GD.PushError("SimVehicleAdapter.UseRoad: " + e.Message);
            return false;
        }
    }

    /// <summary>Flat ground plane (set at the next reset to the spawn height).</summary>
    public void UseFlat()
    {
        _road = null;
        _field = null;
        _groundKind = "";                                   // ui-menus: for UseSpec
        Vehicle.Surfaces = null;
        _surfacesOff = null;
        Vehicle.GroundHeightM = 0;
    }

    /// <summary>Surface layer for a heightfield drive surface (dirt-physics hook, KL-036): the 1 m surface map
    /// written beside the ground file (`*_ground.json` → `*_surface_map.json`), read by the dirt session's
    /// GridSurfaceProvider. Null (every surface drives like asphalt, as before) when the map or table is missing.</summary>
    Mx5.Sim.Surface.SurfaceLayer? LoadSurfaceMap(string groundJson)
    {
        string g = DataPaths.At(groundJson);
        string map = g.EndsWith("_ground.json") ? g[..^"_ground.json".Length] + "_surface_map.json" : "";
        if (map == "" || !System.IO.File.Exists(map)) return null;
        try
        {
            var table = SurfaceTable();
            var warnings = new System.Collections.Generic.List<string>();
            var grid = Mx5.Sim.Surface.GridSurfaceProvider.Load(map, table, warnings);
            foreach (var w in warnings) GD.PushWarning("surface map: " + w);
            var layer = new Mx5.Sim.Surface.SurfaceLayer(table, grid) { Wear = LoadTrailWear(groundJson) };
            layer.ValidateWear(Vehicle.Tyre);
            return layer;
        }
        catch (Exception e)
        {
            GD.PushWarning("SimVehicleAdapter: surface map not used: " + e.Message);
            return null;
        }
    }

    private static readonly System.Collections.Generic.Dictionary<string, Mx5.Sim.Surface.TrailWear?> WearCache = new();

    /// <summary>Ruts and patchy grip of the map's dirt trails (ADR-054), from the same road file the trails are drawn from; null
    /// when the map has none. Shared with the map builder, so the ruts you see are the ruts you drive in.</summary>
    public static Mx5.Sim.Surface.TrailWear? LoadTrailWear(string groundJson)
    {
        string g = DataPaths.At(groundJson).Replace('\\', '/');
        string roads = g.EndsWith("_ground.json") ? g[..^"_ground.json".Length].Replace("/track/terrain/", "/track/geometry/") + "_roads.csv" : "";
        if (roads == "" || !System.IO.File.Exists(roads)) return null;
        lock (WearCache)
        {
            if (!WearCache.TryGetValue(roads, out var w))
                WearCache[roads] = w = Mx5.Sim.Surface.TrailWear.FromRoads(roads, Mx5.Sim.Surface.TrailWearParams.LoadDefault(DataPaths.Root));
            return w;
        }
    }

    /// <summary>Tarmac area beside a single-road track (the mini map's test pad), Godot x and z; empty = none. Set before UseRoad.</summary>
    public Rect2 PadArea { get; set; }

    // >>> weather and tyre condition (ADR-053, PHYSICS_MODEL §7.17)
    double _wetness, _airC = 20;
    string _tyreTemp = "off", _tyreFront = "", _tyreRear = "";
    bool _conditions;
    Mx5.Sim.Tyres.TyreConditionData? _conditionData;
    Mx5.Sim.Tyres.TyreConditionData ConditionData => _conditionData ??= Mx5.Sim.Tyres.TyreConditionData.LoadDefault(DataPaths.Root);

    /// <summary>Weather and tyre temperatures ("warm", "cold" or "off") for this drive. Call before the ground is loaded.</summary>
    public void SetWeather(double wetness, double airC, string tyreTemp)
    {
        _wetness = Math.Clamp(wetness, 0, 1); _airC = airC; _tyreTemp = tyreTemp; _conditions = true;
        _table = null;
        MakeConditions();
    }

    static readonly Mx5.Sim.Surface.SurfaceTable?[] WetSteps = new Mx5.Sim.Surface.SurfaceTable?[21];

    /// <summary>The road gets wetter or dries while driving. Grass, dirt and gravel follow in steps of 5 %, checked by a test
    /// (WeatherWearTests.EveryStepOfWetnessSuitsTheTyre).</summary>
    public void SetWetness(double wetness) => SetWetness(wetness, wetness);

    /// <summary>line: wetness of the racing line, when <see cref="SetDryLine"/> has told where that is.</summary>
    public void SetWetness(double wetness, double line)
    {
        _wetness = Math.Clamp(wetness, 0, 1);
        if (_vehicle == null) return;
        _vehicle.Conditions?.SetWetness(_wetness, line);
        int k = (int)Math.Round(_wetness * 20);
        if (_vehicle.Surfaces is { } layer)
            layer.Table = WetSteps[k] ??= Mx5.Sim.Surface.SurfaceTable.LoadDefault(DataPaths.Root).Wet(k / 20.0, ConditionData.WetGravelMu);
    }

    Mx5.Sim.Race.RaceLine? _dryLine;
    /// <summary>The circuit whose racing line dries first (its csv). Slow the first time per circuit.</summary>
    public void SetDryLine(string csv)
    {
        _dryLine = RaceGrid.LineFor(csv);
        if (_vehicle?.Conditions is { } c) c.DryLine = _dryLine;
    }

    TrackHeat? _heat;
    /// <summary>Warmth of the ground on this map (ADR-230); null = as warm as the air. Acts only with tyre temperatures on.</summary>
    public void SetHeat(TrackHeat? heat)
    {
        _heat = heat;
        if (_vehicle?.Conditions is { } c) c.Heat = heat?.Model;
    }
    /// <summary>Temperature of the ground under the tyres, mean of the four. [deg C]</summary>
    public double RoadHere() => _vehicle?.Conditions is { } c ? (c.RoadC[0] + c.RoadC[1] + c.RoadC[2] + c.RoadC[3]) / 4 : 0;
    public double AirHere() => _vehicle?.Conditions?.AirC ?? 0;

    Mx5.Sim.Race.Puddles? _water;
    /// <summary>The circuit whose puddles this car meets when the road is wet enough (its csv).</summary>
    public void SetPuddles(string csv)
    {
        _water = RaceGrid.PuddlesFor(csv);
        if (_vehicle?.Conditions is { } c) c.Water = _water;
    }
    /// <summary>Deepest water under a tyre now. [mm]</summary>
    public double WaterHere() => _vehicle?.Conditions is { } c ? 1000 * Math.Max(Math.Max(c.WaterM[0], c.WaterM[1]), Math.Max(c.WaterM[2], c.WaterM[3])) : 0;

    /// <summary>Changes the tyres without rebuilding the car: a set from GarageBridge.TyreSets. Until the next car or tyre from the garage.</summary>
    public void FitSet(Godot.Collections.Dictionary set)
    {
        using var _ = set;
        if (_vehicle?.Conditions is { } c)
            c.Fit(set["front"].AsString(), set["rear"].AsString(), set["dry_front"].AsDouble(), set["dry_rear"].AsDouble());
    }

    /// <summary>Wetness under the tyres, mean of the four.</summary>
    public double WetnessHere() => _vehicle?.Conditions is { } c ? (c.WheelWetness[0] + c.WheelWetness[1] + c.WheelWetness[2] + c.WheelWetness[3]) / 4 : 0;

    public double WetnessNow() => _vehicle?.Conditions?.Wetness ?? 0;

    double _wearRate;
    /// <summary>0 = tyres do not wear, 1 = real, more = faster.</summary>
    public void SetWearRate(double rate)
    {
        _wearRate = Math.Max(rate, 0);
        if (_vehicle?.Conditions is { } c) c.WearRate = _wearRate;
    }
    public bool TyresWear => _wearRate > 0 && _vehicle?.Conditions != null;
    public void FitNewTyres() => _vehicle?.Conditions?.FitNew();
    /// <summary>Wear of the most worn tyre, 0 new .. 1 worn out.</summary>
    public double WorstWear() => _vehicle?.Conditions is { } c ? c.WorstWorn : 0;

    /// <summary>Where the least evenly worn tyre is worn most and what spreads the wear; "" while they wear evenly.</summary>
    public string WearAdvice()
    {
        if (_vehicle?.Conditions is not { } c || _wearRate <= 0) return "";
        int wheel = -1; double most = 0.06;
        for (int i = 0; i < 4; i++)
        {
            double hi = Math.Max(c.WearAt(i, 0), Math.Max(c.WearAt(i, 1), c.WearAt(i, 2))), lo = Math.Min(c.WearAt(i, 0), Math.Min(c.WearAt(i, 1), c.WearAt(i, 2)));
            if (hi - lo > most) { most = hi - lo; wheel = i; }
        }
        if (wheel < 0) return "";
        string name = new[] { "front left", "front right", "rear left", "rear right" }[wheel];
        double a = c.WearAt(wheel, 0), m = c.WearAt(wheel, 1), b = c.WearAt(wheel, 2);
        return m > a && m > b ? $"The {name} tyre is worn most in the middle. Less pressure spreads the wear"
            : m < a && m < b && Math.Abs(a - b) < 0.5 * most ? $"The {name} tyre is worn most at both edges. More pressure spreads the wear"
            : b > a ? $"The {name} tyre is worn most on its outer edge. More negative camber spreads the wear"
            : $"The {name} tyre is worn most on its inner edge. Less negative camber spreads the wear";
    }

    /// <summary>Garage ids of the fitted tyres ("" = not known: the general entry); rear "" = same as front.</summary>
    public void SetTyres(string front, string rear)
    {
        _tyreFront = front; _tyreRear = rear;
        MakeConditions();
    }

    void MakeConditions()
    {
        if (_vehicle == null || !_conditions) return;
        var s = _vehicle.Spec;
        _vehicle.Conditions = new Mx5.Sim.Tyres.TyreConditions(ConditionData, _tyreFront, _tyreRear == "" ? null : _tyreRear,
            s.TyrePressureDeltaFrontPa, s.TyrePressureDeltaRearPa, _wetness, _airC, _tyreTemp != "off", _tyreTemp == "cold") { WearRate = _wearRate, DryLine = _dryLine, Water = _water, Heat = _heat?.Model };
    }

    /// <summary>Which entry of tyre_conditions.json the front tyres use ("" = none).</summary>
    public string TyreName() => _vehicle?.Conditions?.Compound(0).Id ?? "";

    /// <summary>For the HUD, per wheel (FL FR RL RR): [tread °C, pressure psi, -1 too cold .. +1 too hot, tread left 1 .. 0 or -1 without wear,
    /// and that of its left, middle and right part as seen from the driver]. Empty without the model.</summary>
    public Godot.Collections.Array TyreRows()
    {
        var rows = new Godot.Collections.Array();
        if (_vehicle?.Conditions is not { Thermal: true } c) return rows;
        for (int i = 0; i < 4; i++)
        {
            var k = c.Compound(i); double t = c.SurfaceC[i];
            double off = t < k.LowC ? (t - k.LowC) / 30 : t > k.HighC ? (t - k.HighC) / 30 : 0;
            rows.Add(new Godot.Collections.Array { t, c.PressurePa[i] / 6894.757293168, Math.Clamp(off, -1, 1), _wearRate > 0 ? Math.Max(0, 1 - c.Worn(i)) : -1,
                Left(i, i % 2 == 0 ? 2 : 0), Left(i, 1), Left(i, i % 2 == 0 ? 0 : 2) });
        }
        return rows;
        double Left(int wheel, int part) => _wearRate > 0 ? Math.Clamp(1 - c.WearAt(wheel, part), 0, 1) : 1;
    }
    // <<< weather and tyre condition

    static Mx5.Sim.Surface.SurfaceTable? _table;

    /// <summary>config/sim/surfaces.json, loaded once and checked against the tyre (throws on a bad table).</summary>
    Mx5.Sim.Surface.SurfaceTable SurfaceTable()
    {
        if (_table != null) return _table;
        var t = Mx5.Sim.Surface.SurfaceTable.LoadDefault(DataPaths.Root);
        if (_wetness > 0) t = t.Wet(_wetness, ConditionData.WetGravelMu);
        t.ValidateAgainst(Vehicle.Tyre);
        return _table = t;
    }

    /// <summary>Surface layer for a single-road track (dirt-physics hook, KL-036): on the road, the runs of the CSV's
    /// optional `surface` column (none → asphalt all round); off the road, a grass verge (the track files have no
    /// terrain surface map). Null when the table cannot be loaded (then everything drives like asphalt, as before).</summary>
    Mx5.Sim.Surface.SurfaceLayer? RoadSurfaces(RoadSurface road, string csvAbs)
    {
        try
        {
            var table = SurfaceTable();
            var segs = new System.Collections.Generic.List<(double, int)>();
            using (var rd = new System.IO.StreamReader(csvAbs))
            {
                var head = (rd.ReadLine() ?? "").Split(',');
                int iS = Array.IndexOf(head, "s_m"), iF = Array.IndexOf(head, "surface");
                if (iS >= 0 && iF >= 0)
                {
                    string? prev = null;
                    for (string? line = rd.ReadLine(); line != null; line = rd.ReadLine())
                    {
                        var c = line.Split(',');
                        if (c.Length <= Math.Max(iS, iF) || c[iF] == prev) continue;
                        prev = c[iF];
                        segs.Add((double.Parse(c[iS], System.Globalization.CultureInfo.InvariantCulture), table.IndexOf(prev)));
                    }
                }
            }
            // British circuits: gravel traps and tarmac run-off where the ground map draws them (ADR-057); grass everywhere on the others.
            string map = "res://track/terrain/" + System.IO.Path.GetFileNameWithoutExtension(csvAbs) + "_ground.json";
            string beside = csvAbs[..^4] + "_ground.json";      // a track from the track builder keeps its files together
            if (System.IO.File.Exists(beside)) map = beside;
            Mx5.Sim.Surface.ISurfaceProvider verge = TerrainBuilder.Verges(map, table) ?? new Mx5.Sim.Surface.UniformSurfaceProvider(table.IndexOf("grass"));
            if (PadArea.HasArea())   // ISO x = -z, y = -x
                verge = new Mx5.Sim.Surface.RectangleSurfaceProvider(-PadArea.End.Y, -PadArea.End.X, -PadArea.Position.Y, -PadArea.Position.X,
                    table.IndexOf("asphalt"), verge, table.TransitionWidthM);
            return new Mx5.Sim.Surface.SurfaceLayer(table,
                new Mx5.Sim.Surface.RoadSurfaceProvider(road, verge, table.TransitionWidthM, segs));
        }
        catch (Exception e)
        {
            GD.PushWarning("SimVehicleAdapter: road surfaces not used: " + e.Message);
            return null;
        }
    }

    Mx5.Sim.Surface.SurfaceLayer? _surfacesOff;

    /// <summary>True when the sim uses per-wheel ground surfaces. Setting false parks the layer (every surface drives
    /// like asphalt, the pre-ADR-033 behaviour; used by the self-test to prove asphalt is unchanged); true restores it.</summary>
    public bool SurfacesActive
    {
        get => Vehicle.Surfaces != null;
        set
        {
            if (!value && Vehicle.Surfaces != null) { _surfacesOff = Vehicle.Surfaces; Vehicle.Surfaces = null; }
            else if (value && Vehicle.Surfaces == null && _surfacesOff != null) { Vehicle.Surfaces = _surfacesOff; _surfacesOff = null; }
        }
    }

    /// <summary>Per wheel (FL, FR, RL, RR): name of the main surface under the tyre in the last substep ("" without a layer).</summary>
    public string[] WheelSurfaceNames()
    {
        var l = Vehicle.Surfaces;
        var r = new string[4];
        for (int i = 0; i < 4; i++) r[i] = l == null ? "" : l.Table[Vehicle.Diag.SurfaceMain[i]].Name;
        return r;
    }

    /// <summary>Per wheel: the surface's friction scale on the asphalt reference (1 on asphalt or without a layer).</summary>
    public double[] WheelMuScale() => (double[])Vehicle.Diag.SurfaceMuScale.Clone();

    /// <summary>Ground direction (up) under each wheel in the last substep (Godot frame).</summary>
    public Vector3[] GroundNormals()
    {
        var o = new Vector3[4];
        for (int i = 0; i < 4; i++)
        {
            var n = IsoToGodot(Vehicle.Diag.GroundNormal[i]);
            o[i] = n.LengthSquared() > 0.5f ? n.Normalized() : Vector3.Up;
        }
        return o;
    }

    /// <summary>Contact points used by the sim in the last substep (Godot frame): corner position with the sim's road height.</summary>
    public Vector3[] WheelContacts()
    {
        var v = Vehicle;
        var r = v.State.OrientationEB.ToMatrix();
        var o = new Vector3[4];
        for (int i = 0; i < 4; i++)
        {
            var p = v.State.PositionE + r * v.Spec.Corners[i].PositionB;
            o[i] = IsoToGodot(new Vec3(p.X, p.Y, v.Diag.GroundHeight[i]));
        }
        return o;
    }

    // ---------------------------------------------- display geometry (car model) --
    // Read-only accessors for the car model (godot/assets/car/mx5_car.gd); added by godot-developer 2026-12-18.

    /// <summary>Unloaded tyre radius (DB tyre.radius_unloaded). [m]</summary>
    public double UnloadedRadiusM => Vehicle.Spec.Tyre.UnloadedRadiusM;
    /// <summary>The same for the rear wheels, when they carry their own tyre. [m]</summary>
    public double UnloadedRadiusRearM => Vehicle.Spec.TyreAt(2).UnloadedRadiusM;
    /// <summary>Steering-wheel angle / road-wheel angle, constant (δ_H,lock / δ_lock; DB steering, ADR-032). [-]</summary>
    public double SteeringRatio => Vehicle.Spec.SteeringWheelLockRad / Vehicle.Spec.RoadWheelLockRad;

    /// <summary>Corner points r_i in the display body frame (Godot axes; origin = the VehicleState reference point,
    /// ground level midway between the axles at the design pose), FL, FR, RL, RR.</summary>
    public Vector3[] CornerPointsVisual()
    {
        var sp = Vehicle.Spec;
        var refB = new Vec3((sp.CgToFrontAxleM - sp.CgToRearAxleM) / 2, 0, -sp.CgHeightM);
        var o = new Vector3[4];
        for (int i = 0; i < 4; i++) o[i] = IsoToGodot(sp.Corners[i].PositionB - refB);
        return o;
    }

    /// <summary>Wheel centres as the sim's corner model places them (Godot world frame): corner point moved along body z
    /// by the suspension travel (compression − design compression) plus the unloaded radius. Used by the self-test to
    /// check that the drawn wheels follow the sim.</summary>
    public Vector3[] WheelCentres()
    {
        var v = Vehicle;
        var s = v.State;
        var r = s.OrientationEB.ToMatrix();
        var o = new Vector3[4];
        for (int i = 0; i < 4; i++)
        {
            var c = v.Spec.Corners[i];
            double travel = s.StepCount == 0 ? 0 : Math.Max(v.Diag.Compression[i], 0) - c.DesignCompressionM;
            o[i] = IsoToGodot(s.PositionE + r * (c.PositionB + new Vec3(0, 0, travel + v.Spec.TyreAt(i).UnloadedRadiusM)));
        }
        return o;
    }

    /// <summary>Surface id per wheel from the last substep (0 road, 1 off road).</summary>
    public int[] WheelSurfaces() => (int[])Vehicle.Diag.Surface.Clone();

    /// <summary>True if every state value is finite (self-test).</summary>
    public bool StateFinite()
    {
        var s = Vehicle.State;
        double sum = s.PositionE.X + s.PositionE.Y + s.PositionE.Z + s.VelocityE.Length + s.AngularVelocityB.Length + s.EngineSpeed;
        for (int i = 0; i < 4; i++) sum += s.WheelSpin[i] + s.SlipKappa[i] + s.SlipQ[i];
        return double.IsFinite(sum);
    }

    // ------------------------------------------------------------- control --

    /// <summary>Places the car at rest with the ground point midway between the axles at <paramref name="groundPoint"/>
    /// (Godot frame) and Godot yaw <paramref name="yaw"/> (rotation.y; equal to the ISO yaw, see T-AX-3). Starts in 1st.</summary>
    public void ResetCar(Vector3 groundPoint, float yaw)
    {
        var v = Vehicle;
        v.AutoClutch = AutoClutch;
        var g = GodotToIso(groundPoint);
        if (_road == null && _field == null) v.GroundHeightM = g.Z;
        double off = (v.Spec.CgToFrontAxleM - v.Spec.CgToRearAxleM) / 2; // ground point is this far ahead of the CG
        v.Reset(g.X - off * Math.Cos(yaw), g.Y - off * Math.Sin(yaw), yaw, 0, 1);
        Array.Clear(_spinAngle);
        ObstacleContactTicks = 0;
        ObstacleMaxImpactMs = 0;
        BodyGroundTicks = 0;
        ShellTicks = 0;
        Ffb?.NotifyReset();
    }

    /// <summary>This build has a handbrake that does something (0 torque = none fitted, or no data).</summary>
    public bool HasHandbrake => Vehicle.Spec.HandbrakeTorqueMaxNm > 0;

    /// <summary>One 240 Hz tick. <paramref name="controls"/> is a GDScript VehicleControls; <paramref name="shift"/> +1 up, −1 down, 0 none.</summary>
    /// <remarks>Lets go of the script object at the end (not the object itself, which the script still owns). Left to the garbage
    /// collector, thousands pile up, because driving makes no garbage (ADR-066), and the game can crash when it closes.</remarks>
    public void StepTick(GodotObject controls, int shift)
    {
        using var _ = controls;
        var v = Vehicle;
        v.AutoClutch = AutoClutch;
        double sIn = (double)controls.Get(Names.Steering);
        double lockRad = v.Spec.SteeringWheelLockRad;
        double rotation = Ffb?.WheelRotationDeg ?? WheelRotationDeg;
        if (WheelMapping) sIn = _steerSmoother.Step(sIn, Engine.GetProcessFrames());    // read once per frame, shared out over its ticks
        else _steerSmoother.Reset();
        double rimRight = WheelMapping ? sIn * rotation / 2 * Math.PI / 180 : sIn * lockRad;
        double steerCmd = WheelMapping ? -Math.Clamp(rimRight / lockRad, -1, 1) : -sIn;
        LastSteerCmd = steerCmd;
        var u = new DriverInputs
        {
            SteerCmd = steerCmd,
            Throttle = (double)controls.Get(Names.Throttle),
            Brake = (double)controls.Get(Names.Brake),
            Clutch = (double)controls.Get(Names.Clutch),
            // Handbrake lever [0, 1] (PHYSICS_MODEL §7.13). A car without a handbrake ignores it in the sim.
            Handbrake = controls.Get(Names.Handbrake) is { VariantType: Variant.Type.Float or Variant.Type.Int } hb ? Math.Clamp((double)hb, 0, 1) : 0,
            GearUp = shift > 0,
            GearDown = shift < 0,
        };
        v.Tick(u);
        ResolveGround();
        ResolveShell();
        if (Obstacles != null) ResolveObstacles();
        NoteHits();
        // FFB straight from the tick (tyre forces just computed), not from the render frame.
        Ffb?.UseCar(v.Spec, _bodyDb);
        Ffb?.OnSimTick(v.SteeringWheelTorqueTickMeanNm, rimRight, WheelMapping ? lockRad : 0, v.State.VelocityE.Length);
    }

    // >>> obstacle contact (godot-developer, map pass 2026-12-21; KL-044)
    /// <summary>Static obstacles of the current world, or null (no obstacle contact).</summary>
    public ObstacleField? Obstacles { get; set; }
    /// <summary>Ticks with an obstacle contact, and the largest closing speed seen [m/s] (HUD/self-test).</summary>
    public int ObstacleContactTicks { get; private set; }
    public double ObstacleMaxImpactMs { get; private set; }
    private const string CupDatabase = "config/vehicle/mx5_cup_2026.json";
    private string _bodyDb = CupDatabase;
    /// <summary>The database of the car in use: its length and width are the shape that hits things.</summary>
    public void UseBody(string database) { _bodyDb = database; _bodyHl = double.NaN; _drawn = _mirrors = null; _under = null; }
    private double _bodyHl = double.NaN, _bodyHw, _obsE, _obsMu;
    private readonly System.Collections.Generic.List<int> _near = [];

    /// <summary>Contact parameters and the body rectangle (parameter DB length_max/width_max_outer_rim, RR-001).</summary>
    /// <remarks>The road MX-5's database has neither. It has the Cup car's ND body, so it uses the Cup car's sizes (ASSUMED).</remarks>
    public static (double hl, double hw, double e, double mu, double trunkR, double hedgeHw) ObstacleParams(string database = CupDatabase)
    {
        string root = DataPaths.Root;
        using var db = System.Text.Json.JsonDocument.Parse(System.IO.File.ReadAllText(System.IO.Path.Combine(root, database)));
        var dm = db.RootElement.GetProperty("parameters").GetProperty("dimensions_mass");
        using var cup = System.Text.Json.JsonDocument.Parse(System.IO.File.ReadAllText(System.IO.Path.Combine(root, "config/vehicle/mx5_cup_2026.json")));
        var like = cup.RootElement.GetProperty("parameters").GetProperty("dimensions_mass");
        using var oc = System.Text.Json.JsonDocument.Parse(System.IO.File.ReadAllText(System.IO.Path.Combine(root, "config/world/obstacle_contact.json")));
        double V(System.Text.Json.JsonElement e, string k) => e.GetProperty(k).GetProperty("value").GetDouble();
        // The road car's file has no outside dimensions: it takes the Cup car's, the same body (ASSUMED, KL-096).
        double Size(string k) => V(dm.TryGetProperty(k, out _) ? dm : like, k);
        var o = oc.RootElement;
        return (Size("length_max") / 2, Size("width_max_outer_rim") / 2, V(o, "restitution"), V(o, "friction"),
                V(o, "tree_trunk_radius_m"), V(o, "hedge_half_width_m"));
    }

    /// <summary>
    /// Interim Godot-side obstacle contact (the sim has none yet; proposed sim interface in the map-pass report):
    /// after each tick, the car's plan rectangle is tested against <see cref="Obstacles"/>; on overlap the CG is pushed
    /// out along the contact normal and a planar rigid-body impulse (mass, yaw inertia Izz, restitution, Coulomb
    /// friction) removes the closing velocity at the contact point. No forces reach the tyres or suspension directly.
    /// </summary>
    public void ResolveObstacles()
    {
        var v = Vehicle;
        if (double.IsNaN(_bodyHl))
        {
            try { (_bodyHl, _bodyHw, _obsE, _obsMu, _, _) = ObstacleParams(_bodyDb); }
            catch (Exception e) { GD.PushError("obstacle contact disabled: " + e.Message); Obstacles = null; return; }
        }
        var st = v.State;
        var sp = v.Spec;
        Mat3 R = st.OrientationEB.ToMatrix();
        Vec3 f = R * Vec3.UnitX;
        double fl = Math.Sqrt(f.X * f.X + f.Y * f.Y);
        if (fl < 1e-6) return;
        double hx = f.X / fl, hy = f.Y / fl;
        var body = _drawn ?? (_bodyHl, _bodyHw, 0);
        double off = (sp.CgToFrontAxleM - sp.CgToRearAxleM) / 2;   // middle of the wheelbase ahead of the CG
        double gx = st.PositionE.X, gy = st.PositionE.Y;
        double cx = gx + off * hx, cy = gy + off * hy;
        Obstacles!.Query(cx, cy, body.Hl + 25.0, _near);
        for (int k = _near.Count - 1; k >= 0; k--)                                    // on the other level of a bridge
            if (Obstacles.Shapes[_near[k]] is var q && (st.PositionE.Z < q.Low || st.PositionE.Z > q.High)) _near.RemoveAt(k);
        if (_near.Count == 0) return;
        bool crash = v.Damage != null;
        if (crash)
        {
            CrashWalls();
            if (_mirrors == null || v.Damage!.Any || st.VelocityE.Length > MirrorMs) return;
            gx = st.PositionE.X; gy = st.PositionE.Y; cx = gx + off * hx; cy = gy + off * hy;
        }
        double m = v.MassKg, izz = sp.InertiaB.M22;
        bool hit = false;
        void Touch(in ObstacleField.Shape s, (double Hl, double Hw, double Ahead) c)
        {
            if (!ObstacleField.Contact(s, cx + c.Ahead * hx, cy + c.Ahead * hy, hx, hy, c.Hl, c.Hw, out double nx, out double ny, out double depth, out double px, out double py))
                return;
            hit = true;
            gx += nx * depth; gy += ny * depth; cx += nx * depth; cy += ny * depth;
            px += nx * depth; py += ny * depth;
            Vec3 wE = R * st.AngularVelocityB;
            double rx = px - gx, ry = py - gy;
            double vx = st.VelocityE.X - wE.Z * ry, vy = st.VelocityE.Y + wE.Z * rx;
            double vn = vx * nx + vy * ny;
            if (vn >= 0) return;
            ObstacleMaxImpactMs = Math.Max(ObstacleMaxImpactMs, -vn);
            double rn = rx * ny - ry * nx;
            double jn = -(1 + _obsE) * vn / (1 / m + rn * rn / izz);
            double tx = vx - vn * nx, ty = vy - vn * ny, vt = Math.Sqrt(tx * tx + ty * ty);
            double jx = jn * nx, jy = jn * ny;
            if (vt > 1e-6)
            {
                tx /= vt; ty /= vt;
                double rt = rx * ty - ry * tx;
                double jt = Math.Min(_obsMu * jn, vt / (1 / m + rt * rt / izz));
                jx -= jt * tx; jy -= jt * ty;
            }
            st.VelocityE = new Vec3(st.VelocityE.X + jx / m, st.VelocityE.Y + jy / m, st.VelocityE.Z);
            double dwz = (rx * jy - ry * jx) / izz;
            st.AngularVelocityB = st.AngularVelocityB + R.Transposed() * new Vec3(0, 0, dwz);
        }
        foreach (int id in _near)
        {
            var s = Obstacles.Shapes[id];
            if (!crash) Touch(s, body);
            if (s.Tall && _mirrors is { } m2) Touch(s, m2);
        }
        if (hit)
        {
            st.PositionE = new Vec3(gx, gy, st.PositionE.Z);
            ObstacleContactTicks++;
        }
    }
    // <<< obstacle contact

    /// <summary>Tick-mean steering torque of the last tick (ISO, + = CCW) [N m]: what the FFB receives.</summary>
    public double SteeringTorqueNm => Vehicle.SteeringWheelTorqueTickMeanNm;

    /// <summary>Ground point between the axles and orientation, Godot frame: what <see cref="FillState"/> gives as position and orientation.</summary>
    public (Vector3 P, Quaternion Q) Pose()
    {
        var s = Vehicle.State; var sp = Vehicle.Spec;
        var r = s.OrientationEB.ToMatrix();
        return (IsoToGodot(s.PositionE + r * new Vec3((sp.CgToFrontAxleM - sp.CgToRearAxleM) / 2, 0, -sp.CgHeightM)), IsoToGodot(r).GetRotationQuaternion());
    }

    /// <summary>Half the car's length and width in plan (parameter DB), for contact.</summary>
    public (double Length, double Width) BodyHalfSize()
    {
        var o = ObstacleParams(_bodyDb);
        return (o.hl, o.hw);
    }

    /// <summary>[half length, half width] of the body for scripts. [m]</summary>
    public double[] BodyHalf() { var (l, w) = BodyHalfSize(); return [l, w]; }

    /// <summary>Writes the display snapshot into a GDScript VehicleState (Godot frame, floats). Lap fields are left alone.</summary>
    /// <remarks>Lets go of the script object at the end (not the object itself, which the script still owns). Left to the garbage
    /// collector, thousands pile up, because driving makes no garbage (ADR-066), and the game can crash when it closes.</remarks>
    public void FillState(GodotObject state)
    {
        using var _ = state;
        Fill(state);
    }

    /// <summary>Brings the drawn wheels' angle and travel up to the sim's present step. In the air a wheel hangs no lower than its free spring lets it.</summary>
    private void TrackWheels()
    {
        var v = Vehicle; var s = v.State;
        for (int i = 0; i < 4; i++)
        {
            // WheelAngle is wrapped in the sim; accumulate the increment so the display angle stays unwrapped.
            double d = Math.IEEERemainder(s.WheelAngle[i] - _spinAngle[i] % (2 * Math.PI), 2 * Math.PI);
            _spinAngle[i] += d;
            _travel[i] = s.StepCount == 0 ? 0 : Math.Max(v.Diag.Compression[i], 0) - v.Spec.Corners[i].DesignCompressionM;
        }
    }

    /// <summary>As <see cref="FillState"/>, for a caller that still needs the object and lets go of it itself.</summary>
    internal void Fill(GodotObject state)
    {
        var v = Vehicle;
        var s = v.State;
        var r = s.OrientationEB.ToMatrix();
        double a = v.Spec.CgToFrontAxleM, b = v.Spec.CgToRearAxleM;
        // Body reference point = ground point midway between the axles at the design pose (vehicle_state.gd).
        var p = s.PositionE + r * new Vec3((a - b) / 2, 0, -v.Spec.CgHeightM);
        TrackWheels();
        // Godot copies both arrays into the state, so they can be used again.
        state.Set(Names.Position, IsoToGodot(p));
        state.Set(Names.Orientation, IsoToGodot(r).GetRotationQuaternion());
        state.Set(Names.Velocity, IsoToGodot(s.VelocityE));
        state.Set(Names.Speed, (float)s.VelocityE.Length);
        state.Set(Names.EngineRpm, (float)(s.EngineSpeed * Units.RadSToRpm));
        state.Set(Names.Gear, s.Gear);
        state.Set(Names.WheelSpinAngle, _spinAngle);
        state.Set(Names.SuspensionTravel, _travel);
        state.Set(Names.SteeringAngle, DrawnSteer);
        state.Set(Names.SimTime, (float)v.SimTimeS);
    }

    // ------------------------------------------------------- T-AX checks --

    /// <summary>T-AX-1..3 (PHYSICS_MODEL §5). Returns an empty string on pass, else the failures.</summary>
    public static string AxisSelfCheck()
    {
        var fails = new System.Collections.Generic.List<string>();
        var m = IsoToGodot(Mat3.Identity);
        if (!m.IsEqualApprox(Basis.Identity)) fails.Add("T-AX-1: M I Mᵀ != I");
        var mm = new Basis(IsoToGodot(Vec3.UnitX), IsoToGodot(Vec3.UnitY), IsoToGodot(Vec3.UnitZ));
        if (Math.Abs(mm.Determinant() - 1) > 1e-6) fails.Add($"T-AX-1: det M = {mm.Determinant()}");
        var rnd = new Random(7);
        for (int k = 0; k < 20; k++)
        {
            var v = new Vec3(rnd.NextDouble() - 0.5, rnd.NextDouble() - 0.5, rnd.NextDouble() - 0.5) * 100;
            var back = GodotToIso(IsoToGodot(v));
            if ((back - v).Length > 1e-4 * v.Length) fails.Add("T-AX-2: vector round trip"); // float precision at the boundary
            var q = Quat.FromEuler(rnd.NextDouble() * 6 - 3, rnd.NextDouble() - 0.5, rnd.NextDouble() - 0.5);
            var rg = IsoToGodot(q.ToMatrix());
            var w = IsoToGodot(q.ToMatrix() * v);
            if ((rg * IsoToGodot(v) - w).Length() > 1e-4f * (float)v.Length) fails.Add("T-AX-2: rotation round trip");
        }
        var yawed = IsoToGodot(Quat.FromAxisAngle(Vec3.UnitZ, 0.1).ToMatrix());
        if (Math.Abs(yawed.GetEuler().Y - 0.1f) > 1e-6f) fails.Add($"T-AX-3: yaw +0.1 → rotation.y {yawed.GetEuler().Y}");
        if (!IsoToGodot(Vec3.UnitX).IsEqualApprox(Vector3.Forward)) fails.Add("T-AX-3: ISO +x != Godot −Z");
        // Forward wheel spin = positive rotation about ISO +y (left) = rotation about Godot −X.
        if (!IsoToGodot(Vec3.UnitY).IsEqualApprox(Vector3.Left)) fails.Add("T-AX-3: ISO +y != Godot −X");
        return string.Join("; ", fails);
    }
}
