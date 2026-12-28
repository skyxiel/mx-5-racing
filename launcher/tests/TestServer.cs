using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Mx5Launcher.Core;

namespace Mx5Launcher.Tests;

/// <summary>Stands in for GitHub: a release list and files, with ways to go wrong.</summary>
public sealed class TestServer : IDisposable
{
    readonly HttpListener _listener = new();
    readonly ConcurrentDictionary<string, byte[]> _files = new();
    readonly List<string> _releases = new();
    public string Url { get; }
    public string Feed => Url + "releases";
    /// <summary>Breaks the next download off after this many bytes.</summary>
    public int? CutAfter;
    /// <summary>Holds file downloads back until set, so a test can look at the window meanwhile.</summary>
    public readonly ManualResetEventSlim Gate = new(true);
    public readonly ConcurrentQueue<string> Ranges = new();

    public TestServer()
    {
        var probe = new TcpListener(IPAddress.Loopback, 0);
        probe.Start();
        int port = ((IPEndPoint)probe.LocalEndpoint).Port;
        probe.Stop();
        Url = $"http://localhost:{port}/";
        _listener.Prefixes.Add(Url);
        _listener.Start();
        Task.Run(Serve);
    }

    public Release Publish(string version, byte[] zip, string notes = "", byte[]? launcher = null, string? digest = null)
    {
        var assets = new List<string> { Asset($"MX-5-Racing-{version}-windows.zip", zip, digest) };
        if (launcher is not null) assets.Add(Asset(ReleaseFeed.LauncherFile, launcher, null));
        string Text(string s) => "\"" + s.Replace("\\", "\\\\").Replace("\"", "\\\"").Replace("\n", "\\n") + "\"";
        lock (_releases)
            _releases.Add($$"""{"tag_name":"v{{version}}","draft":false,"prerelease":true,"body":{{Text(notes)}},"published_at":"2026-12-28T12:00:00Z","assets":[{{string.Join(",", assets)}}]}""");
        return ReleaseFeed.Parse(Json()).First(r => r.Version.ToString() == version);

        string Asset(string name, byte[] data, string? sha)
        {
            string path = $"{version}/{name}";
            _files[path] = data;
            return $$"""{"name":"{{name}}","size":{{data.Length}},"digest":"sha256:{{sha ?? Sha(data)}}","browser_download_url":"{{Url}}{{path}}"}""";
        }
    }

    byte[] Json() { lock (_releases) return Encoding.UTF8.GetBytes("[" + string.Join(",", _releases) + "]"); }

    public static string Sha(byte[] data)
    {
        using var hash = SHA256.Create();
        return BitConverter.ToString(hash.ComputeHash(data)).Replace("-", "").ToLowerInvariant();
    }

    /// <summary>A package laid out as tools/release/package.py makes it.</summary>
    public static byte[] GameZip(string version, int padding = 0, string? extra = null)
    {
        var memory = new MemoryStream();
        using (var zip = new ZipArchive(memory, ZipArchiveMode.Create, true))
        {
            void Add(string name, byte[] data)
            {
                using var s = zip.CreateEntry(name, CompressionLevel.NoCompression).Open();
                s.Write(data, 0, data.Length);
            }
            string top = $"MX-5-Racing-{version}-windows/";
            Add(top + GameLibrary.GameExe, Encoding.ASCII.GetBytes("game " + version));
            Add(top + "data/config/a.json", new byte[padding]);
            if (extra is not null) Add(top + extra, new byte[1]);
        }
        return memory.ToArray();
    }

    async Task Serve()
    {
        while (_listener.IsListening)
        {
            HttpListenerContext context;
            try { context = await _listener.GetContextAsync(); }
            catch (Exception) { return; }
            _ = Task.Run(() => { try { Answer(context); } catch (Exception) { } });
        }
    }

    void Answer(HttpListenerContext context)
    {
        string path = context.Request.Url!.AbsolutePath.TrimStart('/');
        var reply = context.Response;
        if (path == "releases")
        {
            byte[] json = Json();
            reply.OutputStream.Write(json, 0, json.Length);
            reply.Close();
            return;
        }
        if (!_files.TryGetValue(path, out var data)) { reply.StatusCode = 404; reply.Close(); return; }
        int from = 0;
        if (context.Request.Headers["Range"] is { } range)
        {
            Ranges.Enqueue(range);
            from = int.Parse(range.Substring("bytes=".Length).TrimEnd('-'));
            reply.StatusCode = 206;
        }
        reply.ContentLength64 = data.Length - from;
        if (CutAfter is { } cut)
        {
            CutAfter = null;
            reply.OutputStream.Write(data, from, cut);
            reply.OutputStream.Flush();
            Thread.Sleep(300); // let the client take what was sent
            reply.Abort();
            return;
        }
        int half = (data.Length - from) / 2;
        reply.OutputStream.Write(data, from, half);
        reply.OutputStream.Flush();
        Gate.Wait();
        reply.OutputStream.Write(data, from + half, data.Length - from - half);
        reply.Close();
    }

    public void Dispose() { Gate.Set(); _listener.Close(); }
}

public sealed class TempFolder : IDisposable
{
    public string Path { get; } = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "mx5-launcher-" + Guid.NewGuid().ToString("N").Substring(0, 8));
    public TempFolder() { Directory.CreateDirectory(Path); }
    public void Dispose() { try { Directory.Delete(Path, true); } catch (IOException) { } catch (UnauthorizedAccessException) { } }
}
