using Mx5.Sim.Powertrain;

namespace Mx5Racing;

/// <summary>Fuel on board (ADR-061), for the HUD and the pit stop.</summary>
public partial class SimVehicleAdapter
{
    private FuelTank? _tank;

    /// <summary>A tank for this car ("cup", "road", "seven"); optionL = the garage's fuel load option [L]. Rate 0 = no burn.</summary>
    public void FitTank(string car, double optionL, double rate)
    {
        _tank = new FuelTank(FuelData.LoadDefault(car, DataPaths.Root), optionL) { Rate = rate };
        Vehicle.Fuel = _tank;
    }

    public bool HasFuel => _tank != null;
    public double FuelL => _tank?.LevelL ?? 0;
    public double FuelTankL => _tank?.Data.TankL ?? 0;
    public double FuelStartL => _tank?.ReferenceL ?? 0;
    public double FuelBurnedL => _tank?.BurnedL ?? 0;
    public double RefuelLPerS => _tank?.Data.RefuelLPerS ?? 1;
    public bool FuelEmpty => _tank is { Empty: true };
    public double MassKg => Vehicle.MassKg;
    public void SetFuel(double litres) => _tank?.Set(litres);
    public void SetFuelRate(double rate) { if (_tank != null) _tank.Rate = rate; }
}
