// Brake torque capacity per wheel (docs/research/brakes.md §2): p = p_max·b (linear map, ASSUMED),
// T_b = μ_pad · p · A_eff · r_eff. Front: opposed caliper, A_eff = 2·Σ_one side πd²/4. Rear:
// floating single piston, A_eff = 2·πd²/4 (ASSUMED). No ABS/EBD (calibration UNKNOWN; KL-025).
// The torque is applied through the stick/slip pair in the wheel block.
#pragma once
#include <array>
#include <vector>

#include "mx5/parameter_db.hpp"

namespace mx5 {

struct BrakeParams {
    double gain_front_N_m_per_Pa = 0;  // K_b,f per wheel
    double gain_rear_N_m_per_Pa = 0;   // K_b,r per wheel
    double max_line_pressure_Pa = 0;   // p_max at full pedal
    std::vector<UsedParam> provenance;
};

// Per-wheel capacity (FL, FR, RL, RR) for brake input b ∈ [0, 1].
std::array<double, 4> brake_capacity(const BrakeParams& p, double brake_input);
// Front fraction of brake torque, β = K_f / (K_f + K_r) (brakes.md §2.4).
double brake_bias_front(const BrakeParams& p);

}  // namespace mx5
