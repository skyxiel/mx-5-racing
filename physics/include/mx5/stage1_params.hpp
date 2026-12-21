// Stage-1 parameters (PHYSICS_MODEL §4.3 "Parameters"), SI after B1 conversion.
#pragma once
#include <array>
#include <vector>

#include "mx5/math.hpp"
#include "mx5/parameter_db.hpp"

namespace mx5 {

enum Corner { FL = 0, FR = 1, RL = 2, RR = 3 };  // fixed order (§1.3.1)

struct CornerParams {
    Vec3 r_B;                 // corner point in body frame, m (z = −h_cg: ground level at design pose)
    double k_wheel_N_m;       // wheel-referred main-spring rate k_s·MR² (rigid tyre, suspension.md §4.2)
    double bump_onset_m;      // compression where the bump stop starts: δ_0 + gap
    double k_bump_N_m;        // bump-stop rate, linear (n = 1 dev placeholder)
    double c_bump_N_s_m;      // corner damping in compression (δ̇ > 0)
    double c_rebound_N_s_m;   // corner damping in extension
    double delta0_m;          // compression at the design pose (derived: f_k(δ_0) = static load)
    double static_load_N;     // static corner load used to derive δ_0 (also the T-VD-1 oracle)
};

struct Stage1Params {
    double mass_kg = 0;
    Mat3 inertia_B_kg_m2;     // about the CG, body axes
    double gravity_m_s2 = units::kStandardGravity_m_s2;
    std::array<CornerParams, 4> corner{};
    double k_arb_front_N_m = 0;  // wheel-referred, = K_phi,ARB / t² (suspension.md §3.4)
    double k_arb_rear_N_m = 0;
    // Geometry kept for oracles and reports.
    double wheelbase_m = 0, a_m = 0, b_m = 0, track_front_m = 0, track_rear_m = 0, cg_height_m = 0,
           cg_lateral_m = 0;
    std::vector<UsedParam> provenance;
};

// Corner spring force f_k(δ) (N vs m): 0 for δ ≤ 0, linear main spring, linear bump stop beyond
// the onset; continuous everywhere (§4.3). No helper-spring segment (rate UNKNOWN; KL-020).
double corner_spring_force(const CornerParams& c, double delta_m);
// Its potential energy U(δ) = ∫0^δ f_k (J), for energy tests.
double corner_spring_energy(const CornerParams& c, double delta_m);

// Builds stage-1 parameters from the database plus scenario test values.
// Throws LoadError listing every missing / UNKNOWN / invalid value.
Stage1Params load_stage1_params(const ParameterDb& db, const TestValues& tv);

}  // namespace mx5
