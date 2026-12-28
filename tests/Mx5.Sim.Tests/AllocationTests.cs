using System;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;

namespace Mx5.Sim.Tests;

/// <summary>Driving must not make garbage: at 240 ticks a second it adds up to collector pauses in the game.</summary>
public class AllocationTests
{
    [Fact]
    public void Tick_AllocatesNothing_OnceWarm()
    {
        var v = new Vehicle(CarSpec.LoadDefault(), SimSettings.LoadDefault()) { AutoClutch = true };
        v.Reset(0, 0, 0, 0, 1);
        // Throttle, shifts, braking with steering, and a stop: every stick/slip branch of the wheel blocks.
        void Drive()
        {
            for (int k = 0; k < 2400; k++)
                v.Tick(new DriverInputs
                {
                    SteerCmd = 0.2 * Math.Sin(k / 100.0),
                    Throttle = k < 1500 ? 1 : 0,
                    Brake = k < 1500 ? 0 : 0.8,
                    GearUp = k is 500 or 1000,
                    GearDown = k is 1600 or 1800,
                });
        }
        Drive();
        long before = GC.GetAllocatedBytesForCurrentThread();
        Drive();
        Assert.True(GC.GetAllocatedBytesForCurrentThread() - before < 1024, $"{GC.GetAllocatedBytesForCurrentThread() - before} bytes in 2400 ticks");
    }
}
