#include "mx5/scenario.hpp"

#include <algorithm>
#include <cmath>
#include <filesystem>
#include <fstream>
#include <stdexcept>

namespace mx5 {

using nlohmann::json;
namespace fs = std::filesystem;

namespace {

Vec3 vec3(const json& j, const char* name) {
    if (!j.is_array() || j.size() != 3) throw std::runtime_error(std::string(name) + " must be [x, y, z]");
    return {j[0].get<double>(), j[1].get<double>(), j[2].get<double>()};
}

std::int64_t to_tick(double t, int tick_rate, const std::string& what) {
    const double x = t * tick_rate;
    const double r = std::round(x);
    if (t < 0 || std::abs(x - r) > 1e-9)
        throw std::runtime_error(what + ": time " + std::to_string(t) + " s is not on a tick boundary (1/" +
                                 std::to_string(tick_rate) + " s)");
    return static_cast<std::int64_t>(r);
}

std::string resolve(const fs::path& base, const std::string& p) {
    if (p.empty()) return p;
    fs::path q(p);
    return (q.is_absolute() ? q : (base / q)).lexically_normal().string();
}

}  // namespace

Scenario load_scenario(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    if (!in) throw std::runtime_error("cannot open scenario '" + path + "'");
    const json j = json::parse(in);
    const fs::path base = fs::path(path).parent_path();
    Scenario sc;
    sc.path = path;
    sc.description = j.value("description", "");
    sc.vehicle_config_path = resolve(base, j.at("vehicle_config").get<std::string>());
    sc.sim.substep_rate_hz = j.value("substep_rate_hz", 960);
    sc.sim.tick_rate_hz = j.value("tick_rate_hz", 120);
    sc.sim.ground_height_m = j.value("ground_height_m", 0.0);
    if (j.contains("anchor")) {
        sc.sim.anchor.k_N_m = j["anchor"].at("k_N_per_m").get<double>();
        sc.sim.anchor.c_N_s_m = j["anchor"].at("c_N_s_per_m").get<double>();
    }
    const double duration = j.at("duration_s").get<double>();
    sc.ticks = to_tick(duration, sc.sim.tick_rate_hz, "duration_s");
    if (j.contains("test_values")) sc.test_values = parse_test_values(j["test_values"]);
    if (j.contains("initial_state")) {
        const json& s = j["initial_state"];
        if (s.contains("position_offset_m")) sc.position_offset_m = vec3(s["position_offset_m"], "position_offset_m");
        if (s.contains("velocity_E_m_s")) sc.velocity_E_m_s = vec3(s["velocity_E_m_s"], "velocity_E_m_s");
        if (s.contains("angular_velocity_B_rad_s"))
            sc.angular_velocity_B_rad_s = vec3(s["angular_velocity_B_rad_s"], "angular_velocity_B_rad_s");
        if (s.contains("euler_zyx_rad")) {
            const Vec3 e = vec3(s["euler_zyx_rad"], "euler_zyx_rad");
            sc.yaw = e.x;
            sc.pitch = e.y;
            sc.roll = e.z;
        }
    }
    for (const auto& e : j.value("controls", json::array())) {
        ControlEvent c;
        c.tick = to_tick(e.at("t_s").get<double>(), sc.sim.tick_rate_hz, "controls");
        c.inputs.steer_cmd = std::clamp(e.value("steer_cmd", 0.0), -1.0, 1.0);
        c.inputs.throttle = std::clamp(e.value("throttle", 0.0), 0.0, 1.0);
        c.inputs.brake = std::clamp(e.value("brake", 0.0), 0.0, 1.0);
        c.inputs.clutch = std::clamp(e.value("clutch", 0.0), 0.0, 1.0);
        c.inputs.gear_up = e.value("gear_up", false);
        c.inputs.gear_down = e.value("gear_down", false);
        sc.controls.push_back(c);
    }
    for (const auto& e : j.value("test_loads", json::array())) {
        LoadEvent l;
        l.tick = to_tick(e.at("t_s").get<double>(), sc.sim.tick_rate_hz, "test_loads");
        if (e.contains("force_E_N")) l.loads.force_E_N = vec3(e["force_E_N"], "force_E_N");
        if (e.contains("moment_B_N_m")) l.loads.moment_B_N_m = vec3(e["moment_B_N_m"], "moment_B_N_m");
        l.loads.anchor_enabled = e.value("anchor_enabled", false);
        sc.loads.push_back(l);
    }
    auto by_tick = [](const auto& a, const auto& b) { return a.tick < b.tick; };
    std::stable_sort(sc.controls.begin(), sc.controls.end(), by_tick);
    std::stable_sort(sc.loads.begin(), sc.loads.end(), by_tick);
    if (j.contains("telemetry")) {
        sc.output_path = resolve(base, j["telemetry"].value("output", ""));
        sc.telemetry_every_substep = j["telemetry"].value("every_substep", true);
    }
    return sc;
}

VehicleState scenario_initial_state(const Scenario& sc, const Vehicle& v) {
    VehicleState s = v.design_pose_state();
    s.p_E = s.p_E + sc.position_offset_m;
    s.q_EB = from_euler_zyx(sc.yaw, sc.pitch, sc.roll);
    s.v_E = sc.velocity_E_m_s;
    s.w_B = sc.angular_velocity_B_rad_s;
    return s;
}

}  // namespace mx5
