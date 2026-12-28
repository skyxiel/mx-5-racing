using System;
using System.IO;

namespace Mx5Launcher;

/// <summary>Desktop and Start menu shortcuts to the launcher.</summary>
static class Shortcuts
{
    const string FileName = "MX-5 Racing.lnk";

    /// <summary>Keeps a copy of the launcher with the game, so the downloaded one can be thrown away, and points
    /// the shortcuts at it. An existing shortcut that opens something else is replaced only after asking.</summary>
    public static void Install(LauncherOptions options)
    {
        string home = Path.Combine(options.Root, Path.GetFileName(options.Exe));
        if (!SamePath(home, options.Exe)) File.Copy(options.Exe, home, true);

        dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
        foreach (string folder in new[] { options.StartMenu, options.Desktop })
        {
            string link = Path.Combine(folder, FileName);
            bool exists = File.Exists(link);
            dynamic shortcut = shell.CreateShortcut(link); // reads the existing one, if any
            if (exists && !SamePath((string)shortcut.TargetPath, home) &&
                !options.Ask($"There is already an \"MX-5 Racing\" shortcut in\n{folder}\n\nIt opens something else, such as an older copy of the game. Make it open this launcher instead?"))
                continue;
            shortcut.TargetPath = home;
            shortcut.Arguments = "";
            shortcut.WorkingDirectory = options.Root;
            shortcut.IconLocation = home + ",0";
            shortcut.Description = "MX-5 Racing";
            shortcut.Save();
        }
    }

    static bool SamePath(string a, string b) => string.Equals(a, b, StringComparison.OrdinalIgnoreCase);
}
