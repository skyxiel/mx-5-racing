using System;
using System.Diagnostics;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows;
using Mx5Launcher.Core;

namespace Mx5Launcher;

public partial class App : Application
{
    const string AfterUpdate = "--updated";
    Mutex? _onlyOne;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        _onlyOne = new Mutex(true, "MX-5-Racing-Launcher", out bool first);
        if (!first)
        {
            BringOtherToFront();
            Shutdown();
            return;
        }
        string exe = Process.GetCurrentProcess().MainModule!.FileName;
        SelfUpdate.CleanUp(exe);
        var options = new LauncherOptions
        {
            Exe = exe,
            // A launcher that has just replaced itself does not look again, so a wrong release cannot make it loop.
            UpdateSelf = !e.Args.Contains(AfterUpdate),
            Restart = () =>
            {
                _onlyOne.Dispose();
                Process.Start(exe, AfterUpdate);
                Shutdown();
            },
        };
        new MainWindow(options).Show();
    }

    static void BringOtherToFront()
    {
        IntPtr window = FindWindow(null, Mx5Launcher.MainWindow.WindowTitle);
        if (window == IntPtr.Zero) return;
        ShowWindow(window, 9); // SW_RESTORE
        SetForegroundWindow(window);
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string? type, string title);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr window, int how);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr window);
}
