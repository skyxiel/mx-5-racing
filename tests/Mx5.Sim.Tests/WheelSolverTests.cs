using System;
using System.Linq;
using Mx5.Sim.Model;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// The solve for wheel spin and lagged slip on its own (PHYSICS_MODEL §2.2.1), against the same linear equations followed with a step 400 times
/// finer. Taken at the middle of the step (θ = ½) every part of it must be of second order: one term with the wrong share of θ and it is not.
/// </summary>
public class WheelSolverTests(ITestOutputHelper output)
{
    // The two rear wheels of a car at about 18 m/s: what torque changes with spin, lagged slip and lagged side slip, and how fast the last one moves.
    private static readonly double[] Spin = [61, 61], Inertia = [0.95, 1.2], Torque = [180, -60], PerSpin = [-14, -9], PerSlip = [-14000, -9000], PerSide = [2600, -1900], SideRate = [5, -3];
    private static readonly double[] Ground = [17.6, 18.9], Slip = [0.03, -0.02];
    private const double Re = 0.305, Relax = 0.16;

    /// <summary>Spin and slip of both wheels after one step, and the torque of the pair that holds them together (0 without).</summary>
    private static double[] OneStep(double dt, double theta, bool locked)
    {
        var settings = TestCar.Settings with { WheelSolveTheta = theta };
        var car = new Vehicle(TestCar.Spec, settings);
        var solver = new WheelSolver(car, new StepWork(TestCar.Spec, settings, dt), [2, 3]);
        var b = solver.Inputs;
        for (int k = 0; k < 2; k++)
        {
            int i = 2 + k;
            b.Inertia[i] = Inertia[k]; b.X[i] = Spin[k]; b.Tau[i] = Torque[k]; b.DTauDx[i] = PerSpin[k]; b.DTauDk[i] = PerSlip[k]; b.DTauDq[i] = PerSide[k];
            b.DQ[i] = SideRate[k] * dt; b.Vcx[i] = Ground[k]; b.Kappa[i] = Slip[k]; b.Re[i] = Re; b.SigmaK[i] = Relax;
        }
        var pair = new FrictionPair();
        pair.Set(1e6, true, 0); pair.Row[2] = 1; pair.Row[3] = -1;
        if (locked) solver.Pairs.Add(pair);
        long guard = 0;
        var r = solver.Solve([2, 3], null, ref guard);
        Assert.Equal(0, guard);
        return [r.X[2], r.X[3], r.Kappa[2], r.Kappa[3], locked ? pair.Lambda : 0];
    }

    /// <summary>The same over the same time by fourth-order steps; the torque of the pair as its mean.</summary>
    private static double[] Exact(double time, bool locked)
    {
        const int N = 400;
        double h = time / N;
        double[] D(double[] y, double t)
        {
            var torque = Enumerable.Range(0, 2).Select(k => Torque[k] + PerSpin[k] * (y[k] - Spin[k]) + PerSlip[k] * (y[2 + k] - Slip[k]) + PerSide[k] * SideRate[k] * t).ToArray();
            // Both speed up alike: (T0 + L) / I0 = (T1 - L) / I1.
            double pair = locked ? (Inertia[0] * torque[1] - Inertia[1] * torque[0]) / (Inertia[0] + Inertia[1]) : 0;
            double Lag(int k) => (Re * y[k] - Ground[k] - Math.Abs(Ground[k]) * y[2 + k]) / Relax;
            return [(torque[0] + pair) / Inertia[0], (torque[1] - pair) / Inertia[1], Lag(0), Lag(1), pair / time];
        }
        double[] y = [Spin[0], Spin[1], Slip[0], Slip[1], 0];
        double[] Plus(double[] d, double f) => y.Zip(d, (a, b) => a + f * b).ToArray();
        for (int n = 0; n < N; n++)
        {
            double t = n * h;
            var k1 = D(y, t); var k2 = D(Plus(k1, h / 2), t + h / 2); var k3 = D(Plus(k2, h / 2), t + h / 2); var k4 = D(Plus(k3, h), t + h);
            y = y.Select((a, i) => a + h / 6 * (k1[i] + 2 * k2[i] + 2 * k3[i] + k4[i])).ToArray();
        }
        return y;
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void AtTheMiddleOfTheStep_EverythingIsOfSecondOrder(bool locked)
    {
        (double Spin, double Slip, double Pair) Errors(double theta, double dt)
        {
            double[] e = OneStep(dt, theta, locked).Zip(Exact(dt, locked), (a, b) => a - b).ToArray();
            return (Math.Sqrt(e[0] * e[0] + e[1] * e[1]), Math.Sqrt(e[2] * e[2] + e[3] * e[3]), Math.Abs(e[4]));
        }
        const double Dt = 1.0 / 7680;
        foreach (var (theta, order) in new[] { (0.5, 2), (1.0, 1) })
        {
            var (e, half) = (Errors(theta, Dt), Errors(theta, Dt / 2));
            output.WriteLine($"{(locked ? "locked together" : "free")}, theta {theta}: spin {e.Spin:E1} rad/s off ({e.Spin / half.Spin:F2} times as much as with half the step), slip {e.Slip:E1} ({e.Slip / half.Slip:F2} times){(locked ? $", torque between them {e.Pair:E1} N m ({e.Pair / half.Pair:F2} times)" : "")}");
            // One step is off by dt^(order + 1), a mean over the step by dt^order.
            double step = Math.Pow(2, order + 1), mean = Math.Pow(2, order);
            Assert.InRange(e.Spin / half.Spin, 0.95 * step, 1.05 * step);
            Assert.InRange(e.Slip / half.Slip, 0.95 * step, 1.05 * step);
            if (locked) Assert.InRange(e.Pair / half.Pair, 0.95 * mean, 1.05 * mean);
        }
    }
}
