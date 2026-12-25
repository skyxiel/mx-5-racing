using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Garage;

/// <summary>
/// Engine curve composition (PHYSICS_MODEL §7.10, <c>engine_curve_mods_v1</c>) and the clutch capacity check (§7.12,
/// <c>clutch_v1</c>). Pure functions; the stock car never passes through <see cref="Compose"/>.
/// </summary>
public static class PowertrainParts
{
    public static EngineCurve ParseCurve(JsonElement e, string file)
    {
        string kind = e.GetProperty("kind").GetString() ?? "";
        if (kind is not ("ratio" or "table")) throw new FormatException($"{file}: engine_curve kind '{kind}' (ratio | table).");
        var pts = e.GetProperty("points").EnumerateArray().Select(p => p.EnumerateArray().Select(x => x.GetDouble()).ToArray()).ToArray();
        if (pts.Length == 0 || pts.Any(p => p.Length != 2 || !(p[1] > 0))) throw new FormatException($"{file}: engine_curve points are [rpm, positive value].");
        if (pts.Zip(pts.Skip(1)).Any(z => z.Second[0] <= z.First[0])) throw new FormatException($"{file}: engine_curve speeds must ascend.");
        return new EngineCurve(kind, pts.Select(p => Units.ToSi(p[0], "rpm", "engine_curve")).ToArray(), pts.Select(p => p[1]).ToArray());
    }

    /// <summary>
    /// T_WOT(ω) = T_base(ω)·g(ω) on the union of both sets of knots (so the product is exact at every knot of either curve),
    /// or the replacement table. Inertia, closed-throttle torque and the rev limit are unchanged.
    /// </summary>
    public static EngineSpec Compose(EngineSpec engine, EngineCurve curve)
    {
        if (curve.Kind == "table") return engine with { WotSpeedRadS = [.. curve.SpeedRadS], WotTorqueNm = [.. curve.Value] };
        var w = engine.WotSpeedRadS;
        var knots = w.Concat(curve.SpeedRadS.Where(x => x > w[0] && x < w[^1])).Distinct().OrderBy(x => x).ToArray();
        return engine with { WotSpeedRadS = knots, WotTorqueNm = knots.Select(x => Interp(w, engine.WotTorqueNm, x) * Interp(curve.SpeedRadS, curve.Value, x)).ToArray() };
    }

    /// <summary>One sentence when the clutch cannot carry the engine's peak torque, else null (architecture §6.5).</summary>
    public static string? ClutchShortfall(CarSpec s)
    {
        double peak = s.Engine.WotTorqueNm.Max(), cap = s.Drivetrain.ClutchCapacityNm;
        return cap < peak ? $"The clutch slips at full torque: it holds {cap:F0} N m and the engine makes {peak:F0} N m." : null;
    }

    private static double Interp(IReadOnlyList<double> x, IReadOnlyList<double> y, double at)
    {
        if (at <= x[0]) return y[0];
        if (at >= x[^1]) return y[^1];
        int i = 1;
        while (x[i] < at) i++;
        if (x[i] == at) return y[i];
        return y[i - 1] + (y[i] - y[i - 1]) * (at - x[i - 1]) / (x[i] - x[i - 1]);
    }
}
