namespace Mx5.Sim;

/// <summary>Fixed timing of the physics core (ADR-030).</summary>
public static class SimInfo
{
    /// <summary>Physics updates per second, fixed by the owner's brief.</summary>
    public const int TickRateHz = 240;

    /// <summary>Internal substeps per tick: 8, so dt = 1/1920 s (ADR-031; the ADR-026 fallback).</summary>
    public const int SubstepsPerTick = 8;

    /// <summary>Tick length [s].</summary>
    public const double TickDtS = 1.0 / TickRateHz;

    /// <summary>Substep length [s].</summary>
    public const double SubstepDtS = TickDtS / SubstepsPerTick;
}
