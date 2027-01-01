using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Mx5.Sim.Ffb;

/// <summary>
/// Driver's force-feedback and wheel settings (comfort/hardware choices, not vehicle data). Defaults live in
/// <c>config/ffb/ffb_defaults.json</c>; the driver's copy is saved to the Godot user folder
/// (<c>user://ffb_settings.json</c>). Every default is ASSUMED (comfort starting point), none is car data.
/// Sign convention of the output: + = push the rim clockwise (to the right), same as the input layer's steering.
/// </summary>
public sealed class FfbSettings
{
    public const int CurrentVersion = 2;
    /// <summary>Format of the file. 1 (or none) = before ADR-180: the force had the wrong sign and one fixed scale for all cars.</summary>
    [JsonPropertyName("version")] public double Version { get; set; } = CurrentVersion;
    /// <summary>Master switch. Off = the wheel is never driven.</summary>
    [JsonPropertyName("enabled")] public bool Enabled { get; set; } = true;
    /// <summary>Overall strength multiplier, 0..2. At 1 the car's hardest cornering uses the whole wheel; above 1 it clips.</summary>
    [JsonPropertyName("strength")] public double Strength { get; set; } = 0.8;
    /// <summary>Scale the force to the car in use (see <see cref="CarTrim"/>). Off = <see cref="FullScaleNm"/> for every car.</summary>
    [JsonPropertyName("auto_scale")] public bool AutoScale { get; set; } = true;
    /// <summary>Per car: what the Auto button measured, as a share of the estimate for that car. No entry = 1.</summary>
    [JsonPropertyName("car_trim")] public Dictionary<string, double> CarTrim { get; set; } = new();
    /// <summary>Straight line from car torque to wheel torque. Off lifts small forces and squeezes large ones: for gear and belt wheels.</summary>
    [JsonPropertyName("linear")] public bool Linear { get; set; } = false;
    /// <summary>Lighter wheel when the car stands or crawls.</summary>
    [JsonPropertyName("soften_parked")] public bool SoftenParked { get; set; } = true;
    /// <summary>The direction check has seen the wheel turn the way it was pushed.</summary>
    [JsonPropertyName("direction_checked")] public bool DirectionChecked { get; set; } = false;
    /// <summary>Car steering-wheel torque that gives 100 % device output at strength 1, when <see cref="AutoScale"/> is off. [N m]</summary>
    [JsonPropertyName("full_scale_nm")] public double FullScaleNm { get; set; } = 20.0;
    /// <summary>Device damper (wheel firmware), fraction of the device's maximum coefficient, 0..1.</summary>
    [JsonPropertyName("damping")] public double Damping { get; set; } = 0.15;
    /// <summary>Drag against quick turning that grows with road speed: keeps the wheel from swinging by itself, 0..2.</summary>
    [JsonPropertyName("steadiness")] public double Steadiness { get; set; } = 1.0;
    /// <summary>Gain on the physics torque above <see cref="RoadDetailSplitHz"/>, 0..1 (1 = unfiltered physics).</summary>
    [JsonPropertyName("road_detail")] public double RoadDetail { get; set; } = 1.0;
    /// <summary>Split frequency of the road-detail filter (one-pole low-pass). [Hz]</summary>
    [JsonPropertyName("road_detail_split_hz")] public double RoadDetailSplitHz { get; set; } = 10.0;
    /// <summary>Minimum force: output offset that overcomes the wheel's own friction near centre, 0..0.3.</summary>
    [JsonPropertyName("min_force")] public double MinForce { get; set; } = 0.04;
    /// <summary>Hard torque cap, fraction of the device maximum, 0..1. Nothing above this is ever sent.</summary>
    [JsonPropertyName("max_output")] public double MaxOutput { get; set; } = 1.0;
    /// <summary>Flip the output if the wheel pushes the wrong way (the direction check sets it).</summary>
    [JsonPropertyName("invert")] public bool Invert { get; set; } = false;
    /// <summary>Physical rotation of the wheel lock to lock, as set in the wheel's driver. [deg]</summary>
    [JsonPropertyName("wheel_rotation_deg")] public double WheelRotationDeg { get; set; } = 900;
    /// <summary>Time to ramp the force in from zero. [s]</summary>
    [JsonPropertyName("ramp_in_s")] public double RampInS { get; set; } = 1.0;
    /// <summary>Time to fade the force out to zero (pause, reset, focus loss). [s]</summary>
    [JsonPropertyName("fade_out_s")] public double FadeOutS { get; set; } = 0.25;
    /// <summary>Rim angle past the car's lock at which the end-stop reaches the cap. [deg]</summary>
    [JsonPropertyName("end_stop_deg")] public double EndStopDeg { get; set; } = 10;

    private static readonly JsonSerializerOptions Json = new() { WriteIndented = true, ReadCommentHandling = JsonCommentHandling.Skip, AllowTrailingCommas = true };

    /// <summary>Copy with every value clamped to its allowed range (a hand-edited file cannot ask for more than the cap).</summary>
    public FfbSettings Sanitised() => new()
    {
        Enabled = Enabled,
        Strength = Clamp(Strength, 0, 2, 0.8),
        AutoScale = AutoScale,
        CarTrim = (CarTrim ?? new()).Where(t => double.IsFinite(t.Value)).ToDictionary(t => t.Key, t => Math.Clamp(t.Value, 0.3, 3)),
        Linear = Linear,
        SoftenParked = SoftenParked,
        DirectionChecked = DirectionChecked,
        FullScaleNm = Clamp(FullScaleNm, 0.5, 100, 20),
        Damping = Clamp(Damping, 0, 1, 0.15),
        Steadiness = Clamp(Steadiness, 0, 2, 1),
        RoadDetail = Clamp(RoadDetail, 0, 1, 1),
        RoadDetailSplitHz = Clamp(RoadDetailSplitHz, 1, 60, 10),
        MinForce = Clamp(MinForce, 0, 0.3, 0.04),
        MaxOutput = Clamp(MaxOutput, 0, 1, 1),
        Invert = Invert,
        WheelRotationDeg = Clamp(WheelRotationDeg, 90, 2520, 900),
        RampInS = Clamp(RampInS, 0.2, 10, 1),
        FadeOutS = Clamp(FadeOutS, 0.05, 2, 0.25),
        EndStopDeg = Clamp(EndStopDeg, 1, 90, 10),
    };

    private static double Clamp(double v, double lo, double hi, double fallback) => double.IsFinite(v) ? Math.Clamp(v, lo, hi) : fallback;

    public string ToJson() => JsonSerializer.Serialize(this, Json);

    public static FfbSettings FromJson(string text)
    {
        var s = JsonSerializer.Deserialize<FfbSettings>(text, Json) ?? new FfbSettings();
        using var d = JsonDocument.Parse(text, new JsonDocumentOptions { CommentHandling = JsonCommentHandling.Skip, AllowTrailingCommas = true });
        int version = d.RootElement.TryGetProperty("version", out var v) && v.TryGetDouble(out double n) ? (int)n : 1;
        // Old strengths and caps were chosen against a force that pushed the wrong way, so they mean nothing now. An old
        // "invert" undid that wrong sign, which the code itself does now: it goes back to off as well.
        if (version < 2) s = new FfbSettings { Enabled = s.Enabled, WheelRotationDeg = s.WheelRotationDeg };
        return s.Sanitised();
    }

    /// <summary>Loads the user file if it exists, else the defaults file, else built-in defaults. Never throws.</summary>
    public static FfbSettings Load(string? userPath, string? defaultsPath, out string source)
    {
        foreach (var (p, name) in new[] { (userPath, "user"), (userPath is null ? null : userPath + ".bak", "backup"), (defaultsPath, "defaults") })
        {
            try
            {
                if (p != null && File.Exists(p)) { source = $"{name}: {p}"; return FromJson(File.ReadAllText(p)); }
            }
            catch (Exception e) { source = $"{name} unreadable ({e.Message})"; }
        }
        source = "built-in";
        return new FfbSettings();
    }

    public void Save(string path)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        string tmp = path + ".tmp";      // never leave a half-written file
        File.WriteAllText(tmp, Sanitised().ToJson());
        if (File.Exists(path)) File.Copy(path, path + ".bak", overwrite: true);
        File.Move(tmp, path, overwrite: true);
    }
}
