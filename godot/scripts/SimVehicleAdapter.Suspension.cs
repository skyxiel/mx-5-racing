using Godot;
using Mx5.Sim.Offroad;

namespace Mx5Racing;

/// <summary>What the suspension does, for the off-road challenges (ADR-210). Off, and free, in every other mode.</summary>
public partial class SimVehicleAdapter
{
    private SuspensionLog? _suspension;
    private WaterTub? _tub;

    /// <summary>From here on, from nothing. tub: with an open tub of water on board.</summary>
    public void StartSuspensionLog(bool tub)
    {
        _suspension = new SuspensionLog();
        _tub = tub ? new WaterTub() : null;
    }

    public void StopSuspensionLog() { _stopped = _suspension; _suspension = null; }
    private SuspensionLog? _stopped;

    private void LogSuspension(bool floor)
    {
        if (_suspension == null) return;
        const double dt = 1.0 / Mx5.Sim.SimInfo.TickRateHz;
        _suspension.Step(Vehicle, dt, floor);
        _tub?.Step(Vehicle, dt);
    }

    /// <summary>Travel per wheel (FL FR RL RR; -1 hanging, 0 standing, 1 on the bump stop), without a run being logged. 0 before the first step.</summary>
    public double[] SuspensionTravelNow()
    {
        var o = new double[4];
        if (Vehicle.State.StepCount == 0) return o;
        for (int i = 0; i < 4; i++) o[i] = SuspensionLog.Share(Vehicle.Spec.Corners[i], Vehicle.Diag.Compression[i]);
        return o;
    }

    /// <summary>Hard knocks in this run so far.</summary>
    public int Knocks => (_suspension ?? _stopped)?.Knocks ?? 0;
    /// <summary>Litres still in the tub and lost; a full tub without one on board.</summary>
    public double WaterLeft => _tub?.LeftL ?? WaterTub.FullL;
    public double WaterLost => _tub?.LostL ?? 0;

    /// <summary>The run's figures for the report; empty before the first run.</summary>
    public Godot.Collections.Dictionary SuspensionReport()
    {
        if ((_suspension ?? _stopped) is not { } s) return [];
        var light = new double[4]; var off = new double[4];
        for (int i = 0; i < 4; i++) { light[i] = s.Light(i); off[i] = s.OffGround(i); }
        return new Godot.Collections.Dictionary
        {
            ["travel"] = (double[])s.MostTravel.Clone(), ["stops"] = (int[])s.StopHits.Clone(), ["floor"] = s.FloorHits, ["knocks"] = s.Knocks, ["light"] = light, ["off"] = off,
            ["flight_s"] = s.LongestFlightS, ["hardest_g"] = s.HardestG, ["shake_g"] = s.ShakeG, ["roll_deg"] = Mathf.RadToDeg(s.MaxRollRad), ["pitch_deg"] = Mathf.RadToDeg(s.MaxPitchRad),
        };
    }
}
