// Wheel block (PHYSICS_MODEL §2.2.1): T-NUM-11 (step drive torque vs the linear analytic
// solution), T-NUM-12 (stick/slip brake stop), standstill hold, pivot-guard counter.
#include <gtest/gtest.h>

#include <cmath>
#include <complex>
#include <cstdio>

#include "mx5/component_params.hpp"
#include "test_helpers.hpp"

using namespace mx5;

namespace {
const TyreMX5T1& tyre() {
    static const TyreParams p = [] {
        nlohmann::json j = {{"tyre.rolling_resistance_coeff", mx5test::tv_entry(0.0, "none")}};
        return load_tyre_params(mx5test::db(), parse_test_values(j));
    }();
    static const TyreMX5T1 t(p);
    return t;
}
WheelBlockParams wheel(double Iw = 1.0) {
    nlohmann::json j = {{"tyre.wheel_spin_inertia", mx5test::tv_entry(Iw, "kg*m^2")}};
    return load_wheel_params(mx5test::db(), parse_test_values(j), 280.0);
}

// Linear analytic response of x = (Ω − Ω_ss, κ′ − κ_ss): ẋ = A x, x(t) = e^{At} x0 (2×2, distinct
// eigenvalues).
struct Linear2 {
    std::complex<double> l1, l2;
    double a11, a12, a21, a22;
    void eval(double t, const double x0[2], double x[2]) const {
        // e^{At} = (e^{l1 t}(A − l2 I) − e^{l2 t}(A − l1 I)) / (l1 − l2)
        const auto e1 = std::exp(l1 * t), e2 = std::exp(l2 * t);
        const std::complex<double> d = l1 - l2;
        auto m = [&](double a, double diag) {
            return (e1 * (a - diag * l2) - e2 * (a - diag * l1)) / d;
        };
        const auto m11 = m(a11, 1), m12 = m(a12, 0), m21 = m(a21, 0), m22 = m(a22, 1);
        x[0] = (m11 * x0[0] + m12 * x0[1]).real();
        x[1] = (m21 * x0[0] + m22 * x0[1]).real();
    }
};
}  // namespace

// T-NUM-11: wheel at V = 20 m/s, free rolling, step drive torque 20 N·m (linear range). Proposed
// pass: response within 1 % (frequency, damping, trajectory) at dt = 1/960 s.
TEST(TNum11, StepDriveTorqueVsLinearAnalytic) {
    const double V = 20.0, FN = tyre().params().load_nominal_N, T = 20.0, Iw = 1.0;
    const double Re = tyre().params().radius_effective_m, sig = tyre().params().sigma_kappa_m;
    const double K = tyre().Kx(FN);
    Linear2 lin;
    lin.a11 = 0;
    lin.a12 = -Re * K / Iw;
    lin.a21 = Re / sig;
    lin.a22 = -V / sig;
    const double tr = lin.a11 + lin.a22, det = lin.a11 * lin.a22 - lin.a12 * lin.a21;
    const std::complex<double> disc = std::sqrt(std::complex<double>(tr * tr - 4 * det));
    lin.l1 = 0.5 * (tr + disc);
    lin.l2 = 0.5 * (tr - disc);
    const double wn = std::sqrt(det), zeta = -tr / (2 * wn);
    const double kss = T / (Re * K), Wss = V * (1 + kss) / Re;
    std::printf("[T-NUM-11] linear system: wn = %.2f rad/s (%.2f Hz), zeta = %.4f, kappa_ss = %.3e\n", wn,
                wn / (2 * units::kPi), zeta, kss);

    double err_rms[4];
    for (int k = 0; k < 4; ++k) {
        const int hz = 960 << k;
        const double dt = 1.0 / hz;
        const WheelBlock blk(tyre(), wheel(Iw));
        WheelBlockState s;
        s.omega_rad_s = V / Re;
        WheelBlockInputs in;
        in.v_cx_m_s = V;
        in.normal_load_N = FN;
        in.drive_torque_N_m = T;
        const double x0[2] = {s.omega_rad_s - Wss, -kss};
        double se = 0;
        const int n = static_cast<int>(0.25 * hz);
        for (int i = 1; i <= n; ++i) {
            blk.step(s, in, dt);
            double x[2];
            lin.eval(i * dt, x0, x);
            const double e = (s.kappa_lag - (kss + x[1])) / kss;
            se += e * e;
        }
        err_rms[k] = std::sqrt(se / n);
        EXPECT_EQ(s.pivot_guard_count, 0);
        // Discrete eigenvalues of the implicit update → equivalent continuous frequency and damping.
        if (k == 0) {
            // M = (I − dt A)^{-1}; eigenvalues μ = 1/(1 − dt λ); λ_eq = ln μ / dt.
            const std::complex<double> mu = 1.0 / (1.0 - dt * lin.l1);
            const std::complex<double> leq = std::log(mu) / dt;
            const double wn_eq = std::abs(leq), zeta_eq = -leq.real() / wn_eq;
            const double wd = lin.l1.imag(), wd_eq = leq.imag();
            std::printf("[T-NUM-11] dt=1/960: damped freq error %.2f %%, damping ratio %.4f vs %.4f (%.1f %%)\n",
                        100 * (wd_eq - wd) / wd, zeta_eq, zeta, 100 * (zeta_eq - zeta) / zeta);
            EXPECT_LT(std::abs(wd_eq - wd) / wd, 0.01) << "frequency (proposed 1 %)";
            EXPECT_LT(std::abs(zeta_eq - zeta) / zeta, 0.01) << "damping (proposed 1 %)";
        }
    }
    std::printf("[T-NUM-11] kappa' RMS error / kappa_ss: 1/960 %.3e, 1/1920 %.3e, 1/3840 %.3e, 1/7680 %.3e\n",
                err_rms[0], err_rms[1], err_rms[2], err_rms[3]);
    EXPECT_LT(err_rms[0], 0.01) << "trajectory (proposed 1 %)";
    EXPECT_NEAR(err_rms[2] / err_rms[3], 2.0, 0.3);  // first order
}

// T-NUM-12: wheel at 10 rad/s, constant brake torque, no tyre load: stops at t = I·Ω0/T_b within one
// step, then stays exactly at Ω = 0 with no chatter.
TEST(TNum12, StickSlipBrakeStop) {
    const double Iw = 1.2, W0 = 10.0, Tb = 30.0, dt = 1.0 / 960;
    const WheelBlock blk(tyre(), wheel(Iw));
    WheelBlockState s;
    s.omega_rad_s = W0;
    WheelBlockInputs in;
    in.normal_load_N = 0.0;
    in.brake_capacity_N_m = Tb;
    long long stop_step = -1;
    int sign_changes = 0;
    for (long long i = 1; i <= 2000; ++i) {
        const double before = s.omega_rad_s;
        blk.step(s, in, dt);
        if (stop_step < 0 && s.omega_rad_s == 0.0) stop_step = i;
        if (before * s.omega_rad_s < 0) ++sign_changes;
        if (stop_step > 0) {
            ASSERT_EQ(s.omega_rad_s, 0.0) << "chatter at step " << i;
            ASSERT_EQ(s.brake, FrictionState::Stuck);
        }
    }
    const double t_expected = Iw * W0 / Tb;
    std::printf("[T-NUM-12] stop at %.6f s (expected %.6f s, %lld steps)\n", stop_step * dt, t_expected, stop_step);
    EXPECT_LE(std::abs(stop_step * dt - t_expected), dt + 1e-12);
    EXPECT_EQ(sign_changes, 0);
}

// Braked wheel of a stationary car on the ground: stays at Ω = 0, κ′ stays 0 (KL-003 part).
TEST(WheelBlock, StandstillBrakedHolds) {
    const WheelBlock blk(tyre(), wheel());
    WheelBlockState s;
    WheelBlockInputs in;
    in.normal_load_N = 2800.0;
    in.brake_capacity_N_m = 500.0;
    for (int i = 0; i < 9600; ++i) blk.step(s, in, 1.0 / 960);
    EXPECT_EQ(s.omega_rad_s, 0.0);
    EXPECT_NEAR(s.kappa_lag, 0.0, 1e-15);
}

// Unbraked wheel at standstill with an initial tread deflection: the low-speed damping removes the
// rocking (it would be undamped without it, tyres.md §4.7).
TEST(WheelBlock, StandstillRockingDamped) {
    const WheelBlock blk(tyre(), wheel());
    WheelBlockState s;
    s.kappa_lag = 1e-3;
    WheelBlockInputs in;
    in.normal_load_N = 2800.0;
    double late = 0;
    for (int i = 0; i < 960; ++i) {
        blk.step(s, in, 1.0 / 960);
        if (i > 480) late = std::max(late, std::abs(s.kappa_lag));
    }
    std::printf("[WheelBlock] standstill rocking: |kappa'| after 0.5 s <= %.3e (start 1e-3)\n", late);
    EXPECT_LT(late, 1e-5);
}

// Deliberate lock-up: wheel locks under heavy braking at speed; κ′ → −1; report the guard counter.
TEST(WheelBlock, LockUpReachesSliding) {
    const WheelBlock blk(tyre(), wheel());
    WheelBlockState s;
    const double V = 30.0;
    s.omega_rad_s = V / tyre().params().radius_effective_m;
    WheelBlockInputs in;
    in.v_cx_m_s = V;
    in.normal_load_N = 3000.0;
    in.brake_capacity_N_m = 3000.0;
    for (int i = 0; i < 960; ++i) blk.step(s, in, 1.0 / 960);
    std::printf("[WheelBlock] lock-up: Omega = %.3e, kappa' = %.4f, pivot guard fired %lld times\n", s.omega_rad_s,
                s.kappa_lag, static_cast<long long>(s.pivot_guard_count));
    EXPECT_EQ(s.omega_rad_s, 0.0);
    EXPECT_NEAR(s.kappa_lag, -1.0, 1e-3);
}
