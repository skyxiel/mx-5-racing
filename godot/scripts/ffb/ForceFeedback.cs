using System;
using Godot;
using Mx5.Sim.Ffb;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;

namespace Mx5Racing.Ffb;

/// <summary>
/// Force feedback for the drive test (PROJECT_BRIEF stage 1). Physics torque in, wheel command out.
///
/// Timing (ADR-180): <see cref="OnSimTick"/> is called by SimVehicleAdapter straight after each 240 Hz sim tick and queues the
/// command. The ticks come in one bunch per drawn frame, so a steady thread in WheelHaptics plays them back evenly, about one
/// frame later (<see cref="FfbPlayout"/>). The interval between commands and that delay are measured and logged.
///
/// Scale: each car's own peak torque fills the wheel, from an estimate or, after the Auto button, from what was driven.
///
/// Safety: ramps in from zero; fades to zero on pause, reset, window focus loss, no device, disabled; silence on
/// quit and crash (WheelHaptics hooks); hard cap in <see cref="FfbSettings.MaxOutput"/>; the queue fades out if the game hangs.
/// Never opens the device in --selftest, --headless or with --no-ffb (nobody holds the wheel then).
/// </summary>
public partial class ForceFeedback : Node
{
    // TMX in PC mode (owner's wheel). Other wheels: change here or add a setting when needed.
    public const ushort WheelVendor = 0x044F, WheelProduct = 0xB67F;
    public const int HistoryTicks = 960; // 4 s at 240 Hz
    private const double ReopenIntervalS = 2.0;
    private const double CheckIntervalS = 0.5, MinRestartGapS = 5.0;
    private const double ResetHoldS = 0.4;
    private const double TestPushS = 0.6, TestPushLevel = 0.15;
    // Direction check: push harder and harder until the rim has clearly moved, then let go.
    // Until that check has been done a wrong sign is possible: gentle, whatever the strength says.
    private const double UncheckedShare = 0.5;
    private const double CheckS = 2.0, CheckLevel = 0.5, CheckMovedDeg = 6;

    private FfbSettings _settings = new();
    private FfbProcessor _proc = new(new FfbSettings());
    private readonly WheelHaptics _wheel = new();
    private readonly float[] _history = new float[HistoryTicks], _requested = new float[HistoryTicks];
    private readonly bool[] _clipHist = new bool[HistoryTicks];
    private int _head;
    private readonly FfbAutoScale _auto = new();
    private CarSpec? _car;
    private string _carKey = "";
    private double _carEstimate, _lastSpeed;
    private double _checkLeft, _checkFrom;
    private bool _deviceAllowed;
    private bool _focused = true;
    private bool _paused, _resumed, _sawRunning;
    private double _checkTimer, _sinceRestart;
    private int _dropouts;
    private double _reopenTimer;
    private ulong _simTicks, _seenTicks;
    private double _lastTorque, _lastAngle, _lastLock;
    private double _testTimer, _testDir;
    private double _logTimer;
    /// <summary>--ffb-zero: open the wheel and run the whole path, but every command and damper sent is 0 (diagnostic).</summary>
    private bool _zeroOnly;

    public string SettingsSource { get; private set; } = "";
    /// <summary>Set by the scene when the game is paused (the sim does not tick then).</summary>
    public bool Paused
    {
        get => _paused;
        set { if (_paused && !value) _resumed = true; _paused = value; }
    }
    public double Command { get; private set; }
    public double Requested { get; private set; }
    public double Gain => _proc.Gain;
    public double LastTorqueNm => _lastTorque;
    public bool DeviceOpen => _wheel.IsOpen;
    public string DeviceStatus => _deviceAllowed ? _wheel.Status + (_zeroOnly ? " [--ffb-zero: sending 0 only]" : "") : "off (" + _offReason + ")";
    private string _offReason = "";
    public double WheelRotationDeg => _settings.WheelRotationDeg;
    public double MaxOutput => _settings.MaxOutput;
    /// <summary>Torque at the car's wheel that fills the player's wheel at strength 1. [N m]</summary>
    public double ScaleNm => _proc.ScaleNm;
    /// <summary>0..1: driving done of what the Auto button needs.</summary>
    public double AutoProgress => _auto.Progress;
    /// <summary>What the direction check found, for the settings screen.</summary>
    public string CheckResult { get; private set; } = "";
    public bool Checking => _checkLeft > 0;
    public bool NeedsCheck => _wheel.IsOpen && !_settings.DirectionChecked;

    public static string UserPath => ProjectSettings.GlobalizePath("user://ffb_settings.json");
    public static string DefaultsPath => DataPaths.At("res://config/ffb/ffb_defaults.json");

    public override void _Ready()
    {
        ProcessMode = ProcessModeEnum.Always;
        bool selftest = Array.IndexOf(OS.GetCmdlineUserArgs(), "--selftest") >= 0;
        // The self-test checks the repository defaults, never the driver's saved file.
        _settings = FfbSettings.Load(selftest ? null : UserPath, DefaultsPath, out var src);
        SettingsSource = src;
        _proc = new FfbProcessor(_settings);
        var args = OS.GetCmdlineUserArgs();
        if (Array.IndexOf(args, "--selftest") >= 0) _offReason = "self-test";
        else if (Array.IndexOf(args, "--no-ffb") >= 0) _offReason = "--no-ffb";
        else if (DisplayServer.GetName() == "headless") _offReason = "headless";
        _deviceAllowed = _offReason == "";
        _zeroOnly = Array.IndexOf(args, "--ffb-zero") >= 0;
        if (_deviceAllowed) TryOpen();
        GD.Print($"FFB: settings from {SettingsSource}; device {DeviceStatus}");
    }

    private void TryOpen()
    {
        if (!_settings.Enabled) return;
        string before = _wheel.Status;
        if (_wheel.Open(WheelVendor, WheelProduct)) _proc.Silence(0.2); // always start from zero and ramp in
        if (_wheel.Status != before) GD.Print("FFB device: " + _wheel.Status);
    }

    /// <summary>
    /// Called right after the sim tick. <paramref name="rimTorqueNm"/>: physics torque at the car's wheel (ISO, + = CCW);
    /// <paramref name="rimAngleRightRad"/>: rim angle, + = right; <paramref name="carLockRad"/>: car lock for the end stop
    /// (0 = none); <paramref name="speedMs"/>: the car's speed.
    /// </summary>
    public void OnSimTick(double rimTorqueNm, double rimAngleRightRad, double carLockRad, double speedMs)
    {
        _simTicks++;
        _lastSpeed = speedMs;
        _auto.Add(rimTorqueNm, speedMs, 1.0 / Engine.PhysicsTicksPerSecond);
        _lastTorque = rimTorqueNm; _lastAngle = rimAngleRightRad; _lastLock = carLockRad;
        StepAndSend(1.0 / Engine.PhysicsTicksPerSecond, true);
    }

    /// <summary>The car whose torque comes next: the force is scaled to it. <paramref name="key"/>: its database path, whose name keeps the Auto result.</summary>
    public void UseCar(CarSpec car, string key)
    {
        if (ReferenceEquals(car, _car)) return;
        _car = car;
        _carKey = System.IO.Path.GetFileNameWithoutExtension(key);
        _carEstimate = SteeringTorque.PeakEstimate(car);
        _auto.Clear();
        ScaleToCar();
    }

    private void ScaleToCar() => _proc.CarScaleNm = _carEstimate * (_settings.CarTrim.TryGetValue(_carKey, out double t) ? t : 1);

    /// <summary>The Auto button: takes the scale from the driving done since this car was chosen. Returns what to tell the player.</summary>
    public string AutoFromDriving()
    {
        double peak = _auto.PeakNm();
        if (peak <= 0 || _carEstimate <= 0) return $"Drive a few hard laps first ({100 * _auto.Progress:F0} % done).";
        _settings.CarTrim[_carKey] = Math.Clamp(peak / _carEstimate, 0.3, 3);
        _settings.AutoScale = true;
        ScaleToCar();
        return $"Set for this car: its hardest cornering is {_proc.CarScaleNm:F0} N m.";
    }

    public override void _PhysicsProcess(double delta)
    {
        // No sim tick this physics frame (paused, loading, scene without sim): keep stepping with the last torque
        // so the safety fade still runs and the watchdog sees updates.
        if (_seenTicks == _simTicks) StepAndSend(delta, false);
        _seenTicks = _simTicks;
        if (_deviceAllowed && !_wheel.IsOpen && _settings.Enabled)
        {
            _reopenTimer -= delta;
            if (_reopenTimer <= 0) { _reopenTimer = ReopenIntervalS; TryOpen(); }
        }
        KeepEffectAlive(delta);
        WatchCheck();
        _logTimer += delta;
        if (_logTimer >= 10 && _wheel.IsOpen)
        {
            _logTimer = 0;
            GD.Print("FFB " + LatencyText());
            GD.Print($"FFB state: command {Command:0.00}, wheel effect running: {_wheel.EffectRunning()?.ToString() ?? "unknown"}, dropouts {_dropouts}");
        }
    }

    /// <summary>
    /// The wheel or Windows can stop the effect without any send failing; the force then stayed off until the game was
    /// restarted. Reopen the wheel (which resets it) after every pause or focus loss, and when the effect is found
    /// stopped while driving. Opening always starts from zero and ramps in.
    /// </summary>
    private void KeepEffectAlive(double delta)
    {
        _sinceRestart += delta;
        if (!_wheel.IsOpen || _paused || !_focused || _checkLeft > 0) return;
        if (_resumed) { _resumed = false; RestartWheel(); return; }
        _checkTimer += delta;
        if (_checkTimer < CheckIntervalS) return;
        _checkTimer = 0;
        bool? running = _wheel.EffectRunning();
        if (running == true) _sawRunning = true;
        // Only trust "stopped" from a driver that has said "running" since the last open.
        else if (running == false && _sawRunning && _sinceRestart >= MinRestartGapS)
        {
            _dropouts++;
            GD.Print($"FFB dropout {_dropouts} at {Time.GetTimeStringFromSystem()}: the wheel stopped the force (command {Command:0.00}); restarting it");
            RestartWheel();
        }
    }

    private void RestartWheel()
    {
        _sinceRestart = 0; _checkTimer = 0; _sawRunning = false;
        _wheel.Close();
        TryOpen();
    }

    private void StepAndSend(double dt, bool simTicked)
    {
        bool allow = simTicked && !Paused && _focused && _wheel.IsOpen && _testTimer <= 0 && _checkLeft <= 0;
        var o = _proc.Step(_lastTorque, _lastAngle, _lastLock, dt, allow, _lastSpeed);
        double cmd = o.Command;
        if (!_settings.DirectionChecked) cmd *= UncheckedShare;
        if (_testTimer > 0)
        {
            // Owner-started direction test: a gentle half-sine push, independent of the physics.
            _testTimer -= dt;
            cmd = _testDir * Math.Min(TestPushLevel, _settings.MaxOutput) * Math.Sin(Math.PI * Math.Clamp(1 - _testTimer / TestPushS, 0, 1));
            if (_settings.Invert) cmd = -cmd;
        }
        if (_checkLeft > 0)
        {
            _checkLeft -= dt;
            cmd = CheckLevel * Math.Clamp(1 - _checkLeft / CheckS, 0, 1);   // to the right, as the wheel itself sees it
        }
        Command = cmd;
        Requested = o.Requested;
        _history[_head] = (float)cmd;
        _requested[_head] = (float)o.Requested;
        _clipHist[_head] = o.Clipped && o.Gain > 0;
        _head = (_head + 1) % HistoryTicks;
        if (_wheel.IsOpen) _wheel.Queue.Push(_zeroOnly ? 0 : cmd, _zeroOnly ? 0 : o.Damper, WheelHaptics.Now());
    }

    /// <summary>
    /// Finds out which way this wheel turns when it is pushed, and sets "invert" to match. Started by the player, hands off the
    /// rim: a force that grows to half the wheel's strength over 2 s and stops as soon as the rim has moved 6 degrees.
    /// </summary>
    public void CheckDirection()
    {
        if (!_wheel.IsOpen || _checkLeft > 0) return;
        _testTimer = 0;
        _checkFrom = _wheel.RimPosition();
        _checkLeft = CheckS;
        CheckResult = "Hands off: the wheel is about to turn a little.";
    }

    private void WatchCheck()
    {
        if (CheckResult == "" || !CheckResult.StartsWith("Hands off")) return;
        double moved = (_wheel.RimPosition() - _checkFrom) * _settings.WheelRotationDeg / 2;
        bool clear = Math.Abs(moved) >= CheckMovedDeg;
        if (!clear && _checkLeft > 0 && _wheel.IsOpen) return;
        _checkLeft = 0;
        _wheel.Zero();
        if (!clear) { CheckResult = "The wheel did not turn. Is it switched on, and were your hands off it?"; return; }
        bool was = _settings.Invert;
        _settings.Invert = moved < 0;
        _settings.DirectionChecked = true;
        _proc.ApplySettings(_settings);
        SaveSettings();
        CheckResult = was == _settings.Invert ? "The direction is right." : "The direction was wrong. It is put right now.";
    }

    // ------------------------------------------------------------ safety --

    /// <summary>Car reset: drop to zero now, hold, then ramp in again.</summary>
    public void NotifyReset() { _proc.Silence(ResetHoldS); if (_checkLeft <= 0) _wheel.Queue.Flush(); }

    public override void _Notification(int what)
    {
        if (what == NotificationApplicationFocusOut) { _focused = false; _checkLeft = 0; }
        else if (what == NotificationApplicationFocusIn) { _focused = true; _resumed = true; }
        else if (what == NotificationWMCloseRequest || what == NotificationPredelete) Shutdown();
    }

    public override void _ExitTree() => Shutdown();

    private void Shutdown()
    {
        if (_wheel.IsOpen) GD.Print("FFB at exit: " + LatencyText());
        _wheel.Close();
    }

    // ---------------------------------------------------------- HUD / UI --

    /// <summary>Last 4 s of the command sent (oldest first), fraction of device maximum, + = right.</summary>
    public float[] GetHistory() => Unroll(_history);
    public float[] GetRequestedHistory() => Unroll(_requested);

    private float[] Unroll(float[] src)
    {
        var o = new float[HistoryTicks];
        for (int i = 0; i < HistoryTicks; i++) o[i] = src[(_head + i) % HistoryTicks];
        return o;
    }

    /// <summary>Share of the last 0.5 s in which the cap cut the command.</summary>
    public double ClipFraction()
    {
        int n = 120, c = 0;
        for (int i = 1; i <= n; i++) if (_clipHist[(_head - i + HistoryTicks) % HistoryTicks]) c++;
        return (double)c / n;
    }

    public string LatencyText() => _wheel.TimingText();

    public void ResetLatencyStats() => _wheel.ClearTiming();

    /// <summary>Gentle direction test started by the owner from the settings panel: +1 = push right, −1 = left.</summary>
    public void TestPush(int direction)
    {
        if (!_wheel.IsOpen || _checkLeft > 0) return;
        _testDir = Math.Sign(direction);
        _testTimer = TestPushS;
    }

    public Godot.Collections.Dictionary GetSettings() =>
        (Godot.Collections.Dictionary)Json.ParseString(_settings.ToJson());

    /// <summary>Changes one setting (JSON key) at once; call <see cref="SaveSettings"/> to keep it.</summary>
    public void SetSetting(string key, Variant value)
    {
        var d = GetSettings();
        d[key] = value;
        _settings = FfbSettings.FromJson(Json.Stringify(d));
        _proc.ApplySettings(_settings);
        if (!_settings.Enabled) _wheel.Zero();
    }

    public void SaveSettings() => _settings.Save(UserPath);

    public void RestoreDefaults()
    {
        bool invert = _settings.Invert, known = _settings.DirectionChecked;   // a fact about the wheel, not a taste
        _settings = FfbSettings.Load(null, DefaultsPath, out _);
        if (known) { _settings.Invert = invert; _settings.DirectionChecked = true; }
        _proc.ApplySettings(_settings);
        ScaleToCar();
    }
}
