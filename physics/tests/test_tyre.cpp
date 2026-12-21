// MX5-T1 tyre (tyres.md §4, §7): placeholder coefficients, sign tests T-SIGN-1/2, envelope,
// analytic slopes vs finite differences, guards.
#include <gtest/gtest.h>

#include <cmath>

#include "mx5/component_params.hpp"
#include "test_helpers.hpp"

using namespace mx5;

namespace {
const TyreParams& tp() {
    static const TyreParams p = [] {
        nlohmann::json j = {{"tyre.rolling_resistance_coeff", mx5test::tv_entry(0.0, "none")}};
        return load_tyre_params(mx5test::db(), parse_test_values(j));
    }();
    return p;
}
TyreInputs at(double kappa, double q, double FN) {
    TyreInputs in;
    in.kappa_lag = kappa;
    in.q_lag = q;
    in.normal_load_N = FN;
    in.v_cx_m_s = 30.0;  // above the low-speed blend: no numerical damping
    in.omega_rad_s = 100.0;
    in.wheel_inertia_kg_m2 = 1.0;
    in.corner_mass_kg = 280.0;
    return in;
}
}  // namespace

// tyres.md §4.4 check: C = 1.410, B = 14.19, E = −1.337 for s_m = 0.10, K/F_N = 20; peak 1.000·D at 0.100.
TEST(Tyre, PlaceholderCoefficientsMatchDoc) {
    const TyreMX5T1 tyre(tp());
    const double FN = tp().load_nominal_N;
    const MFCoeffs c = tyre.coeffs_x(FN);
    EXPECT_NEAR(c.C, 1.410, 5e-4);
    EXPECT_NEAR(c.B, 14.19, 5e-3);
    EXPECT_NEAR(c.E, -1.337, 5e-3);
    double best = 0, s_best = 0;
    for (int i = 1; i <= 20000; ++i) {
        const double s = i * 1e-5;
        const double f = mf_force(c, s);
        if (f > best) best = f, s_best = s;
    }
    EXPECT_NEAR(best / c.D, 1.0, 1e-9);
    EXPECT_NEAR(s_best, 0.100, 1e-4);
    EXPECT_NEAR(mf_slope(c, 0.0), tyre.Kx(FN), 1e-6 * tyre.Kx(FN));
    // Sliding ratio: F(large)/D → r.
    EXPECT_NEAR(mf_force(c, 1e6) / c.D, tp().r_x, 1e-3);
}

// T-SIGN-1: drive κ > 0 → F_x > 0; brake κ < 0 → F_x < 0; locked wheel κ = −1.
TEST(Tyre, TSign1) {
    const TyreMX5T1 tyre(tp());
    EXPECT_GT(tyre.evaluate(at(0.05, 0, 3000)).Fx_N, 0.0);
    EXPECT_LT(tyre.evaluate(at(-0.05, 0, 3000)).Fx_N, 0.0);
    EXPECT_DOUBLE_EQ(steady_state_kappa(0.0, 0.3, 25.0), -1.0);
    EXPECT_GT(steady_state_kappa(90.0, 0.3, 25.0), 0.0);
}

// T-SIGN-2: contact velocity to the right of the heading (v_cy < 0) → α > 0 and F_y > 0.
TEST(Tyre, TSign2) {
    const TyreMX5T1 tyre(tp());
    const double alpha = steady_state_alpha(25.0, -2.0);
    EXPECT_GT(alpha, 0.0);
    const TyreOutputs o = tyre.evaluate(at(0.0, std::tan(alpha), 3000));
    EXPECT_GT(o.Fy_N, 0.0);
    EXPECT_LT(o.Mz_N_m, 0.0);  // self-aligning: M_z = −t·F_y
}

// T-TY-07: |F| never exceeds max(μx, μy)·F_N.
TEST(Tyre, EnvelopeBound) {
    const TyreMX5T1 tyre(tp());
    for (double FN : {500.0, 2752.0, 3900.0, 5850.0})
        for (double k = -1.0; k <= 1.0; k += 0.01)
            for (double q = -1.0; q <= 1.0; q += 0.02) {
                const TyreOutputs o = tyre.evaluate(at(k, q, FN));
                const double lim = std::max(tyre.coeffs_x(FN).D, tyre.coeffs_y(FN, 0).D);
                ASSERT_LE(std::hypot(o.Fx_N, o.Fy_N), lim * (1 + 1e-12)) << FN << " " << k << " " << q;
            }
}

TEST(Tyre, PureSlipReproducesCurve) {
    const TyreMX5T1 tyre(tp());
    const double FN = 3200;
    for (double k : {-0.3, -0.05, 0.02, 0.1, 0.4})
        EXPECT_NEAR(tyre.evaluate(at(k, 0, FN)).Fx_N, mf_force(tyre.coeffs_x(FN), k), 1e-9);
}

TEST(Tyre, SlopesMatchFiniteDifferences) {
    const TyreMX5T1 tyre(tp());
    const double h = 1e-7;
    for (auto [k, q] : {std::pair{0.01, 0.0}, {0.05, 0.03}, {-0.2, 0.1}, {0.15, -0.2}, {-0.02, -0.01}}) {
        const TyreOutputs o = tyre.evaluate(at(k, q, 3000));
        const double dk = (tyre.evaluate(at(k + h, q, 3000)).Fx_N - tyre.evaluate(at(k - h, q, 3000)).Fx_N) / (2 * h);
        const double dq = (tyre.evaluate(at(k, q + h, 3000)).Fx_N - tyre.evaluate(at(k, q - h, 3000)).Fx_N) / (2 * h);
        const double ek = (tyre.evaluate(at(k + h, q, 3000)).Fy_N - tyre.evaluate(at(k - h, q, 3000)).Fy_N) / (2 * h);
        const double eq = (tyre.evaluate(at(k, q + h, 3000)).Fy_N - tyre.evaluate(at(k, q - h, 3000)).Fy_N) / (2 * h);
        const double tol = 1e-5 * 3000 / 1e-2;
        EXPECT_NEAR(o.dFx_dkappa, dk, tol) << k << " " << q;
        EXPECT_NEAR(o.dFx_dq, dq, tol) << k << " " << q;
        EXPECT_NEAR(o.dFy_dkappa, ek, tol) << k << " " << q;
        EXPECT_NEAR(o.dFy_dq, eq, tol) << k << " " << q;
    }
}

TEST(Tyre, Guards) {
    const TyreMX5T1 tyre(tp());
    const TyreOutputs air = tyre.evaluate(at(0.1, 0.1, 0.0));
    EXPECT_TRUE(air.airborne);
    EXPECT_EQ(air.Fx_N, 0.0);
    EXPECT_EQ(air.Fy_N, 0.0);
    EXPECT_TRUE(tyre.evaluate(at(0.05, 0, 9000)).load_clamped);
    // E ≥ 1 is rejected, not clamped (tyres.md §4.4).
    TyreParams bad = tp();
    bad.r_x = 0.05;
    bad.kappa_peak = 0.3;
    EXPECT_THROW(TyreMX5T1{bad}, LoadError);
}
