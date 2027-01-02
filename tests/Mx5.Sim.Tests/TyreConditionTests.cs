using System;
using System.Linq;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Surface;
using Mx5.Sim.Tyres;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Tyre temperature, pressure and weather (PHYSICS_MODEL §7.17, ADR-053).</summary>
public class TyreConditionTests(ITestOutputHelper output)
{
    private static readonly TyreConditionData D = TyreConditionData.LoadDefault();
    private static readonly SurfaceTable Table = SurfaceTable.LoadDefault();
    private static CarSpec Road => RoadTestValidationTests.Spec("road_nd2_club");
    private static CarSpec Cup => RoadTestValidationTests.Spec("cup_2026");
    private const double Psi = 6894.757;

    private static Vehicle Car(CarSpec spec, TyreConditions? c, string surface = "asphalt", double kmh = 60, double wet = 0)
    {
        var v = new Vehicle(spec, TestCar.Settings) { Surfaces = SurfaceLayer.Uniform(Table.Wet(wet, D.WetGravelMu), surface), Conditions = c };
        v.Reset(0, 0, 0, kmh / 3.6, 0);
        return v;
    }

    private static double StopM(Vehicle v)
    {
        for (int k = 0; k < 30 * 240 && v.State.VelocityE.X > 0.05; k++) v.Tick(new DriverInputs { Brake = 1 });
        return v.State.PositionE.X;
    }

    /// <summary>Grip and stiffness along the road: no change at all. Up and down, a few degrees do move the pressure and with it the tyre's spring (§7.16), so
    /// that is off here and checked below.</summary>
    [Fact]
    public void WarmTyresAtStandardPressureInTheDry_AreBitIdenticalToNoModel()
    {
        foreach (var (car, tyre) in new[] { (Road, "tyres.oe_road_summer"), (Cup, "tyres.cup_slick_h") })
        {
            var spec = car with { Tyre = car.Tyre with { VerticalStiffnessPressureGain = 0 } };
            Vehicle a = Car(spec, null), b = Car(spec, new TyreConditions(D, tyre, null));
            for (int k = 0; k < 240 * 4; k++)
            {
                var u = new DriverInputs { SteerCmd = 0.15 * Math.Sin(k / 90.0), Throttle = k < 480 ? 0.5 : 0, Brake = k > 700 ? 0.4 : 0 };
                a.Tick(u); b.Tick(u);
            }
            output.WriteLine($"{tyre}: surface {string.Join(" ", b.Conditions!.SurfaceC.Select(t => t.ToString("F1")))} C, pressure {b.Conditions.PressurePa[0] / Psi:F1} psi");
            Assert.Equal(a.State.Hash(), b.State.Hash());
            for (int i = 0; i < 4; i++) Assert.InRange(b.Conditions.VerticalStiffnessScale(i, car.Tyre.VerticalStiffnessPressureGain), 0.99, 1.01);
        }
    }

    /// <summary>§7.16: a tyre is a stiffer spring with more air in it, k = k0 (1 + gain (p / p0 - 1)), so a soft one lets the car sit lower. Front and rear each by their own pressure.</summary>
    [Fact]
    public void Pressure_StiffensTheTyre_AndLiftsTheCar()
    {
        double Height(double psiFront, double psiRear, out double front, out double rear)
        {
            var c = new TyreConditions(D, "tyres.oe_road_summer", null, psiFront * Psi, psiRear * Psi);
            var v = Car(Road, c, kmh: 0);
            for (int k = 0; k < 3 * 240; k++) v.Tick(new DriverInputs { Brake = 1, Clutch = 1 });
            double[] stiffer = [.. Enumerable.Range(0, 4).Select(i => c.VerticalStiffnessScale(i, Road.Tyre.VerticalStiffnessPressureGain))];
            for (int i = 0; i < 4; i++)
            {
                Assert.Equal(1, v.Diag.NormalLoad[i] / Road.Corners[i].StaticLoadN, 0.002);
                Assert.Equal(v.Diag.NormalLoad[i] / (Road.Tyre.VerticalStiffnessNPerM * stiffer[i]), v.Diag.TyreSquash[i], 7);
            }
            (front, rear) = (stiffer[0], stiffer[2]);
            return v.State.PositionE.Z;
        }
        double standard = Height(0, 0, out double one, out _), soft = Height(-8, -8, out double low, out _), hard = Height(8, 8, out double high, out _);
        Height(8, -8, out double hardFront, out double softRear);
        output.WriteLine($"tyre stiffness x{low:F3} with 8 psi less, x{one:F3} as standard, x{high:F3} with 8 psi more; car {(soft - standard) * 1000:F2} and {(hard - standard) * 1000:F2} mm higher; hard front x{hardFront:F3} with soft rear x{softRear:F3}");
        Assert.InRange(one, 0.99, 1.01);
        Assert.True(low < 0.9 && high > 1.1 && soft < standard - 0.001 && hard > standard + 0.001);
        Assert.True(hardFront > 1.1 && softRear < 0.9);
    }

    [Fact]
    public void WetRoad_LengthensStops_SlicksMost()
    {
        double Dist(CarSpec s, string tyre, double wet) => StopM(Car(s, new TyreConditions(D, tyre, null, wetness: wet), wet: wet, kmh: 80));
        double rd = Dist(Road, "tyres.oe_road_summer", 0), rh = Dist(Road, "tyres.oe_road_summer", 0.4), rw = Dist(Road, "tyres.oe_road_summer", 1);
        double cd = Dist(Cup, "tyres.cup_slick_h", 0), cw = Dist(Cup, "tyres.cup_slick_h", 1);
        output.WriteLine($"80-0 km/h: road tyre dry {rd:F1}, damp {rh:F1}, wet {rw:F1} m; slick dry {cd:F1}, wet {cw:F1} m");
        Assert.True(rd < rh && rh < rw);
        Assert.InRange(rw / rd, 1.25, 1.65);
        Assert.True(cw / cd > rw / rd + 0.2 && cw > rw);
    }

    [Fact]
    public void Rain_TurnsDirtToMud_AndKeepsTheMapIndices()
    {
        var wet = Table.Wet(1, D.WetGravelMu);
        for (int i = 0; i < Table.Count; i++) { Assert.Equal(Table[i].Name, wet[i].Name); Assert.True(wet[i].Tyre.MuScale <= Table[i].Tyre.MuScale); }
        Assert.Equal(Table[Table.IndexOf("mud")].Tyre.MuScale, wet[wet.IndexOf("dirt")].Tyre.MuScale, 9);
        Assert.Same(Table, Table.Wet(0, D.WetGravelMu));
        foreach (double w in new[] { 0.4, 1.0 }) foreach (var s in new[] { Road, Cup }) Table.Wet(w, D.WetGravelMu).ValidateAgainst(new Mx5T1(s.Tyre));
        double dry = StopM(Car(Road, new TyreConditions(D, "tyres.gravel_rally", null), "dirt")), muddy = StopM(Car(Road, new TyreConditions(D, "tyres.gravel_rally", null, wetness: 1), "dirt", wet: 1));
        output.WriteLine($"60-0 km/h on dirt: dry {dry:F1} m, after rain {muddy:F1} m");
        Assert.True(muddy > dry);
    }

    [Fact]
    public void Temperature_RisesWhenSliding_FadesGrip_AndCoolsAgain()
    {
        var c = new TyreConditions(D, "tyres.oe_road_summer", null);
        var v = Car(Road, c);
        v.Reset(0, 0, 0, 0, 1);
        v.AutoClutch = true;
        double start = c.SurfaceC[2], p0 = c.PressurePa[2];
        double hot = 0, grip = 1;
        for (int k = 0; k < 240 * 40; k++) { v.Tick(new DriverInputs { Throttle = 1, SteerCmd = 0.6, GearUp = k == 300 }); hot = Math.Max(hot, c.SurfaceC.Max()); grip = Math.Min(grip, Enumerable.Range(0, 4).Min(c.TemperatureGrip)); }
        double after = c.SurfaceC.Max(), psi = c.PressurePa.Max() / Psi;
        for (int k = 0; k < 240 * 60; k++) v.Tick(new DriverInputs { Brake = 0.3, Clutch = 1 });
        output.WriteLine($"40 s of full throttle and lock: {start:F0} -> {hot:F0} C, least grip {grip:F2}, pressure {p0 / Psi:F1} -> {psi:F1} psi; a minute parked: {c.SurfaceC.Max():F0} C");
        Assert.True(hot > start + 25 && hot < 300 && grip < 1);
        Assert.True(psi * Psi > p0);
        Assert.True(c.SurfaceC.Max() < after - 5);
    }

    [Fact]
    public void ColdSlicks_GripLess_AndSteadyLappingSettlesInASensibleRange()
    {
        double cold = StopM(Car(Cup, new TyreConditions(D, "tyres.cup_slick_h", null, startCold: true))), warm = StopM(Car(Cup, new TyreConditions(D, "tyres.cup_slick_h", null)));
        output.WriteLine($"slick 60-0 km/h: warm {warm:F1} m, cold {cold:F1} m");
        Assert.True(cold > warm * 1.05);
        // Ten minutes alternating a brisk bend and a straight: warms towards, and stays inside or near, the working range.
        var c = new TyreConditions(D, "tyres.cup_slick_h", null, startCold: true);
        var v = Car(Cup, c, kmh: 90); v.Reset(0, 0, 0, 25, 3); v.AutoClutch = true;
        for (int k = 0; k < 240 * 300; k++)
        {
            double speed = v.State.VelocityE.Length;
            v.Tick(new DriverInputs { Throttle = Math.Clamp((27 - speed) * 0.4, 0, 1), SteerCmd = k / 240 % 16 < 8 ? 0.10 : -0.10 });
        }
        output.WriteLine($"five minutes of bends: surface {string.Join(" ", c.SurfaceC.Select(t => t.ToString("F0")))} C, core {string.Join(" ", c.CoreC.Select(t => t.ToString("F0")))} C, {c.PressurePa[0] / Psi:F1} psi");
        Assert.All(c.SurfaceC, t => Assert.InRange(t, 35, 130));
    }

    [Fact]
    public void EveryTyreInTheGarage_HasItsOwnEntry()
    {
        foreach (var o in CatalogueTests.G.Categories.Where(c => c.Id is "tyre" or "tyre_rear").SelectMany(c => c.Options))
        {
            Assert.Equal(o.Component!.Id, D.For(o.Id).Id);
            Assert.InRange(D.For(o.Id).Wet, 0.5, o.Id is "cup_wet_p2h" or "tyres.race_wet" or "tyres.kart_wet" ? 1.2 : 1.1);   // the real rain tyres
        }
    }

    [Fact]
    public void Pressure_FromTheGarage_ReachesTheTyres_WithTheRightDirections()
    {
        var g = CatalogueTests.G;
        var sel = g.Preset("rally_car").Selection.With("tyre_pressure_front", "-8psi").With("tyre_pressure_rear", "-8psi");
        var spec = g.Apply(sel).Spec;
        Assert.Equal(-8 * Psi, spec.TyrePressureDeltaFrontPa, 0);
        TyreConditions At(double psi) => new(D, "tyres.gravel_rally", null, psi * Psi, psi * Psi);
        var sealedRoad = TyreSurface.Reference; var dirt = Table[Table.IndexOf("dirt")].Tyre;
        TyreSurface Sf(double psi, TyreSurface s) => At(psi).Apply(0, s, 20, 0.014);
        output.WriteLine($"dirt grip at 22 / 30 / 36 psi: {Sf(-8, dirt).MuScale:F3} {Sf(0, dirt).MuScale:F3} {Sf(6, dirt).MuScale:F3}; asphalt {Sf(-8, sealedRoad).MuScale:F3} {Sf(0, sealedRoad).MuScale:F3} {Sf(6, sealedRoad).MuScale:F3}");
        Assert.True(Sf(-8, dirt).MuScale > Sf(0, dirt).MuScale && Sf(6, dirt).MuScale < Sf(0, dirt).MuScale);
        Assert.True(Sf(-8, sealedRoad).MuScale < 1 && Sf(6, sealedRoad).MuScale < 1);
        Assert.True(Sf(-8, sealedRoad).RollingResistanceExtra > 0 && Sf(6, sealedRoad).RollingResistanceExtra < 0);
    }
}
