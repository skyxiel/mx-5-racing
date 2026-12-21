// SADEV 6-speed sequential + final drive + clutch relations (docs/research/drivetrain.md §3–5,
// ADR-023). Components only: ratio/efficiency maths, shift sequencing, dog engagement (D10/D11),
// clutch capacity and the stick/slip lock torque (D8). The coupled engine–rear-axle block of
// §2.2.1 is stage-2 vehicle work and not in this build.
#pragma once
#include <array>
#include <vector>

#include "mx5/parameter_db.hpp"

namespace mx5 {

struct DrivetrainParams {
    std::array<double, 6> gear_ratio{};     // i_g,n, from tooth counts (ADR-023 reading)
    double input_stage_ratio = 0;           // 22/19
    double final_drive_ratio = 0;           // i_fd
    std::array<double, 6> overall_ratio{};  // N_n = i_g,n · i_fd
    double eta_mesh = 0, eta_hypoid = 0;
    int meshes_per_gear = 2;                // reading A: every gear incl. 6th passes two meshes
    double shift_time_up_s = 0, shift_time_down_s = 0;
    double blip_band_rad_s = 0;
    double clutch_capacity_N_m = 0;
    std::vector<UsedParam> provenance;
};

double gear_efficiency(const DrivetrainParams& p);  // η = η_mesh^meshes · η_hyp (all gears)
// D3: carrier torque T_c = η^s · N_n · T_in, s = +1 for T_in ≥ 0 (drive), −1 (coast).
double carrier_torque(const DrivetrainParams& p, int gear, double T_in);

struct DogEngagement {
    double omega_m_after = 0;   // mean rear-wheel speed after
    double omega_e_after = 0;   // engine speed after (= N·Ω_m)
    double energy_loss_J = 0;   // D11, ≥ 0
};
// D10/D11: perfectly plastic engagement of engine side (I_E) and driveline (I_D) through ratio N.
DogEngagement dog_engage(double I_E, double I_D, double N, double omega_e, double omega_m);

// Clutch capacity T_cl,max(u_c) = (1 − c(u_c))·T_cap, c linear (ASSUMED).
double clutch_capacity(const DrivetrainParams& p, double clutch_pedal);

// Sequential gearbox state machine (§5.1): N below 1st, one gear per event, path open and
// ignition cut during the shift; engagement after ceil(t_shift/dt) substeps.
class Gearbox {
public:
    enum class Phase { Engaged, Shifting };
    Gearbox(const DrivetrainParams& p, double dt) : p_(p), dt_(dt) {}
    void request_up();
    void request_down();
    // Advance one substep. Returns true on the substep the new gear engages.
    bool step();
    int gear() const { return gear_; }            // 0 = neutral, 1..6
    int target() const { return target_; }
    Phase phase() const { return phase_; }
    bool path_open() const { return phase_ == Phase::Shifting || gear_ == 0; }
    bool ignition_cut() const { return phase_ == Phase::Shifting && upshift_; }
    double overall_ratio() const { return gear_ == 0 ? 0.0 : p_.overall_ratio[gear_ - 1]; }
    // Downshift auto-blip (bang-bang, ASSUMED): throttle 1 while ω_e < N_target·Ω_m − band.
    double blip_throttle(double omega_e, double omega_m) const;

private:
    const DrivetrainParams& p_;
    double dt_;
    int gear_ = 0, target_ = 0;
    Phase phase_ = Phase::Engaged;
    bool upshift_ = false;
    long long steps_left_ = 0;
    void start(int target, double t_shift, bool up);
};

}  // namespace mx5
