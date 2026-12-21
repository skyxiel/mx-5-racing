// T-PERF-1: cost of one substep. Proposed budget ≤ 0.25 ms per substep (numerical_simulation.md
// §9.7). Measured here for the stage-1 body only; the budget is meant for the full model, so the
// result is a lower bound, not a pass for later stages.
#include <gtest/gtest.h>

#include <chrono>
#include <cstdio>

#include "mx5/tyre_mx5t1.hpp"
#include "test_helpers.hpp"

using namespace mx5;

TEST(TPerf1, Stage1SubstepCost) {
    const Stage1Params p = mx5test::stage1(mx5test::stage1_tv(0.5, 0.7, 20000.0, 8000.0));
    Vehicle v(p, mx5test::sim());
    VehicleState s = v.design_pose_state();
    s.p_E.z += 0.02;
    v.reset(s);
    const long long ticks = 125000;  // 10^6 substeps
    const auto t0 = std::chrono::steady_clock::now();
    mx5test::run_ticks(v, ticks);
    const auto t1 = std::chrono::steady_clock::now();
    const double us = std::chrono::duration<double, std::micro>(t1 - t0).count() / (ticks * 8.0);
#ifdef NDEBUG
    const char* cfg = "Release";
#else
    const char* cfg = "Debug";
#endif
    std::printf("[T-PERF-1] %s: %.4f us per stage-1 substep (budget 250 us; real-time factor at 1/1920 s: %.0fx)\n",
                cfg, us, (1e6 / 1920.0) / us);
    EXPECT_LT(us, 250.0);
}
