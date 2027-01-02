using System;
using System.Linq;
using Mx5.Sim;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// Wheel-load tests W-1…W-4 (ADR-036.5, docs/phase2/Physics_Test_Decisions.md §2.5): the actual P2 §9.2 check of
/// "the wheel goes light". Expected behaviour is defined by the oracle before the run.
///
/// Oracle (this sim's suspension, KL-014: corner forces act at the support points h below the CG, no roll centres, no
/// geometry): per-axle roll stiffness K_phi = k_w t²/2 + k_ARB t²; steady roll φ = m a_y h / (K_F + K_R − m g h) (the
/// −m g h term is the roll-CG correction, as T-NUM-10); lateral transfer per axle ΔF = K_axle φ / t. Pitch likewise:
/// K_θ = 2 k_F a² + 2 k_R b², θ = m a_x h / (K_θ − m g h), longitudinal transfer per wheel (m a_x h + m g h θ)/(2 L).
/// The accelerations are the body-frame ones measured in the run, so the test checks the load distribution, not the
/// tyre grip.
/// With wheels on springy tyres (PHYSICS_MODEL §7.16) every spring has its tyre in a row behind it: K = K_s K_t / (K_s + K_t) in roll
/// (K_t = k_t t²/2) and likewise in pitch. Each test runs with and without them.
/// </summary>
public class WheelLoadTests(ITestOutputHelper output)
{
    private const double G = 9.80665;

    private sealed record Oracle(double KF, double KR, double KTheta, double M, double H, double TF, double TR, double L, double[] Static)
    {
        public static Oracle Of(CarSpec sp, bool springyTyres)
        {
            double tf = sp.TrackFrontM, tr = sp.TrackRearM, kf = sp.Corners[0].WheelRateNPerM, kr = sp.Corners[2].WheelRateNPerM;
            double a = sp.CgToFrontAxleM, b = sp.CgToRearAxleM, tyreF = sp.TyreAt(0).VerticalStiffnessNPerM, tyreR = sp.TyreAt(2).VerticalStiffnessNPerM;
            double InARow(double spring, double tyre) => springyTyres ? spring * tyre / (spring + tyre) : spring;
            return new Oracle(InARow(kf * tf * tf / 2 + sp.ArbFrontNPerM * tf * tf, tyreF * tf * tf / 2), InARow(kr * tr * tr / 2 + sp.ArbRearNPerM * tr * tr, tyreR * tr * tr / 2),
                2 * InARow(kf, tyreF) * a * a + 2 * InARow(kr, tyreR) * b * b, sp.MassKg, sp.CgHeightM, tf, tr, a + b, sp.Corners.Select(c => c.StaticLoadN).ToArray());
        }
        public (double DF, double DR) Lateral(double ay)
        {
            double phi = M * ay * H / (KF + KR - M * G * H);
            return (KF * phi / TF, KR * phi / TR);
        }
        public double LongPerWheel(double ax)
        {
            double th = M * ax * H / (KTheta - M * G * H);
            return (M * ax * H + M * G * H * th) / (2 * L);
        }
        /// <summary>Corner loads FL FR RL RR at body accelerations (a_x, a_y); +a_y = left turn (left wheels inside).</summary>
        public double[] Loads(double ax, double ay)
        {
            var (dF, dR) = Lateral(ay);
            double dl = LongPerWheel(ax);
            return [Static[0] - dF - dl, Static[1] + dF - dl, Static[2] - dR + dl, Static[3] + dR + dl];
        }
        /// <summary>a_y at which the inside front unloads fully (no longitudinal acceleration).</summary>
        public double FrontLiftAy() => Static[0] * TF * (KF + KR - M * G * H) / (KF * M * H);
    }

    // The sums here have upright wheels whose roll centre lies on the road. Real paths, with theirs: SuspensionGeometryTests.
    private static SimSettings With(bool springyTyres) => TestCar.Settings with { WheelMassModel = springyTyres, SuspensionGeometry = false };

    private static Vec3 AccelB(Vehicle v) => v.State.OrientationEB.ToMatrix().Transposed() * v.Diag.AccelerationE;

    /// <summary>
    /// Test-only steer law (not car physics): the steer command integrates the a_y error once per tick (gain 0.015 per
    /// m/s² per s). Speed is held by the callers.
    /// </summary>
    private static double SteerStep(double steer, double ayTarget, double ay) => Math.Clamp(steer + 0.015 * (ayTarget - ay) / 240.0, -1, 1);

    private sealed record Steady(double Ay, double Ax, double[] Fn, double SumFn, bool AllContact);

    private static Steady SteadyTurn(CarSpec spec, double ayTarget, bool springyTyres, int substeps = SimInfo.SubstepsPerTick, double v0 = 20)
    {
        var v = new Vehicle(spec, With(springyTyres), SimInfo.TickRateHz, substeps);
        v.Reset(0, 0, 0, v0, 3);
        double steer = 0;
        int n = 9 * 240, avg = 240;
        var fn = new double[4]; double ay = 0, ax = 0, sum = 0; bool contact = true;
        for (int k = 0; k < n; k++)
        {
            var aB = AccelB(v);
            steer = SteerStep(steer, ayTarget, aB.Y);
            double speed = v.State.VelocityE.Length;
            v.Tick(new DriverInputs { SteerCmd = steer, Throttle = Math.Clamp(0.3 + (v0 - speed) * 0.5, 0, 1) });
            if (k >= n - avg)
            {
                aB = AccelB(v);
                ay += aB.Y / avg; ax += aB.X / avg;
                for (int i = 0; i < 4; i++) { fn[i] += v.Diag.NormalLoad[i] / avg; sum += v.Diag.NormalLoad[i] / avg; contact &= v.Diag.Contact[i]; }
            }
        }
        return new Steady(ay, ax, fn, sum, contact);
    }

    /// <summary>W-1 steady turn: per-axle lateral transfer within ±8 % of the oracle, ΣF_N = m g within 0.5 %, all in contact.</summary>
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void W1_SteadyTurn_LateralTransferMatchesOracle(bool springyTyres)
    {
        var sp = TestCar.Spec;
        var o = Oracle.Of(sp, springyTyres);
        output.WriteLine($"Cup: K_phi F/R {o.KF:F0}/{o.KR:F0} N m/rad, m g h {o.M * G * o.H:F0} N m/rad, front-lift a_y {o.FrontLiftAy():F2} m/s2");
        foreach (double ayT in new[] { 3.0, 6.0, 8.0 })
        {
            var r = SteadyTurn(sp, ayT, springyTyres);
            var (dF, dR) = o.Lateral(r.Ay);
            double sF = (r.Fn[1] - r.Fn[0]) / 2, sR = (r.Fn[3] - r.Fn[2]) / 2;
            double eF = (sF - dF) / dF, eR = (sR - dR) / dR, eSum = (r.SumFn - o.M * G) / (o.M * G);
            output.WriteLine($"W-1 a_y {r.Ay:F2} m/s2 (target {ayT}), a_x {r.Ax:F3}: F_N FL/FR/RL/RR {r.Fn[0]:F0}/{r.Fn[1]:F0}/{r.Fn[2]:F0}/{r.Fn[3]:F0} N; transfer F {sF:F0} vs {dF:F0} N ({eF:P2}), R {sR:F0} vs {dR:F0} N ({eR:P2}); sum F_N {eSum:P3} of m g; all contact {r.AllContact}");
            Assert.True(Math.Abs(r.Ay - ayT) < 0.3, "a_y reached");
            Assert.True(Math.Abs(eF) < 0.08 && Math.Abs(eR) < 0.08, "per-axle transfer within 8 %");
            if (springyTyres) Assert.True(Math.Abs(eF) < 0.01 && Math.Abs(eR) < 0.01, "within 1 %: the side forces act on the road, not at a point that leans into it");
            Assert.True(Math.Abs(eSum) < 0.005, "sum of loads = m g within 0.5 %");
            Assert.True(r.AllContact, "contact kept on all four");
        }
    }

    /// <summary>
    /// W-2 combined braking and turning (trail braking): a_y held near 6 m/s² by steer while the brake ramps a_x
    /// 0 → −6 m/s² over 2 s. Corner loads within ±10 % of the oracle at the measured accelerations; inside rear lightest
    /// at the end of the ramp.
    /// </summary>
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void W2_TrailBraking_CornerLoadsMatchOracle(bool springyTyres)
    {
        var sp = TestCar.Spec;
        var o = Oracle.Of(sp, springyTyres);
        var v = new Vehicle(sp, With(springyTyres));
        v.Reset(0, 0, 0, 26, 3);
        double steer = 0, brake = 0, worst = 0;
        int settle = 6 * 240, ramp = 2 * 240;
        double[] last = new double[4]; double axEnd = 0, ayEnd = 0;
        for (int k = 0; k < settle + ramp; k++)
        {
            var aB = AccelB(v);
            steer = SteerStep(steer, 6.0, aB.Y);
            double speed = v.State.VelocityE.Length;
            var u = new DriverInputs { SteerCmd = steer };
            if (k < settle) u.Throttle = Math.Clamp(0.3 + (26 - speed) * 0.5, 0, 1);
            else
            {
                double axT = -6.0 * (k - settle + 1) / ramp;
                brake = Math.Clamp(brake + 0.2 * (aB.X - axT) / 240.0, 0, 1);
                u.Brake = brake;
            }
            v.Tick(u);
            if (k >= settle + ramp / 4 && k % 24 == 0)
            {
                aB = AccelB(v);
                var exp = o.Loads(aB.X, aB.Y);
                var sb = new System.Text.StringBuilder($"W-2 t {v.SimTimeS:F2} s a_x {aB.X:F2} a_y {aB.Y:F2} v {v.State.VelocityE.Length:F1}:");
                for (int i = 0; i < 4; i++)
                {
                    double e = (v.Diag.NormalLoad[i] - exp[i]) / exp[i];
                    worst = Math.Max(worst, Math.Abs(e));
                    sb.Append($" {v.Diag.NormalLoad[i]:F0}/{exp[i]:F0} ({e:P1})");
                }
                output.WriteLine(sb.ToString());
            }
        }
        var aE = AccelB(v); axEnd = aE.X; ayEnd = aE.Y;
        for (int i = 0; i < 4; i++) last[i] = v.Diag.NormalLoad[i];
        output.WriteLine($"W-2 end: a_x {axEnd:F2}, a_y {ayEnd:F2}; worst corner error {worst:P1} (bound 10 %); lightest corner index {Array.IndexOf(last, last.Min())} (inside rear = 2)");
        Assert.True(axEnd < -5.0 && ayEnd > 4.5, "trail-braking state reached");
        Assert.True(worst < 0.10, "corner loads within 10 % of the oracle");
        Assert.Equal(2, Array.IndexOf(last, last.Min()));
    }

    /// <summary>Test copy with the CG (and the support points, which sit h below it) raised to <paramref name="h"/>.</summary>
    private static CarSpec WithCgHeight(CarSpec sp, double h) => sp with
    {
        CgHeightM = h,
        Corners = sp.Corners.Select(c => c with { PositionB = new Vec3(c.PositionB.X, c.PositionB.Y, -h) }).ToArray(),
    };

    /// <summary>
    /// W-3 unloading allowed: a test copy with a raised CG whose oracle lifts the inside front at a_y = 5 m/s². The wheel
    /// may unload fully; F_N ≥ 0 always, contact false ⇔ F_N = 0, lift a_y within ±5 % of the oracle, no NaN, recovery.
    /// A quarter of a second after the wheel lifts the steering is turned back over a second and a half: so tall a car falls over not far beyond.
    /// </summary>
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void W3_InsideFrontMayUnload_AtTheOracleAy(bool springyTyres)
    {
        var sp0 = TestCar.Plain;
        var o0 = Oracle.Of(sp0, springyTyres);
        // h from the lift condition a_lift K_F m h = F_s t_F (K − m g h):  h = F_s t_F K / (m (a_lift K_F + F_s t_F g)).
        double aLift = 5.0, k = o0.KF + o0.KR;
        double h = o0.Static[0] * o0.TF * k / (o0.M * (aLift * o0.KF + o0.Static[0] * o0.TF * G));
        var sp = WithCgHeight(sp0, h);
        var o = Oracle.Of(sp, springyTyres);
        output.WriteLine($"W-3 test copy: CG height {sp0.CgHeightM:F3} -> {h:F3} m; oracle inside-front lift at a_y {o.FrontLiftAy():F3} m/s2 (K - m g h = {k - o.M * G * h:F0} N m/rad)");
        var v = new Vehicle(sp, With(springyTyres));
        v.Reset(0, 0, 0, 20, 3);
        double steer = 0, held = 0, ayLift = double.NaN, lean = 0;
        bool nan = false, badFlag = false, negative = false;
        int up = 10 * 240, back = int.MaxValue;
        for (int t = 0; t < 2 * up; t++)
        {
            if (t < back) held = steer = SteerStep(steer, 1.3 * aLift * t / up, AccelB(v).Y);
            else steer = held * Math.Max(1 - (t - back) / 360.0, 0);
            double speed = v.State.VelocityE.Length;
            v.Tick(new DriverInputs { SteerCmd = steer, Throttle = Math.Clamp(0.3 + (20 - speed) * 0.5, 0, 1) });
            lean = Math.Max(lean, Math.Abs(v.State.OrientationEB.ToEuler().Roll) * 180 / Math.PI);
            nan |= !double.IsFinite(v.State.VelocityE.Length + v.State.AngularVelocityB.Length + v.State.PositionE.Length);
            for (int i = 0; i < 4; i++)
            {
                double fn = v.Diag.NormalLoad[i];
                negative |= fn < 0;
                badFlag |= v.Diag.Contact[i] != (fn > 0);
            }
            if (double.IsNaN(ayLift) && !v.Diag.Contact[0]) { ayLift = AccelB(v).Y; back = t + 60; }
        }
        bool recovered = Enumerable.Range(0, 4).All(i => v.Diag.Contact[i]);
        double err = (ayLift - o.FrontLiftAy()) / o.FrontLiftAy();
        output.WriteLine($"W-3 inside front (FL) first lost contact at a_y {ayLift:F3} m/s2 vs oracle {o.FrontLiftAy():F3} ({err:P2}); F_N < 0 seen {negative}; contact flag mismatch {badFlag}; NaN {nan}; all four in contact at the end {recovered}; most lean {lean:F1} deg");
        Assert.False(nan);
        Assert.False(negative, "F_N >= 0 always");
        Assert.False(badFlag, "contact false <=> F_N = 0");
        Assert.True(Math.Abs(err) < 0.05, "lift a_y within 5 % of the oracle");
        Assert.True(recovered, "contact recovers");
        Assert.True(lean < 6, "the car stays on its wheels");
    }

    /// <summary>W-4: parked loads = DB static loads within 0.1 %; W-1 transfer per unit a_y changes &lt; 0.5 % from 8 to 32 substeps.</summary>
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void W4_StaticLoads_And_SubstepIndependence(bool springyTyres)
    {
        var sp = TestCar.Spec;
        var v = new Vehicle(sp, With(springyTyres));
        v.Reset(0, 0, 0);
        for (int k = 0; k < 3 * 240; k++) v.Tick(new DriverInputs { Brake = 1 });
        for (int i = 0; i < 4; i++)
        {
            double e = (v.Diag.NormalLoad[i] - sp.Corners[i].StaticLoadN) / sp.Corners[i].StaticLoadN;
            output.WriteLine($"W-4 static corner {i}: sim {v.Diag.NormalLoad[i]:F2} N vs DB {sp.Corners[i].StaticLoadN:F2} N ({e:P3})");
            Assert.True(Math.Abs(e) < 0.001, "static load within 0.1 %");
        }
        var r8 = SteadyTurn(sp, 6.0, springyTyres, 8);
        var r32 = SteadyTurn(sp, 6.0, springyTyres, 32);
        double t8F = (r8.Fn[1] - r8.Fn[0]) / 2 / r8.Ay, t32F = (r32.Fn[1] - r32.Fn[0]) / 2 / r32.Ay;
        double t8R = (r8.Fn[3] - r8.Fn[2]) / 2 / r8.Ay, t32R = (r32.Fn[3] - r32.Fn[2]) / 2 / r32.Ay;
        output.WriteLine($"W-4 transfer per a_y [N per m/s2]: front {t8F:F2} (8 sub) vs {t32F:F2} (32 sub), rear {t8R:F2} vs {t32R:F2}");
        Assert.True(Math.Abs(t8F - t32F) / t32F < 0.005 && Math.Abs(t8R - t32R) / t32R < 0.005, "transfer change < 0.5 % between substep counts");
    }
}
