using System;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;

namespace Mx5.Sim.Tests;

/// <summary>Front- and four-wheel drive and downforce (ADR-110), on the Cup car's data with only the layout changed.</summary>
public class DriveLayoutTests
{
    private static Vehicle Car(DriveLayout layout, Func<CarSpec, CarSpec>? also = null)
    {
        var s = CarSpec.LoadDefault();
        s = s with { Drivetrain = s.Drivetrain with { Layout = layout, FrontLsdPreloadNm = 30, FrontLsdLocking = 0.2, CentrePreloadNm = 50, CentreLocking = 0.3 } };
        if (also != null) s = also(s);
        return new Vehicle(s, SimSettings.LoadDefault()) { AutoClutch = true };
    }

    private static void Run(Vehicle v, double seconds, DriverInputs u, Action? each = null)
    {
        for (int k = 0; k < seconds * SimInfo.TickRateHz; k++) { v.Tick(u); each?.Invoke(); }
    }

    [Theory]
    [InlineData(DriveLayout.Rear, new[] { 2, 3 })]
    [InlineData(DriveLayout.Front, new[] { 0, 1 })]
    [InlineData(DriveLayout.All, new[] { 0, 1, 2, 3 })]
    public void PowerReachesTheDrivenWheelsOnly(DriveLayout layout, int[] driven)
    {
        var v = Car(layout);
        v.Reset(0, 0, 0, 15, 2);
        Run(v, 1.0, new DriverInputs { Throttle = 1 });
        for (int i = 0; i < 4; i++)
            if (driven.Contains(i)) Assert.True(v.Diag.Fx[i] > 500, $"wheel {i} pulls only {v.Diag.Fx[i]:F0} N");
            else Assert.True(v.Diag.Fx[i] < 0, $"wheel {i} is not driven but pulls {v.Diag.Fx[i]:F0} N");
        Assert.True(Math.Abs(v.State.PositionE.Y) < 0.01, "runs straight");
        Assert.True(v.State.VelocityE.X > 16.5, $"{v.State.VelocityE.X:F2} m/s");
        Assert.Equal(0, v.State.PivotGuardCount);
    }

    /// <summary>The driveline neither makes nor loses energy beyond its stated losses: the change in stored energy is the logged power.</summary>
    [Theory]
    [InlineData(DriveLayout.Front)]
    [InlineData(DriveLayout.All)]
    public void EnergyBalances(DriveLayout layout)
    {
        double Error(int substeps)
        {
            var s = Car(layout).Spec;
            var v = new Vehicle(s, SimSettings.LoadDefault(), SimInfo.TickRateHz, substeps);
            v.Reset(0, 0, 0, 20, 3);
            var u = new DriverInputs { Throttle = 0.6, SteerCmd = 0.08 };
            for (int k = 0; k < 240; k++) v.Tick(u);
            double e0 = v.MechanicalEnergyJ(), work = 0;
            for (int k = 0; k < 240 * substeps; k++) { v.StepSubstep(u, default, false); work += v.Diag.NonConservativePowerW * v.Dt; }
            return Math.Abs(v.MechanicalEnergyJ() - e0 - work) / Math.Abs(work);
        }
        Assert.True(Error(8) < 0.01, $"{Error(8):P3}");
    }

    /// <summary>From rest on a slippery road four driven wheels beat two.</summary>
    [Fact]
    public void FourWheelDriveLeavesTheLineQuickest()
    {
        double Speed(DriveLayout l)
        {
            var v = Car(l, s => s with { Tyre = s.Tyre with { MuX0 = 0.4, MuY0 = 0.4 } });
            v.Reset(0, 0, 0);
            v.Tick(new DriverInputs { GearUp = true });
            Run(v, 3, new DriverInputs { Throttle = 1 });
            return v.State.VelocityE.X;
        }
        double all = Speed(DriveLayout.All), rear = Speed(DriveLayout.Rear), front = Speed(DriveLayout.Front);
        Assert.True(all > 1.3 * Math.Max(rear, front), $"all {all:F1}, rear {rear:F1}, front {front:F1} m/s");
    }

    /// <summary>Full power in a bend on a slippery road: front drive runs wide, rear drive does not.</summary>
    [Fact]
    public void FrontDrivePushesWideUnderPower()
    {
        double Bend(DriveLayout l)
        {
            var v = Car(l, s => s with { Tyre = s.Tyre with { MuX0 = 0.5, MuY0 = 0.5 } });
            v.Reset(0, 0, 0, 9, 1);
            Run(v, 1.5, new DriverInputs { Throttle = 0.15, SteerCmd = 0.2 });
            Run(v, 0.5, new DriverInputs { Throttle = 1, SteerCmd = 0.2 });
            return v.State.AngularVelocityB.Z / v.State.VelocityE.Length;
        }
        double front = Bend(DriveLayout.Front), rear = Bend(DriveLayout.Rear);
        Assert.True(front < 0.8 * rear, $"front {front:F4}, rear {rear:F4} rad/m");
    }

    /// <summary>1/2 rho CzA v^2 lands on each axle, and nothing changes on a car without wings.</summary>
    [Fact]
    public void DownforcePressesEachAxle()
    {
        var v = Car(DriveLayout.Rear, s => s with { Aero = s.Aero with { LiftAreaFrontM2 = 1.0, LiftAreaRearM2 = 2.0 } });
        var plain = Car(DriveLayout.Rear);
        foreach (var c in new[] { v, plain }) { c.Reset(0, 0, 0, 50, 6); Run(c, 1.5, new DriverInputs { Throttle = 0.5 }); }
        double q = 0.5 * v.Settings.AirDensityKgM3 * v.State.VelocityE.X * v.State.VelocityE.X;
        double total = v.Diag.NormalLoad.Sum() - plain.Diag.NormalLoad.Sum(), front = v.Diag.NormalLoad[0] + v.Diag.NormalLoad[1] - plain.Diag.NormalLoad[0] - plain.Diag.NormalLoad[1];
        Assert.InRange(total / (3.0 * q), 0.97, 1.03);
        Assert.InRange(front / q, 0.85, 1.15);
    }

    [Fact]
    public void FourWheelDriveIsRepeatable()
    {
        ulong Hash()
        {
            var v = Car(DriveLayout.All);
            v.Reset(0, 0, 0, 10, 2);
            Run(v, 2, new DriverInputs { Throttle = 0.8, SteerCmd = 0.3 });
            Run(v, 1, new DriverInputs { Brake = 0.7, Handbrake = 1, SteerCmd = -0.4 });
            return v.State.Hash();
        }
        Assert.Equal(Hash(), Hash());
    }
}
