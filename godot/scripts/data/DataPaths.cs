using System;
using Godot;

namespace Mx5Racing;

/// <summary>Where the game's data files are (ADR-044). `config/` and `track/` are hidden from Godot, so an exported
/// game has them in a `data` folder beside the program; in the project they are read from the project folder.
/// The GDScript side is `data_path.gd`; the self-test checks that both give the same answer.</summary>
public static class DataPaths
{
    /// <summary>Folder that holds `config/` and `track/`, as an ordinary disk path.</summary>
    public static string Root { get; } = OS.HasFeature("template")
        ? OS.GetExecutablePath().GetBaseDir().PathJoin("data")
        : ProjectSettings.GlobalizePath("res://").TrimEnd('/');

    /// <summary>Disk path for a data file given as `res://config/...` or `res://track/...`. `user://` paths become
    /// disk paths too; anything else is returned as it is.</summary>
    public static string At(string path) =>
        path.StartsWith("res://", StringComparison.Ordinal) ? Root.PathJoin(path["res://".Length..])
        : path.StartsWith("user://", StringComparison.Ordinal) ? ProjectSettings.GlobalizePath(path)
        : path;
}
