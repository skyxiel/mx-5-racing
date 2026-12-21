using System;
using Mx5.Sim.Model;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

public class SmokeTests(ITestOutputHelper output)
{
    [Fact]
    public void LaunchBrakeSteer()
    {
        var v = TestCar.Make();
        v.AutoClutch = true;
        v.Reset(0, 0, 0, 0, 1);
        var u = new DriverInputs { Throttle = 1 };
        double t100 = -1;
        for (int k = 0; k < 240 * 12; k++)
        {
            var s = v.State;
            u.GearUp = s.EngineSpeed > 7000 * Units.RpmToRadS && s.ShiftTimer == 0 && s.Gear < 6;
            v.Tick(u);
            if (k % 120 == 0)
                output.WriteLine($"t {v.SimTimeS:F2} v {v.State.VelocityE.X:F2} g {v.State.Gear} we {v.State.EngineSpeed * Units.RadSToRpm:F0} Om {v.State.WheelSpin[2]:F1}/{v.State.WheelSpin[0]:F1} k' {v.State.SlipKappa[2]:F3} FN {v.Diag.NormalLoad[0]:F0}/{v.Diag.NormalLoad[2]:F0} cl {v.State.ClutchStuck} z {v.State.PositionE.Z:F4} guard {v.State.PivotGuardCount}");
            if (t100 < 0 && v.State.VelocityE.X >= 100 / 3.6) t100 = v.SimTimeS;
        }
        output.WriteLine($"0-100 km/h {t100:F2} s");
        u = new DriverInputs { Brake = 1 };
        for (int k = 0; k < 240 * 6; k++)
        {
            v.Tick(u);
            if (k % 60 == 0)
                output.WriteLine($"t {v.SimTimeS:F2} v {v.State.VelocityE.X:F2} ax {v.Diag.AccelerationE.X:F2} Om {v.State.WheelSpin[0]:F1}/{v.State.WheelSpin[2]:F1} stuck {v.State.BrakeStuck[0]} {v.State.BrakeStuck[2]} we {v.State.EngineSpeed * Units.RadSToRpm:F0} g {v.State.Gear}");
        }
        Assert.True(double.IsFinite(v.State.PositionE.X));
    }
}
