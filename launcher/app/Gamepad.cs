using System;
using System.Runtime.InteropServices;
using System.Windows.Threading;

namespace Mx5Launcher;

/// <summary>Watches Xbox controllers for the A button (XInput, part of Windows).</summary>
sealed class Gamepad
{
    const ushort ButtonA = 0x1000;

    readonly DispatcherTimer _timer;
    bool _held = true; // a button already down when the launcher opens does not count
    int _tick;

    public bool Connected { get; private set; }
    public event Action? ConnectionChanged, Pressed;

    public Gamepad()
    {
        _timer = new DispatcherTimer(TimeSpan.FromMilliseconds(40), DispatcherPriority.Input, (_, _) => Poll(), Dispatcher.CurrentDispatcher);
    }

    public void Stop() => _timer.Stop();

    void Poll()
    {
        // Asking for controllers that are not there is slow, so without one it is done once a second.
        if (!Connected && _tick++ % 25 != 0) return;
        bool any = false, down = false;
        for (uint i = 0; i < 4; i++)
        {
            if (XInputGetState(i, out var state) != 0) continue;
            any = true;
            down |= (state.Buttons & ButtonA) != 0;
        }
        if (any != Connected) { Connected = any; ConnectionChanged?.Invoke(); }
        bool pressed = down && !_held;
        _held = down;
        if (pressed) Pressed?.Invoke();
    }

    [StructLayout(LayoutKind.Sequential)]
    struct State
    {
        public uint Packet;
        public ushort Buttons;
        public byte LeftTrigger, RightTrigger;
        public short LeftX, LeftY, RightX, RightY;
    }

    [DllImport("xinput1_4.dll")] static extern uint XInputGetState(uint index, out State state);
}
