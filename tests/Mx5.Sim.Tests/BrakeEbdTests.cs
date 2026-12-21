using System;
using Mx5.Sim;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// EBD (ADR-036.2, PHYSICS_MODEL §7.13a). R-BRK-1 from docs/phase2/ABS_and_Braking_Investigation.md §7:
/// with EBD, at no pedal does a rear wheel lock before a front one.
/// </summary>
public class BrakeEbdTests(ITestOutputHelper output)
{
    private const double V60 = 26.8224; // 60 mph [m/s]

    /// <summary>Straight stop from 60 mph in neutral at a constant pedal. A wheel counts as locked once its slip
    /// (V - Omega R_e)/V exceeds 0.5 while V > 2 m/s. Returns the first lock time per axle (NaN = never).</summary>
    private static (double FrontLockS, double RearLockS, double DistM, int EbdSubsteps) Stop(CarSpec spec, double pedal)
    {
        var car = new Vehicle(spec, TestCar.Settings);
        car.Reset(0, 0, 0, V60, 0);
        double tf = double.NaN, trr = double.NaN, x0 = car.State.PositionE.X;
        int ebd = 0;
        var u = new DriverInputs { Brake = pedal };
        for (int k = 0; k < 20 * 1920 && car.State.VelocityE.X > 0.05; k++)
        {
            car.StepSubstep(u, default, k % car.SubstepsPerTick == 0);
            double v = car.State.VelocityE.X;
            for (int i = 0; i < 4; i++)
            {
                if (car.Diag.EbdLimited[i]) ebd++;
                double re = spec.TyreAt(i).RollingRadiusM;
                if (v > 2 && (v - car.State.WheelSpin[i] * re) / v > 0.5)
                {
                    if (i < 2 && double.IsNaN(tf)) tf = car.SimTimeS;
                    if (i >= 2 && double.IsNaN(trr)) trr = car.SimTimeS;
                }
            }
        }
        return (tf, trr, car.State.PositionE.X - x0, ebd);
    }

    [Fact]
    public void RBrk1_Ebd_NoRearLockBeforeFront()
    {
        foreach (var (id, spec) in new[] { ("cup_2026", TestCar.Spec), ("road_nd2_club", RoadTestValidationTests.Spec("road_nd2_club")) })
        {
            Assert.True(spec.EbdEnabled, $"{id}: EBD expected on (DB brakes.ebd_enabled)");
            foreach (double pedal in new[] { 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0 })
            {
                var r = Stop(spec, pedal);
                var off = Stop(spec with { EbdEnabled = false }, pedal);
                output.WriteLine($"{id} pedal {pedal:F1}: EBD on: first lock front {r.FrontLockS:F3} s, rear {r.RearLockS:F3} s, 60-0 {r.DistM:F2} m, EBD-limited wheel-substeps {r.EbdSubsteps} | EBD off (hardware rear, contrast): front {off.FrontLockS:F3} s, rear {off.RearLockS:F3} s, {off.DistM:F2} m");
                if (!double.IsNaN(r.RearLockS))
                    Assert.True(!double.IsNaN(r.FrontLockS) && r.FrontLockS <= r.RearLockS, $"{id} pedal {pedal}: rear locked at {r.RearLockS:F3} s before the front ({r.FrontLockS:F3} s)");
            }
        }
    }

    /// <summary>EBD is identity when it is off or below the cut-out speed: a stop from below the cut-out matches EBD off bit for bit.</summary>
    [Fact]
    public void Ebd_InactiveBelowCutout_BitIdentical()
    {
        var spec = TestCar.Spec;
        double v0 = 0.9 * spec.EbdCutoutSpeedMs;
        ulong Run(CarSpec s)
        {
            var car = new Vehicle(s, TestCar.Settings);
            car.Reset(0, 0, 0, v0, 0);
            var u = new DriverInputs { Brake = 1.0 };
            for (int k = 0; k < 2 * 1920; k++) car.StepSubstep(u, default, k % car.SubstepsPerTick == 0);
            return car.State.Hash();
        }
        Assert.Equal(Run(spec with { EbdEnabled = false }), Run(spec));
    }
}
