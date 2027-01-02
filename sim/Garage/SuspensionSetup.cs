using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Garage;

/// <summary>
/// Ride height (PHYSICS_MODEL §7.6, <c>ride_height_v1</c>) and bilinear dampers (§7.8, <c>damper_bilinear_v1</c>) as pure
/// functions on the assembled car. The garage calls them only when an active option carries one of their model inputs, so
/// the stock car never passes through here.
/// </summary>
public static class SuspensionSetup
{
    private const string RideFront = "ride_height_delta_front", RideRear = "ride_height_delta_rear", DamperPrefix = "damper_";

    public static bool Handles(string modelInput) =>
        modelInput is RideFront or RideRear || modelInput.StartsWith(DamperPrefix, StringComparison.Ordinal);

    // ------------------------------------------------------------------ ride height

    /// <summary>Per-axle ride-height change of the active options, positive = higher. [m]</summary>
    public static (double Front, double Rear) RideHeightDelta(IEnumerable<GarageOption> options)
    {
        double f = 0, r = 0;
        foreach (var mi in options.SelectMany(o => o.ModelInputs))
        {
            if (mi.Name == RideFront) f += Units.ToSi(mi.Value, mi.Unit, mi.Name);
            else if (mi.Name == RideRear) r += Units.ToSi(mi.Value, mi.Unit, mi.Name);
        }
        return (f, r);
    }

    /// <summary>How much a taller or shorter tyre lifts each axle: the "add" entries on the unloaded radius; a rear-axle part lifts the rear only. [m]</summary>
    public static (double Front, double Rear) TyreLift(IEnumerable<GarageOption> options)
    {
        double f = 0, r = 0;
        foreach (var o in options)
            foreach (var e in o.Entries.Where(e => e.Key == "tyre.radius_unloaded" && e.Op == "add"))
            {
                double dz = Units.ToSi(e.Value, e.Unit, e.Key);
                if (o.Axle != "rear") f += dz;
                r += dz;
            }
        return (f, r);
    }

    /// <summary>
    /// Cup minimum ride height (RR-001 Art. 3.4.7, dry) on the lowest point between the axles. The floor line is straight, so
    /// its lowest point is at the lower axle.
    /// </summary>
    public static void CheckRideHeight(ParameterDatabase db, (double Front, double Rear) dz, GarageMode mode)
    {
        if (mode != GarageMode.Cup) return;
        double height = db.Scalar("suspension.static_ride_height_cup") + Math.Min(dz.Front, dz.Rear);
        double min = db.Scalar("dimensions_mass.ride_height_min_dry");
        db.ThrowIfMissing();
        if (height < min - 1e-9)
            throw new FormatException($"Ride height {height / Units.InToM:F3} in is below the Cup minimum {min / Units.InToM:F3} in (RR-001).");
    }

    /// <summary>
    /// Moves the CG with the sprung mass only: Δh = (m_s / M)·Δz(x_cg), Δz(x) linear between the axles. The unsprung mass
    /// stays on the road. The rake rotation of the inertia and the shift of the unsprung share about the CG are second order
    /// and neglected (architecture §4.5).
    /// </summary>
    public static MassProperties RaiseSprungMass(MassProperties m, ParameterDatabase db, (double Front, double Rear) dz)
    {
        double L = db.Scalar("dimensions_mass.wheelbase_max");
        double unsprung = 2 * (db.Scalar("dimensions_mass.unsprung_mass_front") + db.Scalar("dimensions_mass.unsprung_mass_rear"));
        db.ThrowIfMissing();
        double atCg = dz.Front + (dz.Rear - dz.Front) * m.CgToFrontAxleM / L;
        return m with { CgHeightM = m.CgHeightM + atCg * (m.MassKg - unsprung) / m.MassKg };
    }

    /// <summary>
    /// Raising the car on its perches drops the wheel from the body. So the bump stop starts Δz later in compression, the wheel can hang down
    /// Δz less, and it rests at another place of the way its suspension leads it (§7.20): other roll centre, other camber gain.
    /// </summary>
    public static CarSpec ShiftWheels(CarSpec spec, (double Front, double Rear) dz)
    {
        if (dz == (0, 0)) return spec;
        var corners = spec.Corners.Select((c, i) => (Corner: c, Up: i < 2 ? dz.Front : dz.Rear))
            .Select(x => x.Corner with { BumpStopStartM = x.Corner.BumpStopStartM + x.Up, DroopFromRestM = x.Corner.DroopFromRestM - x.Up }).ToArray();
        if (corners.Any(c => c.BumpStopStartM <= c.DesignCompressionM)) throw new FormatException("Too low: the car would rest on its bump stops.");
        if (corners.Any(c => c.DroopFromRestM <= 0)) throw new FormatException("Too high: the wheels would hang on their stops.");
        return spec with { Corners = corners, Movement = spec.Movement?.Raised(dz.Front, dz.Rear) };
    }

    // ------------------------------------------------------------------ dampers

    public static bool HasDamperCurve(IEnumerable<GarageOption> options) =>
        options.Any(o => o.ModelInputs.Any(mi => mi.Name.StartsWith(DamperPrefix, StringComparison.Ordinal)));

    /// <summary>
    /// Any damper input puts the published force-speed curve (suspension.damper_fv_*_typical) on all four corners. A click
    /// option scales one direction of one axle: input <c>damper_ratio_{low|high}_{bump|rebound}_{front|rear}</c> multiplies the
    /// curve at its slowest and its fastest point, linear in speed between them.
    /// </summary>
    public static CarSpec ApplyDamperCurves(CarSpec spec, IReadOnlyCollection<GarageOption> options, ParameterDatabase db)
    {
        if (!HasDamperCurve(options)) return spec;
        var ratio = new Dictionary<string, double>(StringComparer.Ordinal);
        foreach (var mi in options.SelectMany(o => o.ModelInputs).Where(mi => mi.Name.StartsWith(DamperPrefix, StringComparison.Ordinal)))
        {
            if (mi.Name == "damper_curve")
            {
                if (mi.Text != "typical") throw new FormatException($"Unknown damper_curve '{mi.Text}'.");
            }
            else ratio[mi.Name] = mi.Value;
        }
        return WithPublishedCurve(spec, db, ratio);
    }

    /// <summary>The published curve on all four corners: the Cup car's standard dampers (suspension.damper_curve_on, ADR-250).</summary>
    public static CarSpec WithPublishedCurve(CarSpec spec, ParameterDatabase db, IReadOnlyDictionary<string, double> ratio)
    {
        var corners = new CornerSpec[4];
        foreach (bool front in new[] { true, false })
        {
            string axle = front ? "front" : "rear";
            var rows = db.Rows($"suspension.damper_fv_{axle}_typical");
            double mr = db.Scalar($"suspension.motion_ratio_{axle}");
            db.ThrowIfMissing();
            var bump = Fit(Direction(rows, +1, "bump"));
            var reb = Fit(Direction(rows, -1, "rebound"));
            for (int i = front ? 0 : 2; i < (front ? 2 : 4); i++)
                corners[i] = spec.Corners[i] with
                {
                    // Wheel-referred: force x MR, speed / MR, so slope x MR^2.
                    DampingBumpNsPerM = bump.C1 * mr * mr, DampingBumpHighNsPerM = bump.C2 * mr * mr, DamperKneeBumpMs = bump.Knee / mr,
                    DampingReboundNsPerM = reb.C1 * mr * mr, DampingReboundHighNsPerM = reb.C2 * mr * mr, DamperKneeReboundMs = reb.Knee / mr,
                };

            (double V, double F)[] Direction(double[][] table, int sign, string dir)
            {
                var pts = table.Where(r => r[0] * sign > 0).Select(r => (V: Math.Abs(r[0]), F: Math.Abs(r[1]))).OrderBy(p => p.V).ToArray();
                double lo = ratio.GetValueOrDefault($"damper_ratio_low_{dir}_{axle}", 1), hi = ratio.GetValueOrDefault($"damper_ratio_high_{dir}_{axle}", 1);
                double v0 = pts[0].V, v1 = pts[^1].V;
                return pts.Select(p => (p.V, p.F * (lo + (hi - lo) * (p.V - v0) / (v1 - v0)))).ToArray();
            }
        }
        return spec with { Corners = corners };
    }

    /// <summary>
    /// Bilinear fit of a digressive curve (shaft values, one direction): c1 through the origin and the slowest point, c2 through
    /// the two fastest points, the knee where the two lines meet. Three points give three coefficients, so nothing is tuned.
    /// </summary>
    public static (double C1, double C2, double Knee) Fit(IReadOnlyList<(double V, double F)> p)
    {
        if (p.Count < 3) throw new FormatException("A bilinear damper fit needs three points per direction.");
        var (a, b) = (p[^2], p[^1]);
        double c1 = p[0].F / p[0].V, c2 = (b.F - a.F) / (b.V - a.V);
        double knee = (a.F - c2 * a.V) / (c1 - c2);
        if (!(c1 > c2 && c2 >= 0 && knee > 0 && knee < b.V)) throw new FormatException("The damper curve is not digressive; the bilinear fit does not apply.");
        return (c1, c2, knee);
    }
}
