// One undriven-wheel block of PHYSICS_MODEL §2.2.1 item 1: wheel spin Ω with the lagged slips
// (κ′, q′), linearly implicit Euler, pivot guard, and the brake as a stick/slip friction pair
// (item 2). Inputs from outside the block (contact velocity, F_N, drive torque) are held at step k.
// Component only: the stage-2 vehicle integration (driven-axle block with differential, LSD and
// clutch) is not part of this build.
#pragma once
#include <array>
#include <cstdint>

#include "mx5/tyre_mx5t1.hpp"

namespace mx5 {

enum class FrictionState { Slipping, Stuck };

struct WheelBlockParams {
    double inertia_kg_m2 = 0;          // I_w (UNKNOWN in the database: test value needed)
    double corner_mass_kg = 0;         // m_c for the lateral low-speed damping
    double pivot_epsilon = 0.1;        // ε_pivot, numerical ASSUMPTION (§2.2.1 item 1)
};

struct WheelBlockState {
    double omega_rad_s = 0;
    double kappa_lag = 0;
    double q_lag = 0;
    FrictionState brake = FrictionState::Slipping;
    std::int64_t pivot_guard_count = 0;  // implicit_pivot_guard counter
};

struct WheelBlockInputs {
    double v_cx_m_s = 0, v_cy_m_s = 0;  // contact-point velocity in W, step k
    double normal_load_N = 0;
    double inclination_rad = 0;
    double drive_torque_N_m = 0;        // from the differential (0 for a front wheel)
    double brake_capacity_N_m = 0;      // T_b ≥ 0 (static = kinetic capacity)
};

struct WheelBlockStepInfo {
    TyreOutputs tyre;                   // tyre output at step k (what the body would receive)
    double brake_torque_N_m = 0;        // friction torque actually applied on the wheel
    bool pivot_guard_fired = false;
};

class WheelBlock {
public:
    WheelBlock(const TyreMX5T1& tyre, const WheelBlockParams& p) : tyre_(tyre), p_(p) {}
    // Advances the block by dt. Returns the step-k tyre output and brake torque.
    WheelBlockStepInfo step(WheelBlockState& s, const WheelBlockInputs& in, double dt) const;
    const WheelBlockParams& params() const { return p_; }

private:
    const TyreMX5T1& tyre_;
    WheelBlockParams p_;
};

// Solves A·x = b for n ≤ 7 by fixed-order Gaussian elimination (no pivoting: fixed operation order
// for determinism). Returns the smallest |pivot| encountered.
double solve_fixed_order(int n, double A[7][7], double b[7], double x[7]);

}  // namespace mx5
