// Engine torque model (docs/research/engine.md §3–6, ADR-027): full-load table interpolated with
// a monotone cubic (PCHIP), closed-throttle fit, linear part throttle, first-order throttle lag
// (exact discrete form), hard-cut limiter with hysteresis, stall threshold.
// Not modelled: idle controller (gain and authority are not in the database; KL-024).
#pragma once
#include <vector>

#include "mx5/parameter_db.hpp"

namespace mx5 {

struct EngineParams {
    std::vector<double> knot_speed_rad_s;   // strictly increasing
    std::vector<double> knot_torque_N_m;
    double limiter_speed_rad_s = 0;         // ω_lim
    double limiter_hysteresis_rad_s = 0;    // Δω_hyst
    double inertia_kg_m2 = 0;               // I_e
    double ct_c0_N_m = 0, ct_c1_N_m_s = 0, ct_c2_N_m_s2 = 0;  // T_ct = −(c0 + c1 ω + c2 ω²)
    double throttle_tau_s = 0;
    double stall_speed_rad_s = 0;
    std::vector<UsedParam> provenance;
};

struct EngineState {
    double throttle_eff = 0;  // u_th,eff after lag
    bool limiter_cut = false;
};

class Engine {
public:
    explicit Engine(const EngineParams& p);  // throws LoadError on a malformed table
    double wot_torque(double omega) const;              // T_WOT(ω); held flat outside the table
    double closed_throttle_torque(double omega) const;  // T_ct(ω) ≤ 0 for ω ≥ 0
    // E4/E6: T_ct + u·(T_WOT − T_ct), or T_ct while the limiter cuts.
    double torque(double omega, double throttle_eff, bool cut) const;
    // E5 exact discrete lag: u ← u + (u_pedal − u)(1 − e^{−dt/τ}).
    void update_throttle(EngineState& s, double pedal, double dt) const;
    // E6: cut_{k+1} = (ω ≥ ω_lim) OR (cut_k AND ω > ω_lim − Δω_hyst).
    void update_limiter(EngineState& s, double omega) const;
    bool below_stall(double omega) const { return omega < p_.stall_speed_rad_s; }
    const EngineParams& params() const { return p_; }

private:
    EngineParams p_;
    std::vector<double> slope_;  // PCHIP derivatives at the knots
};

}  // namespace mx5
