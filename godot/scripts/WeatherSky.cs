using Godot;
using Mx5.Sim.Weather;

namespace Mx5Racing;

/// <summary>The changing weather (<see cref="WeatherCycle"/>) for the drive scene's scripts.</summary>
public partial class WeatherSky : RefCounted
{
    private WeatherCycle _c = new(1, false);

    public double Rain => _c.Rain;
    public double Cloud => _c.Cloud;
    public double Wetness => _c.Wetness;
    public double LineWetness => _c.LineWetness;
    public bool Showering => _c.Showering;
    public double LeftS => _c.LeftS;

    public void Begin(int seed, bool startsWet) => _c = new WeatherCycle(seed, startsWet);
    public void Restart() => _c.Restart();
    /// <summary>About how long the race takes [s]: the first change then falls inside it.</summary>
    public void PlanFor(double raceS) => _c.PlanFor(raceS);
    public void Hurry(double inS) => _c.Hurry(inS);
    public void Step(double dt) => _c.Step(dt);
}
