// T-NUM-4 (repeatability, numerical_simulation.md §9.5: 4a, 4b, 4e here; 4c Release vs Debug is run
// from the command line on the headless runner; 4d needs the Godot binding) and the
// floating-point environment / contraction checks of PHYSICS_MODEL §2.6.
#include <gtest/gtest.h>

#include <cmath>

#include "mx5/fp_env.hpp"
#include "test_helpers.hpp"

using namespace mx5;

namespace {

TestLoads loads_at(long long tick60) {  // changes only on 60 Hz boundaries
    TestLoads L;
    L.moment_B_N_m = {600.0 * std::sin(0.11 * tick60), 900.0 * std::cos(0.07 * tick60), 50.0};
    L.force_E_N = {0.0, 0.0, (tick60 % 40 < 20) ? -2000.0 : 0.0};
    return L;
}

VehicleState start(const Vehicle& v) {
    VehicleState s = v.design_pose_state();
    s.p_E.z += 0.05;
    s.w_B = {0.1, -0.05, 0.02};
    return s;
}

const Stage1Params& params() {
    static const Stage1Params p = mx5test::stage1(mx5test::stage1_tv(0.5, 0.7, 20000.0, 8000.0));
    return p;
}

}  // namespace

TEST(TNum4, A_SameRunTwiceBitIdentical) {
    VehicleState out[2];
    for (int r = 0; r < 2; ++r) {
        Vehicle v(params(), mx5test::sim());
        v.reset(start(v));
        for (long long t = 0; t < 12500; ++t) {  // 10^5 substeps
            v.set_test_loads(loads_at(t / 2));
            v.step_tick();
        }
        out[r] = v.state();
    }
    EXPECT_TRUE(mx5test::bit_equal(out[0], out[1]));
}

TEST(TNum4, B_SaveRestoreMidRun) {
    Vehicle a(params(), mx5test::sim());
    a.reset(start(a));
    VehicleState saved;
    for (long long t = 0; t < 2000; ++t) {
        if (t == 625) saved = a.state();  // tick 625 = substep 5000
        a.set_test_loads(loads_at(t / 2));
        a.step_tick();
    }
    Vehicle b(params(), mx5test::sim());
    b.reset(saved);
    for (long long t = 625; t < 2000; ++t) {
        b.set_test_loads(loads_at(t / 2));
        b.step_tick();
    }
    EXPECT_TRUE(mx5test::bit_equal(a.state(), b.state()));
}

TEST(TNum4, E_TickRateInvariance60x16vs120x8) {
    Vehicle a(params(), mx5test::sim(960, 60));
    Vehicle b(params(), mx5test::sim(960, 120));
    a.reset(start(a));
    b.reset(start(b));
    for (long long t60 = 0; t60 < 1200; ++t60) {
        a.set_test_loads(loads_at(t60));
        a.step_tick();
        for (int k = 0; k < 2; ++k) {
            b.set_test_loads(loads_at(t60));
            b.step_tick();
        }
        ASSERT_TRUE(mx5test::bit_equal(a.state(), b.state())) << "tick " << t60;
    }
}

TEST(Determinism, FloatingPointEnvironment) {
    std::string why;
    EXPECT_TRUE(fp_environment_ok(&why)) << why;
    std::printf("[DET] %s\n", build_description().c_str());
}

// No contraction: a·b + c must round twice. Inputs chosen so that fma(a, b, c) differs.
TEST(Determinism, NoFmaContraction) {
    volatile double a = 1.0 + std::ldexp(1.0, -30), b = 1.0 - std::ldexp(1.0, -30), c = -1.0;
    const double fused = std::fma(a, b, c);
    volatile double prod = a * b;
    const double twice = prod + c;
    const double expr = a * b + c;  // what the compiler emits for ordinary code
    ASSERT_NE(fused, twice) << "inputs do not discriminate";
    EXPECT_EQ(expr, twice) << "compiler contracted a*b+c into an FMA";
}
