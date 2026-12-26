using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Headless;

/// <summary>
/// Independent point-mass hand calculation (method M2, road_test_reference.md §4.3). It shares only the INPUT numbers with
/// the sim (passed in explicitly), never its code: own torque-table interpolation, own traction limit, explicit Euler at 1 ms.
/// Model: launch rpm held by clutch slip (car accelerates under T_e(launch)·η·n/r, engine inertia not loading the car)
/// until v·n/r reaches the launch speed; then locked, a = (F_drive − F_rr − F_drag) / m_eq with
/// m_eq = m + (I_e n² η + 4 I_w) / r² when <see cref="RotatingInertia"/>; rear-axle traction limit μ (m g l_f/L + m a h/L)
/// (wheels then spin and the car gets μ N_r); upshift at the shift rpm with no drive for the shift time.
/// </summary>
public sealed class PointMassLaunch
{
    public double MassKg, Gravity = 9.80665;
    public double[] TorqueRpm = [], TorqueNm = [];
    public double RevLimitRpm = 7500;
    public double[] OverallRatios = [];
    public double Efficiency;
    public double RollingRadiusM;
    public double RollingResistanceCoeff;
    public double CdA, Rho = 1.225;
    public double Mu = 1.0;
    public double FrontWeightFraction, CgHeightM, WheelbaseM;
    public double EngineInertia, WheelInertiaEach;
    public bool RotatingInertia = true;
    public double ShiftTimeS, ShiftRpm = 7450;
    public double Dt = 0.001;

    /// <summary>Hand calc with the SAME input numbers as the sim's CarSpec (C_rr scaled by R_0/R_e as the sim's rolling-resistance
    /// moment is). <paramref name="cda"/> 0 because the sim has no aero model; pass a CdA for the reference-note §4.3 variant.</summary>
    public static PointMassLaunch FromSpec(CarSpec s, bool rotatingInertia = true, double cda = 0, double? crr = null)
    {
        var dt = s.Drivetrain;
        return new PointMassLaunch
        {
            MassKg = s.MassKg,
            TorqueRpm = s.Engine.WotSpeedRadS.Select(w => w * Units.RadSToRpm).ToArray(),
            TorqueNm = s.Engine.WotTorqueNm.ToArray(),
            RevLimitRpm = s.Engine.RevLimitRadS * Units.RadSToRpm,
            ShiftRpm = Math.Min(7450, s.Engine.RevLimitRadS * Units.RadSToRpm - 50), // a part may lower the limit
            OverallRatios = Enumerable.Range(1, dt.GearCount).Select(dt.OverallRatio).ToArray(),
            Efficiency = dt.Efficiency,
            RollingRadiusM = s.Tyre.RollingRadiusM,
            RollingResistanceCoeff = crr ?? s.Tyre.RollingResistanceCoeff * s.Tyre.UnloadedRadiusM / s.Tyre.RollingRadiusM,
            CdA = cda,
            Mu = s.Tyre.MuX0,
            FrontWeightFraction = s.CgToRearAxleM / s.WheelbaseM,
            CgHeightM = s.CgHeightM,
            WheelbaseM = s.WheelbaseM,
            EngineInertia = s.Engine.InertiaKgM2,
            WheelInertiaEach = s.Tyre.WheelSpinInertiaKgM2,
            RotatingInertia = rotatingInertia,
            ShiftTimeS = dt.ShiftTimeUpS,
        };
    }

    public double Torque(double rpm)
    {
        if (rpm <= TorqueRpm[0]) return TorqueNm[0];
        if (rpm >= TorqueRpm[^1]) return TorqueNm[^1];
        int i = 0;
        while (rpm > TorqueRpm[i + 1]) i++;
        return TorqueNm[i] + (TorqueNm[i + 1] - TorqueNm[i]) * (rpm - TorqueRpm[i]) / (TorqueRpm[i + 1] - TorqueRpm[i]);
    }

    public sealed record Result(List<(double T, double X, double V, int Gear)> Trace)
    {
        public double TimeToSpeed(double v) => Cross(p => p.V, v);
        public double TimeToDistance(double x) => Cross(p => p.X, x);
        public double TrapSpeed(double x, double w) => w / (TimeToDistance(x) - TimeToDistance(x - w));
        private double Cross(Func<(double T, double X, double V, int Gear), double> f, double level)
        {
            for (int i = 1; i < Trace.Count; i++)
            {
                double a = f(Trace[i - 1]), b = f(Trace[i]);
                if (a < level && b >= level) return Trace[i - 1].T + (level - a) / (b - a) * (Trace[i].T - Trace[i - 1].T);
            }
            return double.NaN;
        }
    }

    /// <summary>Standing start at <paramref name="launchRpm"/> until <paramref name="tEnd"/> or the distance end.</summary>
    public Result Run(double launchRpm, double tEnd = 30, double xEnd = double.PositiveInfinity)
    {
        const double RpmPerRadS = 60 / (2 * Math.PI);
        double m = MassKg, g = Gravity, r = RollingRadiusM, L = WheelbaseM, h = CgHeightM;
        double lf = (1 - FrontWeightFraction) * L; // CG to front axle: rear static load = m g lf / L
        double t = 0, x = 0, v = 0, shiftLeft = 0;
        int gear = 1;
        bool locked = false;
        var trace = new List<(double, double, double, int)> { (0, 0, 0, 1) };
        double wheelInertiaMass = RotatingInertia ? 4 * WheelInertiaEach / (r * r) : 0;
        while (t < tEnd && x < xEnd)
        {
            double n = OverallRatios[gear - 1];
            double resist = RollingResistanceCoeff * m * g + 0.5 * Rho * CdA * v * v;
            double a;
            if (shiftLeft > 0)
            {
                a = -resist / (m + wheelInertiaMass);
                shiftLeft -= Dt;
            }
            else
            {
                double rpm = locked ? v * n / r * RpmPerRadS : launchRpm;
                if (!locked && rpm < launchRpm) rpm = launchRpm;
                if (locked && rpm >= ShiftRpm && gear < OverallRatios.Length) { gear++; shiftLeft = ShiftTimeS; continue; }
                double te = rpm >= RevLimitRpm ? 0 : Torque(rpm);
                double fDrive = te * Efficiency * n / r;
                double mEq = m + wheelInertiaMass + (locked && RotatingInertia ? EngineInertia * n * n * Efficiency / (r * r) : 0);
                a = (fDrive - resist) / mEq;
                // Tyre force needed at the rear axle: car + rear-wheel inertia share; compare with the rear traction limit.
                double fx = m * a + resist + (RotatingInertia ? 2 * WheelInertiaEach / (r * r) * a : 0);
                double nr = m * g * lf / L + m * a * h / L;
                if (fx > Mu * nr)
                {
                    // Traction-limited: rear tyres at μ, a solves a m = μ (m g lf/L + m a h/L) − resist (wheels spin up).
                    a = (Mu * m * g * lf / L - resist) / (m - Mu * m * h / L);
                }
                if (!locked && v * n / r * RpmPerRadS >= launchRpm) locked = true;
            }
            v = Math.Max(0, v + a * Dt);
            x += v * Dt;
            t += Dt;
            trace.Add((t, x, v, gear));
        }
        return new Result(trace);
    }

    /// <summary>Equilibrium top speed in the top gear (P_wheel = resistances) or the limiter speed, whichever is lower. [m/s]</summary>
    public (double V, bool LimiterBound) TopSpeed()
    {
        const double RpmPerRadS = 60 / (2 * Math.PI);
        double n = OverallRatios[^1], r = RollingRadiusM, m = MassKg;
        double vLim = RevLimitRpm / RpmPerRadS * r / n;
        for (double v = 1; v < vLim; v += 0.001)
        {
            double f = Torque(v * n / r * RpmPerRadS) * Efficiency * n / r - RollingResistanceCoeff * m * Gravity - 0.5 * Rho * CdA * v * v;
            if (f <= 0) return (v, false);
        }
        return (vLim, true);
    }
}
