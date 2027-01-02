using System;
using System.IO;
using System.Linq;
using Mx5.Sim.Headless;
using Xunit;

namespace Mx5.Sim.Tests;

/// <summary>The measuring bench (roadmap package 2.1).</summary>
public class BenchTests
{
    [Fact]
    public void TBench1_TwoRunsAreIdentical_AndEveryTestGivesANumber()
    {
        var a = Bench.Run(only: ["road_nd2_club"]).Single();
        var b = Bench.Run(only: ["road_nd2_club"]).Single();
        Assert.Equal(a.Hashes, b.Hashes);
        Assert.Equal(a.Values.OrderBy(p => p.Key), b.Values.OrderBy(p => p.Key));
        Assert.All(a.Values, p => Assert.True(double.IsFinite(p.Value), p.Key));
    }

    [Fact]
    public void TBench2_WritingKeepsTheHandWrittenText()
    {
        string path = Path.GetTempFileName();
        File.WriteAllText(path, "# Title\n\nBy hand.\n");
        BenchReport.Write(path, "first\n");
        File.AppendAllText(path, "After.\n");
        BenchReport.Write(path, "second\n");
        string text = File.ReadAllText(path);
        File.Delete(path);
        Assert.Equal($"# Title\n\nBy hand.\n\n{BenchReport.Begin}\nsecond\n{BenchReport.End}\nAfter.\n", text);
    }
}
