// Engine (engine.md §3–6): table, PCHIP monotonicity, peak power, closed throttle, E4, lag, limiter.
#include <gtest/gtest.h>

#include <cmath>

#include "mx5/component_params.hpp"
#include "test_helpers.hpp"

using namespace mx5;

namespace {
const Engine& eng() {
    static const Engine e(load_engine_params(mx5test::db(), {}));
    return e;
}
double rpm(double r) { return r * units::kRpm_to_rad_s; }
}  // namespace

TEST(Engine, TableKnotsReproduced) {
    const auto& p = eng().params();
    EXPECT_EQ(p.knot_speed_rad_s.size(), 26u);  // 11 (ASSUMED) + 15 (ESTIMATED)
    for (std::size_t i = 0; i < p.knot_speed_rad_s.size(); ++i)
        EXPECT_NEAR(eng().wot_torque(p.knot_speed_rad_s[i]), p.knot_torque_N_m[i], 1e-9);
    EXPECT_NEAR(eng().wot_torque(rpm(4000)), 204.73, 1e-9);
    EXPECT_NEAR(eng().wot_torque(rpm(7500)), 167.55, 1e-9);
}

TEST(Engine, MonotoneFallAndPeakPowerNear7000) {
    double prev = 1e9, best = 0, best_rpm = 0;
    for (int r = 4250; r <= 7500; ++r) {
        const double T = eng().wot_torque(rpm(r));
        EXPECT_LE(T, prev + 1e-9) << r;
        prev = T;
        if (T * rpm(r) > best) best = T * rpm(r), best_rpm = r;
    }
    std::printf("[Engine] peak power %.2f kW at %.0f rpm (formula: 135.0 kW at 7000 rpm)\n", best / 1e3, best_rpm);
    EXPECT_NEAR(best_rpm, 7000, 30);
    EXPECT_NEAR(best / 1e3, 135.0, 0.2);
}

TEST(Engine, ClosedThrottleAndPartThrottle) {
    EXPECT_NEAR(eng().closed_throttle_torque(rpm(7500)), -38.56, 0.01);  // engine.md §4.1
    EXPECT_NEAR(eng().closed_throttle_torque(rpm(1000)), -18.14, 0.01);
    const double w = rpm(5500);
    EXPECT_DOUBLE_EQ(eng().torque(w, 1.0, false), eng().wot_torque(w));
    EXPECT_DOUBLE_EQ(eng().torque(w, 0.0, false), eng().closed_throttle_torque(w));
    EXPECT_DOUBLE_EQ(eng().torque(w, 1.0, true), eng().closed_throttle_torque(w));
}

TEST(Engine, ThrottleLagExactDiscrete) {
    EngineState s;
    const double dt = 1.0 / 960, tau = eng().params().throttle_tau_s;
    const int n = 48;  // 0.05 s = τ
    for (int i = 0; i < n; ++i) eng().update_throttle(s, 1.0, dt);
    EXPECT_NEAR(s.throttle_eff, 1.0 - std::exp(-n * dt / tau), 1e-12);
}

TEST(Engine, LimiterHysteresis) {
    EngineState s;
    const double lim = rpm(7500), hyst = rpm(50);
    eng().update_limiter(s, lim - 1.0);
    EXPECT_FALSE(s.limiter_cut);
    eng().update_limiter(s, lim);
    EXPECT_TRUE(s.limiter_cut);
    eng().update_limiter(s, lim - 0.5 * hyst);
    EXPECT_TRUE(s.limiter_cut);  // still inside the band
    eng().update_limiter(s, lim - hyst - 1e-6);
    EXPECT_FALSE(s.limiter_cut);
    EXPECT_TRUE(eng().below_stall(rpm(299)));
    EXPECT_FALSE(eng().below_stall(rpm(301)));
}
