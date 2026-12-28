using Godot;
using Mx5.Sim;
using Mx5.Sim.Drift;

namespace Mx5Racing;

/// <summary>Reads the car after each tick and scores its drift (ADR-064, <see cref="DriftScore"/>).</summary>
public partial class DriftJudge : RefCounted
{
    private DriftScore _s = new();
    private int _touches;

    public double Banked => _s.Banked;
    public double Pending => _s.Pending;
    public int Times => _s.Times;
    public double AngleDeg => _s.AngleDeg;
    public bool Drifting => _s.Drifting;
    public double BestDrift => _s.BestDrift;
    public double BestAngleDeg => _s.BestAngleDeg;
    public double LongestS => _s.LongestS;
    public int Spins => _s.Spins;

    public void Restart(SimVehicleAdapter sim) { _s = new(); _touches = sim.ObstacleContactTicks; }
    public void Finish() => _s.Finish();

    /// <summary>"" | "banked" | "lost" | "switched".</summary>
    public string Step(SimVehicleAdapter sim, double worth, double dt)
    {
        var v = sim.Vehicle;
        var m = v.State.OrientationEB.ToMatrix();
        Vec3 x = m * Vec3.UnitX, y = m * Vec3.UnitY, u = v.State.VelocityE;
        int sealedWheels = 0;
        for (int i = 0; i < 4; i++)
            if (v.Surfaces is not { } l || l.Table[v.Diag.SurfaceMain[i]].Tyre.Looseness < 0.05) sealedWheels++;
        bool touched = sim.ObstacleContactTicks != _touches;
        _touches = sim.ObstacleContactTicks;
        return _s.Step(u.X * x.X + u.Y * x.Y + u.Z * x.Z, u.X * y.X + u.Y * y.Y + u.Z * y.Z, sealedWheels >= 2, touched, dt, worth) switch
        {
            DriftScore.Event.Banked => "banked", DriftScore.Event.Lost => "lost", DriftScore.Event.Switched => "switched", _ => "",
        };
    }
}
