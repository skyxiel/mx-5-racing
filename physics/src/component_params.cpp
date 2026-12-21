#include "mx5/component_params.hpp"

#include <cmath>
#include <string>

#include "mx5/units.hpp"

namespace mx5 {

using units::Dim;

TyreParams load_tyre_params(const ParameterDb& db, const TestValues& tv) {
    ParamReader rd(db, tv);
    TyreParams p;
    p.load_nominal_N = rd.scalar("tyre.load_nominal", Dim::Force);
    p.load_clamp_N = rd.scalar("tyre.load_clamp_model", Dim::Force);
    p.mu_x0 = rd.scalar("tyre.mu_x_peak_nominal", Dim::Dimensionless);
    p.mu_y0 = rd.scalar("tyre.mu_y_peak_nominal", Dim::Dimensionless);
    p.p_mu_x = rd.scalar("tyre.mu_load_sensitivity_x", Dim::Dimensionless);
    p.p_mu_y = rd.scalar("tyre.mu_load_sensitivity_y", Dim::Dimensionless);
    p.k_x0 = rd.scalar("tyre.slip_stiffness_x_normalised", Dim::Dimensionless);
    p.k_y0 = rd.scalar("tyre.cornering_stiffness_y_normalised", Dim::InvAngle);
    p.p_Ky = rd.scalar("tyre.load_at_max_cornering_stiffness_factor", Dim::Dimensionless);
    p.p_Kx = rd.scalar("tyre.slip_stiffness_x_load_factor", Dim::Dimensionless);
    p.kappa_peak = rd.scalar("tyre.slip_ratio_at_peak", Dim::Dimensionless);
    p.alpha_peak_rad = rd.scalar("tyre.slip_angle_at_peak", Dim::Angle);
    p.r_x = rd.scalar("tyre.sliding_ratio_x", Dim::Dimensionless);
    p.r_y = rd.scalar("tyre.sliding_ratio_y", Dim::Dimensionless);
    p.p_gamma = rd.scalar("tyre.camber_mu_loss", Dim::InvAngleSq);
    p.c_gamma0 = rd.scalar("tyre.camber_stiffness", Dim::InvAngle);
    p.sigma_kappa_m = rd.scalar("tyre.relaxation_length_long", Dim::Length);
    p.sigma_alpha_m = rd.scalar("tyre.relaxation_length_lat", Dim::Length);
    p.v_low_m_s = rd.scalar("tyre.low_speed_blend_speed", Dim::Speed);
    p.zeta_low_speed = rd.scalar("tyre.low_speed_damping_ratio", Dim::Dimensionless);
    p.v_rr_m_s = rd.scalar("tyre.rolling_resistance_smoothing_speed", Dim::Speed);
    p.f_rr = rd.scalar("tyre.rolling_resistance_coeff", Dim::Dimensionless);
    p.radius_unloaded_m = rd.scalar("tyre.radius_unloaded", Dim::Length);
    p.radius_effective_m = rd.scalar("tyre.radius_effective_rolling", Dim::Length);
    p.width_m = rd.scalar("tyre.width", Dim::Length);
    p.contact_pressure_Pa = rd.scalar("tyre.contact_pressure", Dim::Pressure);
    rd.finish();
    p.provenance = rd.used();
    return p;
}

EngineParams load_engine_params(const ParameterDb& db, const TestValues& tv) {
    ParamReader rd(db, tv);
    EngineParams p;
    const auto low = rd.table("engine.wot_torque_curve_below_4000", {Dim::AngVel, Dim::Torque});
    const auto high = rd.table("engine.wot_torque_curve_4000_7500", {Dim::AngVel, Dim::Torque});
    p.limiter_speed_rad_s = rd.scalar("engine.rev_limit", Dim::AngVel);
    p.limiter_hysteresis_rad_s = rd.scalar("engine.limiter_hysteresis", Dim::AngVel);
    p.inertia_kg_m2 = rd.scalar("engine.rotating_inertia", Dim::Inertia);
    p.ct_c0_N_m = rd.scalar("engine.closed_throttle_c0", Dim::Torque);
    p.ct_c1_N_m_s = rd.scalar("engine.closed_throttle_c1", Dim::TorsDamping);
    p.ct_c2_N_m_s2 = rd.scalar("engine.closed_throttle_c2", Dim::TorsQuadDamping);
    p.throttle_tau_s = rd.scalar("engine.throttle_time_constant", Dim::Time);
    p.stall_speed_rad_s = rd.scalar("engine.stall_speed", Dim::AngVel);
    rd.finish();
    // Merge the two tables (ASSUMED below 4000 rpm, ESTIMATED above); a shared knot must agree.
    for (const auto* t : {&low, &high})
        for (const auto& row : *t) {
            if (!p.knot_speed_rad_s.empty() && std::abs(row[0] - p.knot_speed_rad_s.back()) < 1e-9) {
                if (std::abs(row[1] - p.knot_torque_N_m.back()) > 1e-9)
                    throw LoadError({"engine torque tables disagree at a shared knot"});
                continue;
            }
            p.knot_speed_rad_s.push_back(row[0]);
            p.knot_torque_N_m.push_back(row[1]);
        }
    p.provenance = rd.used();
    return p;
}

DrivetrainParams load_drivetrain_params(const ParameterDb& db, const TestValues& tv) {
    ParamReader rd(db, tv);
    DrivetrainParams p;
    const auto pairs = rd.teeth_pairs("transmission.gear_teeth_1st_to_6th");
    const auto input = rd.teeth_list("transmission.final_drive_teeth");  // the printed "19/22" pair
    p.final_drive_ratio = rd.scalar("transmission.ring_and_pinion", Dim::Dimensionless);
    const auto db_ratios = rd.vector("transmission.gear_ratios_1st_to_6th", Dim::Dimensionless);
    const auto db_overall = rd.vector("transmission.overall_ratios_1st_to_6th", Dim::Dimensionless);
    const double db_input = rd.scalar("transmission.input_stage_ratio", Dim::Dimensionless);
    p.eta_mesh = rd.scalar("transmission.efficiency_per_gear_mesh", Dim::Dimensionless);
    p.eta_hypoid = rd.scalar("transmission.efficiency_hypoid", Dim::Dimensionless);
    p.shift_time_up_s = rd.scalar("transmission.shift_time_up", Dim::Time);
    p.shift_time_down_s = rd.scalar("transmission.shift_time_down", Dim::Time);
    p.blip_band_rad_s = rd.scalar("transmission.blip_band", Dim::AngVel);
    p.clutch_capacity_N_m = rd.scalar("transmission.clutch_torque_capacity", Dim::Torque);
    rd.finish();

    std::vector<std::string> bad;
    if (pairs.size() != 6) bad.push_back("transmission.gear_teeth_1st_to_6th needs 6 pairs");
    if (input.size() != 2) bad.push_back("transmission.final_drive_teeth needs 2 tooth counts");
    if (db_ratios.size() != 6 || db_overall.size() != 6) bad.push_back("gear ratio lists need 6 entries");
    if (!bad.empty()) throw LoadError(bad);
    // ADR-023 reading: the printed 19/22 pair is a 22/19 step-down input stage; each gear pair
    // [a, b] gives b/a. Ratios are formed here from tooth counts (§1.2.1, "teeth").
    p.input_stage_ratio = static_cast<double>(input[1]) / input[0];
    for (int n = 0; n < 6; ++n) {
        p.gear_ratio[n] = static_cast<double>(pairs[n].second) / pairs[n].first * p.input_stage_ratio;
        p.overall_ratio[n] = p.gear_ratio[n] * p.final_drive_ratio;
        // Cross-check against the rounded (4-decimal) ratios stored in the database.
        if (std::abs(p.gear_ratio[n] - db_ratios[n]) > 6e-5 || std::abs(p.overall_ratio[n] - db_overall[n]) > 6e-5)
            bad.push_back("gear " + std::to_string(n + 1) + ": ratio from teeth disagrees with the database list");
    }
    if (std::abs(p.input_stage_ratio - db_input) > 6e-5) bad.push_back("input stage ratio disagrees with teeth");
    if (!bad.empty()) throw LoadError(bad);
    p.provenance = rd.used();
    return p;
}

BrakeParams load_brake_params(const ParameterDb& db, const TestValues& tv) {
    ParamReader rd(db, tv);
    BrakeParams p;
    const double mu_f = rd.scalar("brakes.pad_friction_front", Dim::Dimensionless);
    const double mu_r = rd.scalar("brakes.pad_friction_rear", Dim::Dimensionless);
    const double r_f = rd.scalar("brakes.front_effective_radius", Dim::Length);
    const double r_r = rd.scalar("brakes.rear_effective_radius", Dim::Length);
    const auto d_front = rd.vector("brakes.front_piston_diameters", Dim::Length);  // one side
    const double pistons = rd.scalar("brakes.front_pistons_per_caliper", Dim::Dimensionless);
    const double d_rear = rd.scalar("brakes.rear_piston_diameter", Dim::Length);
    p.max_line_pressure_Pa = rd.scalar("brakes.max_line_pressure", Dim::Pressure);
    rd.finish();
    if (static_cast<double>(d_front.size()) * 2.0 != pistons)
        throw LoadError({"brakes.front_piston_diameters must list the pistons of one side (" +
                         std::to_string(static_cast<int>(pistons) / 2) + " values)"});
    const double pi = units::kPi;
    double a_side = 0;
    for (double d : d_front) a_side += pi * d * d / 4.0;
    const double A_f = 2.0 * a_side;                     // opposed caliper
    const double A_r = 2.0 * pi * d_rear * d_rear / 4.0; // floating single piston (ASSUMED)
    p.gain_front_N_m_per_Pa = mu_f * A_f * r_f;
    p.gain_rear_N_m_per_Pa = mu_r * A_r * r_r;
    p.provenance = rd.used();
    return p;
}

WheelBlockParams load_wheel_params(const ParameterDb& db, const TestValues& tv, double corner_mass_kg,
                                   std::vector<UsedParam>* provenance) {
    ParamReader rd(db, tv);
    WheelBlockParams p;
    p.inertia_kg_m2 = rd.scalar("tyre.wheel_spin_inertia", Dim::Inertia);
    rd.finish();
    if (!(p.inertia_kg_m2 > 0)) throw LoadError({"tyre.wheel_spin_inertia must be > 0"});
    p.corner_mass_kg = corner_mass_kg;
    if (provenance) *provenance = rd.used();
    return p;
}

}  // namespace mx5
