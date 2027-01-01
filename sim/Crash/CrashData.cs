using System;
using System.IO;
using System.Text.Json;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Crash;

/// <summary>Numbers of <c>config/sim/crash.json</c> in SI units (ADR-190).</summary>
public sealed record CrashData
{
    /// <summary>Crush force per metre of width at the first lasting dent, and its growth with depth. [N/m], [N/m²]</summary>
    public double A { get; init; }
    public double B { get; init; }
    public double SideStrength { get; init; }
    public double RearStrength { get; init; }
    public double MaxFrontM { get; init; }
    public double MaxRearM { get; init; }
    public double MaxSideM { get; init; }
    public double ReboundMs { get; init; }
    public double ContactHeightM { get; init; }
    public double BendToeRad { get; init; }
    public double BendGripLoss { get; init; }
    public double BendDrag { get; init; }
    public double LeakS { get; init; }
    public double OverheatLoss { get; init; }
    public double CrushedDrag { get; init; }

    public static CrashData Load(string path)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(path));
        double V(string k) => doc.RootElement.GetProperty(k).GetProperty("value").GetDouble();
        return new CrashData
        {
            A = V("crush_a_n_per_m"), B = V("crush_b_n_per_m2"), SideStrength = V("side_strength"), RearStrength = V("rear_strength"),
            MaxFrontM = V("max_crush_front_m"), MaxRearM = V("max_crush_rear_m"), MaxSideM = V("max_crush_side_m"),
            ReboundMs = V("rebound_ms"), ContactHeightM = V("contact_height_m"),
            BendToeRad = V("bend_toe_deg") * Math.PI / 180, BendGripLoss = V("bend_grip_loss"), BendDrag = V("bend_drag"),
            LeakS = V("leak_s"), OverheatLoss = V("overheat_loss"), CrushedDrag = V("crushed_drag"),
        };
    }

    public static CrashData LoadDefault(string? start = null) => Load(ParameterDatabase.FindRepoFile(Path.Combine("config", "sim", "crash.json"), start));
}
