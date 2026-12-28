using System;
using System.Collections.Generic;
using System.IO;
using System.Text.Json;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Tyres;

/// <summary>Working range and wet grip of one tyre (component id, or the garage option's short name): full grip between Low and High [deg C]. LossAt30: grip lost 30 deg C outside.</summary>
public sealed record TyreCompound(string Id, double LowC, double HighC, double LossAt30, double Wet, double Life = 1)
{
    /// <summary>Best warm pressure of this tyre on its car [Pa]; 0 = the shared standard.</summary>
    public double StandardPa { get; init; }
    /// <summary>Temperature the tyre starts at when it is warm: a third of the way into its range.</summary>
    public double WarmC => LowC + (HighC - LowC) / 3;
    /// <summary>1 inside the range, falling with the square of the distance outside it, never below 0.6.</summary>
    public double GripAt(double tempC)
    {
        double off = tempC < LowC ? LowC - tempC : tempC > HighC ? tempC - HighC : 0;
        return off == 0 ? 1.0 : Math.Max(0.6, 1 - LossAt30 * off * off / 900);
    }
}

/// <summary>Numbers of config/sim/tyre_conditions.json (all tagged there; most ASSUMED).</summary>
public sealed record TyreConditionData(
    double SurfaceJK, double CoreJK, double SurfaceCoreWK, double RoadWK, double WetRoadWK, double AirWK, double AirWKPerMs,
    double SlipShare, double SlipShareLoose, double RollShare,
    double StandardPa, double DeadBand, double LossAt30Pct, double StiffExp, double RollExp, double LooseGain,
    double WetMu, double WetMuPerMs, double WetMuFloor, double WetGravelMu, double WornWorkJ, double WearHotGain, double WornLoss, double WornWetLoss, double WornMax, IReadOnlyDictionary<string, TyreCompound> Compounds)
{
    public TyreCompound For(string? tyreId) => tyreId != null && (Compounds.TryGetValue(tyreId, out var c) || Compounds.TryGetValue("tyres." + tyreId, out c)) ? c : Compounds["default"];

    public static TyreConditionData LoadDefault(string? start = null)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(ParameterDatabase.FindRepoFile(Path.Combine("config", "sim", "tyre_conditions.json"), start)));
        double V(string group, string key) => doc.RootElement.GetProperty(group).GetProperty(key).GetProperty("value").GetDouble();
        var comp = new Dictionary<string, TyreCompound>();
        foreach (var c in doc.RootElement.GetProperty("compounds").EnumerateObject())
            comp[c.Name] = new(c.Name, c.Value.GetProperty("low").GetDouble(), c.Value.GetProperty("high").GetDouble(), c.Value.GetProperty("loss_at_30").GetDouble(), c.Value.GetProperty("wet").GetDouble(),
                c.Value.TryGetProperty("life", out var lf) ? lf.GetDouble() : 1)
                { StandardPa = c.Value.TryGetProperty("standard_pressure", out var sp) ? sp.GetDouble() : 0 };
        const string t = "thermal", p = "pressure", w = "wet";
        return new(V(t, "surface_heat_capacity"), V(t, "core_heat_capacity"), V(t, "surface_core_conductance"), V(t, "road_conductance"), V(t, "wet_road_conductance"),
            V(t, "air_conductance"), V(t, "air_conductance_per_speed"), V(t, "slip_heat_share"), V(t, "slip_heat_share_loose"), V(t, "rolling_heat_share"),
            V(p, "standard"), V(p, "dead_band"), V(p, "grip_loss_at_30_percent_off"), V(p, "stiffness_exponent"), V(p, "rolling_exponent"), V(p, "loose_grip_gain_at_30_percent_low"),
            V(w, "asphalt_mu"), V(w, "asphalt_mu_per_speed"), V(w, "asphalt_mu_floor"), V(w, "gravel_mu"),
            V("wear", "work_to_worn"), V("wear", "hot_gain_at_30"), V("wear", "grip_loss_when_worn"), V("wear", "wet_loss_when_worn"), V("wear", "most"), comp);
    }
}

/// <summary>
/// Tyre temperature, pressure and wet road (PHYSICS_MODEL §7.17). It only changes the ground factors each tyre is given
/// (<see cref="TyreSurface"/>), so the tyre model itself is untouched, and a Vehicle without it is bit-identical to before.
/// Two temperatures per tyre: the tread surface sets grip, the core sets pressure. One value across the tread.
/// Wear: 0 new, 1 worn out, from the work done sliding on sealed ground.
/// </summary>
public sealed class TyreConditions
{
    private const double AtmPa = 101325, Kelvin = 273.15;
    private readonly TyreConditionData _d;
    private readonly TyreCompound[] _c = new TyreCompound[4];
    private readonly double[] _setPa = new double[4], _muF = [1, 1, 1, 1], _kF = [1, 1, 1, 1], _loose = [1, 1, 1, 1], _rollF = [1, 1, 1, 1];

    public double[] SurfaceC { get; } = new double[4];
    public double[] CoreC { get; } = new double[4];
    /// <summary>Gauge pressure now. [Pa]</summary>
    public double[] PressurePa { get; } = new double[4];
    /// <summary>0 dry .. 1 wet road.</summary>
    public double Wetness { get; private set; }
    public double AirC { get; }
    /// <summary>False: temperatures stay where they start, so only pressure settings and the wet road act.</summary>
    public bool Thermal { get; }
    public bool StartCold { get; }
    /// <summary>0 = tyres do not wear, 1 = real, more = faster. A player setting.</summary>
    public double WearRate { get; set; }
    /// <summary>0 new .. 1 worn out; driving on goes a little beyond.</summary>
    public double[] Wear { get; } = new double[4];
    public TyreCompound Compound(int wheel) => _c[wheel];
    private double StandardPa(int i) => _c[i].StandardPa > 0 ? _c[i].StandardPa : _d.StandardPa;
    /// <summary>Grip left by temperature alone, 0.6..1.</summary>
    public double TemperatureGrip(int i) => Thermal ? _c[i].GripAt(SurfaceC[i]) : 1;

    public TyreConditions(TyreConditionData data, string? frontTyre, string? rearTyre, double pressureDeltaFrontPa = 0, double pressureDeltaRearPa = 0,
        double wetness = 0, double airC = 20, bool thermal = true, bool startCold = false)
    {
        _d = data; Wetness = Math.Clamp(wetness, 0, 1); AirC = airC; Thermal = thermal; StartCold = startCold;
        for (int i = 0; i < 4; i++)
        {
            _c[i] = data.For(i < 2 ? frontTyre : rearTyre ?? frontTyre);
            _setPa[i] = StandardPa(i) + (i < 2 ? pressureDeltaFrontPa : pressureDeltaRearPa);
            if (_setPa[i] < 60000) throw new FormatException("Tyre pressure too low.");
        }
        Reset();
    }

    /// <summary>The road gets wetter or dries.</summary>
    public void SetWetness(double wetness) => Wetness = Math.Clamp(wetness, 0, 1);

    /// <summary>A new set, at its starting temperature.</summary>
    public void FitNew() { Array.Clear(Wear); Reset(); }

    /// <summary>Grip left by wear alone.</summary>
    public double WearGrip(int i) => Wear[i] == 0 ? 1 : 1 - _d.WornLoss * Wear[i] * Wear[i];

    private void AddWear(int i, double work, double loose, double dt)
    {
        double hot = Thermal ? Math.Max(0, SurfaceC[i] - _c[i].HighC) / 30 : 0;
        Wear[i] = Math.Min(_d.WornMax, Wear[i] + WearRate * work * (1 - loose) * (1 + _d.WearHotGain * hot) * dt / (_d.WornWorkJ * _c[i].Life));
    }

    /// <summary>Back to the starting temperature. Wear stays: these are the same tyres.</summary>
    public void Reset()
    {
        for (int i = 0; i < 4; i++) { SurfaceC[i] = CoreC[i] = Thermal && StartCold ? AirC : _c[i].WarmC; Update(i); }
    }

    /// <summary>Pressure and the factors that follow from the present temperatures. The pressure setting is a warm one.</summary>
    private void Update(int i)
    {
        PressurePa[i] = (_setPa[i] + AtmPa) * (CoreC[i] + Kelvin) / (_c[i].WarmC + Kelvin) - AtmPa;
        double ratio = PressurePa[i] / StandardPa(i), off = Math.Max(0, Math.Abs(ratio - 1) - _d.DeadBand);
        double band = Math.Max(0.30 - _d.DeadBand, 0.01);
        double grip = Math.Max(0.7, 1 - _d.LossAt30Pct * off * off / (band * band));
        _muF[i] = grip * TemperatureGrip(i);
        _loose[i] = Math.Clamp(1 - _d.LooseGain * Math.Sign(ratio - 1) * off / band, 0.9, 1.08);
        _kF[i] = off == 0 ? 1 : Math.Pow(ratio, _d.StiffExp);
        _rollF[i] = off == 0 ? 1 : Math.Pow(ratio, _d.RollExp);
    }

    /// <summary>Wet-road factor of tyre i at a speed on a sealed road.</summary>
    public double WetFactor(int i, double speedMs)
    {
        if (Wetness == 0) return 1;
        double mu = Math.Max(_d.WetMuFloor, (_d.WetMu + _d.WetMuPerMs * Math.Max(0, speedMs - 14)) * _c[i].Wet * (1 - _d.WornWetLoss * Math.Min(Wear[i], 1)));
        return 1 + Wetness * (Math.Min(mu, 1) - 1);
    }

    /// <summary>The ground as tyre i meets it now. Everything at 1 returns the input untouched.</summary>
    public TyreSurface Apply(int i, in TyreSurface sf, double speedMs, double rollingCoeff)
    {
        double l = sf.Looseness;
        double rubber = _muF[i] * WearGrip(i), pressure = rubber + l * (_loose[i] - rubber);        // rubber temperature matters on sealed roads, footprint on loose ground
        double f = pressure * (1 + (1 - l) * (WetFactor(i, speedMs) - 1));
        double k = 1 + (1 - l) * (_kF[i] - 1);
        if (f == 1 && k == 1 && _rollF[i] == 1) return sf;
        // Peak slip follows grip / stiffness (brush theory), which also keeps the curve single-peaked (tyres.md §4.4).
        return sf with
        {
            MuScale = sf.MuScale * f, StiffnessScale = sf.StiffnessScale * k, PeakSlipScale = sf.PeakSlipScale * f / k,
            RollingResistanceExtra = sf.RollingResistanceExtra + rollingCoeff * (_rollF[i] - 1),
        };
    }

    /// <summary>Advances the temperatures by one tick from the last substep's forces.</summary>
    public void Step(Vehicle v, double dt)
    {
        if (!Thermal && WearRate == 0) return;
        var s = v.State; var d = v.Diag;
        double road = AirC;
        for (int i = 0; i < 4; i++)
        {
            var ty = v.TyreAt(i).Spec;
            double loose = v.Surfaces == null ? 0 : v.Surfaces.Table[d.SurfaceMain[i]].Tyre.Looseness;
            double rolling = Math.Abs(s.WheelSpin[i]) * ty.RollingRadiusM;
            double vx = v.ContactVx[i], slipX = Math.Abs(s.WheelSpin[i] * ty.RollingRadiusM - vx), slipY = Math.Abs(v.ContactVy[i]);
            double work = d.Contact[i] ? Math.Abs(d.Fx[i]) * slipX + Math.Abs(d.Fy[i]) * slipY : 0;
            if (WearRate > 0) AddWear(i, work, loose, dt);
            if (!Thermal) continue;
            double heat = work * (_d.SlipShare + loose * (_d.SlipShareLoose - _d.SlipShare));
            double roll = ty.RollingResistanceCoeff * d.NormalLoad[i] * rolling * _d.RollShare;
            double ground = d.Contact[i] ? _d.RoadWK + Wetness * (_d.WetRoadWK - _d.RoadWK) : 0;
            double air = _d.AirWK + _d.AirWKPerMs * Math.Abs(vx), across = _d.SurfaceCoreWK * (SurfaceC[i] - CoreC[i]);
            SurfaceC[i] += dt / _d.SurfaceJK * (heat - ground * (SurfaceC[i] - road) - air * (SurfaceC[i] - AirC) - across);
            CoreC[i] += dt / _d.CoreJK * (roll + across - 0.15 * air * (CoreC[i] - AirC));
            SurfaceC[i] = Math.Clamp(SurfaceC[i], -30, 300);
            Update(i);
        }
    }
}
