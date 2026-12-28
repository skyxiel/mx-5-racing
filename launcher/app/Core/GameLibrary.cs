using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

namespace Mx5Launcher.Core;

/// <summary>The installed game. Each version has its own folder under "versions" and only gets its final name once it
/// is complete, so the folders alone say what is installed and a failed update leaves the old version playable.
/// Saves are elsewhere (%APPDATA%\Godot) and are never touched.</summary>
public sealed class GameLibrary
{
    public const string GameExe = "MX-5 Racing.exe";
    const string Unfinished = ".new-", Discarded = ".old-";

    readonly Downloader _downloader;
    public string Root { get; }
    string Versions => Path.Combine(Root, "versions");

    public GameLibrary(string root, Downloader downloader) { Root = root; _downloader = downloader; }

    public static string DefaultRoot =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MX-5 Racing");

    /// <summary>The newest complete version on this PC, or null.</summary>
    public GameVersion? Installed => InstalledVersions().OrderByDescending(v => v).FirstOrDefault();

    public string FolderOf(GameVersion version) => Path.Combine(Versions, version.ToString());
    public string ExeOf(GameVersion version) => Path.Combine(FolderOf(version), GameExe);

    IEnumerable<GameVersion> InstalledVersions()
    {
        if (!Directory.Exists(Versions)) yield break;
        foreach (string dir in Directory.GetDirectories(Versions))
            if (GameVersion.TryParse(Path.GetFileName(dir)) is { } v && File.Exists(ExeOf(v))) yield return v;
    }

    /// <summary>Installs a release beside whatever is there, then removes older versions. Also used to repair.</summary>
    public async Task InstallAsync(Release release, IProgress<Progress>? progress, CancellationToken cancel)
    {
        Directory.CreateDirectory(Versions);
        CheckSpace(release.Game.Size);
        string zip = Path.Combine(Root, "downloads", release.Game.Name);
        await _downloader.FetchAsync(release.Game, zip, progress, cancel).ConfigureAwait(false);

        string fresh = Path.Combine(Versions, Unfinished + release.Version);
        DeleteFolder(fresh);
        await Task.Run(() => Unpack(zip, fresh, progress, cancel), cancel).ConfigureAwait(false);
        if (!File.Exists(Path.Combine(fresh, GameExe)))
            throw new LauncherException("The download does not hold the game. Nothing was changed.");

        string target = FolderOf(release.Version);
        if (Directory.Exists(target) && !Discard(target))
            throw new LauncherException("The game is still running. Close it, then try again.");
        Directory.Move(fresh, target);
        Directory.Delete(Path.GetDirectoryName(zip)!, true);
        CleanUp();
    }

    /// <summary>Removes older versions and leftovers. A version that is being played stays until the next time.</summary>
    public void CleanUp()
    {
        if (!Directory.Exists(Versions)) return;
        var newest = Installed;
        if (newest is not null)
            foreach (var old in InstalledVersions().Where(v => v < newest).ToList()) Discard(FolderOf(old));
        foreach (string dir in Directory.GetDirectories(Versions, Discarded + "*")) DeleteFolder(dir);
    }

    // Moved aside first, so what is left of a folder that could not be deleted is never taken for a game.
    bool Discard(string folder)
    {
        if (IsRunning(Path.Combine(folder, GameExe))) return false;
        string aside = Path.Combine(Versions, Discarded + Guid.NewGuid().ToString("N").Substring(0, 8));
        try { Directory.Move(folder, aside); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; }
        DeleteFolder(aside);
        return true;
    }

    // Windows lets the folder of a running program be renamed, but never lets the program be opened for writing.
    static bool IsRunning(string exe)
    {
        if (!File.Exists(exe)) return false;
        try { using (File.Open(exe, FileMode.Open, FileAccess.ReadWrite, FileShare.None)) return false; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return true; }
    }

    static void DeleteFolder(string folder)
    {
        try { if (Directory.Exists(folder)) Directory.Delete(folder, true); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { } // tried again at the next clean-up
    }

    void CheckSpace(long zipSize)
    {
        // The zip itself plus the unpacked game, about two and a half times as large.
        long need = zipSize * 4;
        long free = new DriveInfo(Path.GetPathRoot(Path.GetFullPath(Root))!).AvailableFreeSpace;
        if (free < need)
            throw new LauncherException($"There is not enough room on the disk. The game needs about {need / 1_000_000} MB free.");
    }

    static void Unpack(string zip, string folder, IProgress<Progress>? progress, CancellationToken cancel)
    {
        string inside = Path.GetFullPath(folder) + Path.DirectorySeparatorChar;
        using var stream = File.OpenRead(zip);
        using var archive = new ZipArchive(stream, ZipArchiveMode.Read);
        long total = archive.Entries.Sum(e => e.Length), done = 0;
        foreach (var entry in archive.Entries)
        {
            cancel.ThrowIfCancellationRequested();
            // Everything is in one folder named after the version; that level is dropped.
            int slash = entry.FullName.IndexOf('/');
            if (slash < 0 || entry.FullName.EndsWith("/")) continue;
            string path = Path.GetFullPath(Path.Combine(folder, entry.FullName.Substring(slash + 1)));
            if (!path.StartsWith(inside, StringComparison.Ordinal))
                throw new LauncherException("The download holds a file that would land outside the game folder. Nothing was changed.");
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            using (var from = entry.Open())
            using (var to = File.Create(path)) from.CopyTo(to);
            done += entry.Length;
            progress?.Report(new Progress { Stage = Stage.Unpacking, Done = done, Total = total });
        }
    }
}
