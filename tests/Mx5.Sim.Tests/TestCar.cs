using Mx5.Sim.Model;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Tests;

/// <summary>Shared fixtures: the database car (with stage-1 test values) and sim settings.</summary>
public static class TestCar
{
    private static CarSpec? _spec;
    private static SimSettings? _settings;
    public static CarSpec Spec => _spec ??= CarSpec.LoadDefault();
    public static SimSettings Settings => _settings ??= SimSettings.LoadDefault();

    public static Vehicle Make(CarSpec? spec = null, int tickRateHz = SimInfo.TickRateHz, int substeps = SimInfo.SubstepsPerTick) =>
        new(spec ?? Spec, Settings, tickRateHz, substeps);
}
