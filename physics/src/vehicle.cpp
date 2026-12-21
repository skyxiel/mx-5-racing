#include "mx5/vehicle.hpp"

#include <algorithm>
#include <cmath>
#include <stdexcept>
#include <string>

#include "mx5/fp_env.hpp"

namespace mx5 {

Vehicle::Vehicle(const Stage1Params& params, const SimConfig& cfg) : p_(params), cfg_(cfg) {
    // §2.1: N = dt_tick / dt must be an integer. Rates are integers, so the check is exact.
    if (cfg.substep_rate_hz <= 0 || cfg.tick_rate_hz <= 0 || cfg.substep_rate_hz % cfg.tick_rate_hz != 0)
        throw std::invalid_argument("substep rate " + std::to_string(cfg.substep_rate_hz) +
                                    " Hz is not an integer multiple of tick rate " +
                                    std::to_string(cfg.tick_rate_hz) + " Hz (PHYSICS_MODEL §2.1)");
    substeps_ = cfg.substep_rate_hz / cfg.tick_rate_hz;
    dt_ = 1.0 / static_cast<double>(cfg.substep_rate_hz);
    inv_inertia_ = inverse(p_.inertia_B_kg_m2);

    // Test anchor: stiffest anchor mode must keep ω·dt < 0.5 (§4.3, §2.4 item 4), and the anchor
    // damping must keep c·dt/m_eff < 0.5. Modes: translation, yaw, and pitch/roll through the
    // lever h (corner points sit at z = −h_cg).
    if (cfg.anchor.k_N_m < 0 || cfg.anchor.c_N_s_m < 0)
        throw std::invalid_argument("anchor stiffness and damping must be >= 0");
    if (cfg.anchor.k_N_m > 0 || cfg.anchor.c_N_s_m > 0) {
        double sum_r2 = 0, sum_h2 = 0;
        for (const auto& c : p_.corner) {
            sum_r2 += c.r_B.x * c.r_B.x + c.r_B.y * c.r_B.y;
            sum_h2 += c.r_B.z * c.r_B.z;
        }
        const double I = p_.inertia_B_kg_m2.m[0][0], Iyy = p_.inertia_B_kg_m2.m[1][1],
                     Izz = p_.inertia_B_kg_m2.m[2][2];
        const double rate_ratio = std::max({4.0 / p_.mass_kg, sum_r2 / Izz, sum_h2 / Iyy, sum_h2 / I});
        const double w_dt = std::sqrt(cfg.anchor.k_N_m * rate_ratio) * dt_;
        const double c_dt = cfg.anchor.c_N_s_m * rate_ratio * dt_;
        if (w_dt >= 0.5 || c_dt >= 0.5)
            throw std::invalid_argument("anchor too stiff for dt: omega*dt = " + std::to_string(w_dt) +
                                        ", c*dt/m = " + std::to_string(c_dt) + " (limit 0.5)");
    }
    state_ = design_pose_state();
    publish_snapshot();
}

VehicleState Vehicle::design_pose_state() const {
    VehicleState s;
    s.p_E = {0.0, 0.0, cfg_.ground_height_m + p_.cg_height_m};
    for (int i = 0; i < 4; ++i) s.contact[i] = true;
    return s;
}

void Vehicle::reset(const VehicleState& s) {
    state_ = s;
    substep_in_tick_ = 0;
    publish_snapshot();
}

void Vehicle::set_controls(const DriverInputs& in) {
    pending_controls_ = in;
    if (in.gear_up || in.gear_down) gear_events_pending_ = true;
}

void Vehicle::set_test_loads(const TestLoads& tl) { pending_loads_ = tl; }

void Vehicle::begin_tick() {
    // §2.3: zero-order hold for the N substeps of this tick.
    controls_ = pending_controls_;
    loads_ = pending_loads_;
    substep_in_tick_ = 0;
    // Anchor engagement: P_i,0 is the corner's horizontal position when the anchor is enabled.
    if (loads_.anchor_enabled && !state_.anchor_engaged) {
        const Mat3 R = to_matrix(state_.q_EB);
        for (int i = 0; i < 4; ++i) state_.anchor_ref_E[i] = state_.p_E + R * p_.corner[i].r_B;
        state_.anchor_engaged = true;
    } else if (!loads_.anchor_enabled) {
        state_.anchor_engaged = false;
    }
}

void Vehicle::step_substep() {
#ifndef NDEBUG
    std::string why;
    if (!fp_environment_ok(&why)) throw std::logic_error("FP environment check failed: " + why);
#endif
    // Edge events: delivered on the first substep of the tick, consumed once (stage 1: counted only).
    if (substep_in_tick_ == 0 && gear_events_pending_) {
        ++gear_events_consumed_;
        gear_events_pending_ = false;
    }
    VehicleState& s = state_;
    const double m = p_.mass_kg;
    const double zg = cfg_.ground_height_m;

    // 1. Rotation matrix body → earth.
    const Mat3 R = to_matrix(s.q_EB);

    // 2. Corner kinematics (fixed order FL, FR, RL, RR).
    std::array<Vec3, 4> P{}, vP{};
    std::array<double, 4> delta{}, delta_dot{};
    for (int i = 0; i < 4; ++i) {
        const Vec3& r = p_.corner[i].r_B;
        P[i] = s.p_E + R * r;
        vP[i] = s.v_E + R * cross(s.w_B, r);
        delta[i] = p_.corner[i].delta0_m + (zg - P[i].z);  // + = compressed
        delta_dot[i] = -vP[i].z;
    }

    // 3. Anti-roll bars, wheel-referred: A_L = k_ARB·(δ_L − δ_R), A_R = −A_L.
    std::array<double, 4> A{};
    A[FL] = p_.k_arb_front_N_m * (delta[FL] - delta[FR]);
    A[FR] = -A[FL];
    A[RL] = p_.k_arb_rear_N_m * (delta[RL] - delta[RR]);
    A[RR] = -A[RL];

    // 4.–5. Corner forces and assembly.
    Vec3 F_E{0.0, 0.0, -m * p_.gravity_m_s2};
    Vec3 M_B{};
    double p_nc = 0.0;
    const bool anchor = s.anchor_engaged;
    for (int i = 0; i < 4; ++i) {
        const CornerParams& c = p_.corner[i];
        double FN = 0.0;
        if (delta[i] > 0.0) {
            const double cd = delta_dot[i] > 0.0 ? c.c_bump_N_s_m : c.c_rebound_N_s_m;
            FN = std::max(0.0, corner_spring_force(c, delta[i]) + cd * delta_dot[i] + A[i]);
        }
        s.contact[i] = FN > 0.0;
        diag_.corner[i] = {delta[i], delta_dot[i], FN, s.contact[i]};
        // Power not stored in springs/ARB: Σ (f_k + A − F_N)·δ̇ (equals −c·δ̇² when not clipped).
        p_nc += (corner_spring_force(c, delta[i]) + A[i] - FN) * delta_dot[i];

        Vec3 Fi{0.0, 0.0, FN};
        if (anchor) {
            const double fx = -cfg_.anchor.k_N_m * (P[i].x - s.anchor_ref_E[i].x) - cfg_.anchor.c_N_s_m * vP[i].x;
            const double fy = -cfg_.anchor.k_N_m * (P[i].y - s.anchor_ref_E[i].y) - cfg_.anchor.c_N_s_m * vP[i].y;
            Fi.x += fx;
            Fi.y += fy;
            p_nc -= cfg_.anchor.c_N_s_m * (vP[i].x * vP[i].x + vP[i].y * vP[i].y);
        }
        F_E += Fi;
        M_B += cross(c.r_B, mul_transpose(R, Fi));  // r_i × (Rᵀ·F_i)
    }
    F_E += loads_.force_E_N;
    M_B += loads_.moment_B_N_m;

    diag_.force_E_N = F_E;
    diag_.moment_B_N_m = M_B;
    diag_.power_external_W = dot(loads_.force_E_N, s.v_E) + dot(loads_.moment_B_N_m, s.w_B);
    diag_.power_nonconservative_W = p_nc;
    diag_.test_loads_active = norm(loads_.force_E_N) > 0.0 || norm(loads_.moment_B_N_m) > 0.0;
    diag_.anchor_active = anchor;

    // 6. Velocities (semi-implicit Euler: forces from state k).
    s.v_E = s.v_E + (dt_ / m) * F_E;
    const Mat3& I = p_.inertia_B_kg_m2;
    const Vec3 gyro = cross(s.w_B, I * s.w_B);
    s.w_B = s.w_B + dt_ * (inv_inertia_ * (M_B - gyro));

    // 7. Positions with the NEW velocities; quaternion by the exponential map, then normalise.
    s.p_E = s.p_E + dt_ * s.v_E;
    s.q_EB = normalized(s.q_EB * exp_half_rotation(s.w_B, dt_));
    if (!(std::abs(norm(s.q_EB) - 1.0) < 1e-12))
        throw std::runtime_error("quaternion norm check failed after normalisation (§4.3)");

    // 8. Counter.
    ++s.step_count;
    ++substep_in_tick_;
}

void Vehicle::publish_snapshot() {
    Snapshot& sn = snapshot_;
    sn.step_count = state_.step_count;
    sn.time_s = static_cast<double>(state_.step_count) * dt_;  // §2.1: time = step_count × dt
    sn.p_E = state_.p_E;
    sn.q_EB = state_.q_EB;
    sn.v_E = state_.v_E;
    sn.w_B = state_.w_B;
    sn.euler = to_euler_zyx(to_matrix(state_.q_EB));
    sn.accel_E_m_s2 = (1.0 / p_.mass_kg) * diag_.force_E_N;
    sn.moment_B_N_m = diag_.moment_B_N_m;
    sn.corner = diag_.corner;
    sn.controls_applied = controls_;
    sn.test_loads_active = diag_.test_loads_active;
    sn.anchor_active = diag_.anchor_active;
}

double Vehicle::mechanical_energy(const VehicleState& s) const {
    const Mat3 R = to_matrix(s.q_EB);
    const Mat3& I = p_.inertia_B_kg_m2;
    double e = 0.5 * p_.mass_kg * dot(s.v_E, s.v_E) + 0.5 * dot(s.w_B, I * s.w_B);
    e += p_.mass_kg * p_.gravity_m_s2 * s.p_E.z;
    std::array<double, 4> delta{};
    for (int i = 0; i < 4; ++i) {
        const Vec3 P = s.p_E + R * p_.corner[i].r_B;
        delta[i] = p_.corner[i].delta0_m + (cfg_.ground_height_m - P.z);
        e += corner_spring_energy(p_.corner[i], delta[i]);
        if (s.anchor_engaged) {
            const double dx = P.x - s.anchor_ref_E[i].x, dy = P.y - s.anchor_ref_E[i].y;
            e += 0.5 * cfg_.anchor.k_N_m * (dx * dx + dy * dy);
        }
    }
    const double df = delta[FL] - delta[FR], dr = delta[RL] - delta[RR];
    e += 0.5 * p_.k_arb_front_N_m * df * df + 0.5 * p_.k_arb_rear_N_m * dr * dr;
    return e;
}

}  // namespace mx5
