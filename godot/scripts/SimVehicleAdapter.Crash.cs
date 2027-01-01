using System;
using Godot;
using Mx5.Sim;
using Mx5.Sim.Crash;
using Mx5.Sim.Model;

namespace Mx5Racing;

/// <summary>Crashes (ADR-190): gives the car its <see cref="CrashDamage"/>, feeds it walls and rolling over, and tells the game what happened.</summary>
public partial class SimVehicleAdapter
{
    /// <summary>The body leans this far before its sides and roof are tested against the ground (cosine; about 40 degrees).</summary>
    private const double Leaning = 0.76;
    /// <summary>Mirrors are only tested on a whole car at manoeuvring speed: in a crash they break off. [m/s]</summary>
    private const double MirrorMs = 8;
    /// <summary>Roof: nothing below this, then metres per m/s. ASSUMED, looks only.</summary>
    private const double RoofFromMs = 1.5, RoofPerMs = 0.035;
    private static CrashData? _crashData;

    private double _damageEffect = -1;            // below 0: cars are as strong as rocks, and the contact is the old one
    private BodyGroundContact? _shell;
    private double _heightM = 1.2, _sinceHitS = 9, _lastHitMs;
    private long _notedStep;

    public CrashDamage? Damage => _vehicle?.Damage;
    public bool CanBreak => _vehicle?.Damage != null;
    /// <summary>Crashes since the game started, and the last one: closing speed [m/s] and where on the car (display body frame).</summary>
    public int CrashCount { get; private set; }
    public double CrashMs { get; private set; }
    public Vector3 CrashPoint { get; private set; }
    /// <summary>Ticks with a side or the roof on the ground since the last reset.</summary>
    public int ShellTicks { get; private set; }

    /// <summary>"off", "looks" (dents only), "normal" or "full": how much a crash does to the car. Keeps the damage there is.</summary>
    public void SetDamage(string level)
    {
        _damageEffect = level switch { "looks" => 0, "normal" => 0.5, "full" => 1, _ => -1 };
        FitDamage();
    }

    private void FitDamage()
    {
        if (_vehicle == null) return;
        if (_damageEffect < 0) { _vehicle.Damage = null; return; }
        try { _crashData ??= CrashData.LoadDefault(DataPaths.Root); }
        catch (Exception e) { GD.PushError("crash damage off: " + e.Message); _damageEffect = -1; return; }
        if (_vehicle.Damage is { } d) d.Effect = _damageEffect;
        else _vehicle.Damage = new CrashDamage(_crashData, _damageEffect);
        FitOutline();
    }

    private void FitOutline()
    {
        if (Damage is not { } d) return;
        if (double.IsNaN(_bodyHl)) (_bodyHl, _bodyHw, _obsE, _obsMu, _, _) = ObstacleParams(_bodyDb);
        var b = _drawn ?? (_bodyHl, _bodyHw, 0);
        d.SetOutline(b.Hl, b.Hw, (Vehicle.Spec.CgToFrontAxleM - Vehicle.Spec.CgToRearAxleM) / 2 + b.Ahead);
    }

    /// <summary>Points of the sides, bonnet, boot and roof, for lying on them.</summary>
    private void FitShell(double front, double rear, double hw, double height)
    {
        _heightM = height;
        var sp = Vehicle.Spec;
        var origin = new Vec3((sp.CgToFrontAxleM - sp.CgToRearAxleM) / 2, 0, -sp.CgHeightM);
        var at = new System.Collections.Generic.List<Vec3>();
        foreach (double s in new[] { -1.0, 1.0 })
        {
            foreach (double x in new[] { 0.8 * front, 0, -0.85 * rear })
            {
                at.Add(new Vec3(x, s * hw, 0.33));
                at.Add(new Vec3(x, s * hw * 0.95, 0.62));
            }
            at.Add(new Vec3(0.95 * front, s * 0.7 * hw, 0.60));
            at.Add(new Vec3(-0.95 * rear, s * 0.7 * hw, 0.72));
            at.Add(new Vec3(0.1, s * 0.62 * hw, height));
            at.Add(new Vec3(-0.25 * rear, s * 0.62 * hw, height));
        }
        _shell = new BodyGroundContact([.. at.ConvertAll(p => origin + p)]);
    }

    /// <summary>Lying on its side or its roof. Costs nothing while the car is on its wheels.</summary>
    private void ResolveShell()
    {
        if (_shell == null || Vehicle.State.OrientationEB.ToMatrix().M22 > Leaning) return;
        if (double.IsNaN(_bodyHl)) (_bodyHl, _bodyHw, _obsE, _obsMu, _, _) = ObstacleParams(_bodyDb);
        if (_shell.Resolve(Vehicle, _obsMu) <= 0) return;
        ShellTicks++;
        if (Damage is not { } d || _shell.HardestMs < 0.5) return;
        d.HitGround(_shell.HardestMs, _shell.HardestB);
        if (_shell.HardestB.Z > 0.15) d.DentRoof(Math.Max(_shell.HardestMs - RoofFromMs, 0) * RoofPerMs);
    }

    /// <summary>A rival, after all cars have moved (RaceField.Walls).</summary>
    internal void AfterRaceTick()
    {
        ResolveShell();
        if (Obstacles != null) ResolveObstacles();
        NoteHits();
    }

    private void CrashWalls()
    {
        bool hit = false;
        foreach (int id in _near)
        {
            var s = Obstacles!.Shapes[id];
            if (!CrashContact.Wall(Vehicle, new CrashContact.Solid(s.Cx, s.Cy, s.Ux, s.Uy, s.Hl, s.Hw, s.K == ObstacleField.Kind.Circle), _obsE, _obsMu, out double closing)) continue;
            hit = true;
            ObstacleMaxImpactMs = Math.Max(ObstacleMaxImpactMs, closing);
        }
        if (hit) ObstacleContactTicks++;
    }

    /// <summary>One event per blow: a crash lasts many ticks, and a car sliding along a wall is not a row of crashes.</summary>
    private void NoteHits()
    {
        if (Damage is not { } d) return;
        long step = Vehicle.State.StepCount;            // in a race the player's car passes here twice per tick
        double dt = Math.Clamp((step - _notedStep) * Vehicle.Dt, 0, 1), ms = d.HitMs;
        _notedStep = step;
        d.HitMs = 0;
        _lastHitMs *= Math.Exp(-dt / 0.5);
        _sinceHitS += dt;
        if (ms < 0.8) return;
        bool fresh = _sinceHitS > 0.25 || ms > 1.5 * _lastHitMs + 0.5;
        _sinceHitS = 0;
        if (!fresh) return;
        _lastHitMs = CrashMs = ms;
        var sp = Vehicle.Spec;
        CrashPoint = IsoToGodot(d.HitPointB - new Vec3((sp.CgToFrontAxleM - sp.CgToRearAxleM) / 2, 0, -sp.CgHeightM));
        CrashCount++;
    }

    // ------------------------------------------------------------ for the scripts --

    public int DamageVersion => Damage?.Version ?? 0;
    public bool Damaged => Damage is { Any: true };
    /// <summary>12 depths [m] (front left to right, left side front to rear, rear left to right, right side front to rear), then the roof's.</summary>
    public float[] Dents()
    {
        var o = new float[CrashDamage.Cells + 1];
        if (Damage is not { } d) return o;
        for (int k = 0; k < CrashDamage.Cells; k++) o[k] = (float)d.Crush[k];
        o[^1] = (float)d.RoofM;
        return o;
    }

    /// <summary>Per wheel (FL FR RL RR): toe [rad, + = left], how bent 0..1.</summary>
    public float[] BentWheels()
    {
        var o = new float[8];
        if (Damage is not { Any: true } d) return o;
        for (int i = 0; i < 4; i++) { o[2 * i] = (float)d.ToeRad[i]; o[2 * i + 1] = (float)d.Bend[i]; }
        return o;
    }

    public Vector3 Pose_V() => IsoToGodot(Vehicle.State.VelocityE);
    public double CoolantLeft => Damage?.Coolant ?? 1;
    public bool Leaking => Damage is { Leak: > 0 };
    public double EnginePower => Damage?.PowerShare ?? 1;
    public double RepairS => Damage?.RepairS ?? 0;
    /// <summary>1 on its wheels, 0 on its side, -1 on its roof.</summary>
    public double Upright() => Vehicle.State.OrientationEB.ToMatrix().M22;
    public void RepairDamage() => Damage?.Repair();
    public void PatchUpDamage() => Damage?.PatchUp();
    /// <summary>Debug menu and tests: one piece pushed in (see <see cref="Dents"/>), or the car thrown on its side.</summary>
    public void Dent(int piece, double depth)
    {
        if (piece == CrashDamage.Cells) Damage?.DentRoof(depth);
        else Damage?.Dent(piece / 3, piece % 3, depth);
    }

    /// <summary>As ResetCar, but already rolling.</summary>
    public void ResetRolling(Vector3 groundPoint, float yaw, double speedMs)
    {
        ResetCar(groundPoint, yaw);
        var s = Vehicle.State;
        Vehicle.Reset(s.PositionE.X, s.PositionE.Y, yaw, speedMs, 3);
    }

    public void Push(Vector3 v) => Vehicle.State.VelocityE += GodotToIso(v);

    public void Throw(double upMs, double rollRadS)
    {
        var s = Vehicle.State;
        s.VelocityE += new Vec3(0, 0, upMs);
        s.AngularVelocityB += new Vec3(rollRadS, 0, 0);
    }

    /// <summary>The steering as drawn: without the toe of a bent wheel, which the car model adds itself.</summary>
    private float DrawnSteer => (float)(Vehicle.Diag.SteerAngle[0] - (Damage?.ToeRad[0] ?? 0));
}
