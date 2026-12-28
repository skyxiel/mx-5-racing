using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.ExceptionServices;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Mx5Launcher.Core;
using Xunit;

namespace Mx5Launcher.Tests;

/// <summary>Drives the real window against a test server. Saves pictures of it in the folder named by
/// MX5_LAUNCHER_SCREENSHOTS, if that is set.</summary>
public sealed class WindowTests : IDisposable
{
    readonly TestServer _server = new();
    readonly TempFolder _temp = new();
    readonly LauncherOptions _options;
    string? _started;
    int _questions;

    public WindowTests()
    {
        string Folder(string name) => Directory.CreateDirectory(Path.Combine(_temp.Path, name)).FullName;
        string exe = Path.Combine(Folder("Downloads"), ReleaseFeed.LauncherFile);
        File.Copy(typeof(MainWindow).Assembly.Location, exe);
        _options = new LauncherOptions
        {
            FeedUrl = _server.Feed, Root = Path.Combine(_temp.Path, "game"), Exe = exe,
            Desktop = Folder("Desktop"), StartMenu = Folder("Start menu"), UpdateSelf = false,
            Ask = _ => { _questions++; return true; },
            StartGame = path => { _started = path; return Run("exit 0"); },
        };
    }

    public void Dispose() { _server.Dispose(); _temp.Dispose(); }

    static Process Run(string command) =>
        Process.Start(new ProcessStartInfo("cmd.exe", "/c " + command) { UseShellExecute = false, CreateNoWindow = true })!;

    static string Notes
    {
        get
        {
            var dir = new DirectoryInfo(AppDomain.CurrentDomain.BaseDirectory);
            while (!File.Exists(Path.Combine(dir!.FullName, "CHANGELOG.md"))) dir = dir.Parent;
            string log = File.ReadAllText(Path.Combine(dir.FullName, "CHANGELOG.md")).Replace("\r", "");
            return Regex.Match(log, @"^## [^\n]*\n(.*?)(?=^## |\z)", RegexOptions.Multiline | RegexOptions.Singleline).Groups[1].Value;
        }
    }

    [Fact]
    public void InstallsFromNothingThenPlays() => InWindow(async w =>
    {
        await Until(w, "Install");
        Picture(w, "1-install");
        _server.Gate.Reset();
        Press(w, "Primary");
        await For(() => Text(w, "StatusText").StartsWith("Downloading"));
        Picture(w, "2-installing");
        Assert.Equal("Cancel", Find<Button>(w, "Secondary").Content);
        _server.Gate.Set();
        await Until(w, "Play");
        Picture(w, "3-ready");

        string home = Path.Combine(_options.Root, ReleaseFeed.LauncherFile);
        Assert.True(File.Exists(home));
        foreach (string folder in new[] { _options.Desktop, _options.StartMenu })
        {
            dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
            Assert.Equal(home, (string)shell.CreateShortcut(Path.Combine(folder, "MX-5 Racing.lnk")).TargetPath, ignoreCase: true);
        }
        Assert.Equal(0, _questions);

        bool closed = false;
        w.Closed += (_, _) => closed = true;
        Press(w, "Primary");
        await For(() => closed);
        Assert.EndsWith(Path.Combine("0.2.0-alpha", GameLibrary.GameExe), _started);
    }, () => _server.Publish("0.2.0-alpha", TestServer.GameZip("0.2.0-alpha", 3_000_000), Notes));

    [Fact]
    public void AsksBeforeReplacingAnotherShortcut() => InWindow(async w =>
    {
        await Until(w, "Install");
        Press(w, "Primary");
        await Until(w, "Play");
        Assert.Equal(1, _questions);
    }, () =>
    {
        _server.Publish("0.2.0", TestServer.GameZip("0.2.0"));
        dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
        dynamic old = shell.CreateShortcut(Path.Combine(_options.Desktop, "MX-5 Racing.lnk"));
        old.TargetPath = Path.Combine(Environment.SystemDirectory, "conhost.exe");
        old.Save();
    });

    [Fact]
    public void UpdatesByItselfAndTheOldVersionStaysPlayable() => InWindow(async w =>
    {
        await For(() => Text(w, "StatusText").StartsWith("Downloading"));
        Assert.Equal("Play 0.2.0-alpha now", Find<Button>(w, "Secondary").Content);
        Picture(w, "4-updating");
        _server.Gate.Set();
        await Until(w, "Play");
        Assert.Equal("Version 0.3.0-alpha", Text(w, "VersionText"));
    }, () =>
    {
        InstallNow("0.2.0-alpha");
        _server.Publish("0.3.0-alpha", TestServer.GameZip("0.3.0-alpha", 3_000_000), Notes);
        _server.Gate.Reset();
    });

    [Fact]
    public void WaitsForAPressWhenAutomaticUpdatesAreOff() => InWindow(async w =>
    {
        await Until(w, "Update");
        Picture(w, "5-update-by-hand");
        Assert.Equal("Version 0.2.0", Text(w, "VersionText"));
        Press(w, "Primary");
        await Until(w, "Play");
        Assert.Equal("Version 0.3.0", Text(w, "VersionText"));
    }, () =>
    {
        InstallNow("0.2.0");
        new LauncherSettings { UpdateAutomatically = false }.Save(_options.Root);
        _server.Publish("0.3.0", TestServer.GameZip("0.3.0"), Notes);
    });

    [Fact]
    public void PlaysWithoutInternet() => InWindow(async w =>
    {
        await Until(w, "Play");
        Assert.Contains("You can still play", Text(w, "StatusText"));
        Picture(w, "6-offline");
    }, () => { InstallNow("0.2.0"); _options.FeedUrl = "http://localhost:1/"; });

    [Fact]
    public void SaysSoWhenNothingIsPublishedYet() => InWindow(async w =>
    {
        await Until(w, "Check again");
        Picture(w, "7-nothing-yet");
    }, () => { });

    [Fact]
    public void SaysSoWhenTheGameBreaks() => InWindow(async w =>
    {
        await Until(w, "Play");
        Press(w, "Primary");
        await For(() => Text(w, "StatusText").StartsWith("The game closed straight away"));
        Assert.True(Find<Button>(w, "Primary").IsEnabled);
    }, () => { InstallNow("0.2.0"); _options.StartGame = _ => Run("exit 3"); });

    [Fact]
    public void AVersionBeingPlayedIsNotRemoved()
    {
        InstallNow("0.2.0");
        var library = new GameLibrary(_options.Root, new Downloader(Downloader.CreateClient()));
        string exe = library.ExeOf(GameVersion.TryParse("0.2.0")!);
        // A real program running from that folder.
        File.Copy(Path.Combine(Environment.SystemDirectory, "ping.exe"), exe, true);
        using var game = Process.Start(new ProcessStartInfo(exe, "-n 60 127.0.0.1") { UseShellExecute = false, CreateNoWindow = true })!;
        try
        {
            InstallNow("0.3.0");
            Assert.False(game.HasExited);
            Assert.Equal("0.3.0", library.Installed!.ToString());
            Assert.True(File.Exists(exe));
        }
        finally { game.Kill(); game.WaitForExit(); }
        library.CleanUp();
        Assert.False(File.Exists(exe));
    }

    // ---------------------------------------------------------------- tools

    void InstallNow(string version)
    {
        var release = _server.Publish(version, TestServer.GameZip(version));
        new GameLibrary(_options.Root, new Downloader(Downloader.CreateClient()))
            .InstallAsync(release, null, CancellationToken.None).GetAwaiter().GetResult();
    }

    /// <summary>Runs a test on a thread of its own with a message loop, as WPF needs.</summary>
    void InWindow(Func<MainWindow, Task> test, Action prepare)
    {
        prepare();
        Exception? failure = null;
        var thread = new Thread(() =>
        {
            SynchronizationContext.SetSynchronizationContext(new DispatcherSynchronizationContext());
            var window = new MainWindow(_options);
            window.Show();
            async void Go()
            {
                try { await test(window); }
                catch (Exception e) { failure = e; }
                finally { window.Close(); Dispatcher.CurrentDispatcher.BeginInvokeShutdown(DispatcherPriority.Background); }
            }
            Go();
            Dispatcher.Run();
        });
        thread.SetApartmentState(ApartmentState.STA);
        thread.Start();
        Assert.True(thread.Join(TimeSpan.FromSeconds(90)), "the window test did not finish");
        if (failure is not null) ExceptionDispatchInfo.Capture(failure).Throw();
    }

    static T Find<T>(MainWindow w, string name) where T : class => (T)w.FindName(name);
    static string Text(MainWindow w, string name) => Find<TextBlock>(w, name).Text;
    static void Press(MainWindow w, string name) => Find<Button>(w, name).RaiseEvent(new RoutedEventArgs(ButtonBase.ClickEvent));

    static async Task For(Func<bool> ready)
    {
        var clock = Stopwatch.StartNew();
        while (!ready())
        {
            Assert.True(clock.Elapsed.TotalSeconds < 30, "waited too long");
            await Task.Delay(30);
        }
    }

    static async Task Until(MainWindow w, string button)
    {
        try { await For(() => Text(w, "PrimaryText") == button && Find<Button>(w, "Primary").IsEnabled); }
        catch (Exception) { throw new Exception($"wanted \"{button}\" but the window says \"{Text(w, "PrimaryText")}\": {Text(w, "StatusText")}"); }
    }

    static void Picture(MainWindow w, string name)
    {
        string? folder = Environment.GetEnvironmentVariable("MX5_LAUNCHER_SCREENSHOTS");
        if (string.IsNullOrEmpty(folder)) return;
        Directory.CreateDirectory(folder);
        w.UpdateLayout();
        var page = Find<Grid>(w, "Page");
        const int scale = 2;
        var bitmap = new RenderTargetBitmap((int)page.ActualWidth * scale, (int)page.ActualHeight * scale, 96 * scale, 96 * scale, PixelFormats.Pbgra32);
        bitmap.Render(page);
        var png = new PngBitmapEncoder();
        png.Frames.Add(BitmapFrame.Create(bitmap));
        using var file = File.Create(Path.Combine(folder, name + ".png"));
        png.Save(file);
    }
}
