#include "mx5/wheel_block.hpp"

#include <cmath>

namespace mx5 {

double solve_fixed_order(int n, double A[7][7], double b[7], double x[7]) {
    double min_pivot = 1e300;
    for (int k = 0; k < n; ++k) {
        const double piv = A[k][k];
        min_pivot = std::fmin(min_pivot, std::fabs(piv));
        for (int i = k + 1; i < n; ++i) {
            const double f = A[i][k] / piv;
            for (int j = k; j < n; ++j) A[i][j] -= f * A[k][j];
            b[i] -= f * b[k];
        }
    }
    for (int i = n - 1; i >= 0; --i) {
        double acc = b[i];
        for (int j = i + 1; j < n; ++j) acc -= A[i][j] * x[j];
        x[i] = acc / A[i][i];
    }
    return min_pivot;
}

namespace {
double sgn(double x) { return x > 0 ? 1.0 : (x < 0 ? -1.0 : 0.0); }
}  // namespace

WheelBlockStepInfo WheelBlock::step(WheelBlockState& s, const WheelBlockInputs& in, double dt) const {
    WheelBlockStepInfo info;
    const TyreParams& tp = tyre_.params();
    const double Re = tp.radius_effective_m;
    const double I = p_.inertia_kg_m2;
    const double Vabs = std::fabs(in.v_cx_m_s);

    TyreInputs ti;
    ti.kappa_lag = s.kappa_lag;
    ti.q_lag = s.q_lag;
    ti.normal_load_N = in.normal_load_N;
    ti.inclination_rad = in.inclination_rad;
    ti.v_cx_m_s = in.v_cx_m_s;
    ti.v_cy_m_s = in.v_cy_m_s;
    ti.omega_rad_s = s.omega_rad_s;
    ti.wheel_inertia_kg_m2 = I;
    ti.corner_mass_kg = p_.corner_mass_kg;
    const TyreOutputs t = tyre_.evaluate(ti);  // one tyre evaluation per step
    info.tyre = t;

    // Right-hand side without the brake, states (Ω, κ′, q′):
    //   I dΩ/dt = T_d − R_e F_x + M_y (+ brake)
    //   σ_κ dκ′/dt = Ω R_e − V_cx − |V_cx| κ′        (tyres.md §4.7)
    //   σ_α dq′/dt = −V_cy − |V_cx| q′
    double f[3] = {(in.drive_torque_N_m - Re * t.Fx_N + t.My_N_m) / I,
                   (s.omega_rad_s * Re - in.v_cx_m_s - Vabs * s.kappa_lag) / tp.sigma_kappa_m,
                   (-in.v_cy_m_s - Vabs * s.q_lag) / tp.sigma_alpha_m};
    double J[3][3] = {{(-Re * t.dFx_domega + t.dMy_domega) / I, -Re * t.dFx_dkappa / I, -Re * t.dFx_dq / I},
                      {Re / tp.sigma_kappa_m, -Vabs / tp.sigma_kappa_m, 0.0},
                      {0.0, 0.0, -Vabs / tp.sigma_alpha_m}};

    auto build = [&](double A[7][7]) {
        for (int i = 0; i < 3; ++i)
            for (int j = 0; j < 3; ++j) A[i][j] = (i == j ? 1.0 : 0.0) - dt * J[i][j];
    };
    // Δs for a right-hand side vector r: (I − dt J) Δs = dt r. Returns min pivot.
    auto solve = [&](const double r[3], double out[3]) {
        double A[7][7] = {}, b[7] = {}, x[7] = {};
        build(A);
        for (int i = 0; i < 3; ++i) b[i] = dt * r[i];
        const double mp = solve_fixed_order(3, A, b, x);
        for (int i = 0; i < 3; ++i) out[i] = x[i];
        return mp;
    };

    // Pivot guard: test the matrix once; past the force peak, zero the positive (destabilising)
    // tyre-slope terms of the Ω row and count it (§2.2.1 item 1).
    {
        double A[7][7] = {}, b[7] = {0, 0, 0}, x[7] = {};
        build(A);
        const double mp = solve_fixed_order(3, A, b, x);
        if (mp < p_.pivot_epsilon) {
            for (int j = 0; j < 3; ++j)
                if (J[0][j] > 0.0) J[0][j] = 0.0;
            ++s.pivot_guard_count;
            info.pivot_guard_fired = true;
        }
    }

    // Brake as stick/slip pair between wheel and upright (§2.2.1 item 2). The system is linear in
    // the friction torque τ: Δs = Δs0 + τ·Δs1, with Δs1 the response to a unit torque on Ω.
    double d0[3], d1[3];
    solve(f, d0);
    const double unit[3] = {1.0 / I, 0.0, 0.0};
    solve(unit, d1);
    const double Tb = in.brake_capacity_N_m;
    // τ that makes Ω_{k+1} = 0 this step (T_stop).
    const double tau_stop = (-s.omega_rad_s - d0[0]) / d1[0];

    double tau = 0.0;
    if (Tb <= 0.0) {
        tau = 0.0;
        s.brake = FrictionState::Slipping;
    } else if (s.brake == FrictionState::Stuck || s.omega_rad_s == 0.0) {
        if (std::fabs(tau_stop) <= Tb) {
            tau = tau_stop;
            s.brake = FrictionState::Stuck;
        } else {  // breaks away: kinetic friction opposes the motion the other torques cause
            tau = Tb * sgn(tau_stop);
            s.brake = FrictionState::Slipping;
        }
    } else {
        tau = -Tb * sgn(s.omega_rad_s);
        const double omega_new = s.omega_rad_s + d0[0] + tau * d1[0];
        if (sgn(omega_new) != sgn(s.omega_rad_s) && std::fabs(tau_stop) <= Tb) {
            tau = tau_stop;  // reached Δω = 0 within capacity: stick exactly
            s.brake = FrictionState::Stuck;
        }
    }
    const double dOmega = d0[0] + tau * d1[0];
    s.omega_rad_s = (s.brake == FrictionState::Stuck) ? 0.0 : s.omega_rad_s + dOmega;
    s.kappa_lag += d0[1] + tau * d1[1];
    s.q_lag += d0[2] + tau * d1[2];
    info.brake_torque_N_m = tau;
    return info;
}

}  // namespace mx5
