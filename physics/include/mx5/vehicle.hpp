// Stage-1 vehicle: 6-DOF rigid body on four massless corner spring–dampers over a flat ground
// plane (PHYSICS_MODEL §4.3). No tyre horizontal forces, no wheels, no drivetrain, no aero.
#pragma once
#include <array>
#include <cstdint>

#include "mx5/math.hpp"
#include "mx5/stage1_params.hpp"

namespace mx5 {

// §3.2: driver inputs after boundary B2 (ISO sign). Latched per tick; unused in stage 1.
struct DriverInputs {
    double steer_cmd = 0.0;  // [−1, 1], + = left
    double throttle = 0.0;   // [0, 1]
    double brake = 0.0;      // [0, 1]
    double clutch = 0.0;     // [0, 1], 1 = pressed
    bool gear_up = false;    // edge events, delivered on the first substep of the tick
    bool gear_down = false;
};

// Headless-only test inputs (ADR-028): never set by Godot. Held per tick like controls.
struct TestLoads {
    Vec3 force_E_N;          // F_ext_E, applied at the CG, earth frame
    Vec3 moment_B_N_m;       // M_ext_B, body frame
    bool anchor_enabled = false;
};

// Test-only horizontal anchor spring–damper per corner (ASSUMPTION; ω·dt < 0.5 enforced).
struct AnchorParams {
    double k_N_m = 0.0;
    double c_N_s_m = 0.0;
};

// Complete simulation state (§4.3 "State" plus the anchor reference, which is state once engaged).
struct VehicleState {
    std::int64_t step_count = 0;
    Vec3 p_E;                // CG position, m, E
    Quat q_EB;               // body → earth
    Vec3 v_E;                // CG velocity, m/s, E
    Vec3 w_B;                // angular velocity (p, q, r), rad/s, B
    std::array<bool, 4> contact{};          // diagnostic, recomputed every step
    bool anchor_engaged = false;
    std::array<Vec3, 4> anchor_ref_E{};     // P_i,0 (x, y used) when the anchor was engaged
};

struct CornerOutput {
    double delta_m = 0, delta_dot_m_s = 0, normal_force_N = 0;
    bool contact = false;
};

// Per-substep outputs computed from state k (forces) — used by telemetry and energy bookkeeping.
struct SubstepDiagnostics {
    Vec3 force_E_N;           // total force F_E at step k
    Vec3 moment_B_N_m;        // total moment M_B at step k
    std::array<CornerOutput, 4> corner{};
    double power_external_W = 0;       // F_ext·v + M_ext·ω (test loads)
    double power_nonconservative_W = 0;// corner dampers / clipping + anchor dampers (≤ 0 when passive)
    bool test_loads_active = false;
    bool anchor_active = false;
};

struct Snapshot {
    std::int64_t step_count = 0;
    double time_s = 0;
    Vec3 p_E;
    Quat q_EB;
    Vec3 v_E;
    Vec3 w_B;
    Euler euler;              // display only
    Vec3 accel_E_m_s2;        // F_E/m from the last substep
    Vec3 moment_B_N_m;
    std::array<CornerOutput, 4> corner{};
    DriverInputs controls_applied;
    bool test_loads_active = false;
    bool anchor_active = false;
};

struct SimConfig {
    int substep_rate_hz = 960;   // 1/dt (ASSUMPTION, §2.1; fallback 1920)
    int tick_rate_hz = 120;      // outer tick; N = substep_rate / tick_rate must be an integer
    double ground_height_m = 0;  // z_g, flat plane with normal +Z_E
    AnchorParams anchor;
};

class Vehicle {
public:
    // Throws std::invalid_argument if N·dt ≠ tick period or the anchor violates ω·dt < 0.5.
    Vehicle(const Stage1Params& params, const SimConfig& cfg);

    // State at the design pose: corners at ground level with δ = δ_0, at rest.
    VehicleState design_pose_state() const;
    void reset(const VehicleState& s);

    void set_controls(const DriverInputs& in);  // latched for the next tick
    void set_test_loads(const TestLoads& tl);   // latched for the next tick (headless only)

    // One outer tick: N substeps, then publish the snapshot. The optional observer is called after
    // every substep with the diagnostics of that substep (forces from state k) and the new state.
    template <class Observer>
    void step_tick(Observer&& obs) {
        begin_tick();
        for (int i = 0; i < substeps_; ++i) {
            step_substep();
            obs(diag_, state_);
        }
        publish_snapshot();
    }
    void step_tick() {
        step_tick([](const SubstepDiagnostics&, const VehicleState&) {});
    }

    const VehicleState& state() const { return state_; }
    const Snapshot& snapshot() const { return snapshot_; }
    const SubstepDiagnostics& last_diagnostics() const { return diag_; }
    const Stage1Params& params() const { return p_; }
    double dt() const { return dt_; }
    int substeps_per_tick() const { return substeps_; }
    std::int64_t gear_events_consumed() const { return gear_events_consumed_; }

    // Total mechanical energy of a state (J): kinetic + gravity + corner springs + ARB + anchor.
    double mechanical_energy(const VehicleState& s) const;

    // Lower-level entry points (tests). step_substep uses the latched inputs of the current tick.
    void begin_tick();
    void step_substep();
    void publish_snapshot();

private:
    Stage1Params p_;
    SimConfig cfg_;
    Mat3 inv_inertia_;
    double dt_;
    int substeps_;
    VehicleState state_;
    DriverInputs pending_controls_, controls_;
    TestLoads pending_loads_, loads_;
    bool gear_events_pending_ = false;
    int substep_in_tick_ = 0;
    std::int64_t gear_events_consumed_ = 0;
    SubstepDiagnostics diag_;
    Snapshot snapshot_;
};

}  // namespace mx5
