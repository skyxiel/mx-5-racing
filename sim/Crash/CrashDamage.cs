using System;
using Mx5.Sim.Model;

namespace Mx5.Sim.Crash;

/// <summary>
/// What crashes have done to a car (ADR-240): how deep twelve pieces of its outline are pushed in, and what follows for the
/// wheels, the engine and the air. Set as <see cref="Vehicle.Damage"/>; null there = the car cannot be damaged, bit-identical to before.
/// </summary>
public sealed class CrashDamage(CrashData data, double effect)
{
    public const int Front = 0, Left = 1, Rear = 2, Right = 3, Cells = 12;

    public CrashData Data { get; } = data;
    /// <summary>How much the damage changes the driving: 0 = only looks, 1 = full.</summary>
    public double Effect { get => _effect; set { if (value != _effect) { _effect = value; Changed(); } } }
    private double _effect = effect;

    /// <summary>Depth [m] per piece: 3 · face + part. Front and rear from left to right, the sides from front to rear.</summary>
    public double[] Crush { get; } = new double[Cells];
    /// <summary>Roof and upper edges pushed in, from rolling over. [m] Looks only.</summary>
    public double RoofM { get; set; }
    /// <summary>Half the outline [m], and its middle ahead of the CG.</summary>
    public double HalfLen { get; private set; } = 1.96;
    public double HalfWid { get; private set; } = 0.87;
    public double Ahead { get; private set; }

    /// <summary>Goes up when something got worse or was repaired: time to draw the car again.</summary>
    public int Version { get; private set; }
    /// <summary>The hardest closing speed since somebody last asked and set it to 0, and where it was (body frame). [m/s]</summary>
    public double HitMs { get; set; }
    public Vec3 HitPointB { get; private set; }
    /// <summary>Metal gave way and has not sprung back yet.</summary>
    internal bool Sprung;
    private double _calmS;

    // What the vehicle model reads each step.
    public double[] ToeRad { get; } = new double[4];
    public double[] Bend { get; } = new double[4];
    public double[] Grip { get; } = [1, 1, 1, 1];
    public double[] Drag { get; } = new double[4];
    public double PowerShare { get; private set; } = 1;
    public double AirDrag { get; private set; } = 1;
    public double FrontLift { get; private set; } = 1;
    public double RearLift { get; private set; } = 1;
    /// <summary>Coolant left, 1 .. 0, and whether it runs out.</summary>
    public double Coolant { get; private set; } = 1;
    public double Leak { get; private set; }
    public bool EngineBroken { get; private set; }
    public bool Any { get; private set; }

    public void SetOutline(double halfLen, double halfWid, double ahead) { HalfLen = halfLen; HalfWid = halfWid; Ahead = ahead; }

    public double Strength(int face) => face switch { Front => 1, Rear => Data.RearStrength, _ => Data.SideStrength };
    public double MaxM(int face) => face switch { Front => Data.MaxFrontM, Rear => Data.MaxRearM, _ => Data.MaxSideM };

    /// <summary>Middle and half the length of a piece along its face: y for front and rear, x from the outline's middle for the sides, + to the left or front.</summary>
    private (double Mid, double Half) Piece(int face, int part)
    {
        double half = (face is Front or Rear ? HalfWid : HalfLen) / 3;
        return ((1 - part) * 2 * half, half);
    }

    /// <summary>Metres of piece <paramref name="part"/> that lie in the stretch mid ± width/2 of its face.</summary>
    internal double Covered(int face, int part, double mid, double width)
    {
        var (c, h) = Piece(face, part);
        return Math.Max(0, Math.Min(c + h, mid + width / 2) - Math.Max(c - h, mid - width / 2));
    }

    internal void Press(int face, int part, double depth)
    {
        int k = 3 * face + part;
        double to = Math.Min(depth, MaxM(face));
        if (to <= Crush[k] + 1e-6) return;
        Crush[k] = to;
        Sprung = true; _calmS = 0;
        Changed();
    }

    internal void Struck(double closing, Vec3 pointB)
    {
        if (closing > HitMs) { HitMs = closing; HitPointB = pointB; }
    }

    /// <summary>A side or the roof met the ground.</summary>
    public void HitGround(double closing, Vec3 pointB) => Struck(closing, pointB);

    /// <summary>Pushes one piece in by hand (debug menu, tests).</summary>
    public void Dent(int face, int part, double depth) => Press(face, part, depth);

    public void DentRoof(double depth)
    {
        if (depth <= RoofM) return;
        RoofM = Math.Min(depth, 0.25);
        Changed();
    }

    public void Repair()
    {
        Array.Clear(Crush);
        RoofM = 0; Coolant = 1; HitMs = 0; Sprung = false;
        Changed();
    }

    /// <summary>What marshals can do beside the track: bent back far enough to drive on.</summary>
    public void PatchUp()
    {
        for (int k = 0; k < Cells; k++) Crush[k] *= 0.6;
        RoofM *= 0.6;
        Coolant = Math.Max(Coolant, 0.5);
        Changed();
    }

    /// <summary>Worth a stop: a bent wheel or an engine that is or will be too hot.</summary>
    public bool NeedsPit => Effect > 0 && (Leak > 0 || PowerShare < 0.95 || Math.Max(Math.Max(Bend[0], Bend[1]), Math.Max(Bend[2], Bend[3])) > 0.35);

    /// <summary>Time the pit crew takes for all of it. [s] A game rule.</summary>
    public double RepairS
    {
        get
        {
            if (!Any) return 0;
            double sum = 0;
            foreach (double c in Crush) sum += c;
            return Math.Min(4 + 10 * sum, 30);
        }
    }

    private void Changed()
    {
        Version++;
        Any = RoofM > 0;
        foreach (double c in Crush) Any |= c > 0;
        for (int i = 0; i < 4; i++)
        {
            bool front = i < 2, left = i % 2 == 0;
            // The end of the car has to come back a good way before it reaches the wheel; a knock from the side meets it at once.
            double end = Crush[3 * (front ? Front : Rear) + (left ? 0 : 2)], side = Crush[3 * (left ? Left : Right) + (front ? 0 : 2)];
            double e = Math.Clamp((end - 0.18) / 0.40, 0, 1), s = Math.Clamp((side - 0.04) / 0.20, 0, 1);
            Bend[i] = Math.Min(e + s, 1);
            // Pushed back from the end: toe out at the front, in at the rear. Pushed in from the side: the other way round.
            double toeIn = (front ? 1 : -1) * (s - e);
            ToeRad[i] = Effect * Data.BendToeRad * Math.Clamp(toeIn, -1, 1) * (left ? -1 : 1);
            Grip[i] = 1 - Effect * Data.BendGripLoss * Bend[i];
            Drag[i] = Effect * Data.BendDrag * Bend[i] * Bend[i];
        }
        double nose = (Crush[0] + Crush[1] + Crush[2]) / (3 * Data.MaxFrontM), tail = (Crush[6] + Crush[7] + Crush[8]) / (3 * Data.MaxRearM);
        Leak = Math.Clamp((Crush[1] - 0.12) / 0.25, 0, 1);
        EngineBroken = Effect >= 1 && Crush[1] > 0.6;
        AirDrag = 1 + Effect * Data.CrushedDrag * nose;
        FrontLift = 1 - Effect * Math.Min(1.5 * nose, 1);
        RearLift = 1 - Effect * Math.Min(1.5 * tail, 1);
        Power();
    }

    private void Power() => PowerShare = EngineBroken ? 0 : 1 - Effect * Data.OverheatLoss * Math.Clamp((0.4 - Coolant) / 0.4, 0, 1);

    /// <summary>Once per tick.</summary>
    public void Step(double dt)
    {
        if (Sprung && (_calmS += dt) > 0.15) Sprung = false;
        if (Leak <= 0 || Coolant <= 0) return;
        Coolant = Math.Max(0, Coolant - Leak * dt / Data.LeakS);
        Power();
    }
}
