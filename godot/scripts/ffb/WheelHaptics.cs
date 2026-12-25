using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Threading;
using SDL;
using static SDL.SDL3;

namespace Mx5Racing.Ffb;

/// <summary>
/// The wheel's force-feedback motor through SDL 3 (ppy.SDL3-CS, MIT; SDL zlib). Haptics only: Godot keeps reading
/// the wheel's axes and buttons through its own built-in SDL (investigation 2026-12-18, DECISIONS proposal).
/// Two effects run for the whole session: a constant force (the physics torque) and a damper (firmware, comfort).
///
/// Safety (stage 1 item 7):
///  - every SDL call is under one lock; levels are clamped to ±1 here as a last line;
///  - a watchdog thread zeroes both effects if no update arrives for <see cref="WatchdogMs"/> (main thread stalled);
///  - process exit and unhandled exceptions close every open device (effects stopped, level 0);
///  - repeated send failures close the device (unplugged); the caller may reopen, starting again from zero.
/// </summary>
public sealed unsafe class WheelHaptics : IDisposable
{
    public const int WatchdogMs = 150;
    private static readonly List<WheelHaptics> Open_ = new();
    private static bool _hooks;

    private readonly object _lock = new();
    private SDL_Joystick* _joy;
    private SDL_Haptic* _hap;
    private SDL_HapticEffectID _constId = (SDL_HapticEffectID)(-1), _damperId = (SDL_HapticEffectID)(-1);
    private SDL_HapticEffect _const, _damper;
    private bool _sdlInit;
    private long _lastSend;
    private short _lastLevel;
    private ushort _lastDamper;
    private int _failures;
    private bool _hasStatus;
    private Thread? _watchdog;
    private volatile bool _stopWatchdog;

    public bool IsOpen { get { lock (_lock) return _hap != null; } }
    public string Status { get; private set; } = "not opened";
    public string DeviceName { get; private set; } = "";
    public bool HasDamper { get; private set; }
    public int WatchdogTrips { get; private set; }

    /// <summary>Opens the first joystick with this USB vendor/product id as a haptic device. All forces start at zero.</summary>
    public bool Open(ushort vendor, ushort product)
    {
        lock (_lock)
        {
            if (_hap != null) return true;
            if (!_sdlInit)
            {
                // Keep this second SDL away from other controllers Godot is reading (HIDAPI drivers send init
                // reports; RawInput registration is per process). The wheel is a DirectInput device.
                SDL_SetHint("SDL_JOYSTICK_HIDAPI", "0");
                SDL_SetHint("SDL_JOYSTICK_RAWINPUT", "0");
                SDL_SetHint("SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS", "1");
                if (!SDL_Init(SDL_InitFlags.SDL_INIT_JOYSTICK | SDL_InitFlags.SDL_INIT_HAPTIC))
                {
                    Status = "SDL init failed: " + SDL_GetError();
                    return false;
                }
                _sdlInit = true;
            }
            SDL_UpdateJoysticks();
            using (var js = SDL_GetJoysticks())
            {
                for (int i = 0; js != null && i < js.Count; i++)
                    if (SDL_GetJoystickVendorForID(js[i]) == vendor && SDL_GetJoystickProductForID(js[i]) == product)
                    {
                        _joy = SDL_OpenJoystick(js[i]);
                        break;
                    }
            }
            if (_joy == null) { Status = $"wheel {vendor:X4}:{product:X4} not found"; return false; }
            _hap = SDL_OpenHapticFromJoystick(_joy);
            if (_hap == null) { Status = "haptic open failed: " + SDL_GetError(); CloseLocked(); return false; }
            DeviceName = SDL_GetHapticName(_hap) ?? "";
            uint f = SDL_GetHapticFeatures(_hap);
            if ((f & SDL_HAPTIC_CONSTANT) == 0) { Status = "wheel has no constant-force effect"; CloseLocked(); return false; }
            if ((f & SDL_HAPTIC_GAIN) != 0) SDL_SetHapticGain(_hap, 100);
            if ((f & SDL_HAPTIC_AUTOCENTER) != 0) SDL_SetHapticAutocenter(_hap, 0);

            _const = default;
            _const.type = (SDL_HapticEffectType)SDL_HAPTIC_CONSTANT;
            _const.constant.type = _const.type;
            _const.constant.direction.type = (SDL_HapticDirectionType)SDL_HAPTIC_STEERING_AXIS;
            _const.constant.length = SDL_HAPTIC_INFINITY;
            _const.constant.level = 0;
            fixed (SDL_HapticEffect* p = &_const) _constId = SDL_CreateHapticEffect(_hap, p);
            if ((int)_constId < 0 || !SDL_RunHapticEffect(_hap, _constId, 1))
            {
                Status = "constant effect failed: " + SDL_GetError();
                CloseLocked();
                return false;
            }

            HasDamper = (f & SDL_HAPTIC_DAMPER) != 0;
            if (HasDamper)
            {
                _damper = default;
                _damper.type = (SDL_HapticEffectType)SDL_HAPTIC_DAMPER;
                _damper.condition.type = _damper.type;
                _damper.condition.direction.type = (SDL_HapticDirectionType)SDL_HAPTIC_STEERING_AXIS;
                _damper.condition.length = SDL_HAPTIC_INFINITY;
                _damper.condition.right_sat[0] = 0xFFFF;
                _damper.condition.left_sat[0] = 0xFFFF;
                fixed (SDL_HapticEffect* p = &_damper) _damperId = SDL_CreateHapticEffect(_hap, p);
                HasDamper = (int)_damperId >= 0 && SDL_RunHapticEffect(_hap, _damperId, 1);
            }
            _hasStatus = (f & SDL_HAPTIC_STATUS) != 0;
            _lastLevel = 0; _lastDamper = 0; _failures = 0;
            _lastSend = Stopwatch.GetTimestamp();
            Status = $"open: {DeviceName}" + (HasDamper ? "" : " (no damper effect)");
            lock (Open_) { Open_.Add(this); InstallHooks(); }
            _stopWatchdog = false;
            _watchdog = new Thread(WatchdogLoop) { IsBackground = true, Name = "FFB watchdog" };
            _watchdog.Start();
            return true;
        }
    }

    /// <summary>Sends one command. <paramref name="level"/>: −1..1 of device maximum in SDL's sign;
    /// <paramref name="damper"/>: 0..1. Returns false if the device is not open or the call failed.</summary>
    public bool Send(double level, double damper)
    {
        lock (_lock)
        {
            if (_hap == null) return false;
            if (!double.IsFinite(level)) level = 0;
            if (!double.IsFinite(damper)) damper = 0;
            short l = (short)Math.Round(Math.Clamp(level, -1, 1) * 32767);
            bool ok = true;
            if (l != _lastLevel)
            {
                _const.constant.level = l;
                fixed (SDL_HapticEffect* p = &_const) ok = SDL_UpdateHapticEffect(_hap, _constId, p);
                if (ok) _lastLevel = l;
            }
            ushort d = (ushort)Math.Round(Math.Clamp(damper, 0, 1) * 32767);
            if (HasDamper && Math.Abs(d - _lastDamper) > 160) // ~0.5 % steps: no USB traffic for nothing
            {
                _damper.condition.right_coeff[0] = (short)d;
                _damper.condition.left_coeff[0] = (short)d;
                fixed (SDL_HapticEffect* p = &_damper)
                    if (SDL_UpdateHapticEffect(_hap, _damperId, p)) _lastDamper = d; else ok = false;
            }
            _lastSend = Stopwatch.GetTimestamp();
            if (ok) _failures = 0;
            else if (++_failures >= 10)
            {
                Status = "lost (send failed: " + SDL_GetError() + ")";
                CloseLocked();
            }
            return ok;
        }
    }

    /// <summary>Both effects to zero now (the effects stay running).</summary>
    public void Zero()
    {
        lock (_lock) ZeroLocked();
    }

    private void ZeroLocked()
    {
        if (_hap == null) return;
        _const.constant.level = 0;
        fixed (SDL_HapticEffect* p = &_const) SDL_UpdateHapticEffect(_hap, _constId, p);
        _lastLevel = 0;
        if (HasDamper)
        {
            _damper.condition.right_coeff[0] = 0;
            _damper.condition.left_coeff[0] = 0;
            fixed (SDL_HapticEffect* p = &_damper) SDL_UpdateHapticEffect(_hap, _damperId, p);
            _lastDamper = 0;
        }
    }

    /// <summary>
    /// Is the constant-force effect still playing on the wheel? null = not open or the driver cannot say.
    /// Updates to a stopped effect still succeed, so <see cref="Send"/> alone cannot notice that the wheel dropped it.
    /// </summary>
    public bool? EffectRunning()
    {
        lock (_lock) return _hap == null || !_hasStatus ? null : (bool)SDL_GetHapticEffectStatus(_hap, _constId);
    }

    private void WatchdogLoop()
    {
        while (!_stopWatchdog)
        {
            Thread.Sleep(20);
            lock (_lock)
            {
                if (_hap == null) return;
                if ((_lastLevel != 0 || _lastDamper != 0) && Stopwatch.GetElapsedTime(_lastSend).TotalMilliseconds > WatchdogMs)
                {
                    ZeroLocked();
                    WatchdogTrips++;
                }
            }
        }
    }

    /// <summary>Zero, stop and destroy the effects, close the device. Safe to call repeatedly.</summary>
    public void Close()
    {
        lock (_lock) CloseLocked();
        _watchdog?.Join(200);
    }

    private void CloseLocked()
    {
        _stopWatchdog = true;
        if (_hap != null)
        {
            ZeroLocked();
            SDL_StopHapticEffects(_hap);
            if ((int)_constId >= 0) SDL_DestroyHapticEffect(_hap, _constId);
            if ((int)_damperId >= 0) SDL_DestroyHapticEffect(_hap, _damperId);
            SDL_CloseHaptic(_hap);
            _hap = null;
        }
        _constId = _damperId = (SDL_HapticEffectID)(-1);
        if (_joy != null) { SDL_CloseJoystick(_joy); _joy = null; }
        lock (Open_) Open_.Remove(this);
    }

    public void Dispose()
    {
        Close();
        lock (_lock)
        {
            if (_sdlInit) { SDL_QuitSubSystem(SDL_InitFlags.SDL_INIT_JOYSTICK | SDL_InitFlags.SDL_INIT_HAPTIC); _sdlInit = false; }
        }
    }

    private static void InstallHooks()
    {
        if (_hooks) return;
        _hooks = true;
        AppDomain.CurrentDomain.ProcessExit += (_, _) => CloseAll();
        AppDomain.CurrentDomain.UnhandledException += (_, _) => CloseAll();
    }

    /// <summary>Closes every open wheel (exit and crash paths).</summary>
    public static void CloseAll()
    {
        WheelHaptics[] all;
        lock (Open_) all = Open_.ToArray();
        foreach (var w in all) { try { w.Close(); } catch { /* exiting */ } }
    }
}
