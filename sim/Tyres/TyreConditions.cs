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
    /// <summary>Uneven wear: share of the work moved to one shoulder per degree of camber and per unit of side force over load, and to the middle per 30 % too much pressure.</summary>
    public double WearCamber { get; init; }
    public double WearSide { get; init; }
    public double WearPressure { get; init; }
    /// <summary>Standing water (see the file).</summary>
    public double FillsFrom { get; init; }
    public double ClearM { get; init; }
    public double ClearLossWorn { get; init; }
    public double PlaneDepthM { get; init; }
    public double PlaneSpeed { get; init; }
    public double PlaneFloor { get; init; }
    public double WaterDrag { get; init; }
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
            V("wear", "work_to_worn"), V("wear", "hot_gain_at_30"), V("wear", "grip_loss_when_worn"), V("wear", "wet_loss_when_worn"), V("wear", "most"), comp)
        {
            WearCamber = V("wear", "across_per_camber_degree"), WearSide = V("wear", "across_per_side_force"), WearPressure = V("wear", "across_at_30_percent_pressure"),
            FillsFrom = V("puddles", "fill_from_wetness"), ClearM = V("puddles", "cleared_by_road_tyre_mm") / 1000, ClearLossWorn = V("puddles", "cleared_loss_when_worn"),
            PlaneDepthM = V("puddles", "full_effect_above_cleared_mm") / 1000, PlaneSpeed = V("puddles", "speed_per_sqrt_kpa") / 3.6, PlaneFloor = V("puddles", "grip_floor"),
            WaterDrag = V("puddles", "drag"),
        };
    }
}

/// <summary>Where a road dries first.</summary>
public interface IDryLine
{
    /// <summary>1 on the line .. 0 beside it, at a point of the ISO ground plane; hint = nearest sample last time, -1 = unknown.</summary>
    double Share(double x, double y, ref int hint);
}

/// <summary>Puddles.</summary>
public interface IStandingWater
{
    /// <summary>Water over the road when it is fully wet [m], at a point of the ISO ground plane; hint as in <see cref="IDryLine"/>.</summary>
    double DepthM(double x, double y, ref int hint);
}

/// <summary>Warmth of the ground and the air (ADR-230).</summary>
public interface IRoadHeat
{
    double AirC { get; }
    /// <summary>Temperature of the ground at a place of the ISO earth frame; normal = its upward unit normal. [deg C]</summary>
    double GroundC(double x, double y, double z, in Vec3 normal, string surface);
}

/// <summary>
/// Tyre temperature, pressure and wet road (PHYSICS_MODEL §7.17). It only changes the ground factors each tyre is given
/// (<see cref="TyreSurface"/>), so the tyre model itself is untouched, and a Vehicle without it is bit-identical to before.
/// Two temperatures per tyre: the tread surface sets grip, the core sets pressure. One value across the tread.
/// Wear: 0 new, 1 worn out, from the work done sliding on sealed ground, shared between the inner edge, middle and outer edge.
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
    /// <summary>Null: the ground is as warm as the air, which then never changes.</summary>
    public IRoadHeat? Heat { get; set; }
    private readonly double _airC;
    public double AirC => Heat?.AirC ?? _airC;
    /// <summary>Temperature of the ground under each tyre. [deg C]</summary>
    public double[] RoadC { get; } = new double[4];
    private const int LookEvery = 12;                       // ticks between two looks at the ground per wheel: 20 times a second, one wheel at a time
    private int _tick;
    private bool _looked;
    /// <summary>False: temperatures stay where they start, so only pressure settings and the wet road act.</summary>
    public bool Thermal { get; }
    public bool StartCold { get; }
    /// <summary>0 = tyres do not wear, 1 = real, more = faster. A player setting.</summary>
    public double WearRate { get; set; }
    /// <summary>0 new .. 1 worn out; driving on goes a little beyond.</summary>
    public double[] Wear { get; } = new double[4];
    private readonly double[,] _across = new double[4, 3];
    /// <summary>Wear of one part of the tread: 0 the edge towards the car's middle, 1 the middle, 2 the outer edge.</summary>
    public double WearAt(int wheel, int part) => Wear[wheel] + _across[wheel, part];
    /// <summary>Wear that counts for grip: the root mean square across the tread, so an unevenly worn tyre is worse than an even one.</summary>
    public double Worn(int i)
    {
        double a = _across[i, 0], b = _across[i, 1], c = _across[i, 2], uneven = a * a + b * b + c * c;
        return uneven == 0 ? Wear[i] : Math.Min(Math.Sqrt(Wear[i] * Wear[i] + uneven / 3), _d.WornMax);
    }
    /// <summary>Of the most worn tyre.</summary>
    public double WorstWorn => Math.Max(Math.Max(Worn(0), Worn(1)), Math.Max(Worn(2), Worn(3)));
    public TyreCompound Compound(int wheel) => _c[wheel];
    /// <summary>The tyre's vertical stiffness against that at its standard pressure: a fuller tyre is stiffer (PHYSICS_MODEL §7.16). <paramref name="gain"/>: relative change per relative change of pressure.</summary>
    public double VerticalStiffnessScale(int i, double gain) => 1 + gain * (PressurePa[i] / StandardPa(i) - 1);
    private double StandardPa(int i) => _c[i].StandardPa > 0 ? _c[i].StandardPa : _d.StandardPa;
    /// <summary>Grip left by temperature alone, 0.6..1.</summary>
    public double TemperatureGrip(int i) => Thermal ? _c[i].GripAt(SurfaceC[i]) : 1;

    public TyreConditions(TyreConditionData data, string? frontTyre, string? rearTyre, double pressureDeltaFrontPa = 0, double pressureDeltaRearPa = 0,
        double wetness = 0, double airC = 20, bool thermal = true, bool startCold = false)
    {
        _d = data; _deltaF = pressureDeltaFrontPa; _deltaR = pressureDeltaRearPa; SetWetness(wetness); _airC = airC; Thermal = thermal; StartCold = startCold;
        for (int i = 0; i < 4; i++)
        {
            _c[i] = data.For(i < 2 ? frontTyre : rearTyre ?? frontTyre);
            _setPa[i] = StandardPa(i) + (i < 2 ? pressureDeltaFrontPa : pressureDeltaRearPa);
            if (_setPa[i] < 60000) throw new FormatException("Tyre pressure too low.");
        }
        Reset();
    }

    /// <summary>Wetness of the racing line; the same as <see cref="Wetness"/> until told otherwise.</summary>
    public double LineWetness { get; private set; }
    /// <summary>Null: the whole road is equally wet.</summary>
    public IDryLine? DryLine { get; set; }
    /// <summary>Wetness under each tyre.</summary>
    public double[] WheelWetness { get; } = new double[4];
    /// <summary>Null: no puddles.</summary>
    public IStandingWater? Water { get; set; }
    /// <summary>Water under each tyre now. [m]</summary>
    public double[] WaterM { get; } = new double[4];
    /// <summary>How full the puddles are, 0..1.</summary>
    public double Fill => Math.Clamp((Wetness - _d.FillsFrom) / (1 - _d.FillsFrom), 0, 1);
    private readonly int[] _hint = [-1, -1, -1, -1], _wetHint = [-1, -1, -1, -1];
    private readonly double[] _dry = [1, 1, 1, 1];
    private readonly double _deltaF, _deltaR;

    /// <summary>The road gets wetter or dries.</summary>
    public void SetWetness(double wetness, double line = double.NaN)
    {
        Wetness = Math.Clamp(wetness, 0, 1);
        LineWetness = double.IsNaN(line) ? Wetness : Math.Clamp(line, 0, Wetness);
        if (DryLine == null) Array.Fill(WheelWetness, Wetness);
    }

    private void Under(Vehicle v)
    {
        double fill = Water == null ? 0 : Fill;
        if (DryLine == null && fill == 0) { if (Water != null) { Array.Clear(WaterM); Array.Fill(WheelWetness, Wetness); } return; }
        if (LineWetness == Wetness && fill == 0) { Array.Clear(WaterM); Array.Fill(WheelWetness, Wetness); return; }
        var r = v.State.OrientationEB.ToMatrix();
        for (int i = 0; i < 4; i++)
        {
            var p = v.State.PositionE + r * v.Spec.Corners[i].PositionB;
            WheelWetness[i] = DryLine == null || LineWetness == Wetness ? Wetness : Wetness + DryLine.Share(p.X, p.Y, ref _hint[i]) * (LineWetness - Wetness);
            WaterM[i] = fill == 0 ? 0 : fill * Water!.DepthM(p.X, p.Y, ref _wetHint[i]);
            if (WaterM[i] > 0) WheelWetness[i] = Math.Max(WheelWetness[i], Math.Min(WaterM[i] / 0.001, 1));
        }
    }

    /// <summary>Other tyres on the same car, new and at their starting temperature. dry: their grip on a dry road against the
    /// tyres in the car's own description.</summary>
    public void Fit(string front, string rear, double dryFront, double dryRear)
    {
        for (int i = 0; i < 4; i++)
        {
            _c[i] = _d.For(i < 2 ? front : rear);
            _dry[i] = i < 2 ? dryFront : dryRear;
            _setPa[i] = StandardPa(i) + (i < 2 ? _deltaF : _deltaR);
        }
        FitNew();
    }

    /// <summary>Grip of any tyre at 30 m/s, against itself new on a dry road.</summary>
    public double GripOf(string id, double wear, double wetness) => (1 - _d.WornLoss * wear * wear) * Wet(_d.For(id), wear, wetness, 30);

    /// <summary>A new set, at its starting temperature.</summary>
    public void FitNew() { Array.Clear(Wear); Array.Clear(_across); Reset(); }

    /// <summary>Grip left by wear alone.</summary>
    public double WearGrip(int i) { double w = Worn(i); return w == 0 ? 1 : 1 - _d.WornLoss * w * w; }

    /// <summary>Speed at which a tyre floats on water it cannot clear, and how much of that water's effect it feels at this depth, 0..1.</summary>
    private (double SpeedMs, double Share) Plane(TyreCompound c, double wear, double pressurePa, double depthM)
    {
        double clear = _d.ClearM * Math.Clamp((c.Wet - 0.62) / 0.38, 0, 1.5) * (1 - _d.ClearLossWorn * Math.Min(wear, 1));
        return (_d.PlaneSpeed * Math.Sqrt(pressurePa / 1000), Math.Clamp((depthM - clear) / _d.PlaneDepthM, 0, 1));
    }

    /// <summary>Contact left to tyre i in this depth of water: 1 = all, falling with the square of speed.</summary>
    public double Contact(int i, double depthM, double speedMs)
    {
        if (depthM <= 0) return 1;
        var (v, share) = Plane(_c[i], Worn(i), PressurePa[i], depthM);
        double r = speedMs / v;
        return Math.Max(_d.PlaneFloor, 1 - share * Math.Min(r * r, 1));
    }

    /// <summary>For the worse axle in this depth: the speed at which it floats, and the share of contact it then loses.</summary>
    public (double SpeedMs, double Loss) Floats(double depthM)
    {
        var f = Plane(_c[0], Worn(0) > Worn(1) ? Worn(0) : Worn(1), PressurePa[0], depthM);
        var r = Plane(_c[2], Worn(2) > Worn(3) ? Worn(2) : Worn(3), PressurePa[2], depthM);
        return f.Share / (f.SpeedMs * f.SpeedMs) > r.Share / (r.SpeedMs * r.SpeedMs) ? f : r;
    }

    /// <param name="tilt">+ = this much more of the work on the outer edge and less on the inner one; from camber and side force.</param>
    private void AddWear(int i, double work, double loose, double tilt, double dt)
    {
        double hot = Thermal ? Math.Max(0, SurfaceC[i] - _c[i].HighC) / 30 : 0;
        double was = Wear[i];
        Wear[i] = Math.Min(_d.WornMax, was + WearRate * work * (1 - loose) * (1 + _d.WearHotGain * hot) * dt / (_d.WornWorkJ * _c[i].Life));
        double t = Math.Clamp(tilt, -0.6, 0.6), p = Math.Clamp((PressurePa[i] / StandardPa(i) - 1) / 0.3 * _d.WearPressure, -0.6, 0.6), add = Wear[i] - was;
        _across[i, 0] += add * (-t - p / 2);
        _across[i, 1] += add * p;
        _across[i, 2] += add * (t - p / 2);
    }

    /// <summary>Back to the starting temperature. Wear stays: these are the same tyres.</summary>
    public void Reset()
    {
        Array.Fill(_hint, -1); Array.Fill(_wetHint, -1); Array.Clear(WaterM);
        _looked = false; _tick = 0;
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
        return Wet(_c[i], Worn(i), WheelWetness[i], speedMs);
    }

    private double Wet(TyreCompound c, double wear, double wetness, double speedMs)
    {
        if (wetness == 0) return 1;
        double mu = Math.Max(_d.WetMuFloor, (_d.WetMu + _d.WetMuPerMs * Math.Max(0, speedMs - 14)) * c.Wet * (1 - _d.WornWetLoss * Math.Min(wear, 1)));
        return 1 + wetness * (Math.Min(mu, 1) - 1);
    }

    /// <summary>The ground as tyre i meets it now. Everything at 1 returns the input untouched.</summary>
    public TyreSurface Apply(int i, in TyreSurface sf, double speedMs, double rollingCoeff)
    {
        double l = sf.Looseness;
        double rubber = _muF[i] * WearGrip(i), pressure = rubber + l * (_loose[i] - rubber);        // rubber temperature matters on sealed roads, footprint on loose ground
        double f = _dry[i] * pressure * (1 + (1 - l) * (WetFactor(i, speedMs) - 1));
        double k = 1 + (1 - l) * (_kF[i] - 1), roll = rollingCoeff * (_rollF[i] - 1);
        if (WaterM[i] > 0)                                      // less of the footprint touches the road: less grip and less stiffness alike
        {
            double c = 1 + (1 - l) * (Contact(i, WaterM[i], speedMs) - 1);
            f *= c; k *= c;
            roll += (1 - l) * _d.WaterDrag * WaterM[i] * speedMs * speedMs;
            return sf with { MuScale = sf.MuScale * f, StiffnessScale = sf.StiffnessScale * k, PeakSlipScale = sf.PeakSlipScale * f / k, RollingResistanceExtra = sf.RollingResistanceExtra + roll };
        }
        if (f == 1 && k == 1 && _rollF[i] == 1) return sf;
        // Peak slip follows grip / stiffness (brush theory), which also keeps the curve single-peaked (tyres.md §4.4).
        return sf with
        {
            MuScale = sf.MuScale * f, StiffnessScale = sf.StiffnessScale * k, PeakSlipScale = sf.PeakSlipScale * f / k,
            RollingResistanceExtra = sf.RollingResistanceExtra + roll,
        };
    }

    /// <summary>Advances the temperatures by one tick from the last substep's forces.</summary>
    public void Step(Vehicle v, double dt)
    {
        Under(v);
        if (!Thermal && WearRate == 0) return;
        var s = v.State; var d = v.Diag;
        double airC = AirC;
        if (Heat == null) Array.Fill(RoadC, airC);
        else if (Thermal)
        {
            for (int i = 0; i < 4; i++)
                if (!_looked || _tick % LookEvery == i * LookEvery / 4)
                {
                    var p = s.PositionE + s.OrientationEB.ToMatrix() * v.Spec.Corners[i].PositionB;
                    RoadC[i] = Heat.GroundC(p.X, p.Y, d.GroundHeight[i], d.GroundNormal[i], v.Surfaces == null ? "asphalt" : v.Surfaces.Table[d.SurfaceMain[i]].Name);
                }
            _looked = true;
            _tick = (_tick + 1) % LookEvery;
        }
        for (int i = 0; i < 4; i++)
        {
            var ty = v.TyreAt(i).Spec;
            double loose = v.Surfaces == null ? 0 : v.Surfaces.Table[d.SurfaceMain[i]].Tyre.Looseness;
            double rolling = Math.Abs(s.WheelSpin[i]) * ty.RollingRadiusM;
            double vx = v.ContactVx[i], slipX = Math.Abs(s.WheelSpin[i] * ty.RollingRadiusM - vx), slipY = Math.Abs(v.ContactVy[i]);
            double work = d.Contact[i] ? Math.Abs(d.Fx[i]) * slipX + Math.Abs(d.Fy[i]) * slipY : 0;
            if (WearRate > 0 && work > 0)
            {
                // A force to the left loads the right edge of the footprint. Camber + = top outwards: the outer edge.
                double outer = (i % 2 == 0 ? -1 : 1) * d.Fy[i] / Math.Max(d.NormalLoad[i], 100);
                AddWear(i, work, loose, _d.WearSide * outer + _d.WearCamber * v.Spec.StaticCamberRad[i] * 180 / Math.PI, dt);
            }
            if (!Thermal) continue;
            double heat = work * (_d.SlipShare + loose * (_d.SlipShareLoose - _d.SlipShare));
            double roll = ty.RollingResistanceCoeff * d.NormalLoad[i] * rolling * _d.RollShare;
            double ground = d.Contact[i] ? _d.RoadWK + WheelWetness[i] * (_d.WetRoadWK - _d.RoadWK) : 0;
            double air = _d.AirWK + _d.AirWKPerMs * Math.Abs(vx), across = _d.SurfaceCoreWK * (SurfaceC[i] - CoreC[i]);
            SurfaceC[i] += dt / _d.SurfaceJK * (heat - ground * (SurfaceC[i] - RoadC[i]) - air * (SurfaceC[i] - airC) - across);
            CoreC[i] += dt / _d.CoreJK * (roll + across - 0.15 * air * (CoreC[i] - airC));
            SurfaceC[i] = Math.Clamp(SurfaceC[i], -30, 300);
            Update(i);
        }
    }
}
