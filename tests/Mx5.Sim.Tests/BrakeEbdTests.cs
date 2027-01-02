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
    // ---------------------------------------------------------------------------------------------------------------
    // ABS, road car only (ADR-036.2 stage D; R-BRK-2..4 of ABS_and_Braking_Investigation.md §7). Cup: off (UNKNOWN).
    // ---------------------------------------------------------------------------------------------------------------

    private static CarSpec Road => RoadTestValidationTests.Spec("road_nd2_club");

    [Fact]
    public void Abs_CapabilityGated_RoadOnCupOff()
    {
        Assert.True(Road.AbsEnabled, "road car: ABS standard (RR-179)");
        Assert.False(TestCar.Spec.AbsEnabled, "Cup: ABS off (race-trim status UNKNOWN)");
    }

    /// <summary>No lock-up with ABS: road car, pedal 0.3–1.0 from 60 mph, no wheel exceeds 50 % slip above 2 m/s.</summary>
    [Fact]
    public void Abs_NoLockUp_PedalSweep()
    {
        foreach (double pedal in new[] { 0.3, 0.5, 0.7, 1.0 })
        {
            var r = Stop(Road, pedal);
            output.WriteLine($"road ABS pedal {pedal:F1}: first lock front {r.FrontLockS:F3} s, rear {r.RearLockS:F3} s, 60-0 {r.DistM:F2} m");
            Assert.True(double.IsNaN(r.FrontLockS) && double.IsNaN(r.RearLockS), $"pedal {pedal}: a wheel locked");
        }
    }

    /// <summary>
    /// R-BRK-2: RT-4 with ABS is no shorter than the test-only ideal slip limiter (target 0.10, ABS off) and at most 5 %
    /// longer. R-BRK-3: ABS off reproduces the stage-B RT-4 (45.78 m). R-BRK-4: 8 vs 32 substeps within 0.5 %.
    /// RT-4 is reported against the 34.1 m reference; nothing is tuned to it.
    /// </summary>
    [Fact]
    public void RBrk2to4_Rt4_WithAbs()
    {
        var road = Road;
        var abs8 = BrakingInvestigationTests.Stop("RT-4 ABS", road).R;
        var abs32 = BrakingInvestigationTests.Stop("RT-4 ABS 32 sub", road, substeps: 32).R;
        var off = BrakingInvestigationTests.Stop("RT-4 ABS off", road with { AbsEnabled = false }).R;
        var ideal = BrakingInvestigationTests.Stop("ideal limiter", road with { AbsEnabled = false },
            lim: new BrakingInvestigationTests.LimiterCfg(0.10, 10, 1.0)).R;
        output.WriteLine($"RT-4 60-0 (road): ABS {abs8.DistM:F2} m (32 sub {abs32.DistM:F2} m), ABS off {off.DistM:F2} m, test-only ideal slip limiter {ideal.DistM:F2} m; reference 34.1 m (B1): ABS ratio {abs8.DistM / 34.1:F3} (CALIBRATION CHECK since ADR-037: road mu fitted to this target)");
        Assert.True(abs8.DistM >= ideal.DistM - 0.05 && abs8.DistM <= 1.05 * ideal.DistM, "R-BRK-2: ideal <= ABS <= ideal + 5 %");
        // R-BRK-3 pin moved by ADR-037 P-4 (road mu_x0 1.00 -> 1.196): ABS off 45.78 -> 38.92 m (TEST_RESULTS 2026-12-24).
        // Aero drag in the car (ADR-034 item 3, road CdA 0.7 ASSUMED): 38.92 -> 38.41 m (TEST_RESULTS 2026-12-24, aero).
        // ADR-038 refit (road mu_x0 1.196 -> 1.179, drag on): ABS off 38.41 -> 38.90 m (TEST_RESULTS 2026-12-24).
        // ADR-324 (wheels on their paths, road tyre fitted again to the same two figures): ABS off 38.90 -> 38.96 m.
        Assert.InRange(off.DistM, 38.91, 39.01);
        Assert.True(Math.Abs(abs8.DistM - abs32.DistM) / abs32.DistM < 0.005, "R-BRK-4: substep independence");
    }
}
