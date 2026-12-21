// Headless scenario files (JSON; PHYSICS_MODEL §2.7). Controls use ISO signs (steer + = left).
// Test loads and the anchor exist only here (ADR-028). Event times must fall on tick boundaries.
#pragma once
#include <cstdint>
#include <string>
#include <vector>

#include "mx5/parameter_db.hpp"
#include "mx5/vehicle.hpp"

namespace mx5 {

struct ControlEvent {
    std::int64_t tick = 0;
    DriverInputs inputs;  // gear_up / gear_down apply to that tick only
};
struct LoadEvent {
    std::int64_t tick = 0;
    TestLoads loads;
};

struct Scenario {
    std::string path;
    std::string description;
    std::string vehicle_config_path;  // resolved relative to the scenario file
    std::string output_path;          // resolved relative to the scenario file ("" = none)
    SimConfig sim;
    std::int64_t ticks = 0;
    TestValues test_values;
    // Initial state relative to the design pose.
    Vec3 position_offset_m, velocity_E_m_s, angular_velocity_B_rad_s;
    double yaw = 0, pitch = 0, roll = 0;
    std::vector<ControlEvent> controls;  // sorted by tick
    std::vector<LoadEvent> loads;        // sorted by tick
    bool telemetry_every_substep = true;
};

Scenario load_scenario(const std::string& path);           // throws std::runtime_error / LoadError
VehicleState scenario_initial_state(const Scenario& sc, const Vehicle& v);

}  // namespace mx5
