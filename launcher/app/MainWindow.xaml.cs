using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Shell;
using Mx5Launcher.Core;

namespace Mx5Launcher;

/// <summary>The whole launcher: looks for a new version, installs it, starts the game.</summary>
public partial class MainWindow : Window
{
    public const string WindowTitle = "MX-5 Racing Launcher";

    readonly LauncherOptions _options;
    readonly LauncherSettings _settings;
    readonly HttpClient _http = Downloader.CreateClient();
    readonly Downloader _downloader;
    readonly ReleaseFeed _feed;
    readonly GameLibrary _library;
    readonly Gamepad _gamepad = new();
    Release? _latest;
    CancellationTokenSource? _install;
    Func<Task>? _primary, _secondary;

    public MainWindow(LauncherOptions options)
    {
        _options = options;
        _settings = LauncherSettings.Load(options.Root);
        _downloader = new Downloader(_http);
        _feed = new ReleaseFeed(_http, options.FeedUrl);
        _library = new GameLibrary(options.Root, _downloader);
        InitializeComponent();
        Title = WindowTitle;
        AutoUpdate.IsChecked = _settings.UpdateAutomatically;
        _gamepad.ConnectionChanged += ShowPadHint;
        _gamepad.Pressed += () => { if (IsActive && Primary.IsEnabled) OnPrimary(this, new RoutedEventArgs()); };
        Loaded += async (_, _) =>
        {
            Primary.Focus();
            await Task.Run(_library.CleanUp);
            await CheckAsync();
        };
        Closed += (_, _) => { _gamepad.Stop(); _install?.Cancel(); };
        ShowNotes();
        Show("Checking", null, "Looking for a new version...");
    }

    // ---------------------------------------------------------------- what the window does

    async Task CheckAsync()
    {
        ShowWithOldVersion("Checking", "Looking for a new version...");
        string? problem = null;
        try
        {
            _latest = (await _feed.FetchAsync()).FirstOrDefault();
            if (_latest is not null && _options.UpdateSelf &&
                await SelfUpdate.TryAsync(_latest, _options.Version, _options.Exe, _downloader, CancellationToken.None))
            {
                _options.Restart();
                return;
            }
        }
        catch (Exception e) { problem = Explain(e); }
        ShowNotes();

        var installed = _library.Installed;
        if (installed is null)
        {
            if (_latest is { } first)
                Show("Install", InstallAsync, $"Version {first.Version}, {Megabytes(first.Game.Size)} MB to download.");
            else
                Show("Check again", CheckAsync, problem ?? "There is no version to download yet.", bad: problem is not null);
        }
        else if (_latest is { } next && next.Version > installed)
        {
            if (_settings.UpdateAutomatically) await InstallAsync();
            else Show("Update", InstallAsync, $"Version {next.Version} is ready, {Megabytes(next.Game.Size)} MB to download.",
                $"Play {installed} without updating", PlayAsync);
        }
        else ShowReady(problem is null ? "You have the newest version." : problem + " You can still play.");
    }

    async Task InstallAsync()
    {
        if (_latest is not { } release) return;
        bool firstTime = _library.Installed is null;
        using var cancel = _install = new CancellationTokenSource();
        string label = firstTime ? "Installing" : "Updating";
        ShowWithOldVersion(label, "Starting the download...");
        if (firstTime) SetSecondary("Cancel", () => { cancel.Cancel(); return Task.CompletedTask; });
        Bar.Value = 0;
        Bar.Visibility = Visibility.Visible;
        TaskbarItemInfo.ProgressState = TaskbarItemProgressState.Normal;
        try
        {
            var progress = new Progress<Progress>(p => { if (_install == cancel) ShowProgress(p); });
            await _library.InstallAsync(release, progress, cancel.Token);
            _install = null;
            if (firstTime) AddShortcuts();
            ShowReady($"Version {release.Version} is installed.");
        }
        catch (OperationCanceledException)
        {
            _install = null;
            Show("Install", InstallAsync, "Stopped. The download carries on from here next time.");
        }
        catch (Exception e)
        {
            _install = null;
            if (_library.Installed is null) Show("Try again", InstallAsync, Explain(e), bad: true);
            else Show("Play", PlayAsync, Explain(e), "Try again", InstallAsync, bad: true);
        }
    }

    void AddShortcuts()
    {
        try { Shortcuts.Install(_options); }
        catch (Exception) { } // the game is installed and playable without them
    }

    async Task PlayAsync()
    {
        if (_library.Installed is not { } version) { await CheckAsync(); return; }
        bool updating = _install is not null;
        if (!updating) Show("Starting", null, "Starting the game...");
        else Secondary.IsEnabled = false;
        string? problem = null;
        try
        {
            using var game = _options.StartGame(_library.ExeOf(version));
            // A game that breaks does so at once; one that lasts this long has its window open.
            if (await Task.Run(() => game.WaitForExit(4000)) && game.ExitCode != 0)
                problem = "The game closed straight away. If it keeps doing that, press Repair game.";
        }
        catch (Exception e) { problem = "The game could not be started. " + e.Message; }

        if (problem is null && _install is null) { Close(); return; }
        if (_install is not null)
        {
            // Still downloading: finish that out of the way.
            Secondary.IsEnabled = true;
            if (problem is null) WindowState = WindowState.Minimized;
            else StatusText.Text = problem;
            return;
        }
        Show("Play", PlayAsync, problem!, bad: true);
    }

    static string Explain(Exception e) => e switch
    {
        LauncherException => e.Message,
        HttpRequestException or TaskCanceledException => "GitHub could not be reached. Check your internet connection.",
        UnauthorizedAccessException or IOException => "Windows would not let the launcher change the game folder. Close the game and try again. (" + e.Message + ")",
        _ => "Something went wrong: " + e.Message,
    };

    // ---------------------------------------------------------------- what the window shows

    /// <summary>Sets the big button, the line under it and the optional second button in one go.</summary>
    void Show(string primary, Func<Task>? action, string status, string? secondary = null, Func<Task>? secondaryAction = null, bool bad = false)
    {
        PrimaryText.Text = primary;
        _primary = action;
        Primary.IsEnabled = action is not null;
        StatusText.Text = status;
        StatusText.Foreground = (Brush)FindResource(bad ? "Bad" : "Dim");
        SetSecondary(secondary, secondaryAction);
        Bar.Visibility = Visibility.Collapsed;
        TaskbarItemInfo.ProgressState = TaskbarItemProgressState.None;
        var installed = _library.Installed;
        VersionText.Text = installed is null ? "Not installed" : "Version " + installed;
        Repair.IsEnabled = installed is not null && _latest is not null && action is not null;
        ShowPadHint();
    }

    void ShowReady(string status) => Show("Play", PlayAsync, status);

    /// <summary>For the time it is busy: whoever cannot wait can play the version that is already there.</summary>
    void ShowWithOldVersion(string primary, string status)
    {
        var installed = _library.Installed;
        Show(primary, null, status, installed is null ? null : $"Play {installed} now", PlayAsync);
    }

    void SetSecondary(string? text, Func<Task>? action)
    {
        Secondary.Content = text;
        Secondary.IsEnabled = true;
        Secondary.Visibility = text is null ? Visibility.Collapsed : Visibility.Visible;
        _secondary = action;
    }

    void ShowPadHint() =>
        PadHint.Visibility = _gamepad.Connected && Primary.IsEnabled ? Visibility.Visible : Visibility.Collapsed;

    void ShowProgress(Progress p)
    {
        double part = p.Total > 0 ? (double)p.Done / p.Total : 0;
        // One bar for the whole job: nearly all of the time is the download.
        Bar.Value = p.Stage switch { Stage.Downloading => part * 0.9, Stage.Checking => 0.9, _ => 0.9 + part * 0.1 };
        TaskbarItemInfo.ProgressValue = Bar.Value;
        StatusText.Text = p.Stage switch
        {
            Stage.Downloading => $"Downloading {_latest!.Version}: {Megabytes(p.Done)} of {Megabytes(p.Total)} MB, {p.BytesPerSecond / 1e6:0.0} MB/s",
            Stage.Checking => "Checking the download...",
            _ => "Unpacking...",
        };
    }

    void ShowNotes()
    {
        Notes.Children.Clear();
        NotesTitle.Text = _latest is null ? "What's new" : $"What's new in {_latest.Version}";
        if (_latest is null)
        {
            Notes.Children.Add(new TextBlock { Text = "News about each version appears here.", Foreground = (Brush)FindResource("Dim") });
            return;
        }
        foreach (var line in ReleaseNotes.Read(_latest.Notes))
        {
            var text = new TextBlock { TextWrapping = TextWrapping.Wrap, LineHeight = 21 };
            for (int i = 0; i < line.Pieces.Length; i++)
                text.Inlines.Add(new Run(line.Pieces[i]) { FontWeight = i % 2 == 1 ? FontWeights.SemiBold : FontWeights.Normal });
            if (line.Kind == NoteKind.Heading)
            {
                text.FontWeight = FontWeights.SemiBold;
                text.Foreground = (Brush)FindResource("Accent");
                text.Margin = new Thickness(0, Notes.Children.Count == 0 ? 0 : 12, 0, 4);
                Notes.Children.Add(text);
            }
            else if (line.Kind == NoteKind.Bullet)
            {
                var row = new DockPanel { Margin = new Thickness(0, 0, 0, 5) };
                row.Children.Add(new TextBlock { Text = "\u2022", Width = 16, LineHeight = 21, Foreground = (Brush)FindResource("Dim") });
                row.Children.Add(text);
                Notes.Children.Add(row);
            }
            else
            {
                text.Margin = new Thickness(0, 0, 0, 8);
                Notes.Children.Add(text);
            }
        }
    }

    static long Megabytes(long bytes) => (bytes + 500_000) / 1_000_000;

    // ---------------------------------------------------------------- buttons

    async void OnPrimary(object sender, RoutedEventArgs e) { if (_primary is { } action) await action(); }
    async void OnSecondary(object sender, RoutedEventArgs e) { if (_secondary is { } action) await action(); }
    async void OnRepair(object sender, RoutedEventArgs e) => await InstallAsync();
    void OnMinimise(object sender, RoutedEventArgs e) => WindowState = WindowState.Minimized;
    void OnClose(object sender, RoutedEventArgs e) => Close();

    void OnAutoUpdate(object sender, RoutedEventArgs e)
    {
        _settings.UpdateAutomatically = AutoUpdate.IsChecked == true;
        try { _settings.Save(_options.Root); }
        catch (Exception problem) when (problem is IOException or UnauthorizedAccessException) { StatusText.Text = Explain(problem); }
    }

    void OnSaves(object sender, RoutedEventArgs e)
    {
        // Set by Godot from the project name (docs/troubleshooting.md).
        string saves = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
            "Godot", "app_userdata", "MX-5 Racing");
        if (Directory.Exists(saves)) Process.Start("explorer.exe", $"\"{saves}\"");
        else StatusText.Text = "There are no saves yet. They appear after you have played.";
    }
}
