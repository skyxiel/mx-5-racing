// Gearbox / final drive (drivetrain.md §9): T-DT-1, T-DT-2, T-DT-4, T-DT-5 (timing), T-DT-6.
#include <gtest/gtest.h>

#include <cmath>

#include "mx5/component_params.hpp"
#include "test_helpers.hpp"

using namespace mx5;

namespace {
const DrivetrainParams& dp() {
    static const DrivetrainParams p = load_drivetrain_params(mx5test::db(), {});
    return p;
}
}  // namespace

// T-DT-1: ratios from tooth counts, exact.
TEST(Drivetrain, TDt1Ratios) {
    const int teeth[6][2] = {{14, 29}, {17, 27}, {21, 27}, {21, 23}, {25, 24}, {22, 19}};
    for (int n = 0; n < 6; ++n) {
        const double expect = double(teeth[n][1]) / teeth[n][0] * (22.0 / 19.0);
        EXPECT_NEAR(dp().gear_ratio[n], expect, 1e-12);
        EXPECT_NEAR(dp().overall_ratio[n], expect * 3.455, 1e-12);
    }
    EXPECT_NEAR(dp().gear_ratio[5], 1.0, 1e-12);
    EXPECT_NEAR(gear_efficiency(dp()), 0.98 * 0.98 * 0.96, 1e-15);
}

// T-DT-2: speed per gear at the limiter with R_e fixed at 0.300 m (ADR-023 director check).
TEST(Drivetrain, TDt2SpeedAtLimiter) {
    const double w = 7500 * units::kRpm_to_rad_s, R = 0.300;
    // drivetrain.md §2.1 column A (0.1 km/h resolution); pass < 0.1 %. (ADR-023 lists 245 km/h for
    // 6th; the formula gives 245.5, so that list truncates rather than rounds.)
    const double kmh_expected[6] = {102.4, 133.5, 164.9, 193.6, 220.9, 245.5};
    for (int n = 0; n < 6; ++n) {
        const double v_kmh = w / dp().overall_ratio[n] * R / units::kKmh_to_m_s;
        EXPECT_NEAR(v_kmh, kmh_expected[n], 1e-3 * kmh_expected[n]) << "gear " << n + 1;
    }
}

// T-DT-4: power balance, drive and coast: P_wheel = η^s · P_engine.
TEST(Drivetrain, TDt4PowerBalance) {
    const double eta = gear_efficiency(dp());
    for (int g = 1; g <= 6; ++g)
        for (double Tin : {150.0, -30.0}) {
            const double we = 500.0, wc = we / dp().overall_ratio[g - 1];
            const double Pin = Tin * we, Pout = carrier_torque(dp(), g, Tin) * wc;
            const double expect = Tin >= 0 ? eta * Pin : Pin / eta;
            EXPECT_NEAR(Pout, expect, 1e-9 * std::abs(expect));
        }
    EXPECT_EQ(carrier_torque(dp(), 0, 100.0), 0.0);  // neutral
}

// T-DT-5 (timing part): path open and ignition cut for ceil(t_up/dt) substeps, then engaged.
TEST(Drivetrain, TDt5ShiftTiming) {
    const double dt = 1.0 / 960;
    Gearbox gb(dp(), dt);
    gb.request_up();  // N → 1
    int n = 0;
    while (!gb.step()) ++n;
    EXPECT_EQ(gb.gear(), 1);
    gb.request_up();
    int steps = 0;
    bool cut_all = true;
    while (true) {
        cut_all = cut_all && gb.ignition_cut() && gb.path_open();
        ++steps;
        if (gb.step()) break;
    }
    EXPECT_TRUE(cut_all);
    EXPECT_EQ(gb.gear(), 2);
    EXPECT_FALSE(gb.path_open());
    EXPECT_LE(std::abs(steps * dt - dp().shift_time_up_s), dt);
    gb.request_up();
    gb.request_up();  // ignored while shifting
    while (!gb.step()) {
    }
    EXPECT_EQ(gb.gear(), 3);
    gb.request_down();
    EXPECT_FALSE(gb.ignition_cut());
    // Blip: throttle 1 while ω_e < N_2·Ω_m − band.
    EXPECT_EQ(gb.blip_throttle(100.0, 50.0), 1.0);
    EXPECT_EQ(gb.blip_throttle(dp().overall_ratio[1] * 50.0, 50.0), 0.0);
}

// T-DT-6: dog engagement conserves the momentum sum, ΔE ≥ 0 equals the kinetic-energy loss,
// ΔE = 0 when speeds already match.
TEST(Drivetrain, TDt6DogEngagement) {
    const double IE = 0.15, ID = 2.4, N = dp().overall_ratio[1];
    for (auto [we, wm] : {std::pair{700.0, 90.0}, {300.0, 120.0}, {N * 80.0, 80.0}}) {
        const DogEngagement r = dog_engage(IE, ID, N, we, wm);
        EXPECT_NEAR(ID * r.omega_m_after + N * IE * r.omega_e_after, ID * wm + N * IE * we, 1e-12 * (ID * wm + N * IE * we));
        const double KE0 = 0.5 * IE * we * we + 0.5 * ID * wm * wm;
        const double KE1 = 0.5 * IE * r.omega_e_after * r.omega_e_after + 0.5 * ID * r.omega_m_after * r.omega_m_after;
        EXPECT_GE(r.energy_loss_J, 0.0);
        EXPECT_NEAR(KE0 - KE1, r.energy_loss_J, 1e-9 * KE0);
    }
    EXPECT_NEAR(dog_engage(IE, ID, N, N * 80.0, 80.0).energy_loss_J, 0.0, 1e-9);
    EXPECT_DOUBLE_EQ(clutch_capacity(dp(), 0.0), 307.0);
    EXPECT_DOUBLE_EQ(clutch_capacity(dp(), 1.0), 0.0);
}
