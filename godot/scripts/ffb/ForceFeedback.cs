using System;
using System.Diagnostics;
using Godot;
using Mx5.Sim.Ffb;

namespace Mx5Racing.Ffb;

/// <summary>
/// Force feedback for the drive test (PROJECT_BRIEF stage 1). Physics torque in, wheel command out.
///
/// Timing: <see cref="OnSimTick"/> is called by SimVehicleAdapter straight after each 240 Hz sim tick, so the
/// command leaves in the same call that computed the tyre forces (no render-frame delay). Latency from the end of
/// the tick to the command being issued, and the wall-clock interval between commands, are measured and logged.
///
/// Safety: ramps in from zero; fades to zero on pause, reset, window focus loss, no device, disabled; silence on
/// quit and crash (WheelHaptics hooks); hard cap in <see cref="FfbSettings.MaxOutput"/>; watchdog in WheelHaptics.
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
    private const double TestPushS = 0.6, TestPushLevel = 0.08;

    private FfbSettings _settings = new();
    private FfbProcessor _proc = new(new FfbSettings());
    private readonly WheelHaptics _wheel = new();
    private readonly LatencyStats _latency = new(), _interval = new();
    private readonly float[] _history = new float[HistoryTicks], _requested = new float[HistoryTicks];
    private readonly bool[] _clipHist = new bool[HistoryTicks];
    private int _head;
    private long _lastSendTs;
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

    public static string UserPath => ProjectSettings.GlobalizePath("user://ffb_settings.json");
    public static string DefaultsPath => ProjectSettings.GlobalizePath("res://config/ffb/ffb_defaults.json");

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
    /// (0 = none); <paramref name="tickEndTimestamp"/>: Stopwatch timestamp taken when the tick finished.
    /// </summary>
    public void OnSimTick(double rimTorqueNm, double rimAngleRightRad, double carLockRad, long tickEndTimestamp)
    {
        _simTicks++;
        _lastTorque = rimTorqueNm; _lastAngle = rimAngleRightRad; _lastLock = carLockRad;
        StepAndSend(1.0 / Engine.PhysicsTicksPerSecond, true, tickEndTimestamp);
    }

    public override void _PhysicsProcess(double delta)
    {
        // No sim tick this physics frame (paused, loading, scene without sim): keep stepping with the last torque
        // so the safety fade still runs and the watchdog sees updates.
        if (_seenTicks == _simTicks) StepAndSend(delta, false, 0);
        _seenTicks = _simTicks;
        if (_deviceAllowed && !_wheel.IsOpen && _settings.Enabled)
        {
            _reopenTimer -= delta;
            if (_reopenTimer <= 0) { _reopenTimer = ReopenIntervalS; TryOpen(); }
        }
        KeepEffectAlive(delta);
        _logTimer += delta;
        if (_logTimer >= 10 && _latency.Count > 0)
        {
            _logTimer = 0;
            GD.Print("FFB latency " + LatencyText());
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
        if (!_wheel.IsOpen || _paused || !_focused) return;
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

    private void StepAndSend(double dt, bool simTicked, long tickEndTs)
    {
        bool allow = simTicked && !Paused && _focused && _wheel.IsOpen && _testTimer <= 0;
        var o = _proc.Step(_lastTorque, _lastAngle, _lastLock, dt, allow);
        double cmd = o.Command;
        if (_testTimer > 0)
        {
            // Owner-started direction test: a gentle half-sine push, independent of the physics.
            _testTimer -= dt;
            cmd = _testDir * Math.Min(TestPushLevel, _settings.MaxOutput) * Math.Sin(Math.PI * Math.Clamp(1 - _testTimer / TestPushS, 0, 1));
            if (_settings.Invert) cmd = -cmd;
        }
        Command = cmd;
        Requested = o.Requested;
        _history[_head] = (float)cmd;
        _requested[_head] = (float)o.Requested;
        _clipHist[_head] = o.Clipped && o.Gain > 0;
        _head = (_head + 1) % HistoryTicks;
        if (!_wheel.IsOpen) return;
        _wheel.Send(_zeroOnly ? 0 : cmd, _zeroOnly ? 0 : o.Damper);
        long now = Stopwatch.GetTimestamp();
        if (simTicked && tickEndTs != 0)
        {
            _latency.Add(Stopwatch.GetElapsedTime(tickEndTs, now).TotalMilliseconds);
            if (_lastSendTs != 0) _interval.Add(Stopwatch.GetElapsedTime(_lastSendTs, now).TotalMilliseconds);
            _lastSendTs = now;
        }
    }

    // ------------------------------------------------------------ safety --

    /// <summary>Car reset: drop to zero now, hold, then ramp in again.</summary>
    public void NotifyReset() => _proc.Silence(ResetHoldS);

    public override void _Notification(int what)
    {
        if (what == NotificationApplicationFocusOut) _focused = false;
        else if (what == NotificationApplicationFocusIn) { _focused = true; _resumed = true; }
        else if (what == NotificationWMCloseRequest || what == NotificationPredelete) Shutdown();
    }

    public override void _ExitTree() => Shutdown();

    private void Shutdown()
    {
        if (_latency.Count > 0) GD.Print("FFB latency at exit " + LatencyText());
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

    public string LatencyText() =>
        $"tick end -> command issued: {_latency}; interval between commands: {_interval}" + (_wheel.WatchdogTrips > 0 ? $"; watchdog trips {_wheel.WatchdogTrips}" : "");

    public void ResetLatencyStats() { _latency.Clear(); _interval.Clear(); }

    /// <summary>Gentle direction test started by the owner from the settings panel: +1 = push right, −1 = left.</summary>
    public void TestPush(int direction)
    {
        if (!_wheel.IsOpen) return;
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
        _settings = FfbSettings.Load(null, DefaultsPath, out _);
        _proc.ApplySettings(_settings);
    }
}
