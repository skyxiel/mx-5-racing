using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows;
using Mx5Launcher.Core;

namespace Mx5Launcher;

/// <summary>Everything the window touches outside itself, so the tests can point it at a test server and folder.</summary>
public sealed class LauncherOptions
{
    public string FeedUrl = ReleaseFeed.GitHub;
    public string Root = GameLibrary.DefaultRoot;
    /// <summary>The launcher's own program file.</summary>
    public string Exe = "";
    public string Desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
    public string StartMenu = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
    public GameVersion Version = GameVersion.TryParse(Assembly.GetExecutingAssembly()
        .GetCustomAttribute<AssemblyInformationalVersionAttribute>()!.InformationalVersion)!;
    public bool UpdateSelf = true;
    public Action Restart = () => { };
    public Func<string, bool> Ask = text =>
        MessageBox.Show(text, "MX-5 Racing", MessageBoxButton.YesNo, MessageBoxImage.Question) == MessageBoxResult.Yes;
    public Func<string, Process> StartGame = exe =>
        Process.Start(new ProcessStartInfo(exe) { WorkingDirectory = Path.GetDirectoryName(exe)!, UseShellExecute = false })!;
}
