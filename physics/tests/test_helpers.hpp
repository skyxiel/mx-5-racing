// Shared fixtures for the stage-1 tests. Every value here that is not in the database is a TEST
// value, marked as such, and exists only to exercise code paths.
#pragma once
#include <cstring>
#include <string>

#include <nlohmann/json.hpp>

#include "mx5/parameter_db.hpp"
#include "mx5/stage1_params.hpp"
#include "mx5/vehicle.hpp"

namespace mx5test {

inline const mx5::ParameterDb& db() {
    static const mx5::ParameterDb d = mx5::ParameterDb::load_file(MX5_DB_PATH);
    return d;
}

inline nlohmann::json tv_entry(double v, const char* unit) {
    return {{"value", v}, {"unit", unit}, {"test_value", true}, {"note", "unit-test value"}};
}

// Stage-1 test values: ζ bump/rebound, ARB K_phi (N·m/rad), bump-stop gap and factor.
inline mx5::TestValues stage1_tv(double zeta_b = 0.5, double zeta_r = 0.7, double arb_f = 0.0, double arb_r = 0.0,
                                 double gap = 0.05, double bump_factor = 10.0, double mr_front = 1.0) {
    nlohmann::json j = {
        {"suspension.motion_ratio_front", tv_entry(mr_front, "none")},
        {"suspension.wheel_travel_and_bump_stop_gap", tv_entry(gap, "m")},
        {"suspension.arb_front_stiffness", tv_entry(arb_f, "N*m/rad")},
        {"suspension.arb_rear_stiffness", tv_entry(arb_r, "N*m/rad")},
        {"suspension.damping_ratio_bump", tv_entry(zeta_b, "none")},
        {"suspension.damping_ratio_rebound", tv_entry(zeta_r, "none")},
        {"suspension.bump_stop_rate_factor", tv_entry(bump_factor, "none")},
    };
    return mx5::parse_test_values(j);
}

inline mx5::Stage1Params stage1(const mx5::TestValues& tv) { return mx5::load_stage1_params(db(), tv); }

inline mx5::SimConfig sim(int substep_hz = 960, int tick_hz = 120, double ground = 0.0) {
    mx5::SimConfig c;
    c.substep_rate_hz = substep_hz;
    c.tick_rate_hz = tick_hz;
    c.ground_height_m = ground;
    return c;
}

// Runs `ticks` outer ticks with constant test loads.
inline void run_ticks(mx5::Vehicle& v, long long ticks, const mx5::TestLoads& loads = {}) {
    for (long long i = 0; i < ticks; ++i) {
        v.set_test_loads(loads);
        v.step_tick();
    }
}

inline bool bit_equal(const mx5::VehicleState& a, const mx5::VehicleState& b) {
    auto eq = [](double x, double y) { return std::memcmp(&x, &y, sizeof(double)) == 0; };
    auto eqv = [&](const mx5::Vec3& x, const mx5::Vec3& y) { return eq(x.x, y.x) && eq(x.y, y.y) && eq(x.z, y.z); };
    return a.step_count == b.step_count && eqv(a.p_E, b.p_E) && eqv(a.v_E, b.v_E) && eqv(a.w_B, b.w_B) &&
           eq(a.q_EB.w, b.q_EB.w) && eq(a.q_EB.x, b.q_EB.x) && eq(a.q_EB.y, b.q_EB.y) && eq(a.q_EB.z, b.q_EB.z) &&
           a.contact == b.contact && a.anchor_engaged == b.anchor_engaged;
}

}  // namespace mx5test
