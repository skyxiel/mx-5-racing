using System;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Threading;
using System.Threading.Tasks;

namespace Mx5Launcher.Core;

/// <summary>A problem that is explained to the player as it stands.</summary>
public sealed class LauncherException : Exception
{
    public LauncherException(string message, Exception? inner = null) : base(message, inner) { }
}

public enum Stage { Downloading, Checking, Unpacking }

public struct Progress
{
    public Stage Stage;
    public long Done, Total;
    public double BytesPerSecond;
}

/// <summary>Downloads a release file and checks it. A broken download is continued the next time.</summary>
public sealed class Downloader
{
    readonly HttpClient _http;
    /// <summary>A download that receives nothing for this long is given up.</summary>
    public TimeSpan StallLimit = TimeSpan.FromSeconds(30);

    public Downloader(HttpClient http) { _http = http; }

    public static HttpClient CreateClient()
    {
        var http = new HttpClient { Timeout = TimeSpan.FromSeconds(30) };
        http.DefaultRequestHeaders.UserAgent.ParseAdd("MX5-Racing-Launcher"); // GitHub refuses requests without one
        return http;
    }

    /// <summary>Leaves the checked file at <paramref name="target"/>. Throws and leaves no target if it is not right.</summary>
    public async Task FetchAsync(ReleaseFile file, string target, IProgress<Progress>? progress, CancellationToken cancel)
    {
        string expected = (file.Sha256 ?? await ReadChecksumAsync(file).ConfigureAwait(false)).ToLowerInvariant();
        Directory.CreateDirectory(Path.GetDirectoryName(target)!);
        // Named after the checksum, so a part of an older file is never continued with a newer one.
        string part = $"{target}.{expected.Substring(0, 12)}.part";
        long have = File.Exists(part) ? new FileInfo(part).Length : 0;
        if (have > file.Size) { File.Delete(part); have = 0; }
        if (have < file.Size) await ReceiveAsync(file, part, have, progress, cancel).ConfigureAwait(false);

        progress?.Report(new Progress { Stage = Stage.Checking, Total = file.Size });
        if (Sha256(part) != expected)
        {
            File.Delete(part);
            throw new LauncherException("The download was damaged on the way, so it was thrown away. Try again.");
        }
        File.Delete(target);
        File.Move(part, target);
    }

    async Task<string> ReadChecksumAsync(ReleaseFile file)
    {
        string text = await _http.GetStringAsync(file.ChecksumUrl).ConfigureAwait(false);
        string first = text.Trim().Split(' ')[0];
        if (first.Length != 64) throw new LauncherException("The checksum of this version could not be read. Try again later.");
        return first;
    }

    async Task ReceiveAsync(ReleaseFile file, string part, long have, IProgress<Progress>? progress, CancellationToken cancel)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, file.Url);
        if (have > 0) request.Headers.Range = new RangeHeaderValue(have, null);
        using var reply = await _http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cancel).ConfigureAwait(false);
        reply.EnsureSuccessStatusCode();
        if (reply.StatusCode != HttpStatusCode.PartialContent) have = 0; // the server sent the whole file

        using var source = await reply.Content.ReadAsStreamAsync().ConfigureAwait(false);
        using var sink = new FileStream(part, have > 0 ? FileMode.Append : FileMode.Create, FileAccess.Write);
        var buffer = new byte[128 * 1024];
        var clock = Stopwatch.StartNew();
        long start = have, lastReport = -1000;
        while (true)
        {
            var read = source.ReadAsync(buffer, 0, buffer.Length, cancel);
            // .NET Framework does not stop a pending network read when asked to, so the wait is limited here.
            if (await Task.WhenAny(read, Task.Delay(StallLimit, cancel)).ConfigureAwait(false) != read)
            {
                _ = read.ContinueWith(t => t.Exception, TaskContinuationOptions.OnlyOnFaulted);
                cancel.ThrowIfCancellationRequested();
                throw new LauncherException("The download stopped. Check your internet connection and try again; it carries on where it stopped.");
            }
            int n = await read.ConfigureAwait(false);
            if (n == 0) break;
            have += n;
            if (have > file.Size) throw new LauncherException("The download is larger than it should be, so it was stopped. Try again later.");
            sink.Write(buffer, 0, n);
            if (clock.ElapsedMilliseconds - lastReport < 100 && have < file.Size) continue;
            lastReport = clock.ElapsedMilliseconds;
            progress?.Report(new Progress
            {
                Stage = Stage.Downloading, Done = have, Total = file.Size,
                BytesPerSecond = (have - start) / Math.Max(clock.Elapsed.TotalSeconds, 0.1),
            });
        }
        if (have < file.Size)
            throw new LauncherException("The connection was lost. Try again; the download carries on where it stopped.");
    }

    public static string Sha256(string path)
    {
        using var hash = SHA256.Create();
        using var stream = File.OpenRead(path);
        return BitConverter.ToString(hash.ComputeHash(stream)).Replace("-", "").ToLowerInvariant();
    }
}
