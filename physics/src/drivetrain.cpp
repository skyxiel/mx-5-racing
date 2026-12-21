#include "mx5/drivetrain.hpp"

#include <algorithm>
#include <cmath>

namespace mx5 {

double gear_efficiency(const DrivetrainParams& p) {
    double eta = p.eta_hypoid;
    for (int i = 0; i < p.meshes_per_gear; ++i) eta *= p.eta_mesh;
    return eta;
}

double carrier_torque(const DrivetrainParams& p, int gear, double T_in) {
    if (gear < 1 || gear > 6) return 0.0;
    const double eta = gear_efficiency(p);
    const double N = p.overall_ratio[gear - 1];
    return (T_in >= 0.0 ? eta : 1.0 / eta) * N * T_in;
}

DogEngagement dog_engage(double I_E, double I_D, double N, double we, double wm) {
    DogEngagement r;
    r.omega_m_after = (I_D * wm + N * I_E * we) / (I_D + N * N * I_E);
    r.omega_e_after = N * r.omega_m_after;
    const double slip = we - N * wm;
    r.energy_loss_J = 0.5 * (I_E * I_D / (I_D + N * N * I_E)) * slip * slip;
    return r;
}

double clutch_capacity(const DrivetrainParams& p, double u) {
    u = std::clamp(u, 0.0, 1.0);
    return (1.0 - u) * p.clutch_capacity_N_m;
}

void Gearbox::start(int target, double t_shift, bool up) {
    target_ = target;
    upshift_ = up;
    phase_ = Phase::Shifting;
    steps_left_ = static_cast<long long>(std::ceil(t_shift / dt_ - 1e-9));
    if (steps_left_ < 1) steps_left_ = 1;
}

void Gearbox::request_up() {
    if (phase_ == Phase::Shifting || gear_ >= 6) return;
    start(gear_ + 1, p_.shift_time_up_s, true);
}

void Gearbox::request_down() {
    if (phase_ == Phase::Shifting || gear_ <= 0) return;
    start(gear_ - 1, p_.shift_time_down_s, false);
}

bool Gearbox::step() {
    if (phase_ != Phase::Shifting) return false;
    if (--steps_left_ > 0) return false;
    gear_ = target_;
    phase_ = Phase::Engaged;
    return true;
}

double Gearbox::blip_throttle(double omega_e, double omega_m) const {
    if (phase_ != Phase::Shifting || upshift_ || target_ == 0) return 0.0;
    const double target_speed = p_.overall_ratio[target_ - 1] * omega_m;
    return omega_e < target_speed - p_.blip_band_rad_s ? 1.0 : 0.0;
}

}  // namespace mx5
