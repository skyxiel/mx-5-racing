#include "mx5/stage1_params.hpp"

#include <algorithm>
#include <cmath>
#include <string>

namespace mx5 {

using units::Dim;

double corner_spring_force(const CornerParams& c, double d) {
    if (d <= 0.0) return 0.0;
    double f = c.k_wheel_N_m * d;
    if (d > c.bump_onset_m) f += c.k_bump_N_m * (d - c.bump_onset_m);
    return f;
}

double corner_spring_energy(const CornerParams& c, double d) {
    if (d <= 0.0) return 0.0;
    double u = 0.5 * c.k_wheel_N_m * d * d;
    if (d > c.bump_onset_m) {
        const double e = d - c.bump_onset_m;
        u += 0.5 * c.k_bump_N_m * e * e;
    }
    return u;
}

Stage1Params load_stage1_params(const ParameterDb& db, const TestValues& tv) {
    ParamReader rd(db, tv);
    Stage1Params p;

    // Mass properties (vehicle_dynamics.md §6, ADR-027).
    p.mass_kg = rd.scalar("dimensions_mass.sim_total_mass", Dim::Mass);
    const double front_fraction = rd.scalar("dimensions_mass.front_weight_fraction_cup", Dim::Dimensionless);
    p.wheelbase_m = rd.scalar("dimensions_mass.wheelbase_max", Dim::Length);
    p.track_front_m = rd.scalar("dimensions_mass.track_front_max", Dim::Length);
    p.track_rear_m = rd.scalar("dimensions_mass.track_rear_max", Dim::Length);
    p.cg_height_m = rd.scalar("dimensions_mass.cg_height", Dim::Length);
    p.cg_lateral_m = rd.scalar("dimensions_mass.cg_lateral_offset", Dim::Length);
    const double Ixx = rd.scalar("dimensions_mass.inertia_roll_Ixx", Dim::Inertia);
    const double Iyy = rd.scalar("dimensions_mass.inertia_pitch_Iyy", Dim::Inertia);
    const double Izz = rd.scalar("dimensions_mass.inertia_yaw_Izz", Dim::Inertia);
    const double Ixz = rd.scalar("dimensions_mass.inertia_product_Ixz", Dim::Inertia);

    // Suspension (suspension.md §3–4, §8; corner element of PHYSICS_MODEL §4.3).
    const double ks_f = rd.scalar("suspension.spring_rate_front", Dim::LinStiffness);
    const double ks_r = rd.scalar("suspension.spring_rate_rear", Dim::LinStiffness);
    const double mr_f = rd.scalar("suspension.motion_ratio_front", Dim::Dimensionless);
    const double mr_r = rd.scalar("suspension.motion_ratio_rear", Dim::Dimensionless);
    const double gap = rd.scalar("suspension.wheel_travel_and_bump_stop_gap", Dim::Length);
    const double karb_phi_f = rd.scalar("suspension.arb_front_stiffness", Dim::TorsStiffness);
    const double karb_phi_r = rd.scalar("suspension.arb_rear_stiffness", Dim::TorsStiffness);
    // The database holds these two as text rules (damper_force_velocity, bump_stops); the numbers
    // themselves must come in as explicitly marked test values.
    const double zeta_bump = rd.scalar("suspension.damping_ratio_bump", Dim::Dimensionless);
    const double zeta_reb = rd.scalar("suspension.damping_ratio_rebound", Dim::Dimensionless);
    const double bump_factor = rd.scalar("suspension.bump_stop_rate_factor", Dim::Dimensionless);

    rd.finish();  // stop here with every missing name, before any derived arithmetic

    std::vector<std::string> bad;
    auto require = [&](bool ok, const std::string& what) {
        if (!ok) bad.push_back(what);
    };
    require(p.mass_kg > 0, "dimensions_mass.sim_total_mass must be > 0");
    require(front_fraction > 0 && front_fraction < 1, "front_weight_fraction_cup must be in (0, 1)");
    require(p.wheelbase_m > 0 && p.track_front_m > 0 && p.track_rear_m > 0, "wheelbase and tracks must be > 0");
    require(p.cg_height_m > 0, "cg_height must be > 0");
    require(std::abs(p.cg_lateral_m) < 0.5 * std::min(p.track_front_m, p.track_rear_m),
            "cg_lateral_offset must lie inside the track");
    require(Ixx > 0 && Iyy > 0 && Izz > 0 && Ixx * Izz - Ixz * Ixz > 0, "inertia tensor must be positive definite");
    require(ks_f > 0 && ks_r > 0 && mr_f > 0 && mr_r > 0, "spring rates and motion ratios must be > 0");
    require(gap > 0, "suspension.wheel_travel_and_bump_stop_gap must be > 0 (bump stop beyond static)");
    require(karb_phi_f >= 0 && karb_phi_r >= 0, "ARB stiffness must be >= 0");
    require(zeta_bump >= 0 && zeta_reb >= 0 && bump_factor >= 0, "damping ratios and bump-stop factor must be >= 0");
    if (!bad.empty()) throw LoadError(bad);

    const double g = p.gravity_m_s2;
    const double L = p.wheelbase_m;
    p.b_m = front_fraction * L;          // CG → rear axle (front axle carries b/L of the weight)
    p.a_m = L - p.b_m;                   // CG → front axle
    // Body inertia; products other than I_xz are 0 (not in the database). I_xz sign: ∫x z dm
    // with the tensor element −I_xz (standard Newton–Euler form, vehicle_dynamics.md §2).
    p.inertia_B_kg_m2.m[0][0] = Ixx;
    p.inertia_B_kg_m2.m[1][1] = Iyy;
    p.inertia_B_kg_m2.m[2][2] = Izz;
    p.inertia_B_kg_m2.m[0][2] = p.inertia_B_kg_m2.m[2][0] = -Ixz;

    p.k_arb_front_N_m = karb_phi_f / (p.track_front_m * p.track_front_m);
    p.k_arb_rear_N_m = karb_phi_r / (p.track_rear_m * p.track_rear_m);

    const double W = p.mass_kg * g;
    const double y = p.cg_lateral_m;
    for (int i = 0; i < 4; ++i) {
        const bool front = (i == FL || i == FR);
        const bool left = (i == FL || i == RL);
        const double t = front ? p.track_front_m : p.track_rear_m;
        const double ks = front ? ks_f : ks_r;
        const double mr = front ? mr_f : mr_r;
        CornerParams& c = p.corner[i];
        c.r_B = {front ? p.a_m : -p.b_m, (left ? 0.5 * t : -0.5 * t) - y, -p.cg_height_m};
        // Static corner load: axle share × lateral share (moment balance about the other wheel).
        const double axle = W * (front ? p.b_m : p.a_m) / L;
        c.static_load_N = axle * (left ? (0.5 * t + y) : (0.5 * t - y)) / t;
        c.k_wheel_N_m = ks * mr * mr;                       // suspension.md §3.2: k_w = k_s·MR²
        c.delta0_m = c.static_load_N / c.k_wheel_N_m;       // f_k(δ_0) = static load (main-spring region)
        c.bump_onset_m = c.delta0_m + gap;
        c.k_bump_N_m = bump_factor * c.k_wheel_N_m;         // dev rule "rate = factor × wheel rate"
        // c = 2ζ√(k·m_c), m_c = corner mass (no unsprung split in stage 1; suspension.md §8.3).
        const double crit = 2.0 * std::sqrt(c.k_wheel_N_m * c.static_load_N / g);
        c.c_bump_N_s_m = zeta_bump * crit;
        c.c_rebound_N_s_m = zeta_reb * crit;
    }
    p.provenance = rd.used();
    return p;
}

}  // namespace mx5
