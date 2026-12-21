// Loader (B1): real database loads and validates; UNKNOWN values the model needs are refused with
// every name listed; test values must be marked; derived stage-1 values are as hand-computed.
#include <gtest/gtest.h>

#include <algorithm>
#include <cmath>

#include "mx5/component_params.hpp"
#include "test_helpers.hpp"

using namespace mx5;

namespace {
bool mentions(const LoadError& e, const std::string& name) {
    return std::any_of(e.problems.begin(), e.problems.end(),
                       [&](const std::string& p) { return p.find(name) != std::string::npos; });
}
}  // namespace

TEST(Loader, DatabaseLoadsAndValidates) {
    const ParameterDb& d = mx5test::db();
    EXPECT_EQ(d.schema_version(), "1.1.0");
    EXPECT_EQ(d.size(), 202u);  // ADR-029: vehicle definition v1 = 202 parameters
}

TEST(Loader, Stage1RefusesUnknownAndListsEveryName) {
    try {
        load_stage1_params(mx5test::db(), {});
        FAIL() << "expected LoadError";
    } catch (const LoadError& e) {
        EXPECT_EQ(e.problems.size(), 7u);
        for (const char* n : {"suspension.motion_ratio_front", "suspension.wheel_travel_and_bump_stop_gap",
                              "suspension.arb_front_stiffness", "suspension.arb_rear_stiffness",
                              "suspension.damping_ratio_bump", "suspension.damping_ratio_rebound",
                              "suspension.bump_stop_rate_factor"})
            EXPECT_TRUE(mentions(e, n)) << n;
    }
}

TEST(Loader, TestValueMustBeMarked) {
    nlohmann::json j = {{"suspension.motion_ratio_front", {{"value", 1.0}, {"unit", "none"}}}};
    EXPECT_THROW(parse_test_values(j), LoadError);
    j["suspension.motion_ratio_front"]["test_value"] = false;
    EXPECT_THROW(parse_test_values(j), LoadError);
}

TEST(Loader, KnownValueNeedsExplicitOverride) {
    auto tv = mx5test::stage1_tv();
    nlohmann::json j = {{"dimensions_mass.cg_height", mx5test::tv_entry(0.40, "m")}};
    for (auto& [k, v] : parse_test_values(j)) tv.emplace(k, v);
    try {
        load_stage1_params(mx5test::db(), tv);
        FAIL() << "expected LoadError";
    } catch (const LoadError& e) {
        EXPECT_TRUE(mentions(e, "dimensions_mass.cg_height"));
    }
    tv.at("dimensions_mass.cg_height").overrides_database = true;
    const Stage1Params p = load_stage1_params(mx5test::db(), tv);
    EXPECT_DOUBLE_EQ(p.cg_height_m, 0.40);
    bool found = false;
    for (const auto& u : p.provenance)
        if (u.path == "dimensions_mass.cg_height") found = (u.source == Source::TestOverride);
    EXPECT_TRUE(found);
}

TEST(Loader, Stage1DerivedValues) {
    const Stage1Params p = mx5test::stage1(mx5test::stage1_tv(0.5, 0.7, 0.0, 0.0, 0.05, 10.0, 1.0));
    EXPECT_NEAR(p.mass_kg, 2475 * 0.45359237, 1e-9);                 // C9
    EXPECT_NEAR(p.corner[FL].k_wheel_N_m, 500 * 175.126835246, 1e-3);  // C11, MR_f = 1 (test)
    EXPECT_NEAR(p.corner[RL].k_wheel_N_m, 300 * 175.126835246 * 0.81, 1e-3);  // MR_r = 0.9 ASSUMED
    EXPECT_NEAR(p.a_m + p.b_m, 2.31, 1e-12);
    EXPECT_NEAR(p.b_m / p.wheelbase_m, 0.52, 1e-12);
    // Static corner loads (vehicle_dynamics.md §4.1: 2862 N front, 2642 N rear per wheel).
    EXPECT_NEAR(p.corner[FL].static_load_N, 2862.43, 0.01);
    EXPECT_NEAR(p.corner[RR].static_load_N, 2642.24, 0.01);
    // Corner points: x = +a / −b, y = ±t/2, z = −h.
    EXPECT_DOUBLE_EQ(p.corner[FL].r_B.y, 1.495 / 2);
    EXPECT_DOUBLE_EQ(p.corner[RR].r_B.y, -1.505 / 2);
    EXPECT_DOUBLE_EQ(p.corner[RL].r_B.z, -0.45);
    // Critical damping per front corner (suspension.md §8.3, m_u = 0 here): 2√(k·m_c).
    const double crit = 2 * std::sqrt(p.corner[FL].k_wheel_N_m * p.corner[FL].static_load_N / 9.80665);
    EXPECT_NEAR(p.corner[FL].c_bump_N_s_m, 0.5 * crit, 1e-9);
    EXPECT_NEAR(p.corner[FL].c_rebound_N_s_m, 0.7 * crit, 1e-9);
}

TEST(Loader, ComponentLoadersRefuseUnknowns) {
    try {
        load_tyre_params(mx5test::db(), {});
        FAIL();
    } catch (const LoadError& e) {
        EXPECT_TRUE(mentions(e, "tyre.rolling_resistance_coeff"));
        EXPECT_EQ(e.problems.size(), 1u);
    }
    try {
        load_brake_params(mx5test::db(), {});
        FAIL();
    } catch (const LoadError& e) {
        for (const char* n : {"brakes.pad_friction_front", "brakes.pad_friction_rear", "brakes.front_effective_radius",
                              "brakes.rear_effective_radius", "brakes.front_piston_diameters",
                              "brakes.rear_piston_diameter", "brakes.max_line_pressure"})
            EXPECT_TRUE(mentions(e, n)) << n;
    }
    EXPECT_THROW(load_wheel_params(mx5test::db(), {}, 280.0), LoadError);
    // Engine and drivetrain need no test values (ASSUMED / ESTIMATED values are allowed, ADR-018).
    EXPECT_NO_THROW(load_engine_params(mx5test::db(), {}));
    EXPECT_NO_THROW(load_drivetrain_params(mx5test::db(), {}));
}

TEST(Loader, InvalidEntriesRejected) {
    using nlohmann::json;
    auto one = [](json entry) {
        return json{{"schema_version", "t"}, {"parameters", {{"g", {{"x", entry}}}}}};
    };
    EXPECT_THROW(ParameterDb::from_json(one({{"value", 1.0}, {"unit", "m"}, {"status", "UNKNOWN"}})), LoadError);
    EXPECT_THROW(ParameterDb::from_json(one({{"value", nullptr}, {"unit", "m"}, {"status", "ASSUMED"}})), LoadError);
    EXPECT_THROW(ParameterDb::from_json(one({{"value", 1.0}, {"unit", "m"}, {"status", "GUESS"}})), LoadError);
    EXPECT_THROW(ParameterDb::from_json(one({{"value", json::array({14.5, 29})}, {"unit", "teeth"}, {"status", "VERIFIED"}})),
                 LoadError);
    EXPECT_THROW(ParameterDb::from_json(one({{"value", 3.0}, {"unit", "text"}, {"status", "VERIFIED"}})), LoadError);
    EXPECT_NO_THROW(ParameterDb::from_json(one({{"value", json::array({14, 29})}, {"unit", "teeth"}, {"status", "VERIFIED"}})));
}
