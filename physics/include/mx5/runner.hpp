// Drives a Vehicle through a Scenario with the same step function the game will use (§2.7).
#pragma once
#include <string>

#include "mx5/scenario.hpp"
#include "mx5/stage1_params.hpp"
#include "mx5/telemetry.hpp"

namespace mx5 {

struct RunResult {
    VehicleState final_state;
    Snapshot final_snapshot;
    double max_energy_J = 0;
};

// Loads stage-1 parameters (database + scenario test values), runs the scenario, and writes
// telemetry if `out` is given (header with provenance, build flags and active test inputs).
RunResult run_scenario(const Scenario& sc, const ParameterDb& db, TelemetryWriter* out);

}  // namespace mx5
