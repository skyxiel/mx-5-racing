using System;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Surface;
using Mx5.Sim.Tyres;
using Mx5.Sim.Weather;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Temperature of the ground and what it does to the tyres (PHYSICS_MODEL §11, ADR-230).</summary>
public class RoadHeatTests(ITestOutputHelper output)
{
    private static readonly RoadHeatData H = RoadHeatData.LoadDefault();
    private static readonly TyreConditionData D = TyreConditionData.LoadDefault();
    private static readonly SurfaceTable Table = SurfaceTable.LoadDefault();
    private const double Psi = 6894.757;

    private static RoadHeat At(double hour, double airC = 20, double cloud = 0.2, double wet = 0, double rain = 0)
    {
        var r = new RoadHeat(H);
        r.Settle(hour, airC, cloud, wet, rain);
        return r;
    }

    [Fact]
    public void SilverstoneRaceDay_ComesOutNearTheMeasuredTrack()
    {
        // FIA race weather report, British Grand Prix, 5 July 2026 (RR-323): air 24.4 to 26.4, track 37.5 to 43.8 C, about 15:00 to
        // 16:35 by the clock, which is 14:00 to 15:35 by the sun. Cloud is not in the report: clear to half covered.
        var july = H with { DeclinationDeg = 22.8 };
        double lo = 99, hi = 0;
        foreach (double hour in new[] { 14.0, 15.6 }) foreach (double cloud in new[] { 0.0, 0.5 })
        {
            var r = new RoadHeat(july); r.Settle(hour, 25, cloud, 0, 0);
            output.WriteLine($"{hour:F1} h, cloud {cloud:F1}: air {r.AirC:F1}, sun {r.SunC:F1}, shade {r.ShadeC:F1} C");
            lo = Math.Min(lo, r.SunC); hi = Math.Max(hi, r.SunC);
        }
        Assert.InRange(lo, 35, 47); Assert.InRange(hi, 38, 50);
    }

    [Fact]
    public void Sun_Cloud_Night_AndRain_MoveItTheRightWay()
    {
        RoadHeat noon = At(13), night = At(23), dawn = At(5.8), grey = At(13, cloud: 1), rain = At(13, 12, 1, 1, 1), hot = At(13, 32);
        foreach (var (n, r) in new[] { ("noon", noon), ("night", night), ("sunrise", dawn), ("grey", grey), ("rain", rain), ("hot day", hot) })
            output.WriteLine($"{n}: air {r.AirC:F1}, sun {r.SunC:F1}, shade {r.ShadeC:F1} C");
        Assert.True(noon.SunC > noon.ShadeC + 8 && noon.SunC > noon.AirC + 12);
        Assert.InRange(night.SunC, night.AirC - 6, night.AirC + 6);
        Assert.True(dawn.SunC < night.SunC && grey.SunC < noon.SunC - 5 && Math.Abs(rain.SunC - rain.AirC) < 4);
        Assert.InRange(hot.SunC, 45, 62);
    }

    [Fact]
    public void WithTheSunStandingStill_ItKeepsItsTemperature_UntilTheWeatherChanges()
    {
        var r = At(13);
        double start = r.SunC;
        for (int k = 0; k < 4 * 3600; k++) r.Step(0.25, 13, false, 0.2, 0, 0);
        Assert.Equal(start, r.SunC, 9);
        var log = "";
        for (int k = 0; k < 4 * 600; k++) { r.Step(0.25, 13, false, 1, Math.Min(1, k / 400.0), 0.8); if (k % 480 == 0) log += $" {r.SunC:F1}"; }
        double wet = r.SunC;
        for (int k = 0; k < 4 * 1200; k++) r.Step(0.25, 13, false, 0.2, Math.Max(0, 1 - k / 1200.0), 0);
        output.WriteLine($"dry {start:F1}; ten minutes of rain:{log} -> {wet:F1}; twenty minutes of sun after it: {r.SunC:F1} C");
        Assert.True(wet < start - 8 && r.SunC > wet + 3);
    }

    [Fact]
    public void ADayInTwelveMinutes_StaysFiniteAndFollowsTheSun()
    {
        var r = At(13); double least = 99, most = -99, hour = 13;
        for (int k = 0; k < 4 * 720; k++) { hour = (hour + 24.0 / 720 / 4) % 24; r.Step(30, hour, true, 0.2, 0, 0); least = Math.Min(least, r.SunC); most = Math.Max(most, r.SunC); }
        output.WriteLine($"over a day {least:F1} to {most:F1} C");
        Assert.InRange(least, 0, 20); Assert.InRange(most, 32, 55);
        Assert.InRange(r.SunC, At(13).SunC - 1.5, At(13).SunC + 1.5);
    }

    [Fact]
    public void Shade_FallsAwayFromTheSun()
    {
        var r = At(13); var s = r.ToSun;
        var m = new ShadeMap(); r.Shade = m;
        m.AddBlock([(-10, -5), (10, -5), (10, 5), (-10, 5)], 12);             // 12 m high
        m.AddCrown(100, 0, 3, 2, 8);
        double reach = 12 / s.Z * Math.Sqrt(s.X * s.X + s.Y * s.Y);
        output.WriteLine($"sun {s.X:F2} {s.Y:F2} {s.Z:F2}, shadow of 12 m: {reach:F1} m");
        Assert.Equal(0, r.Lit(0, 5 + 0.5 * reach, 0));                        // north of it
        Assert.Equal(1, r.Lit(0, -6, 0));                                     // south of it
        Assert.Equal(1, r.Lit(0, 5 + 2 * reach, 0));
        Assert.Equal(0, r.Lit(0, 0, 0));                                      // under the roof
        Assert.Equal(1, r.Lit(0, 0, 12.5));                                   // on it
        Assert.Equal(H.TreeThrough, r.Lit(100 - s.X / s.Z * 5, -s.Y / s.Z * 5, 0), 9);
        Assert.Equal(1, r.Lit(100, -8, 0));
        Assert.True(r.GroundC(0, 5 + 0.5 * reach, 0, Vec3.UnitZ, "asphalt") < r.GroundC(0, -6, 0, Vec3.UnitZ, "asphalt") - 8);
        var south = new Vec3(0, -Math.Sin(0.1), Math.Cos(0.1));
        Assert.True(r.GroundC(0, -6, 0, south, "asphalt") > r.GroundC(0, -6, 0, Vec3.UnitZ, "asphalt"));
        Assert.True(r.GroundC(0, -6, 0, Vec3.UnitZ, "grass") < r.GroundC(0, -6, 0, Vec3.UnitZ, "asphalt"));
    }

    private static CarSpec Cup => RoadTestValidationTests.Spec("cup_2026");

    /// <summary>Brisk bends and straights for two minutes; means over the second.</summary>
    private (double Tread, double Psi, double Wear, double Grip) Laps(string tyre, RoadHeat? heat, double airC, double ms)
    {
        var c = new TyreConditions(D, tyre, null, airC: airC) { Heat = heat, WearRate = 1 };
        var v = new Vehicle(Cup, TestCar.Settings) { Surfaces = SurfaceLayer.Uniform(Table, "asphalt"), Conditions = c, AutoClutch = true };
        v.Reset(0, 0, 0, ms, 3);
        double grip = 0, tread = 0; int n = 0;
        for (int k = 0; k < 240 * 128; k++)
        {
            double speed = v.State.VelocityE.Length;
            v.Tick(new DriverInputs { Throttle = Math.Clamp((ms - speed) * 0.4, 0, 1), SteerCmd = k / 240 % 16 < 8 ? 0.10 : -0.10 });
            if (k >= 240 * 64) { n++; for (int i = 0; i < 4; i++) { grip += c.TemperatureGrip(i) / 4; tread += c.SurfaceC[i] / 4; } }
        }
        return (tread / n, c.PressurePa.Average() / Psi, c.Wear.Max(), grip / n);
    }

    [Fact]
    public void AHotRoad_WarmsTheTyres_RaisesThePressure_AndMovesTheGrip()
    {
        foreach (string tyre in new[] { "tyres.cup_slick_h", "tyres.cup_wet_p2h" })
        {
            double ms = tyre.Contains("slick") ? 27 : 33;
            var cold = Laps(tyre, At(23, 10), 10, ms); var mild = Laps(tyre, At(13), 20, ms); var hot = Laps(tyre, At(13, 32), 32, ms);
            foreach (var (n, r) in new[] { ("cool night", cold), ("mild noon", mild), ("hot noon", hot) })
                output.WriteLine($"{tyre} {n}: tread {r.Tread:F1} C, {r.Psi:F1} psi, wear {100 * r.Wear:F2} %, grip by temperature {r.Grip:F3}");
            Assert.True(cold.Tread < mild.Tread - 5 && mild.Tread < hot.Tread - 5 && hot.Tread < 160);
            Assert.True(cold.Psi < mild.Psi && mild.Psi < hot.Psi);
            if (tyre.Contains("slick")) Assert.True(cold.Grip < hot.Grip); else Assert.True(cold.Grip > hot.Grip && hot.Wear > cold.Wear);
        }
    }

    [Fact]
    public void WithoutHeat_TheGroundIsAsWarmAsTheAir()
    {
        var c = new TyreConditions(D, "tyres.cup_slick_h", null, airC: 17);
        var v = new Vehicle(Cup, TestCar.Settings) { Surfaces = SurfaceLayer.Uniform(Table, "asphalt"), Conditions = c };
        v.Reset(0, 0, 0, 20, 0); v.Tick(new DriverInputs());
        Assert.All(c.RoadC, t => Assert.Equal(17, t));
    }
}
