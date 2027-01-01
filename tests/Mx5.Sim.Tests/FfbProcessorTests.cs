using System;
using Mx5.Sim.Ffb;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Device-independent FFB output: sign, cap, ramp/fade, non-finite input.</summary>
public class FfbProcessorTests(ITestOutputHelper output)
{
    private const double Dt = 1.0 / 240;

    [Fact]
    public void SignCapRampAndFade()
    {
        var p = new FfbProcessor(new FfbSettings { MaxOutput = 0.5, RampInS = 1, FadeOutS = 0.25 });
        FfbOutput o = default;
        // Left turn: physics torque -3 N m (pulls rim clockwise) -> command must push RIGHT (+).
        for (int k = 0; k < 240; k++) o = p.Step(-3, 0.5, 8.48, Dt, true, 30);
        output.WriteLine($"T_sw -3 N m, 1 s: command {o.Command:F3} (+ = right), gain {o.Gain:F3}");
        Assert.True(o.Command > 0);
        Assert.Equal(1.0, o.Gain, 6);
        for (int k = 0; k < 240; k++) o = p.Step(-50, 0.5, 8.48, Dt, true, 30);
        output.WriteLine($"T_sw -50 N m: requested {o.Requested:F2}, sent {o.Command:F3}, clipped {o.Clipped}");
        Assert.True(o.Clipped && o.Command <= 0.5 + 1e-12);
        for (int k = 0; k < 60; k++) o = p.Step(-50, 0.5, 8.48, Dt, false, 30);
        output.WriteLine($"fade 0.25 s: command {o.Command:E2}");
        Assert.Equal(0, o.Command, 9);
        o = p.Step(double.NaN, 0, 8.48, Dt, true, 30);
        Assert.True(double.IsFinite(o.Command) && Math.Abs(o.Command) < 1e-9);
    }
}
