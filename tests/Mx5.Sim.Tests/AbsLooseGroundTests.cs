using System;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Surface;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>ABS on loose ground (KL-063, ADR-051; PHYSICS_MODEL §7.13b).</summary>
public class AbsLooseGroundTests(ITestOutputHelper output)
{
    private static readonly SurfaceTable Table = SurfaceTable.LoadDefault();
    private static CarSpec Road => RoadTestValidationTests.Spec("road_nd2_club");

    /// <summary>Full-pedal straight stop from 60 km/h in neutral: distance and the largest front slip above 3 m/s.</summary>
    private static (double DistM, double MaxSlip) Stop(CarSpec spec, string surface)
    {
        var car = new Vehicle(spec, TestCar.Settings) { Surfaces = SurfaceLayer.Uniform(Table, surface) };
        car.Reset(0, 0, 0, 60 / 3.6, 0);
        double worst = 0;
        var u = new DriverInputs { Brake = 1.0 };
        for (int k = 0; k < 30 * 1920 && car.State.VelocityE.X > 0.05; k++)
        {
            car.StepSubstep(u, default, k % car.SubstepsPerTick == 0);
            double v = car.State.VelocityE.X;
            if (v > 3) worst = Math.Max(worst, (v - car.State.WheelSpin[0] * spec.TyreAt(0).RollingRadiusM) / v);
        }
        return (car.State.PositionE.X, worst);
    }

    /// <summary>RR-142: ABS stops on loose gravel are on average 27.2 % longer than with locked wheels (calibration check).</summary>
    [Fact]
    public void Gravel_StopsAreLongerByThePublishedAmount()
    {
        var abs = Stop(Road, "gravel"); var locked = Stop(Road with { AbsEnabled = false }, "gravel");
        output.WriteLine($"60-0 km/h gravel: ABS {abs.DistM:F2} m, locked {locked.DistM:F2} m, ratio {abs.DistM / locked.DistM:F3}");
        Assert.InRange(abs.DistM / locked.DistM, 1.25, 1.29);
        Assert.True(abs.MaxSlip < 0.5, "a wheel came close to lock-up");
    }

    [Theory]
    [InlineData("asphalt")] [InlineData("dirt")] [InlineData("mud")] [InlineData("grass")]
    public void ElsewhereAbsNeverLocksAndStopsNoLater(string surface)
    {
        var abs = Stop(Road, surface); var locked = Stop(Road with { AbsEnabled = false }, surface);
        output.WriteLine($"60-0 km/h {surface}: ABS {abs.DistM:F2} m (largest slip {abs.MaxSlip:F2}), locked {locked.DistM:F2} m");
        Assert.True(abs.MaxSlip < 0.5, $"{surface}: slip {abs.MaxSlip:F2}");
        Assert.True(abs.DistM <= locked.DistM);
    }

    /// <summary>The limit and the surface scaling do nothing on a sealed surface: the same state, bit for bit.</summary>
    [Fact]
    public void Asphalt_IsUntouchedByTheLooseGroundLimit()
    {
        ulong Run(CarSpec spec)
        {
            var car = new Vehicle(spec, TestCar.Settings) { Surfaces = SurfaceLayer.Uniform(Table, "asphalt") };
            car.Reset(0, 0, 0, 60 / 3.6, 0);
            var u = new DriverInputs { Brake = 1.0, SteerCmd = 0.1 };
            for (int k = 0; k < 2 * 1920; k++) car.StepSubstep(u, default, k % car.SubstepsPerTick == 0);
            return car.State.Hash();
        }
        Assert.Equal(Run(Road with { AbsTargetSlipMax = 1.0 }), Run(Road));
    }
}
