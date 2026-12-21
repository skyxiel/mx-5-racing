#include "mx5/engine.hpp"

#include <algorithm>
#include <cmath>
#include <string>

namespace mx5 {

Engine::Engine(const EngineParams& p) : p_(p) {
    const auto& x = p_.knot_speed_rad_s;
    const auto& y = p_.knot_torque_N_m;
    const std::size_t n = x.size();
    if (n < 2 || y.size() != n) throw LoadError({"engine torque table needs >= 2 knots"});
    for (std::size_t i = 1; i < n; ++i)
        if (!(x[i] > x[i - 1])) throw LoadError({"engine torque table speeds must be strictly increasing"});
    if (!(p_.throttle_tau_s > 0 && p_.inertia_kg_m2 > 0 && p_.limiter_speed_rad_s > 0))
        throw LoadError({"engine throttle time constant, inertia and limiter speed must be > 0"});
    // Fritsch–Carlson monotone cubic (PCHIP) knot slopes (engine.md §3.2 recommends PCHIP).
    std::vector<double> h(n - 1), d(n - 1);
    for (std::size_t i = 0; i + 1 < n; ++i) {
        h[i] = x[i + 1] - x[i];
        d[i] = (y[i + 1] - y[i]) / h[i];
    }
    slope_.assign(n, 0.0);
    slope_[0] = d[0];
    slope_[n - 1] = d[n - 2];
    for (std::size_t i = 1; i + 1 < n; ++i) {
        if (d[i - 1] * d[i] <= 0.0) {
            slope_[i] = 0.0;
        } else {  // weighted harmonic mean
            const double w1 = 2.0 * h[i] + h[i - 1], w2 = h[i] + 2.0 * h[i - 1];
            slope_[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i]);
        }
    }
    // End slopes limited to keep monotonicity (Fritsch–Carlson end condition).
    for (std::size_t e : {std::size_t{0}, n - 1}) {
        const double de = d[e == 0 ? 0 : n - 2];
        if (slope_[e] * de <= 0) slope_[e] = 0;
        else if (std::fabs(slope_[e]) > 3.0 * std::fabs(de)) slope_[e] = 3.0 * de;
    }
}

double Engine::wot_torque(double w) const {
    const auto& x = p_.knot_speed_rad_s;
    const auto& y = p_.knot_torque_N_m;
    if (w <= x.front()) return y.front();  // held flat outside the table (ASSUMPTION, KL-024)
    if (w >= x.back()) return y.back();
    const std::size_t i = static_cast<std::size_t>(std::upper_bound(x.begin(), x.end(), w) - x.begin()) - 1;
    const double h = x[i + 1] - x[i];
    const double t = (w - x[i]) / h;
    const double t2 = t * t, t3 = t2 * t;
    const double h00 = 2 * t3 - 3 * t2 + 1, h10 = t3 - 2 * t2 + t, h01 = -2 * t3 + 3 * t2, h11 = t3 - t2;
    return h00 * y[i] + h10 * h * slope_[i] + h01 * y[i + 1] + h11 * h * slope_[i + 1];
}

double Engine::closed_throttle_torque(double w) const {
    return -(p_.ct_c0_N_m + p_.ct_c1_N_m_s * w + p_.ct_c2_N_m_s2 * w * w);
}

double Engine::torque(double w, double u, bool cut) const {
    const double tct = closed_throttle_torque(w);
    if (cut) return tct;
    u = std::clamp(u, 0.0, 1.0);
    return tct + u * (wot_torque(w) - tct);  // g(u) = u, ASSUMED linear map
}

void Engine::update_throttle(EngineState& s, double pedal, double dt) const {
    pedal = std::clamp(pedal, 0.0, 1.0);
    s.throttle_eff += (pedal - s.throttle_eff) * (1.0 - std::exp(-dt / p_.throttle_tau_s));
}

void Engine::update_limiter(EngineState& s, double w) const {
    s.limiter_cut = (w >= p_.limiter_speed_rad_s) ||
                    (s.limiter_cut && w > p_.limiter_speed_rad_s - p_.limiter_hysteresis_rad_s);
}

}  // namespace mx5
