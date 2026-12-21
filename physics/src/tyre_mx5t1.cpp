#include "mx5/tyre_mx5t1.hpp"

#include <algorithm>
#include <cmath>
#include <string>

#include "mx5/units.hpp"

namespace mx5 {

namespace {
constexpr double kPi = units::kPi;

// smoothstep(0, e, x) = 3t² − 2t³ with t = clamp(x/e, 0, 1).
double smoothstep(double edge, double x) {
    if (edge <= 0) return x > 0 ? 1.0 : 0.0;
    double t = x / edge;
    t = std::clamp(t, 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}
}  // namespace

MFCoeffs mf_from_targets(double D, double K, double s_peak, double r) {
    MFCoeffs c;
    c.D = D;
    c.C = 2.0 - (2.0 / kPi) * std::asin(r);  // F(∞)/D = r  →  1 < C < 2
    c.B = K / (c.C * D);                      // dF/ds(0) = B·C·D = K
    const double Bs = c.B * s_peak;           // peak exactly at s_peak
    c.E = (Bs - std::tan(kPi / (2.0 * c.C))) / (Bs - std::atan(Bs));
    return c;
}

double mf_force(const MFCoeffs& c, double s) {
    const double Bs = c.B * s;
    const double phi = Bs - c.E * (Bs - std::atan(Bs));
    return c.D * std::sin(c.C * std::atan(phi));
}

double mf_slope(const MFCoeffs& c, double s) {
    const double Bs = c.B * s;
    const double phi = Bs - c.E * (Bs - std::atan(Bs));
    const double dphi = c.B - c.E * (c.B - c.B / (1.0 + Bs * Bs));
    return c.D * std::cos(c.C * std::atan(phi)) * c.C / (1.0 + phi * phi) * dphi;
}

TyreMX5T1::TyreMX5T1(const TyreParams& p) : p_(p) {
    std::vector<std::string> bad;
    if (!(p.r_x > 0 && p.r_x < 1)) bad.push_back("tyre.sliding_ratio_x must be in (0, 1)");
    if (!(p.r_y > 0 && p.r_y < 1)) bad.push_back("tyre.sliding_ratio_y must be in (0, 1)");
    if (!(p.load_nominal_N > 0 && p.load_clamp_N > 0)) bad.push_back("tyre loads must be > 0");
    if (!(p.sigma_kappa_m > 0 && p.sigma_alpha_m > 0)) bad.push_back("relaxation lengths must be > 0");
    if (!(p.kappa_peak > 0 && p.alpha_peak_rad > 0)) bad.push_back("slip at peak must be > 0");
    if (!bad.empty()) throw LoadError(bad);
    // tyres.md §4.4: reject (never clamp) a set whose curve loses its single peak (E ≥ 1), over the
    // whole load range the model can see.
    for (int i = 1; i <= 200; ++i) {
        const double FN = p.load_clamp_N * i / 200.0;
        const MFCoeffs cx = coeffs_x(FN), cy = coeffs_y(FN, 0.0);
        if (!(cx.D > 0 && cy.D > 0)) bad.push_back("peak friction becomes <= 0 at F_N = " + std::to_string(FN) + " N");
        if (!(cx.E < 1)) bad.push_back("longitudinal E >= 1 at F_N = " + std::to_string(FN) + " N");
        if (!(cy.E < 1)) bad.push_back("lateral E >= 1 at F_N = " + std::to_string(FN) + " N");
        if (!bad.empty()) throw LoadError(bad);
    }
}

double TyreMX5T1::Kx(double FN) const {
    const double dfz = (FN - p_.load_nominal_N) / p_.load_nominal_N;
    return FN * p_.k_x0 * (1.0 + p_.p_Kx * dfz);
}

double TyreMX5T1::Ky(double FN) const {
    return p_.k_y0 * p_.load_nominal_N * std::sin(2.0 * std::atan(FN / (p_.p_Ky * p_.load_nominal_N)));
}

MFCoeffs TyreMX5T1::coeffs_x(double FN) const {
    const double dfz = (FN - p_.load_nominal_N) / p_.load_nominal_N;
    const double mu = p_.mu_x0 * (1.0 + p_.p_mu_x * dfz);
    return mf_from_targets(mu * FN, Kx(FN), p_.kappa_peak, p_.r_x);
}

MFCoeffs TyreMX5T1::coeffs_y(double FN, double gamma) const {
    const double dfz = (FN - p_.load_nominal_N) / p_.load_nominal_N;
    const double mu = p_.mu_y0 * (1.0 + p_.p_mu_y * dfz) * (1.0 - p_.p_gamma * gamma * gamma);
    return mf_from_targets(mu * FN, Ky(FN), std::tan(p_.alpha_peak_rad), p_.r_y);
}

TyreOutputs TyreMX5T1::evaluate(const TyreInputs& in) const {
    TyreOutputs out;
    double FN = in.normal_load_N;
    if (!(FN > 0.0)) {  // §4.10: airborne → no forces; relaxation states decay on their own
        out.airborne = true;
        return out;
    }
    if (FN > p_.load_clamp_N) {
        FN = p_.load_clamp_N;
        out.load_clamped = true;
    }
    const double Re = p_.radius_effective_m;
    const double gamma = in.inclination_rad;
    const MFCoeffs cx = coeffs_x(FN), cy = coeffs_y(FN, gamma);
    const double Kx_ = Kx(FN), Ky_ = Ky(FN);
    const double Cg = p_.c_gamma0 * FN;  // C_γ (N/rad)
    const double km = p_.kappa_peak, qm = std::tan(p_.alpha_peak_rad);

    // §4.5 combined slip with the lagged slips.
    const double sx = in.kappa_lag / km, sy = in.q_lag / qm;
    const double s = std::sqrt(sx * sx + sy * sy);
    double Fx, Fy, dFx_dk, dFx_dq, dFy_dk, dFy_dq;
    if (s < 1e-9) {
        Fx = Kx_ * in.kappa_lag;
        Fy = Ky_ * in.q_lag - Cg * gamma;
        dFx_dk = Kx_;
        dFy_dq = Ky_;
        dFx_dq = dFy_dk = 0.0;
    } else {
        const double Gx = mf_force(cx, s * km), Gy = mf_force(cy, s * qm);
        const double dGx = km * mf_slope(cx, s * km), dGy = qm * mf_slope(cy, s * qm);
        const double g = std::max(0.0, 1.0 - s);
        const double dg = s < 1.0 ? -1.0 : 0.0;
        const double s3 = s * s * s;
        Fx = Gx * sx / s;
        Fy = Gy * sy / s - Cg * gamma * g;
        dFx_dk = dGx * (sx / (s * km)) * (sx / s) + Gx * sy * sy / (km * s3);
        dFx_dq = dGx * (sy / (s * qm)) * (sx / s) - Gx * sx * sy / (qm * s3);
        dFy_dq = dGy * (sy / (s * qm)) * (sy / s) + Gy * sx * sx / (qm * s3) - Cg * gamma * dg * sy / (s * qm);
        dFy_dk = dGy * (sx / (s * km)) * (sy / s) - Gy * sx * sy / (km * s3) - Cg * gamma * dg * sx / (s * km);
    }

    // §4.7 numerical low-speed damping (documented calibration, not tyre physics).
    const double w = 1.0 - smoothstep(p_.v_low_m_s, std::abs(in.v_cx_m_s));
    double dFx_dw = 0.0;
    if (w > 0.0 && in.wheel_inertia_kg_m2 > 0.0) {
        const double Vsx = in.v_cx_m_s - in.omega_rad_s * Re;
        const double wn = Re * std::sqrt(Kx_ / (p_.sigma_kappa_m * in.wheel_inertia_kg_m2));
        const double c_x = 2.0 * p_.zeta_low_speed * wn * in.wheel_inertia_kg_m2 / (Re * Re);
        Fx += -c_x * Vsx * w;
        dFx_dw = c_x * Re * w;
        if (in.corner_mass_kg > 0.0) {
            const double wny = std::sqrt(Ky_ / (p_.sigma_alpha_m * in.corner_mass_kg));
            const double c_y = 2.0 * p_.zeta_low_speed * wny * in.corner_mass_kg;
            Fy += -c_y * in.v_cy_m_s * w;
        }
    }
    // Total force bounded by max(μx, μy)·F_N (§4.5 envelope, §4.7 scale-back). The slopes are
    // scaled by the same factor; the derivative of the factor itself is neglected (ASSUMPTION).
    const double Fmax = std::max(cx.D, cy.D);
    const double Fmag = std::sqrt(Fx * Fx + Fy * Fy);
    if (Fmag > Fmax) {
        const double lam = Fmax / Fmag;
        Fx *= lam;
        Fy *= lam;
        dFx_dk *= lam;
        dFx_dq *= lam;
        dFy_dk *= lam;
        dFy_dq *= lam;
        dFx_dw *= lam;
        out.saturated = true;
    }

    // §4.6 aligning moment, brush trail.
    const double a_half = FN / (2.0 * p_.contact_pressure_Pa * p_.width_m);
    const double t0 = a_half / 3.0;
    const double tan_alpha_sl = 3.0 * cy.D / Ky_;  // tan(atan(3μF_N/K_y))
    const double trail = t0 * std::max(0.0, 1.0 - std::abs(in.q_lag) / tan_alpha_sl);

    // §4.8 rolling resistance; lever = R_e (loaded radius needs k_z, UNKNOWN: KL-023).
    const double th = std::tanh(in.omega_rad_s * Re / p_.v_rr_m_s);
    out.My_N_m = -p_.f_rr * FN * Re * th;
    out.dMy_domega = -p_.f_rr * FN * Re * (1.0 - th * th) * Re / p_.v_rr_m_s;

    out.Fx_N = Fx;
    out.Fy_N = Fy;
    out.Mz_N_m = -trail * Fy;
    out.dFx_dkappa = dFx_dk;
    out.dFx_dq = dFx_dq;
    out.dFy_dkappa = dFy_dk;
    out.dFy_dq = dFy_dq;
    out.dFx_domega = dFx_dw;
    return out;
}

}  // namespace mx5
