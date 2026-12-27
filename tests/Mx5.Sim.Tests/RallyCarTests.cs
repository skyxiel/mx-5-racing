using System;
using System.Linq;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Surface;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>The rally car presets (ADR-052).</summary>
public class RallyCarTests(ITestOutputHelper output)
{
    private static readonly GarageService G = CatalogueTests.G;
    private static CarSpec Spec(string preset) => G.Apply(G.Preset(preset).Selection).Spec;

    [Theory]
    [InlineData("rally_car")]
    [InlineData("rally_car_turbo")]
    public void Preset_IsHigherSofterAndHasMoreBumpTravel(string id)
    {
        var sel = G.Preset(id).Selection;
        Assert.Empty(G.Check(sel));
        CarSpec s = Spec(id), cup = Spec("cup_spec");
        var look = G.LookOf(sel);
        output.WriteLine($"{id}: {s.MassKg:F0} kg, CG {cup.CgHeightM:F3} -> {s.CgHeightM:F3} m, radius {s.Tyre.UnloadedRadiusM:F4} m, drawn {look.DropFrontM * 1000:F1} mm higher");
        Assert.InRange(s.CgHeightM - cup.CgHeightM, 0.055, 0.066);          // 50 mm x sprung share + 15.8 mm, less the guard
        Assert.InRange(look.DropFrontM, 0.0657, 0.0659);
        for (int i = 0; i < 4; i++)
        {
            double Gap(CarSpec c) => c.Corners[i].BumpStopStartM - c.Corners[i].DesignCompressionM;
            output.WriteLine($"  corner {i}: wheel rate {s.Corners[i].WheelRateNPerM:F0} N/m, bump travel {Gap(cup) * 1000:F0} -> {Gap(s) * 1000:F0} mm, damping {s.Corners[i].DampingBumpNsPerM:F0}/{s.Corners[i].DampingReboundNsPerM:F0} N s/m");
            Assert.Equal(0.050, Gap(s) - Gap(cup), 3);                       // the taller tyre adds none
            Assert.True(s.Corners[i].WheelRateNPerM < cup.Corners[i].WheelRateNPerM);
        }
    }

    [Fact]
    public void KeepsItsWheelsOnRoughGroundBetterThanTheRaceCar()
    {
        var table = SurfaceTable.LoadDefault();
        (double Var, double Air) Run(CarSpec spec)
        {
            var car = new Vehicle(spec, TestCar.Settings) { Surfaces = SurfaceLayer.Uniform(table, "dirt") };
            car.Reset(0, 0, 0, 20, 3);
            double sum = 0, sq = 0, air = 0; int n = 0;
            for (int k = 0; k < 8 * 1920; k++)
            {
                car.StepSubstep(new DriverInputs { Throttle = 0.25 }, default, k % car.SubstepsPerTick == 0);
                if (k < 1920) continue;
                for (int i = 0; i < 4; i++) { double r = car.Diag.NormalLoad[i] / spec.Corners[i].StaticLoadN; sum += r; sq += r * r; n++; if (r <= 0) air++; }
            }
            return (Math.Sqrt(sq / n - sum / n * (sum / n)), air / n);
        }
        var cup = Run(Spec("cup_spec")); var rally = Run(Spec("rally_car"));
        output.WriteLine($"wheel load variation: race car {cup.Var:F3} (off the ground {cup.Air:P1}), rally car {rally.Var:F3} ({rally.Air:P1})");
        Assert.True(rally.Var < cup.Var);
    }
}
