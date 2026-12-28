using System;
using System.IO;
using System.Threading;
using System.Threading.Tasks;

namespace Mx5Launcher.Core;

/// <summary>Swaps the launcher's own program for the one in a newer release.</summary>
public static class SelfUpdate
{
    /// <summary>True when <paramref name="exe"/> was replaced, so the caller should start it again.
    /// Windows lets a running program be renamed but not overwritten, hence the ".old" file.</summary>
    public static async Task<bool> TryAsync(Release latest, GameVersion current, string exe, Downloader downloader, CancellationToken cancel)
    {
        if (latest.Launcher is null || !(latest.Version > current)) return false;
        string fresh = exe + ".new", old = exe + ".old";
        try
        {
            await downloader.FetchAsync(latest.Launcher, fresh, null, cancel).ConfigureAwait(false);
            File.Delete(old);
            File.Move(exe, old);
            try { File.Move(fresh, exe); }
            catch { File.Move(old, exe); throw; }
            return true;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; } // a folder we may not write to
    }

    /// <summary>Removes what the last swap left behind.</summary>
    public static void CleanUp(string exe)
    {
        try { File.Delete(exe + ".old"); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }
}
