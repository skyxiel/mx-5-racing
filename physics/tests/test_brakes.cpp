// Brakes (brakes.md §2): gain formula and bias with test values (every brake value is UNKNOWN in
// the database; these numbers only exercise the code).
#include <gtest/gtest.h>

#include <cmath>

#include "mx5/component_params.hpp"
#include "test_helpers.hpp"

using namespace mx5;

TEST(Brakes, GainBiasAndCapacity) {
    using mx5test::tv_entry;
    nlohmann::json j = {
        {"brakes.pad_friction_front", tv_entry(0.45, "none")},
        {"brakes.pad_friction_rear", tv_entry(0.40, "none")},
        {"brakes.front_effective_radius", tv_entry(0.12, "m")},
        {"brakes.rear_effective_radius", tv_entry(0.11, "m")},
        {"brakes.rear_piston_diameter", tv_entry(0.035, "m")},
        {"brakes.max_line_pressure", tv_entry(80.0, "bar")},
    };
    j["brakes.front_piston_diameters"] = {{"value", {0.030, 0.034}}, {"unit", "m"}, {"test_value", true}};
    const BrakeParams p = load_brake_params(mx5test::db(), parse_test_values(j));
    const double pi = units::kPi;
    const double Af = 2 * (pi * 0.030 * 0.030 / 4 + pi * 0.034 * 0.034 / 4);
    const double Ar = 2 * pi * 0.035 * 0.035 / 4;
    EXPECT_NEAR(p.gain_front_N_m_per_Pa, 0.45 * Af * 0.12, 1e-15);
    EXPECT_NEAR(p.gain_rear_N_m_per_Pa, 0.40 * Ar * 0.11, 1e-15);
    EXPECT_DOUBLE_EQ(p.max_line_pressure_Pa, 8.0e6);
    const auto full = brake_capacity(p, 1.0), half = brake_capacity(p, 0.5);
    EXPECT_NEAR(full[FL], p.gain_front_N_m_per_Pa * 8e6, 1e-9);
    EXPECT_NEAR(half[RR], 0.5 * full[RR], 1e-12);
    EXPECT_EQ(brake_capacity(p, -0.2)[FL], 0.0);
    const double beta = brake_bias_front(p);
    EXPECT_NEAR(beta, p.gain_front_N_m_per_Pa / (p.gain_front_N_m_per_Pa + p.gain_rear_N_m_per_Pa), 1e-15);
    // One-side piston list must match the VERIFIED 4 pistons per caliper.
    j["brakes.front_piston_diameters"]["value"] = {0.030, 0.034, 0.030};
    EXPECT_THROW(load_brake_params(mx5test::db(), parse_test_values(j)), LoadError);
}
