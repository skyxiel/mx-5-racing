using Mx5.Sim.Model;
using Mx5.Sim.Powertrain;
using Xunit;

namespace Mx5.Sim.Tests;

public class FuelTests
{
    private static Vehicle Run(FuelTank? tank, double seconds, double throttle = 1)
    {
        var v = TestCar.Make();
        v.AutoClutch = true;
        v.Fuel = tank;
        v.Reset(0, 0, 0, 0, 1);
        for (int k = 0; k < seconds * SimInfo.TickRateHz; k++)
            v.Tick(new DriverInputs { Throttle = throttle, GearUp = k > 0 && v.State.ShiftTimer <= 0 && v.State.EngineSpeed > 0.97 * v.Spec.Engine.RevLimitRadS });
        return v;
    }

    [Fact]
    public void StockCarIsUnchangedWhileTheTankStaysAtItsReference()
    {
        var a = Run(null, 6).State;
        var b = Run(new FuelTank(FuelData.LoadDefault("cup")) { Rate = 0 }, 6).State;
        Assert.Equal(a.PositionE.X, b.PositionE.X);
        Assert.Equal(a.EngineSpeed, b.EngineSpeed);
    }

    [Fact]
    public void FullLoadBurnMatchesATypicalEngineEfficiency()
    {
        var d = FuelData.LoadDefault("cup");
        var tank = new FuelTank(d);
        var e = TestCar.Make().Engine;
        double w = 6500 / Units.RadSToRpm, brake = e.Wot(w).T * w;
        double litres = tank.BurnLPerS((e.Wot(w).T - e.ClosedThrottle(w).T) * w);
        Assert.InRange(brake / (litres * d.DensityKgPerL * d.HeatingValueJPerKg), 0.26, 0.36);
        Assert.InRange(litres * 3600, 30, 60);       // litres an hour flat out
    }

    [Fact]
    public void BurningFuelMakesTheCarLighter()
    {
        var v = Run(new FuelTank(FuelData.LoadDefault("cup")) { Rate = 10 }, 12);
        Assert.InRange(v.Fuel!.BurnedL, 0.3, 3);
        Assert.Equal(v.Spec.MassKg - v.Fuel.BurnedL * v.Fuel.Data.DensityKgPerL, v.MassKg, 9);
        double weight = 0;
        for (int i = 0; i < 4; i++) weight += v.Diag.NormalLoad[i];
        Assert.InRange(weight, 0.9 * v.MassKg * 9.81, 1.1 * v.MassKg * 9.81);
    }

    [Fact]
    public void AnEmptyTankStopsTheEngineAndAFillStartsItAgain()
    {
        var tank = new FuelTank(FuelData.LoadDefault("seven"));
        tank.Set(0.02);
        var v = Run(tank, 8);
        Assert.True(tank.Empty);
        Assert.Equal(0, tank.LevelL);
        double slow = v.State.VelocityE.Length;
        Assert.InRange(slow, 0, 15);
        tank.Set(100);
        Assert.Equal(36, tank.LevelL);
        v.Reset(0, 0, 0, 0, 1);
        for (int k = 0; k < 8 * SimInfo.TickRateHz; k++) v.Tick(new DriverInputs { Throttle = 1 });
        Assert.True(v.State.VelocityE.Length > slow + 3);
    }
}
