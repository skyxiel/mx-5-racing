using Mx5.Sim;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

public class SimInfoTests(ITestOutputHelper output)
{
    [Fact]
    public void SubstepIs1Over1920Seconds()
    {
        output.WriteLine($"tick {SimInfo.TickDtS:G6} s, substep {SimInfo.SubstepDtS:G6} s");
        Assert.Equal(1.0 / 1920.0, SimInfo.SubstepDtS, 15);
    }
}
