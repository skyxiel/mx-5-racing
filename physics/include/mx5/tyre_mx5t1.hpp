// Tyre model MX5-T1 (docs/research/tyres.md §4; ADR-027): simplified Magic Formula built from
// physical targets, normalised-slip combined slip, brush-trail M_z, relaxation states κ′, q′,
// numerical low-speed damping. Evaluated with the lagged slips (never with steady-state κ, α).
// Component only: not yet coupled to the stage-1 body (§4.3 has no tyre forces).
#pragma once
#include <cmath>
#include <string>
#include <vector>

#include "mx5/parameter_db.hpp"

namespace mx5 {

struct TyreParams {
    double load_nominal_N = 0;          // F_N0
    double load_clamp_N = 0;            // F_N,max,model
    double mu_x0 = 0, mu_y0 = 0;        // peak μ at F_N0
    double p_mu_x = 0, p_mu_y = 0;      // load sensitivity of μ
    double k_x0 = 0;                    // normalised slip stiffness K_x / F_N (–)
    double k_y0 = 0;                    // normalised cornering stiffness (1/rad)
    double p_Ky = 0;                    // F_N/F_N0 at max cornering stiffness
    double p_Kx = 0;                    // load factor of K_x
    double kappa_peak = 0;              // κ_m
    double alpha_peak_rad = 0;          // α_m
    double r_x = 0, r_y = 0;            // sliding ratio F(∞)/D
    double p_gamma = 0;                 // camber μ loss (1/rad²)
    double c_gamma0 = 0;                // camber stiffness / F_N (1/rad)
    double sigma_kappa_m = 0, sigma_alpha_m = 0;
    double v_low_m_s = 0;               // low-speed damping blend speed
    double zeta_low_speed = 0;
    double v_rr_m_s = 0;                // rolling-resistance smoothing speed
    double f_rr = 0;                    // rolling-resistance coefficient
    double radius_unloaded_m = 0, radius_effective_m = 0;
    double width_m = 0;
    double contact_pressure_Pa = 0;
    std::vector<UsedParam> provenance;
};

// Pure-slip MF coefficients for one direction (tyres.md §4.4).
struct MFCoeffs {
    double B = 0, C = 0, D = 0, E = 0;
};
// Builds B, C, D, E from D = μF_N, slope K at zero slip, slip at peak s_m and sliding ratio r.
MFCoeffs mf_from_targets(double D, double K, double s_peak, double r);
double mf_force(const MFCoeffs& c, double s);        // F₀(s)
double mf_slope(const MFCoeffs& c, double s);        // dF₀/ds

struct TyreInputs {
    double kappa_lag = 0;      // κ′
    double q_lag = 0;          // q′ = lagged tan α
    double normal_load_N = 0;  // F_N ≥ 0
    double inclination_rad = 0;// γ (+ top leans right)
    double v_cx_m_s = 0, v_cy_m_s = 0;  // contact-point velocity in W
    double omega_rad_s = 0;    // wheel spin Ω
    double wheel_inertia_kg_m2 = 0;     // I_w (for the low-speed damping coefficient)
    double corner_mass_kg = 0;          // m_c (for the lateral low-speed damping)
};

struct TyreOutputs {
    double Fx_N = 0, Fy_N = 0, Mz_N_m = 0, My_N_m = 0;  // on the wheel, W frame
    // Analytic slopes for the implicit wheel block (§2.2.1).
    double dFx_dkappa = 0, dFx_dq = 0, dFy_dkappa = 0, dFy_dq = 0;
    double dFx_domega = 0;   // from the low-speed damping (V_sx = V_cx − Ω R_e)
    double dMy_domega = 0;
    bool load_clamped = false;   // F_N above F_N,max,model (flagged, never silent)
    bool saturated = false;      // MF + damping vector scaled back to max(μx, μy)·F_N
    bool airborne = false;
};

// Steady-state slip definitions (PHYSICS_MODEL §1.4): telemetry and test oracles only, never tyre
// inputs (they divide by |v_cx|).
inline double steady_state_kappa(double omega, double Re, double v_cx) { return (omega * Re - v_cx) / std::abs(v_cx); }
inline double steady_state_alpha(double v_cx, double v_cy) { return std::atan2(-v_cy, std::abs(v_cx)); }

class TyreMX5T1 {
public:
    explicit TyreMX5T1(const TyreParams& p);  // throws LoadError if the targets give E ≥ 1, r ∉ (0,1)
    TyreOutputs evaluate(const TyreInputs& in) const;
    const TyreParams& params() const { return p_; }
    // Load-dependent coefficients (exposed for tests).
    MFCoeffs coeffs_x(double FN) const;
    MFCoeffs coeffs_y(double FN, double gamma) const;
    double Kx(double FN) const;
    double Ky(double FN) const;

private:
    TyreParams p_;
};

}  // namespace mx5
