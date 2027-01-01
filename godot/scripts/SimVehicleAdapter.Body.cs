using System;
using Godot;
using Mx5.Sim;
using Mx5.Sim.Model;

namespace Mx5Racing;

/// <summary>The outline and underside of the car as it is drawn, so that what is seen to touch is what touches (ADR-079).</summary>
public partial class SimVehicleAdapter
{
    private (double Hl, double Hw, double Ahead)? _drawn, _mirrors;      // null: the parameter DB's length and width
    private BodyGroundContact? _under;
    private int _drawHint = -1;

    /// <summary>Ticks with the underside on the ground since the last reset (self-test).</summary>
    public int BodyGroundTicks { get; private set; }

    /// <summary>From Mx5Car.body_shape(): metres from the middle of the wheelbase to the nose and the tail, half the width,
    /// the mirrors (half the width over them, metres ahead of the middle; 0 = none), which only touch what is tall, and points of the underside in the display body frame, and the height of the roof or roll bar. Call again after UseSpec or UseBody.</summary>
    public void SetBodyShape(double front, double rear, double halfWidth, Vector2 mirrors, Vector3[] underside, double height)
    {
        _drawn = ((front + rear) / 2, halfWidth, (front - rear) / 2);
        _mirrors = mirrors.X > 0 ? (0.08, mirrors.X, mirrors.Y) : null;
        var sp = Vehicle.Spec;
        var origin = new Vec3((sp.CgToFrontAxleM - sp.CgToRearAxleM) / 2, 0, -sp.CgHeightM);
        _under = new BodyGroundContact(Array.ConvertAll(underside, p => origin + GodotToIso(p)));
        FitShell(front, rear, halfWidth, height);
        FitOutline();
    }

    private void ResolveGround()
    {
        if (_under == null) return;
        if (double.IsNaN(_bodyHl)) (_bodyHl, _bodyHw, _obsE, _obsMu, _, _) = ObstacleParams(_bodyDb);
        if (_under.Resolve(Vehicle, _obsMu) > 0) BodyGroundTicks++;
    }

    /// <summary>Height of the ground the tyres stand on, under a Godot point.</summary>
    public float GroundHeightAt(Vector3 p) => (float)Vehicle.Ground.Sample(-p.Z, -p.X, ref _drawHint).Height;
}
