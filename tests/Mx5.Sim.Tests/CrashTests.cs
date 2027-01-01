using System;
using System.Linq;
using Mx5.Sim.Crash;
using Mx5.Sim.Model;
using Xunit;
using Solid = Mx5.Sim.Crash.CrashContact.Solid;

namespace Mx5.Sim.Tests;

/// <summary>Bodywork that gives way (ADR-240).</summary>
public class CrashTests
{
    private static readonly CrashData Data = CrashData.LoadDefault();
    private const double E = 0.15, Mu = 0.4;

    private static Vehicle Car(double effect = 1) => new(TestCar.Spec, TestCar.Settings) { AutoClutch = true, Damage = new CrashDamage(Data, effect) };

    /// <summary>Rolls into the thing and on for a while; returns the greatest deceleration [m/s²] and the speed just after.</summary>
    private static (double Peak, double After) Into(Vehicle v, Solid thing, double seconds = 1.0)
    {
        double peak = 0, after = double.NaN, quiet = 0; bool touched = false;
        for (int k = 0; k < 240 * seconds; k++)
        {
            var was = v.State.VelocityE;
            v.Tick(new DriverInputs { Clutch = 1 });
            if (CrashContact.Wall(v, thing, E, Mu, out _)) { touched = true; quiet = 0; }
            else if (touched && ++quiet == 3) after = v.State.VelocityE.X;
            peak = Math.Max(peak, (v.State.VelocityE - was).Length * 240);
            Assert.True(double.IsFinite(v.State.PositionE.Length));
        }
        return (peak, after);
    }

    private static Solid WallAt(double x) => new(x + 1, 0, 1, 0, 1, 10);

    [Theory]
    [InlineData(8)]
    [InlineData(11)]
    [InlineData(15)]
    public void HeadOnCrushFollowsTheMeasuredLine(double speed)
    {
        var v = Car();
        v.Reset(0, 0, 0, speed, 0);
        var (peak, after) = Into(v, WallAt(4));
        // v = b0 + b1 C with b0 = A √(w/(m B)), b1 = √(w B/m), for this car's mass and width.
        double w = 2 * v.Damage!.HalfWid, b0 = Data.A * Math.Sqrt(w / (v.MassKg * Data.B)), b1 = Math.Sqrt(w * Data.B / v.MassKg);
        double want = (speed - b0) / b1;
        foreach (int p in new[] { 0, 1, 2 }) Assert.InRange(v.Damage.Crush[p], 0.85 * want, 1.15 * want);
        Assert.All(v.Damage.Crush.Skip(3), c => Assert.Equal(0, c));
        Assert.InRange(after, -3.2, -1.0);                                  // springs back at about the measured 2.2 m/s
        Assert.True(peak < 75 * 9.81, $"{peak / 9.81:0} g");
        Assert.True(Math.Abs(v.State.PositionE.Y) < 0.05 && Math.Abs(v.State.AngularVelocityB.Z) < 0.1, "straight in, straight out");
    }

    [Fact]
    public void ASoftTouchLeavesNoMark()
    {
        var v = Car();
        v.Reset(0, 0, 0, 2.5, 0);
        Into(v, WallAt(3), 1.5);
        Assert.False(v.Damage!.Any);
        Assert.True(v.Damage.HitMs > 1);
    }

    [Fact]
    public void NobodyGetsThroughAWallHoweverFast()
    {
        foreach (double yaw in new[] { 0, 0.3, 0.8, 1.3 })
        {
            var v = Car();
            v.Reset(0, 0, yaw, 60, 0);
            v.State.VelocityE = new Vec3(60, 0, 0);
            Into(v, new Solid(7.1, 0, 0, 1, 40, 0.1), 2);                   // a thin barrier
            Assert.True(v.State.PositionE.X < 7, $"yaw {yaw}: CG at {v.State.PositionE.X:0.0}");
            Assert.True(v.Damage!.Crush.Max() > 0.2);
        }
    }

    [Theory]
    [InlineData(0.0)]
    [InlineData(0.55)]
    [InlineData(-0.55)]
    public void ATreeDentsWhereItStands(double y)
    {
        var v = Car();
        v.Reset(0, 0, 0, 16, 0);
        Into(v, new Solid(4, y, 1, 0, 0.3, 0.3, true), 0.6);
        int there = y > 0.3 ? 0 : y < -0.3 ? 2 : 1;
        var c = v.Damage!.Crush;
        Assert.Equal(c.Take(3).Max(), c[there]);
        Assert.True(c[there] > 0.35, $"{c[there]:0.00} m");
        if (there != 1)
        {
            Assert.True(c[2 - there] < 0.1);
            Assert.True(v.Damage.Bend[there / 2] > 0.3 && v.Damage.Bend[1 - there / 2] < 0.05, "the wheel behind it is bent, the other is not");
            Assert.True(v.State.AngularVelocityB.Z * y > 0, "and the car turns round the tree");
        }
    }

    [Fact]
    public void TwoCarsShareTheDamageAndKeepTheirMomentum()
    {
        Vehicle a = Car(), b = Car();
        a.Reset(0, 0, 0, 14, 0); b.Reset(4.4, 0, 0, 0, 0);
        double lost = 0;
        for (int k = 0; k < 60; k++)
        {
            a.Tick(new DriverInputs { Clutch = 1 }); b.Tick(new DriverInputs { Clutch = 1 });
            double before = a.MassKg * a.State.VelocityE.X + b.MassKg * b.State.VelocityE.X;
            CrashContact.Cars(a, b, E, Mu, out _, out double nx, out _);
            lost = Math.Max(lost, Math.Abs(a.MassKg * a.State.VelocityE.X + b.MassKg * b.State.VelocityE.X - before));
            if (nx != 0) Assert.True(nx > 0.99);
        }
        Assert.True(lost < 1e-6);
        Assert.InRange(a.State.VelocityE.X, 4, 7.2);
        Assert.InRange(b.State.VelocityE.X, 6.8, 10);
        Assert.True(b.Damage!.Crush[7] > a.Damage!.Crush[1] && a.Damage.Crush[1] > 0.02, $"{a.Damage.Crush[1]:0.00} / {b.Damage.Crush[7]:0.00}: the softer tail gives way more");
    }

    [Fact]
    public void ABentWheelPullsTheCarAside_AndOnlyLooksDoNot()
    {
        double Drift(double effect)
        {
            var v = Car(effect);
            v.Damage!.Dent(CrashDamage.Left, 0, 0.3);
            v.Reset(0, 0, 0, 25, 4);
            for (int k = 0; k < 480; k++) v.Tick(new DriverInputs { Throttle = 0.3 });
            return v.State.PositionE.Y;
        }
        double full = Math.Abs(Drift(1)), some = Math.Abs(Drift(0.5)), looks = Math.Abs(Drift(0));
        Assert.True(full > 1.0 && some < full && some > 0.3 && looks < 0.05, $"{full:0.00} {some:0.00} {looks:0.00}");
    }

    [Fact]
    public void ABrokenRadiatorCostsPowerLater_AndRepairBringsItBack()
    {
        var v = Car(0.5);
        v.Damage!.Dent(CrashDamage.Front, 1, 0.5);
        Assert.Equal(1, v.Damage.PowerShare);
        for (int k = 0; k < 90; k++) v.Damage.Step(1);
        Assert.InRange(v.Damage.PowerShare, 0.6, 0.65);
        Assert.True(v.Damage.NeedsPit && v.Damage.RepairS > 4);
        v.Damage.Repair();
        Assert.True(v.Damage.PowerShare == 1 && !v.Damage.Any && v.Damage.Grip.All(g => g == 1) && v.Damage.ToeRad.All(t => t == 0));
    }

    [Fact]
    public void AnUndamagedCarDrivesExactlyAsWithoutTheModel()
    {
        ulong Run(bool on)
        {
            var v = new Vehicle(TestCar.Spec, TestCar.Settings) { Damage = on ? new CrashDamage(Data, 1) : null };
            v.Reset(0, 0, 0.1, 25, 3);
            for (int k = 0; k < 480; k++) v.Tick(new DriverInputs { Throttle = 0.6, SteerCmd = 0.1 * Math.Sin(k / 50.0) });
            return v.State.Hash();
        }
        Assert.Equal(Run(false), Run(true));
    }

    /// <summary>Dropped sideways at speed, the car rolls, stays above the ground, and comes to rest on its wheels, side or roof.</summary>
    [Fact]
    public void ARollingCarStaysOnTheGroundAndStops()
    {
        var v = Car();
        double z = -v.Spec.CgHeightM;
        var top = new BodyGroundContact([.. from x in new[] { 1.8, -1.8 } from y in new[] { 0.85, -0.85 } from h in new[] { 0.2, 0.75 } select new Vec3(x, y, z + h),
            .. from x in new[] { 0.3, -0.5 } from y in new[] { 0.55, -0.55 } select new Vec3(x, y, z + 1.2)]);
        v.Reset(0, 0, Math.PI / 2, 0, 0, 0.3);
        v.State.VelocityE = new Vec3(14, 0, 0);
        v.State.AngularVelocityB = new Vec3(5, 0, 0);
        double least = 1, lowest = 9;
        for (int k = 0; k < 240 * 12; k++)
        {
            v.Tick(new DriverInputs { Clutch = 1, Brake = 1 });
            double up = v.State.OrientationEB.ToMatrix().M22;
            if (up < 0.8) top.Resolve(v, 0.4);
            least = Math.Min(least, up); lowest = Math.Min(lowest, v.State.PositionE.Z);
        }
        Assert.True(least < -0.5, $"it went over ({least:0.0})");
        Assert.True(lowest > 0.2, $"never through the ground ({lowest:0.00} m)");
        Assert.True(v.State.VelocityE.Length < 0.5 && v.State.AngularVelocityB.Length < 0.5, $"{v.State.VelocityE.Length:0.0} m/s, {v.State.AngularVelocityB.Length:0.0} rad/s");
    }
}
