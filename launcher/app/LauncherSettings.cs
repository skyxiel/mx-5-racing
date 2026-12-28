using System;
using System.IO;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;

namespace Mx5Launcher;

/// <summary>The launcher's own settings, in launcher.json beside the installed game.</summary>
[DataContract]
public sealed class LauncherSettings
{
    [DataMember(Name = "updateAutomatically")] public bool UpdateAutomatically = true;

    static string PathIn(string root) => Path.Combine(root, "launcher.json");

    public static LauncherSettings Load(string root)
    {
        try
        {
            using var stream = File.OpenRead(PathIn(root));
            return (LauncherSettings)new DataContractJsonSerializer(typeof(LauncherSettings)).ReadObject(stream);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or SerializationException)
        {
            return new LauncherSettings(); // none yet, or damaged
        }
    }

    public void Save(string root)
    {
        Directory.CreateDirectory(root);
        using var stream = File.Create(PathIn(root));
        new DataContractJsonSerializer(typeof(LauncherSettings)).WriteObject(stream, this);
    }
}
