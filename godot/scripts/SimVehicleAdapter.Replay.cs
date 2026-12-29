using System;
using Godot;

namespace Mx5Racing;

/// <summary>How a car stands at one moment, for the replay tape: what FillState gives, without a script object.</summary>
public struct CarPose
{
    public Vector3 P, V;
    public Quaternion Q;
    public float Rpm, Steer, Brake, Throttle;
    public int Gear;
    public double Spin0, Spin1, Spin2, Spin3;          // [rad] not wrapped
    public float Travel0, Travel1, Travel2, Travel3;   // [m]
}

public partial class SimVehicleAdapter
{
    internal CarPose ReadPose()
    {
        var v = Vehicle; var s = v.State;
        var (p, q) = Pose();
        TrackWheels();
        return new CarPose
        {
            P = p, Q = q, V = IsoToGodot(s.VelocityE), Rpm = (float)(s.EngineSpeed * Mx5.Sim.Units.RadSToRpm), Gear = s.Gear,
            Steer = (float)v.Diag.SteerAngle[0], Throttle = (float)Math.Clamp(s.ThrottleEff, 0, 1),
            Spin0 = _spinAngle[0], Spin1 = _spinAngle[1], Spin2 = _spinAngle[2], Spin3 = _spinAngle[3],
            Travel0 = (float)_travel[0], Travel1 = (float)_travel[1], Travel2 = (float)_travel[2], Travel3 = (float)_travel[3],
        };
    }
}
