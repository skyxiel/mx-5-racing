using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Mx5Launcher.Core;
using Xunit;

namespace Mx5Launcher.Tests;

public sealed class CoreTests : IDisposable
{
    readonly TestServer _server = new();
    readonly TempFolder _temp = new();
    readonly Downloader _downloader = new(Downloader.CreateClient()) { StallLimit = TimeSpan.FromSeconds(5) };
    readonly GameLibrary _library;

    public CoreTests() { _library = new GameLibrary(_temp.Path, _downloader); }
    public void Dispose() { _server.Dispose(); _temp.Dispose(); }

    Task Install(Release r) => _library.InstallAsync(r, null, CancellationToken.None);
    string[] VersionFolders() => Directory.GetDirectories(Path.Combine(_temp.Path, "versions")).Select(d => Path.GetFileName(d)!).ToArray();
    static GameVersion V(string text) => GameVersion.TryParse(text)!;

    [Fact]
    public void VersionsAreOrdered()
    {
        string[] order = { "0.1.0-alpha", "0.2.0-alpha", "0.2.0-alpha.2", "0.2.0-alpha.10", "0.2.0-beta", "0.2.0", "0.10.0-alpha", "1.0.0" };
        for (int i = 1; i < order.Length; i++) Assert.True(V(order[i]) > V(order[i - 1]), order[i]);
        Assert.Equal(V("v0.2.0-alpha"), V("0.2.0-alpha"));
        Assert.Null(GameVersion.TryParse("../../evil"));
        Assert.Null(GameVersion.TryParse("nightly"));
    }

    [Fact]
    public void FeedOffersOnlyPublishedVersionsWithACheckableDownload()
    {
        const string sha = "\"digest\":\"sha256:00\",";
        string Entry(string tag, string draft, string assets) => $$"""{"tag_name":"{{tag}}","draft":{{draft}},"body":null,"assets":[{{assets}}]}""";
        string Zip(string v, string digest) => $$"""{"name":"MX-5-Racing-{{v}}-windows.zip","size":5,{{digest}}"browser_download_url":"https://x/{{v}}"}""";
        string json = "[" + string.Join(",",
            Entry("v0.2.0-alpha", "false", Zip("0.2.0-alpha", sha)),
            Entry("v0.9.0", "true", Zip("0.9.0", sha)),
            Entry("v0.1.0-alpha", "false", ""),
            Entry("v0.8.0", "false", Zip("0.8.0", "\"digest\":null,")),
            Entry("v0.3.0", "false", Zip("0.3.0", "") + """,{"name":"MX-5-Racing-0.3.0-windows.zip.sha256","size":1,"browser_download_url":"https://x/sum"}"""),
            Entry("nightly", "false", Zip("nightly", sha))) + "]";
        var found = ReleaseFeed.Parse(Encoding.UTF8.GetBytes(json));
        Assert.Equal(new[] { "0.3.0", "0.2.0-alpha" }, found.Select(r => r.Version.ToString()));
        Assert.Equal("https://x/sum", found[0].Game.ChecksumUrl);
    }

    [Fact]
    public async Task InstallsThenUpdatesAndRemovesTheOldVersion()
    {
        Assert.Null(_library.Installed);
        await Install(_server.Publish("0.2.0-alpha", TestServer.GameZip("0.2.0-alpha", 300_000)));
        Assert.Equal(V("0.2.0-alpha"), _library.Installed);
        Assert.True(File.Exists(Path.Combine(_library.FolderOf(V("0.2.0-alpha")), "data", "config", "a.json")));

        await Install(_server.Publish("0.3.0-alpha", TestServer.GameZip("0.3.0-alpha")));
        Assert.Equal("game 0.3.0-alpha", File.ReadAllText(_library.ExeOf(_library.Installed!)));
        Assert.Equal(new[] { "0.3.0-alpha" }, VersionFolders());
        Assert.False(Directory.Exists(Path.Combine(_temp.Path, "downloads")));
    }

    [Fact]
    public async Task RepairPutsBackADamagedGame()
    {
        var release = _server.Publish("0.2.0", TestServer.GameZip("0.2.0"));
        await Install(release);
        File.WriteAllText(_library.ExeOf(release.Version), "broken");
        await Install(release);
        Assert.Equal("game 0.2.0", File.ReadAllText(_library.ExeOf(release.Version)));
        Assert.Single(VersionFolders());
    }

    [Fact]
    public async Task DamagedDownloadLeavesTheOldVersionAlone()
    {
        await Install(_server.Publish("0.2.0", TestServer.GameZip("0.2.0")));
        var bad = _server.Publish("0.3.0", TestServer.GameZip("0.3.0"), digest: new string('0', 64));
        await Assert.ThrowsAsync<LauncherException>(() => Install(bad));
        Assert.Equal(V("0.2.0"), _library.Installed);
        Assert.Empty(Directory.GetFiles(Path.Combine(_temp.Path, "downloads")));
    }

    [Fact]
    public async Task FilesOutsideTheGameFolderAreRefused()
    {
        var evil = _server.Publish("0.2.0", TestServer.GameZip("0.2.0", extra: "../../../escaped.txt"));
        await Assert.ThrowsAsync<LauncherException>(() => Install(evil));
        Assert.Null(_library.Installed);
        Assert.Empty(Directory.GetFiles(_temp.Path, "escaped.txt", SearchOption.AllDirectories));
    }

    [Fact]
    public async Task BrokenDownloadIsContinued()
    {
        var release = _server.Publish("0.2.0", TestServer.GameZip("0.2.0", 2_000_000));
        _server.CutAfter = 1_000_000;
        await Assert.ThrowsAnyAsync<Exception>(() => Install(release));
        await Install(release);
        Assert.Equal(V("0.2.0"), _library.Installed);
        string range = Assert.Single(_server.Ranges);
        Assert.NotEqual("bytes=0-", range);
    }

    [Fact]
    public async Task DownloadThatStallsIsGivenUp()
    {
        _downloader.StallLimit = TimeSpan.FromMilliseconds(500);
        var release = _server.Publish("0.2.0", TestServer.GameZip("0.2.0", 500_000));
        _server.Gate.Reset();
        var e = await Assert.ThrowsAsync<LauncherException>(() => Install(release));
        Assert.Contains("stopped", e.Message);
    }

    [Fact]
    public async Task LauncherReplacesItselfOnlyWithANewerOne()
    {
        string exe = Path.Combine(_temp.Path, "launcher.exe");
        File.WriteAllText(exe, "old");
        var release = _server.Publish("0.3.0", TestServer.GameZip("0.3.0"), launcher: Encoding.ASCII.GetBytes("new"));
        Assert.False(await SelfUpdate.TryAsync(release, V("0.3.0"), exe, _downloader, CancellationToken.None));
        Assert.Equal("old", File.ReadAllText(exe));
        Assert.True(await SelfUpdate.TryAsync(release, V("0.2.0"), exe, _downloader, CancellationToken.None));
        Assert.Equal("new", File.ReadAllText(exe));
        SelfUpdate.CleanUp(exe);
        Assert.Equal(new[] { exe }, Directory.GetFiles(_temp.Path));
    }

    [Fact]
    public void ReleaseNotesAreReadAsPlainLines()
    {
        var lines = ReleaseNotes.Read("### New\n- **Mods:** see [the guide](https://x) and `a.json`\n\nPlain\r\n");
        Assert.Equal(new[] { NoteKind.Heading, NoteKind.Bullet, NoteKind.Text }, lines.Select(l => l.Kind));
        Assert.Equal(new[] { "", "Mods:", " see the guide and a.json" }, lines[1].Pieces);
    }
}
