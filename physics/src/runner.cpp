#include "mx5/runner.hpp"

#include <algorithm>

#include "mx5/fp_env.hpp"

namespace mx5 {

RunResult run_scenario(const Scenario& sc, const ParameterDb& db, TelemetryWriter* out) {
    const Stage1Params params = load_stage1_params(db, sc.test_values);
    Vehicle veh(params, sc.sim);
    veh.reset(scenario_initial_state(sc, veh));

    if (out) {
        out->comment("mx5_headless stage-1 telemetry (SI units, ISO 8855 axes; PHYSICS_MODEL §4.3)");
        out->comment("build: " + build_description());
        out->comment("scenario: " + sc.path + (sc.description.empty() ? "" : " | " + sc.description));
        out->comment("vehicle database: " + sc.vehicle_config_path + " schema " + db.schema_version());
        out->comment("dt = 1/" + std::to_string(sc.sim.substep_rate_hz) + " s, tick = 1/" +
                     std::to_string(sc.sim.tick_rate_hz) + " s, N = " + std::to_string(veh.substeps_per_tick()) +
                     ", ground z = " + std::to_string(sc.sim.ground_height_m) + " m");
        for (const auto& u : params.provenance)
            out->comment("param " + u.path + " = " + u.si_value + " (SI; source unit " + u.unit_in + ") status " +
                         u.status + (u.ref.empty() ? "" : " ref " + u.ref) + " [" + source_name(u.source) + "]");
        bool any_test = false;
        for (const auto& u : params.provenance) any_test = any_test || u.source != Source::Database;
        if (any_test) out->comment("TEST VALUES ACTIVE: results depend on scenario-supplied values (see [test value])");
        if (!sc.loads.empty())
            out->comment("TEST LOADS PRESENT: external force/moment and/or anchor (columns test_loads_active, anchor_active)");
        if (sc.sim.anchor.k_N_m > 0 || sc.sim.anchor.c_N_s_m > 0)
            out->comment("anchor k = " + std::to_string(sc.sim.anchor.k_N_m) + " N/m, c = " +
                         std::to_string(sc.sim.anchor.c_N_s_m) + " N*s/m per corner (ASSUMPTION, test only)");
        out->write_column_header();
    }

    RunResult res;
    res.max_energy_J = veh.mechanical_energy(veh.state());
    DriverInputs controls;
    TestLoads loads;
    std::size_t ci = 0, li = 0;
    for (std::int64_t tick = 0; tick < sc.ticks; ++tick) {
        controls.gear_up = controls.gear_down = false;  // edge events last one tick
        while (ci < sc.controls.size() && sc.controls[ci].tick == tick) controls = sc.controls[ci++].inputs;
        while (li < sc.loads.size() && sc.loads[li].tick == tick) loads = sc.loads[li++].loads;
        veh.set_controls(controls);
        veh.set_test_loads(loads);
        veh.step_tick([&](const SubstepDiagnostics& d, const VehicleState& s) {
            res.max_energy_J = std::max(res.max_energy_J, veh.mechanical_energy(s));
            if (out && sc.telemetry_every_substep) out->write_row(veh, d, s, loads);
        });
        if (out && !sc.telemetry_every_substep) out->write_row(veh, veh.last_diagnostics(), veh.state(), loads);
    }
    res.final_state = veh.state();
    res.final_snapshot = veh.snapshot();
    return res;
}

}  // namespace mx5
