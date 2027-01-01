using System.Linq;
using System.Text.Json;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Tests;

/// <summary>Shared fixtures: the database car (with stage-1 test values) and sim settings.</summary>
public static class TestCar
{
    private static CarSpec? _spec;
    private static SimSettings? _settings;
    public static CarSpec Spec => _spec ??= CarSpec.LoadDefault();
    private static CarSpec? _plain;
    /// <summary>The Cup car with straight-line dampers and straight wheels, for hand calculations that assume both
    /// (the standard car has the published damper curve and toe since ADR-250).</summary>
    public static CarSpec Plain => _plain ??= CarSpecAssembler.Assemble(ParameterDatabase.Load(
        ParameterDatabase.FindRepoFile("config/vehicle/mx5_cup_2026.json"), ParameterDatabase.FindRepoFile("config/vehicle/stage1_test_values.json"))
        .WithOverrides(new[] { ("damper_curve_on", "none"), ("toe_front", "mm"), ("toe_rear", "mm") }.Select(k => new ParameterEntry("suspension." + k.Item1,
            JsonSerializer.SerializeToElement(0.0), k.Item2, "ASSUMED", null, false, null))), Settings);
    public static SimSettings Settings => _settings ??= SimSettings.LoadDefault();

    public static Vehicle Make(CarSpec? spec = null, int tickRateHz = SimInfo.TickRateHz, int substeps = SimInfo.SubstepsPerTick) =>
        new(spec ?? Spec, Settings, tickRateHz, substeps);
}
