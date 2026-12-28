using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Threading.Tasks;

namespace Mx5Launcher.Core;

/// <summary>One file attached to a release. <see cref="Sha256"/> is GitHub's own digest; when it is missing,
/// <see cref="ChecksumUrl"/> is the ".sha256" file published beside it.</summary>
public sealed class ReleaseFile
{
    public string Name = "", Url = "";
    public long Size;
    public string? Sha256, ChecksumUrl;
}

public sealed class Release
{
    public GameVersion Version = null!;
    public string Notes = "";
    public DateTime? Published;
    public ReleaseFile Game = null!;
    public ReleaseFile? Launcher;
}

/// <summary>Reads the game's published releases from GitHub, newest version first. Drafts are never offered.
/// Pre-releases are: every version so far is an alpha.</summary>
public sealed class ReleaseFeed
{
    public const string GitHub = "https://api.github.com/repos/skyxiel/mx-5-racing/releases?per_page=30";
    public const string LauncherFile = "MX-5-Racing-Launcher.exe";

    readonly HttpClient _http;
    readonly string _url;

    public ReleaseFeed(HttpClient http, string url = GitHub) { _http = http; _url = url; }

    public async Task<IReadOnlyList<Release>> FetchAsync()
    {
        using var reply = await _http.GetAsync(_url).ConfigureAwait(false);
        reply.EnsureSuccessStatusCode();
        return Parse(await reply.Content.ReadAsByteArrayAsync().ConfigureAwait(false));
    }

    public static IReadOnlyList<Release> Parse(byte[] json)
    {
        using var stream = new MemoryStream(json);
        var raw = (RawRelease[]?)new DataContractJsonSerializer(typeof(RawRelease[])).ReadObject(stream)
                  ?? Array.Empty<RawRelease>();
        var found = new List<Release>();
        foreach (var r in raw)
        {
            var version = GameVersion.TryParse(r.Tag);
            if (r.Draft || version is null) continue;
            var game = Find(r, $"MX-5-Racing-{version}-windows.zip");
            if (game is null) continue; // the first releases had no download
            found.Add(new Release
            {
                Version = version,
                Notes = r.Body ?? "",
                Published = DateTime.TryParse(r.Published, out var when) ? when : null,
                Game = game,
                Launcher = Find(r, LauncherFile),
            });
        }
        return found.OrderByDescending(r => r.Version).ToList();
    }

    static ReleaseFile? Find(RawRelease release, string name)
    {
        var a = release.Assets?.FirstOrDefault(x => x.Name == name);
        if (a?.Url is null) return null;
        var sidecar = release.Assets!.FirstOrDefault(x => x.Name == name + ".sha256")?.Url;
        var sha = a.Digest?.StartsWith("sha256:", StringComparison.Ordinal) == true ? a.Digest.Substring(7) : null;
        // Without a checksum the file could not be checked, so it is not offered.
        if (sha is null && sidecar is null) return null;
        return new ReleaseFile { Name = name, Url = a.Url, Size = a.Size, Sha256 = sha, ChecksumUrl = sidecar };
    }

    [DataContract]
    sealed class RawRelease
    {
        [DataMember(Name = "tag_name")] public string? Tag = null;
        [DataMember(Name = "draft")] public bool Draft = false;
        [DataMember(Name = "body")] public string? Body = null;
        [DataMember(Name = "published_at")] public string? Published = null;
        [DataMember(Name = "assets")] public RawAsset[]? Assets = null;
    }

    [DataContract]
    sealed class RawAsset
    {
        [DataMember(Name = "name")] public string? Name = null;
        [DataMember(Name = "size")] public long Size = 0;
        [DataMember(Name = "digest")] public string? Digest = null;
        [DataMember(Name = "browser_download_url")] public string? Url = null;
    }
}
