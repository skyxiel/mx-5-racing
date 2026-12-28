using System;
using Mx5.Sim.Model;
using Mx5.Sim.Road;
using Xunit;

namespace Mx5.Sim.Tests;

/// <summary>The underside of the body against the ground (ADR-071).</summary>
public class BodyGroundContactTests
{
    // Nose, middle and tail, 0.10 m above the ground at the design pose.
    private static BodyGroundContact Under(Vehicle v)
    {
        double z = 0.10 - v.Spec.CgHeightM;
        return new BodyGroundContact([new(1.7, 0.68, z), new(1.7, -0.68, z), new(0, 0.68, z), new(0, -0.68, z), new(-1.7, 0.68, z), new(-1.7, -0.68, z)]);
    }

    /// <summary>Level, then a bank of the given slope from x = 0 on, 1 m grid.</summary>
    private static HeightfieldGround Bank(double slope)
    {
        const int n = 120;
        var h = new float[n * n];
        for (int j = 0; j < n; j++) for (int i = 0; i < n; i++) h[j * n + i] = (float)(slope * Math.Clamp(i - 60, 0, 6));
        return new HeightfieldGround(-60, -60, 1, n, n, h);
    }

    private static (double Deepest, bool Finite) Drive(bool contact)
    {
        var v = new Vehicle(TestCar.Spec, TestCar.Settings) { Ground = Bank(0.5) };
        v.Reset(-12, 0, 0, 8, 2);
        var under = Under(v);
        double deepest = 0;
        for (int k = 0; k < 240 * 3; k++)
        {
            v.Tick(new DriverInputs());
            if (contact) under.Resolve(v, 0.4);
            deepest = Math.Max(deepest, Depth(v));
        }
        return (deepest, double.IsFinite(v.State.PositionE.Length + v.State.AngularVelocityB.Length));
    }

    private static double Depth(Vehicle v)
    {
        var R = v.State.OrientationEB.ToMatrix();
        double worst = 0;
        foreach (double x in new[] { 1.7, 0, -1.7 })
        {
            var p = v.State.PositionE + R * new Vec3(x, 0.68, 0.10 - v.Spec.CgHeightM);
            int hint = -1;
            worst = Math.Max(worst, v.Ground.Sample(p.X, p.Y, ref hint).Height - p.Z);
        }
        return worst;
    }

    [Fact]
    public void NoseStaysOutOfABank()
    {
        var without = Drive(false);
        var with = Drive(true);
        Assert.True(without.Deepest > 0.08, $"the case must need the contact: {without.Deepest:0.000} m");
        Assert.True(with.Finite && with.Deepest < 0.05, $"{with.Deepest:0.000} m deep with the contact, {without.Deepest:0.000} m without");
    }

    [Fact]
    public void ClearOfTheGroundNothingChanges()
    {
        Vehicle Run(bool contact)
        {
            var v = new Vehicle(TestCar.Spec, TestCar.Settings);
            v.Reset(0, 0, 0.3, 20, 3);
            var under = Under(v);
            for (int k = 0; k < 480; k++)
            {
                v.Tick(new DriverInputs { Throttle = 0.5, SteerCmd = 0.2 });
                if (contact) Assert.Equal(0, under.Resolve(v, 0.4));
            }
            return v;
        }
        var a = Run(false).State;
        var b = Run(true).State;
        Assert.Equal(a.PositionE, b.PositionE);
        Assert.Equal(a.OrientationEB, b.OrientationEB);
        Assert.Equal(a.VelocityE, b.VelocityE);
    }

    [Fact]
    public void ContactNeverAddsEnergyToAFall()
    {
        var v = new Vehicle(TestCar.Spec, TestCar.Settings);
        v.Reset(0, 0, 0);
        v.State.PositionE += new Vec3(0, 0, -0.106);                  // 6 mm in: hardly any push out, so the impulse is what counts
        v.State.VelocityE = new Vec3(5, 0, -2);
        double Kinetic() => 0.5 * v.MassKg * v.State.VelocityE.Dot(v.State.VelocityE) + 0.5 * v.State.AngularVelocityB.Dot(v.Spec.InertiaB * v.State.AngularVelocityB);
        double was = Kinetic();
        var under = Under(v);
        Assert.True(under.Resolve(v, 0.4) > 0);
        for (int k = 0; k < 5; k++)
        {
            under.Resolve(v, 0.4);
            Assert.True(Kinetic() <= was + 1e-9);
            was = Kinetic();
        }
    }
}
