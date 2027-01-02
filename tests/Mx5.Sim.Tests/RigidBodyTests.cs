using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// Stage-1 rigid-body tests of PHYSICS_MODEL §4.3 and vehicle_dynamics.md (T-NUM-1/3/5/7/10, T-VD-1/2/7, T-SIGN-3). Their hand calculations
/// are those of one rigid body on massless corners, so they run that model (the karts still do). For wheels with their own mass
/// <see cref="WheelMassTests"/> asks the same: free flight, frequencies, energy, loads at rest.
/// </summary>
public class RigidBodyTests(ITestOutputHelper output)
{
    private static readonly double G = Units.StandardGravity;
    private static SimSettings OneBody => TestCar.Settings with { WheelMassModel = false };

    private static CarSpec Undamped() => TestCar.Plain with
    {
        Corners = TestCar.Plain.Corners.Select(c => c with { DampingBumpNsPerM = 0, DampingReboundNsPerM = 0 }).ToArray(),
    };

    /// <summary>S1 configuration of §4.3: no tyre horizontal forces.</summary>
    private static Vehicle S1(CarSpec? spec = null)
    {
        return new Vehicle(spec ?? TestCar.Spec, OneBody) { HorizontalTyreForces = false };
    }

    internal static double MeasureFrequencyHz(IReadOnlyList<double> y, double dt)
    {
        double mean = y.Average();
        var crossings = new List<double>();
        for (int k = 1; k < y.Count; k++)
        {
            double a = y[k - 1] - mean, b = y[k] - mean;
            if (a < 0 && b >= 0) crossings.Add((k - 1 + a / (a - b)) * dt);
        }
        if (crossings.Count < 3) return double.NaN;
        return (crossings.Count - 1) / (crossings[^1] - crossings[0]);
    }

    [Fact]
    public void TNum1a_FreeFall()
    {
        var v = S1();
        v.Reset(0, 0, 0);
        v.GroundHeightM = -1000; // ground lowered out of reach after placing the car
        double z0 = v.State.PositionE.Z, dt = v.Dt;
        int n = 960;
        for (int k = 0; k < n / v.SubstepsPerTick; k++) v.Tick(default);
        double t = n * dt;
        double zDiscrete = z0 - G * dt * dt * n * (n + 1) / 2.0; // semi-implicit Euler closed form
        double zExact = z0 - 0.5 * G * t * t;
        output.WriteLine($"after {t} s: z = {v.State.PositionE.Z:R}, semi-implicit closed form {zDiscrete:R}, exact {zExact:R}; vz = {v.State.VelocityE.Z:R} (exact {-G * t:R})");
        Assert.Equal(zDiscrete, v.State.PositionE.Z, 9);
        Assert.Equal(-G * t, v.State.VelocityE.Z, 9);
        Assert.True(Math.Abs(v.State.PositionE.Z - zExact) <= 0.5 * G * dt * t + 1e-9);
    }

    [Fact]
    public void TNum1b_ForceOverMass()
    {
        // Isolates F/m: aero drag (PM §7.7, tested in AeroDragTests) off, since the body moves within the tick.
        var v = S1(TestCar.Spec with { Aero = new AeroSpec() });
        v.Reset(0, 0, 0);
        v.GroundHeightM = -1000;
        double m = v.Spec.MassKg;
        var f = new Vec3(1000, 500, m * G + 300);
        v.Tick(default, new TestLoads { ForceE = f });
        var a = v.Diag.AccelerationE;
        var expected = new Vec3(1000 / m, 500 / m, 300 / m);
        output.WriteLine($"a = {a}, expected {expected}; test-load flag {v.Diag.TestLoadsActive}");
        Assert.Equal(expected.X, a.X, 12); Assert.Equal(expected.Y, a.Y, 12); Assert.Equal(expected.Z, a.Z, 9);
        Assert.True(v.Diag.TestLoadsActive);
    }

    /// <summary>RK4 reference for the torque-free rigid body (test-only, §2.2).</summary>
    private static (Vec3 W, Quat Q) Rk4TorqueFree(Mat3 I, Vec3 w0, Quat q0, double h, int n)
    {
        var inv = I.Inverse();
        Vec3 Dw(Vec3 w) => inv * (-w.Cross(I * w));
        Quat Dq(Quat q, Vec3 w) { var p = q * new Quat(0, w.X, w.Y, w.Z); return new Quat(0.5 * p.W, 0.5 * p.X, 0.5 * p.Y, 0.5 * p.Z); }
        Quat Add(Quat a, Quat b, double s) => new(a.W + s * b.W, a.X + s * b.X, a.Y + s * b.Y, a.Z + s * b.Z);
        var w = w0; var q = q0;
        for (int k = 0; k < n; k++)
        {
            var k1w = Dw(w); var k1q = Dq(q, w);
            var w2 = w + 0.5 * h * k1w; var q2 = Add(q, k1q, 0.5 * h);
            var k2w = Dw(w2); var k2q = Dq(q2, w2);
            var w3 = w + 0.5 * h * k2w; var q3 = Add(q, k2q, 0.5 * h);
            var k3w = Dw(w3); var k3q = Dq(q3, w3);
            var w4 = w + h * k3w; var q4 = Add(q, k3q, h);
            var k4w = Dw(w4); var k4q = Dq(q4, w4);
            w = w + h / 6 * (k1w + 2 * k2w + 2 * k3w + k4w);
            q = Add(q, new Quat(k1q.W + 2 * k2q.W + 2 * k3q.W + k4q.W, k1q.X + 2 * k2q.X + 2 * k3q.X + k4q.X,
                k1q.Y + 2 * k2q.Y + 2 * k3q.Y + k4q.Y, k1q.Z + 2 * k2q.Z + 2 * k3q.Z + k4q.Z), h / 6).Normalized();
        }
        return (w, q);
    }

    [Fact]
    public void TNum1c_TorqueFreeSpinAgainstRk4()
    {
        var w0 = new Vec3(2.0, 0.3, 0.5);
        double tEnd = 2.0;
        var refr = Rk4TorqueFree(TestCar.Spec.InertiaB, w0, Quat.Identity, 1e-5, (int)(tEnd / 1e-5));
        var errs = new List<double>();
        foreach (int n in new[] { 4, 8, 16 })
        {
            var v = new Vehicle(TestCar.Spec, OneBody, 240, n) { HorizontalTyreForces = false };
            v.Reset(0, 0, 0);
            v.GroundHeightM = -1000;
            v.State.AngularVelocityB = w0;
            for (int k = 0; k < tEnd * 240; k++) v.Tick(default);
            double e = (v.State.AngularVelocityB - refr.W).Length / w0.Length;
            errs.Add(e);
            double qe = Math.Abs(Math.Abs(v.State.OrientationEB.W * refr.Q.W + v.State.OrientationEB.X * refr.Q.X + v.State.OrientationEB.Y * refr.Q.Y + v.State.OrientationEB.Z * refr.Q.Z) - 1);
            var I = v.Spec.InertiaB;
            double h0 = (I * w0).Length, h1 = (I * v.State.AngularVelocityB).Length;
            output.WriteLine($"dt = 1/{240 * n}: |w - w_RK4|/|w0| = {e:E3}, quaternion mismatch 1-|<q,q_RK4>| = {qe:E3}, |H| change {(h1 - h0) / h0:E3}");
        }
        output.WriteLine($"error ratios per halving: {errs[0] / errs[1]:F2}, {errs[1] / errs[2]:F2} (first order -> about 2)");
        Assert.True(errs[1] < 1e-2, "angular velocity within 1 % of RK4 at 1/1920 s (operating dt, ADR-031)");
        Assert.InRange(errs[0] / errs[1], 1.6, 2.4);
    }

    [Theory]
    [InlineData(0.1)]
    [InlineData(0.5)]
    [InlineData(1.0)]
    [InlineData(1.9)]
    [InlineData(2.05)]
    public void TNum3_UndampedSpringMassIntegratorProperty(double omegaDt)
    {
        // The same semi-implicit Euler update as Vehicle (v += dt a; x += dt v) on x'' = -w^2 x, w = 1.
        double h = omegaDt, x = 1, vel = 0, e0 = 0.5;
        int n = 1_000_000, window = 100_000;
        double maxFirst = 0, maxLast = 0, maxRel = 0;
        bool blewUp = false;
        for (int k = 0; k < n; k++)
        {
            vel += h * -x; x += h * vel;
            double e = 0.5 * vel * vel + 0.5 * x * x;
            if (!double.IsFinite(e) || e > 1e6) { blewUp = true; break; }
            if (k < window) maxFirst = Math.Max(maxFirst, e);
            if (k >= n - window) maxLast = Math.Max(maxLast, e);
            maxRel = Math.Max(maxRel, Math.Abs(e - e0) / e0);
        }
        output.WriteLine($"omega*dt = {omegaDt}: {(blewUp ? "GROWTH (unstable)" : "bounded")}; max energy in first / last 1e5 steps {maxFirst:R} / {maxLast:R}; max relative energy excursion {maxRel:G4}, bound omega dt/(2 - omega dt) = {omegaDt / (2 - omegaDt):G4} (ADR-031)");
        if (omegaDt < 2)
        {
            Assert.False(blewUp);
            Assert.True(Math.Abs(maxLast - maxFirst) / maxFirst < 1e-6, "no secular drift over 1e6 steps");
            Assert.True(maxRel <= omegaDt / (2 - omegaDt) * (1 + 1e-9), "excursion <= omega dt / (2 - omega dt)");
        }
        else Assert.True(blewUp, "growth detected above the stability limit (proves the test can fail)");
    }

    [Fact]
    public void TVd7_EnergyUndampedCornersNoDrift()
    {
        var v = S1(Undamped());
        v.Reset(0, 0, 0, 0, 0, -0.005);
        v.State.AngularVelocityB = new Vec3(0.05, 0.03, 0.0);
        var energy = new List<double>();
        int ticks = 60 * 240;
        for (int k = 0; k < ticks; k++) { v.Tick(default); energy.Add(v.MechanicalEnergyJ(includeEngine: false) - v.Spec.MassKg * G * v.Spec.CgHeightM); }
        double firstMean = energy.Take(240).Average(), lastMean = energy.Skip(ticks - 240).Average();
        double spring = v.Spec.Corners.Sum(c => c.SpringEnergy(c.DesignCompressionM));
        double scale = Math.Abs(firstMean) + spring;
        double drift = Math.Abs(lastMean - firstMean) / scale;
        double band = (energy.Max() - energy.Min()) / scale;
        output.WriteLine($"60 s undamped rocking: mean energy first 1 s {firstMean:F4} J, last 1 s {lastMean:F4} J (relative to {scale:F1} J): drift {drift:E2}, oscillation band {band:E2}; contact lost: {v.Diag.Contact.Count(c => !c)} corners");
        Assert.True(drift < 1e-3, "no secular drift (< 0.1 %)");
    }

    [Fact]
    public void TNum5_QuaternionNormOverMillionSteps()
    {
        var v = S1();
        v.Reset(0, 0, 0);
        v.GroundHeightM = -1e9;
        v.State.AngularVelocityB = new Vec3(1.3, -0.7, 2.1);
        double worst = 0;
        long ticks = 1_000_000 / v.SubstepsPerTick;
        for (long k = 0; k < ticks; k++)
        {
            v.Tick(default, new TestLoads { ForceE = new Vec3(0, 0, v.Spec.MassKg * G) });
            worst = Math.Max(worst, Math.Abs(v.State.OrientationEB.Norm - 1));
        }
        output.WriteLine($"{v.State.StepCount} substeps of tumbling: max | |q| - 1 | = {worst:E3}");
        Assert.True(worst < 1e-12);
    }

    [Fact]
    public void TNum7_DropAndSettle()
    {
        var v = TestCar.Make();
        v.Reset(0, 0, 0, 0, 0, 0.3);
        double e0 = v.MechanicalEnergyJ(includeEngine: false);
        double maxRise = 0;
        for (int k = 0; k < 6 * 240; k++)
        {
            for (int n = 0; n < v.SubstepsPerTick; n++)
            {
                v.StepSubstep(default, default, n == 0);
                maxRise = Math.Max(maxRise, (v.MechanicalEnergyJ(includeEngine: false) - e0) / e0);
            }
        }
        double mg = v.Spec.MassKg * G;
        double sum = v.Diag.NormalLoad.Sum();
        double front = (v.Diag.NormalLoad[0] + v.Diag.NormalLoad[1]) / sum;
        double expectedFront = v.Spec.CgToRearAxleM / v.Spec.WheelbaseM;
        output.WriteLine($"drop 0.3 m: max energy rise {maxRise:E3} of E0 = {e0:F1} J; settled loads {string.Join(", ", v.Diag.NormalLoad.Select(f => f.ToString("F1")))} N");
        output.WriteLine($"sum F_N = {sum:F3} N vs m g = {mg:F3} N ({(sum - mg) / mg:E2}); front fraction {front:F5} vs {expectedFront:F5}; |w| = {v.State.AngularVelocityB.Length:E2} rad/s; drift {v.State.PositionE.X:E2} m");
        Assert.True(maxRise <= 1e-6, "energy never rises above the initial value by more than 1e-6 of it");
        Assert.True(Math.Abs(sum - mg) / mg < 1e-3);
        for (int i = 0; i < 4; i++)
            Assert.True(Math.Abs(v.Diag.NormalLoad[i] - v.Spec.Corners[i].StaticLoadN) / v.Spec.Corners[i].StaticLoadN < 1e-3, $"corner {i} within 0.1 % of the static oracle");
    }

    [Fact]
    public void TVd1_StaticCornerLoadsAgainstOracle()
    {
        var v = S1();
        v.Reset(0, 0, 0, 0, 0, 0.01);
        for (int k = 0; k < 10 * 240; k++) v.Tick(default, new TestLoads { AnchorEnabled = true });
        double mg = v.Spec.MassKg * G;
        double sum = v.Diag.NormalLoad.Sum();
        double front = (v.Diag.NormalLoad[0] + v.Diag.NormalLoad[1]) / sum;
        double expected = v.Spec.CgToRearAxleM / v.Spec.WheelbaseM;
        var (_, pitch, roll) = v.State.OrientationEB.ToEuler();
        output.WriteLine($"anchored S1 settle: sum F_N {sum:F4} N (mg {mg:F4}), front fraction {front:F6} (oracle {expected:F6}), roll {roll:E2} rad, pitch {pitch:E2} rad, rates p {v.State.AngularVelocityB.X:E2} q {v.State.AngularVelocityB.Y:E2}; anchor flag {v.Diag.TestAnchorActive}");
        Assert.True(Math.Abs(sum - mg) / mg < 1e-3);
        Assert.True(Math.Abs(front - expected) < 1e-3);
        Assert.True(Math.Abs(v.State.AngularVelocityB.X) < 1e-6 && Math.Abs(v.State.AngularVelocityB.Y) < 1e-6);
        Assert.True(v.Diag.TestAnchorActive);
    }

    [Fact]
    public void TVd2_HeaveAndPitchFrequencies()
    {
        var sp = Undamped();
        double kf = sp.Corners[0].WheelRateNPerM, kr = sp.Corners[2].WheelRateNPerM;
        double a = sp.CgToFrontAxleM, b = sp.CgToRearAxleM, m = sp.MassKg, iyy = sp.InertiaB.M11;
        // 2-DOF (z up, theta nose-down): front corner moves z - a theta, rear z + b theta.
        // The corner forces act at ground level, h below the CG, along the ground normal (§4.3 simplification), so a
        // pitch angle shifts their line of action by h theta: gravity stiffness -m g h in the pitch term.
        double h = sp.CgHeightM;
        double kzz = 2 * kf + 2 * kr, kzt = -2 * kf * a + 2 * kr * b, ktt = 2 * kf * a * a + 2 * kr * b * b - m * G * h;
        double qa = m * iyy, qb = -(kzz * iyy + ktt * m), qc = kzz * ktt - kzt * kzt;
        double disc = Math.Sqrt(qb * qb - 4 * qa * qc);
        double l1 = (-qb - disc) / (2 * qa), l2 = (-qb + disc) / (2 * qa);
        var modes = new[] { l1, l2 }.Select(l => (F: Math.Sqrt(l) / (2 * Math.PI), Phi: new Vec3(-kzt, kzz - l * m, 0))).ToArray();

        var v = S1(sp);
        v.Reset(0, 0, 0, 0, 0, 0.010);
        var z = new List<double>(); var th = new List<double>();
        for (int k = 0; k < 10 * 240; k++)
        {
            v.Tick(default);
            z.Add(v.State.PositionE.Z);
            th.Add(v.State.OrientationEB.ToEuler().Pitch);
        }
        for (int i = 0; i < 2; i++)
        {
            var phi = modes[i].Phi;
            // Modal coordinate eta = phi^T M q / phi^T M phi.
            double den = phi.X * phi.X * m + phi.Y * phi.Y * iyy;
            var eta = z.Zip(th, (zz, tt) => (phi.X * m * zz + phi.Y * iyy * tt) / den).ToList();
            double f = MeasureFrequencyHz(eta, v.TickDtS);
            double err = (f - modes[i].F) / modes[i].F;
            output.WriteLine($"mode {i + 1}: eigen-solution {modes[i].F:F4} Hz (shape z:theta = {phi.X:G3}:{phi.Y:G3}), simulated {f:F4} Hz, error {err:P3}");
            Assert.True(Math.Abs(err) < 0.02);
        }
    }

    [Fact]
    public void TNum10_RollFrequency()
    {
        var sp = Undamped();
        double kf = sp.Corners[0].WheelRateNPerM, kr = sp.Corners[2].WheelRateNPerM;
        // Spring roll stiffness plus the anti-roll bars (k_ARB t^2; zero before ADR-032), minus the gravity term m g h
        // (support points h below the CG, see T-VD-2).
        double kPhi = kf * sp.TrackFrontM * sp.TrackFrontM / 2 + kr * sp.TrackRearM * sp.TrackRearM / 2
                    + sp.ArbFrontNPerM * sp.TrackFrontM * sp.TrackFrontM + sp.ArbRearNPerM * sp.TrackRearM * sp.TrackRearM
                    - sp.MassKg * G * sp.CgHeightM;
        double fExpected = Math.Sqrt(kPhi / sp.InertiaB.M00) / (2 * Math.PI);
        var v = S1(sp);
        v.Reset(0, 0, 0);
        v.State.AngularVelocityB = new Vec3(0.05, 0, 0);
        var roll = new List<double>();
        for (int k = 0; k < 10 * 240; k++) { v.Tick(default); roll.Add(v.State.OrientationEB.ToEuler().Roll); }
        double f = MeasureFrequencyHz(roll, v.TickDtS);
        output.WriteLine($"roll: K_phi = {kPhi:F0} N m/rad, I_xx = {sp.InertiaB.M00} -> {fExpected:F4} Hz; simulated {f:F4} Hz, error {(f - fExpected) / fExpected:P3}");
        Assert.True(Math.Abs(f - fExpected) / fExpected < 0.005);
    }

    [Fact]
    public void TSign3_PitchAndRollSigns()
    {
        var v = TestCar.Make();
        v.Reset(0, 0, 0);
        for (int k = 0; k < 2 * 240; k++) v.Tick(default, new TestLoads { AnchorEnabled = true, MomentB = new Vec3(0, 2000, 0) });
        var (_, pitch, _) = v.State.OrientationEB.ToEuler();
        double dFront = v.Diag.Compression[0] - v.Spec.Corners[0].DesignCompressionM;
        output.WriteLine($"+2000 N m about +y: pitch theta = {pitch:E3} rad (expect > 0, nose down), front compression change {dFront * 1000:F2} mm");
        Assert.True(pitch > 0 && dFront > 0);
        for (int k = 0; k < 2 * 240; k++) v.Tick(default, new TestLoads { AnchorEnabled = true, MomentB = new Vec3(2000, 0, 0) });
        var (_, _, roll) = v.State.OrientationEB.ToEuler();
        double dRight = v.Diag.Compression[1] - v.Spec.Corners[1].DesignCompressionM;
        output.WriteLine($"+2000 N m about +x: roll phi = {roll:E3} rad (expect > 0, right side down), FR compression change {dRight * 1000:F2} mm");
        Assert.True(roll > 0 && dRight > 0);
    }
}
