using System;
using System.Linq;
using Mx5.Sim.Garage;
using Xunit;

namespace Mx5.Sim.Tests;

/// <summary>ND parts added from research/modifications (2026-12-26): published figure in, right car out. T-MOD-CAT-1/2 cover the rest.</summary>
public class NdPartsTests
{
    private static readonly GarageService G = GarageService.LoadDefault();
    private static readonly GarageResult Stock = G.Apply(G.DefaultSelection("road_nd2_club", GarageMode.Open));

    private static GarageResult Fit(string slot, string id) =>
        G.Apply(G.ToBuild(G.DefaultSelection("road_nd2_club", GarageMode.Open)).WithComponent(slot, id));

    [Theory]
    [InlineData("meisterr_zetasport", 78453.2, 39226.6)]
    [InlineData("meisterr_zetarace", 117679.8, 58839.9)]
    [InlineData("koni_gts", 61294.4, 30647.2)]
    [InlineData("bilstein_b14", 60068.5, 40104.0)]
    [InlineData("fm_fox", 70050.7, 39403.5)]
    [InlineData("tein_mono_sport", 68646.6, 49033.2)]
    public void Coilovers_ScaleTheWheelRate_AndKeepTheStockDamper(string id, double front, double rear)
    {
        var s = Fit("springs", "suspension." + id).Spec;
        Assert.Equal(front / 27300, s.Corners[0].WheelRateNPerM / Stock.Spec.Corners[0].WheelRateNPerM, 4);
        Assert.Equal(rear / 17500, s.Corners[2].WheelRateNPerM / Stock.Spec.Corners[2].WheelRateNPerM, 4);
        Assert.Equal(Stock.Spec.Corners[0].DampingBumpNsPerM, s.Corners[0].DampingBumpNsPerM);
    }

    [Theory]
    [InlineData("wheels", "wheels.kogeki_17x8", 4 * (15.95 * 0.45359237 - 8.07))]
    [InlineData("wheels", "wheels.kogeki_17x9", 4 * (16.8 * 0.45359237 - 8.07))]
    [InlineData("weight_reduction", "weight_reduction.antigravity_atx20", -22 * 0.45359237)]
    [InlineData("propshaft", "gearbox.propshaft_carbon_dss", -0.45359237)]
    [InlineData("intake_exhaust", "intake_exhaust.roadstersport_super_street", -7 * 0.45359237)]
    public void LighterParts_RemoveExactlyTheirMass(string slot, string id, double kg) =>
        Assert.Equal(kg, Fit(slot, id).Spec.MassKg - Stock.Spec.MassKg, 2);

    [Fact]
    public void Lowering_MovesTheCentreOfGravityDown_AndStopsAtTheBumpStops()
    {
        var tein = Fit("springs", "suspension.tein_mono_sport").Spec;
        Assert.InRange(1000 * (tein.CgHeightM - Stock.Spec.CgHeightM), -38, -28); // 35-40 mm of the sprung mass
        Assert.Equal(-0.040, G.LookOf(G.ToSelection(G.ToBuild(G.DefaultSelection("road_nd2_club", GarageMode.Open)).WithComponent("springs", "suspension.tein_mono_sport"))).DropFrontM, 6);
        var low = G.ToSelection(G.ToBuild(G.DefaultSelection("road_nd2_club", GarageMode.Open)).WithComponent("springs", "suspension.tein_mono_sport")).With("coilover_height", "down20");
        Assert.Contains(G.Check(low), e => e.Contains("bump stops"));
    }

    [Fact]
    public void Clutch_HoldsItsPublishedTorque() => Assert.Equal(461.0, Fit("clutch", "clutch.fm_nd").Spec.Drivetrain.ClutchCapacityNm, 1);

    [Fact]
    public void AllTogether_IsLegal_AndStockReturnsExactly()
    {
        var b = G.ToBuild(G.DefaultSelection("road_nd2_club", GarageMode.Open));
        var full = b.WithComponent("springs", "suspension.koni_gts").WithComponent("sway_bars", "suspension.fm_sway_bars").WithComponent("wheels", "wheels.kogeki_17x8")
            .WithComponent("weight_reduction", "weight_reduction.antigravity_atx20").WithComponent("propshaft", "gearbox.propshaft_carbon_dss")
            .WithComponent("engine", "engine.bbr_turbo_stage1_class").WithComponent("clutch", "clutch.fm_nd").WithComponent("intake_exhaust", "intake_exhaust.roadstersport_super_street");
        Assert.Empty(G.Check(full));
        double kg = 4 * (15.95 * 0.45359237 - 8.07) - (22 + 1 + 7) * 0.45359237;
        Assert.Equal(kg, G.Apply(full).Spec.MassKg - Stock.Spec.MassKg, 2);
        Assert.Empty(ModificationTests.BitDiff(Stock.Spec, G.Apply(b).Spec));
    }
}
