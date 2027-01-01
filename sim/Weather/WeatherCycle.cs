using System;

namespace Mx5.Sim.Weather;

/// <summary>
/// Weather that changes while you drive (ADR-065): clouds build, a shower falls, the road gets wet and dries again. One state for the
/// whole map. The same seed gives the same weather. All times and rates are ASSUMED: they are chosen so a race of 10 to 20 minutes
/// sees a change, which real weather rarely does.
/// </summary>
public sealed class WeatherCycle
{
    /// <summary>Clouds arrive this long before the rain. [s]</summary>
    public const double WarningS = 45;
    /// <summary>From dry to fully wet in heavy rain, and back again without rain. [s]</summary>
    public const double SoakS = 100, DryS = 330;
    private const double RampS = 20;

    private readonly int _seed;
    private readonly bool _startsWet;
    private Random _rnd = new(0);
    private double _until, _strength;
    private bool _shower;
    private double _raceS;

    public double TimeS { get; private set; }
    /// <summary>0 none .. 1 heavy.</summary>
    public double Rain { get; private set; }
    /// <summary>0 clear .. 1 rain cloud.</summary>
    public double Cloud { get; private set; }
    /// <summary>0 dry .. 1 wet road.</summary>
    public double Wetness { get; private set; }
    /// <summary>The racing line, which the cars dry sooner than the rest of the road. 0 dry .. 1 wet.</summary>
    public double LineWetness { get; private set; }
    /// <summary>How much faster the line dries. ASSUMED.</summary>
    public const double LineDrying = 2.5;
    /// <summary>Until the present dry spell or shower ends. [s]</summary>
    public double LeftS => Math.Max(0, _until - TimeS);
    public bool Showering => _shower;

    /// <param name="raceS">About how long the race takes [s]: the first change then always falls inside it (ADR-160). 0 = no race.</param>
    public WeatherCycle(int seed, bool startsWet, double raceS = 0)
    {
        _seed = seed; _startsWet = startsWet; _raceS = raceS;
        Restart();
    }

    public void Restart()
    {
        _rnd = new Random(_seed);
        TimeS = 0; _strength = 1; _shower = _startsWet;
        Rain = _startsWet ? 0.7 : 0; Cloud = _startsWet ? 1 : 0.2; Wetness = LineWetness = _startsWet ? 1 : 0;
        _until = _startsWet ? Between(25, 60) : Between(70, 240);
        if (_raceS > 0) _until = _raceS * (_startsWet ? Between(0.06, 0.18) : Between(0.20, 0.45));
    }

    /// <summary>The same weather for a race of about this length, from its beginning.</summary>
    public void PlanFor(double raceS) { _raceS = Math.Max(raceS, 0); Restart(); }

    /// <summary>Brings the next change this near, if it is further off. [s]</summary>
    public void Hurry(double inS) => _until = Math.Min(_until, TimeS + inS);

    /// <summary>In races longer than this the spells grow with the race, so it does not rain on and off all the way. [s]</summary>
    public const double LongRaceS = 1200;

    private double Between(double a, double b) => a + (b - a) * _rnd.NextDouble();

    public void Step(double dt)
    {
        TimeS += dt;
        if (TimeS >= _until)
        {
            _shower = !_shower;
            _strength = _shower ? Between(_raceS > 0 ? 0.65 : 0.45, 1) : 0;      // in a race rain is worth a thought about tyres
            _until = TimeS + Math.Max(1, _raceS / LongRaceS) * (_shower ? Between(80, 200) : Between(200, 420));
        }
        double cloud = _shower ? 0.7 + 0.3 * _strength : LeftS < WarningS ? 0.8 : 0.2;
        Rain = Towards(Rain, _shower ? _strength : 0, dt / RampS);
        Cloud = Towards(Cloud, cloud, dt / WarningS);
        // Light rain never soaks the road fully; drying slows as the last film goes.
        double soak = Math.Min(1, 1.25 * Rain);
        double Next(double w, double dries) => soak > w ? Math.Min(soak, w + Rain * dt / SoakS) : Math.Max(soak, w - dries * (0.4 + 0.6 * w) * 1.5 * dt / DryS);
        Wetness = Next(Wetness, 1);
        LineWetness = Math.Min(Next(LineWetness, LineDrying), Wetness);
        if (Wetness < 1e-3 && Rain == 0) Wetness = 0;
        if (LineWetness < 1e-3 && Rain == 0) LineWetness = 0;
    }

    private static double Towards(double x, double to, double by) => x < to ? Math.Min(to, x + by) : Math.Max(to, x - by);
}
