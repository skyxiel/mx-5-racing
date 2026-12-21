// Stage-1 body tests (PHYSICS_MODEL §4.3 list, §5; numerical_simulation.md §9; vehicle_dynamics.md §7).
// Thresholds are the *proposed* ones of the research docs (director approval pending).
#include <gtest/gtest.h>

#include <algorithm>
#include <cmath>
#include <complex>
#include <cstdio>
#include <vector>

#include "test_helpers.hpp"

using namespace mx5;
using mx5test::run_ticks;
using mx5test::sim;
using mx5test::stage1;
using mx5test::stage1_tv;

namespace {

// Ground far below: free body (corners never reach it).
Vehicle free_body(int hz = 960) {
    static const Stage1Params p = stage1(stage1_tv());
    return Vehicle(p, sim(hz, 120, -1000.0));
}

// RK4 reference for torque-free Euler equations I ω̇ = −ω × Iω (test-only, §2.2).
Vec3 rk4_omega(const Mat3& I, Vec3 w, double h, long long n) {
    const Mat3 Ii = inverse(I);
    auto f = [&](const Vec3& x) { return Ii * (-cross(x, I * x)); };
    for (long long k = 0; k < n; ++k) {
        const Vec3 k1 = f(w), k2 = f(w + (0.5 * h) * k1), k3 = f(w + (0.5 * h) * k2), k4 = f(w + h * k3);
        w = w + (h / 6.0) * (k1 + 2.0 * k2 + 2.0 * k3 + k4);
    }
    return w;
}

}  // namespace

TEST(Config, RejectsNonIntegerSubsteps) {
    const Stage1Params p = stage1(stage1_tv());
    EXPECT_THROW(Vehicle(p, sim(1000, 120)), std::invalid_argument);
    EXPECT_NO_THROW(Vehicle(p, sim(960, 120)));
    EXPECT_NO_THROW(Vehicle(p, sim(1920, 60)));
}

TEST(Config, RejectsAnchorTooStiff) {
    const Stage1Params p = stage1(stage1_tv());
    SimConfig c = sim();
    c.anchor.k_N_m = 5e7;  // ω·dt ≫ 0.5
    EXPECT_THROW(Vehicle(p, c), std::invalid_argument);
}

// T-NUM-1a: free fall. Semi-implicit Euler gives v exact and z with the known O(dt) offset.
TEST(TNum1, FreeFall) {
    Vehicle v = free_body();
    VehicleState s = v.design_pose_state();
    s.p_E.z = 0.0;  // 1000 m above the lowered ground
    v.reset(s);
    const long long ticks = 240;  // 2 s
    run_ticks(v, ticks);
    const double g = 9.80665, dt = v.dt();
    const long long n = ticks * 8;
    const double t = n * dt;
    EXPECT_NEAR(v.state().v_E.z, -g * t, 1e-12 * g * t);
    const double z_discrete = s.p_E.z - g * dt * dt * static_cast<double>(n) * (n + 1) / 2.0;
    EXPECT_NEAR(v.state().p_E.z, z_discrete, 1e-10);
    const double z_exact = s.p_E.z - 0.5 * g * t * t;
    const double err = z_exact - v.state().p_E.z;  // first-order offset g·dt·t/2
    EXPECT_NEAR(err, 0.5 * g * dt * t, 1e-9);
    std::printf("[T-NUM-1a] free fall 2 s: z error vs analytic = %.6e m (= g*dt*t/2, first order)\n", err);
}

// T-NUM-1b: a = F/m with a known external force (ground out of reach).
TEST(TNum1, ForceOverMass) {
    Vehicle v = free_body();
    TestLoads L;
    L.force_E_N = {500.0, -300.0, 2000.0};
    VehicleState s = v.design_pose_state();
    s.p_E.z = 0.0;
    v.reset(s);
    run_ticks(v, 120, L);
    const double m = v.params().mass_kg, t = 1.0;
    EXPECT_NEAR(v.state().v_E.x, 500.0 / m * t, 1e-12);
    EXPECT_NEAR(v.state().v_E.y, -300.0 / m * t, 1e-12);
    EXPECT_NEAR(v.state().v_E.z, (2000.0 / m - 9.80665) * t, 1e-12);
    EXPECT_NEAR(v.last_diagnostics().force_E_N.x / m, 500.0 / m, 1e-15);
    EXPECT_TRUE(v.last_diagnostics().test_loads_active);
}

// T-NUM-1c: torque-free spin against an RK4 reference; first-order convergence; |H_E| conserved.
TEST(TNum1, TorqueFreeSpinVsRK4) {
    const Vec3 w0{0.3, 1.0, 0.5};
    const double T = 2.0;
    double err[3];
    for (int k = 0; k < 3; ++k) {
        const int hz = 960 << k;
        Vehicle v = free_body(hz);
        VehicleState s = v.design_pose_state();
        s.p_E.z = 0.0;
        s.w_B = w0;
        v.reset(s);
        run_ticks(v, static_cast<long long>(T * 120));
        const Vec3 ref = rk4_omega(v.params().inertia_B_kg_m2, w0, 1.0 / 30720.0, static_cast<long long>(T * 30720));
        err[k] = norm(v.state().w_B - ref) / norm(ref);
        if (k == 0) {
            const Mat3& I = v.params().inertia_B_kg_m2;
            const double H0 = norm(I * w0);
            const double H1 = norm(to_matrix(v.state().q_EB) * (I * v.state().w_B));
            std::printf("[T-NUM-1c] |H_E| relative drift over 2 s at 1/960: %.3e\n", (H1 - H0) / H0);
            EXPECT_LT(std::abs(H1 - H0) / H0, 1e-3);
        }
    }
    std::printf("[T-NUM-1c] omega rel. error vs RK4: dt=1/960 %.3e, 1/1920 %.3e, 1/3840 %.3e; ratios %.3f %.3f\n",
                err[0], err[1], err[2], err[0] / err[1], err[1] / err[2]);
    EXPECT_LT(err[0], 1e-3);
    EXPECT_NEAR(err[0] / err[1], 2.0, 0.2);
    EXPECT_NEAR(err[1] / err[2], 2.0, 0.2);
}

// T-NUM-3: undamped spring–mass with the same semi-implicit scheme, 10^6 steps. Proposed pass
// (numerical_simulation.md §9.2): no secular drift (< 1e-9 per period) and energy oscillation of
// relative amplitude (max − min)/(2·E0) ≤ ωh; at ωh = 2.05 growth must be detected.
namespace {
struct SpringRun {
    double amplitude, drift, periods;
};
SpringRun spring_run(double wh) {
    double x = 1.0, v = 0.0;
    const double w2h = wh * wh;  // h = 1, ω = wh
    const long long N = 1000000, W = N / 10;
    double emax_first = 0, emax_last = 0, emin = 1e300, emax = 0;
    for (long long k = 0; k < N; ++k) {
        v -= w2h * x;  // v_{k+1} = v_k − h ω² x_k
        x += v;        // x_{k+1} = x_k + h v_{k+1}
        const double e = 0.5 * v * v + 0.5 * w2h * x * x;
        emin = std::min(emin, e);
        emax = std::max(emax, e);
        if (k < W) emax_first = std::max(emax_first, e);
        if (k >= N - W) emax_last = std::max(emax_last, e);
    }
    const double e0 = 0.5 * w2h;
    SpringRun r{(emax - emin) / (2 * e0), std::abs(emax_last - emax_first) / e0, N * wh / (2 * units::kPi)};
    std::printf("[T-NUM-3] wh=%.2f energy amplitude (max-min)/(2E0) = %.4e, drift first->last decile = %.3e "
                "(%.0f periods)\n",
                wh, r.amplitude, r.drift, r.periods);
    return r;
}
}  // namespace

TEST(TNum3, UndampedSpringMassBoundedNoDrift) {
    for (double wh : {0.1, 0.5, 1.0}) {
        const SpringRun r = spring_run(wh);
        EXPECT_LE(r.amplitude, wh) << wh;
        EXPECT_LT(r.drift, 1e-9 * r.periods) << wh;
    }
    // Beyond the limit (ωh = 2.05) the test must see growth (NaN/inf also counts as growth).
    double x = 1.0, v = 0.0;
    const double w2h = 2.05 * 2.05;
    for (int k = 0; k < 300; ++k) {
        v -= w2h * x;
        x += v;
    }
    EXPECT_FALSE(std::abs(x) < 10.0);
}

// Same check at ωh = 1.9, kept separate: close to the limit the energy oscillation of
// semi-implicit Euler is far larger than ωh, so the proposed amplitude bound cannot hold there.
TEST(TNum3, UndampedSpringMassNearLimit_wh1_9) {
    const SpringRun r = spring_run(1.9);
    EXPECT_LT(r.drift, 1e-9 * r.periods);
    EXPECT_LE(r.amplitude, 1.9) << "proposed bound (max-min)/(2E0) <= wh";
}

// T-NUM-5: quaternion norm after 10^6 substeps of rotation.
TEST(TNum5, QuaternionNorm) {
    Vehicle v = free_body();
    VehicleState s = v.design_pose_state();
    s.p_E.z = 0.0;
    s.w_B = {0.7, -1.3, 2.1};
    v.reset(s);
    TestLoads hover;  // cancel gravity so the spinning body stays clear of the lowered ground
    hover.force_E_N = {0.0, 0.0, v.params().mass_kg * v.params().gravity_m_s2};
    run_ticks(v, 125000, hover);  // 10^6 substeps
    EXPECT_EQ(v.state().step_count, 1000000);
    EXPECT_LT(std::abs(norm(v.state().q_EB) - 1.0), 1e-12);
}

// T-NUM-7: drop 0.3 m, settle: energy never rises above its initial value (relative to the static
// equilibrium) by more than 1e-6 of it; static loads match the oracle within 0.1 %.
TEST(TNum7, DropAndSettle) {
    const Stage1Params p = stage1(stage1_tv(0.5, 0.7));
    Vehicle v(p, sim());
    const double E_ref = v.mechanical_energy(v.design_pose_state());
    VehicleState s = v.design_pose_state();
    s.p_E.z += 0.3;
    v.reset(s);
    const double E0 = v.mechanical_energy(s) - E_ref;
    double worst = -1e300;
    bool landed = false;
    for (int t = 0; t < 1200; ++t) {  // 10 s
        v.step_tick([&](const SubstepDiagnostics& d, const VehicleState& st) {
            worst = std::max(worst, v.mechanical_energy(st) - E_ref);
            landed = landed || d.corner[FL].contact;
        });
    }
    EXPECT_TRUE(landed);
    std::printf("[T-NUM-7] E0 = %.3f J above static; max E seen = %.6f J (ratio %.9f)\n", E0, worst, worst / E0);
    EXPECT_LE(worst, E0 * (1 + 1e-6));
    for (int i = 0; i < 4; ++i)
        EXPECT_NEAR(v.snapshot().corner[i].normal_force_N, p.corner[i].static_load_N, 1e-3 * p.corner[i].static_load_N);
}

// T-VD-1: static equilibrium from a disturbed start.
TEST(TVd1, StaticEquilibrium) {
    const Stage1Params p = stage1(stage1_tv(0.5, 0.7, 20000.0, 8000.0));  // ARB test values, symmetric car
    Vehicle v(p, sim());
    VehicleState s = v.design_pose_state();
    s.q_EB = from_euler_zyx(0.0, 0.01, -0.008);
    s.p_E.z += 0.01;
    v.reset(s);
    run_ticks(v, 2400);  // 20 s
    const Snapshot& sn = v.snapshot();
    double sum = 0, front = 0;
    for (int i = 0; i < 4; ++i) sum += sn.corner[i].normal_force_N;
    front = sn.corner[FL].normal_force_N + sn.corner[FR].normal_force_N;
    const double mg = p.mass_kg * p.gravity_m_s2;
    std::printf("[T-VD-1] sum F_N = %.6f N (mg = %.6f), front fraction = %.9f, pitch %.3e roll %.3e\n", sum, mg,
                front / sum, sn.euler.pitch, sn.euler.roll);
    EXPECT_NEAR(sum, mg, 1e-3 * mg);
    EXPECT_NEAR(front / sum, 0.52, 0.001);
    EXPECT_NEAR(sn.euler.pitch, 0.0, 1e-9);
    EXPECT_NEAR(sn.euler.roll, 0.0, 1e-9);
    EXPECT_LT(norm(sn.w_B), 1e-6);
}

// T-VD-2: heave and pitch free response against the 2-DOF eigen-solution of the same model,
// linearised: K = [[Σk, −Σk·x], [−Σk·x, Σk·x² − m·g·h]] (the −mgh term comes from the corner force
// acting along the ground normal at a point h below the CG, the §4.3 simplification).
TEST(TVd2, HeavePitchFrequencies) {
    const Stage1Params p = stage1(stage1_tv(0.0, 0.0));  // undamped
    Vehicle v(p, sim());
    double Sk = 0, Skx = 0, Skx2 = 0;
    for (const auto& c : p.corner) {
        Sk += c.k_wheel_N_m;
        Skx += c.k_wheel_N_m * c.r_B.x;
        Skx2 += c.k_wheel_N_m * c.r_B.x * c.r_B.x;
    }
    const double m = p.mass_kg, Iyy = p.inertia_B_kg_m2.m[1][1];
    const double mgh = m * p.gravity_m_s2 * p.cg_height_m;
    // A = M⁻¹K for q = (Δz, θ).
    const double a11 = Sk / m, a12 = -Skx / m, a21 = -Skx / Iyy, a22 = (Skx2 - mgh) / Iyy;
    const double tr = a11 + a22, dt_ = a11 * a22 - a12 * a21;
    const double l1 = 0.5 * (tr - std::sqrt(tr * tr - 4 * dt_)), l2 = 0.5 * (tr + std::sqrt(tr * tr - 4 * dt_));
    const double f_oracle[2] = {std::sqrt(l1) / (2 * units::kPi), std::sqrt(l2) / (2 * units::kPi)};
    // Eigenvectors (columns) and their inverse for modal projection.
    const double v1[2] = {a12, l1 - a11}, v2[2] = {a12, l2 - a11};
    const double det = v1[0] * v2[1] - v2[0] * v1[1];

    VehicleState s = v.design_pose_state();
    const double z_eq = s.p_E.z;
    s.p_E.z += 0.010;  // drop 10 mm
    v.reset(s);
    std::vector<double> eta[2];
    for (int t = 0; t < 1200; ++t) {  // 10 s, sampled every substep
        v.step_tick([&](const SubstepDiagnostics&, const VehicleState& st) {
            const double dz = st.p_E.z - z_eq;
            const double th = to_euler_zyx(to_matrix(st.q_EB)).pitch;
            eta[0].push_back((v2[1] * dz - v2[0] * th) / det);
            eta[1].push_back((-v1[1] * dz + v1[0] * th) / det);
        });
    }
    for (int j = 0; j < 2; ++j) {
        std::vector<double> crossings;
        for (std::size_t k = 1; k < eta[j].size(); ++k)
            if ((eta[j][k - 1] < 0) != (eta[j][k] < 0))
                crossings.push_back((k - 1 + eta[j][k - 1] / (eta[j][k - 1] - eta[j][k])) * v.dt());
        ASSERT_GE(crossings.size(), 10u) << "mode " << j;
        const double f_sim = 0.5 * (crossings.size() - 1) / (crossings.back() - crossings.front());
        std::printf("[T-VD-2] mode %d: oracle %.5f Hz, sim %.5f Hz, error %.4f %% (without the mgh term the "
                    "oracle would be ~%s)\n",
                    j, f_oracle[j], f_sim, 100 * (f_sim - f_oracle[j]) / f_oracle[j], "0.7 % different");
        EXPECT_NEAR(f_sim, f_oracle[j], 0.02 * f_oracle[j]);
    }
}

// T-VD-7: undamped corners, frictionless, rock the body: energy bounded, no secular drift (60 s).
TEST(TVd7, UndampedEnergyNoDrift) {
    const Stage1Params p = stage1(stage1_tv(0.0, 0.0, 15000.0, 5000.0));
    Vehicle v(p, sim());
    VehicleState s = v.design_pose_state();
    s.p_E.z += 0.005;
    s.w_B = {0.05, 0.03, 0.0};
    v.reset(s);
    const double E0 = v.mechanical_energy(s);
    const double E_ref = v.mechanical_energy(v.design_pose_state());
    double first = -1e300, last = -1e300, lo = 1e300, hi = -1e300;
    const int ticks = 7200;
    for (int t = 0; t < ticks; ++t) {
        v.step_tick([&](const SubstepDiagnostics& d, const VehicleState& st) {
            const double e = v.mechanical_energy(st) - E_ref;
            lo = std::min(lo, e);
            hi = std::max(hi, e);
            if (t < 120) first = std::max(first, e);
            if (t >= ticks - 120) last = std::max(last, e);
            for (const auto& c : d.corner) ASSERT_TRUE(c.contact);  // linear regime, no lift-off
        });
    }
    const double scale = E0 - E_ref;
    std::printf("[T-VD-7] oscillation energy %.4f J; band %.3e rel; drift (max first s vs last s) %.3e rel\n", scale,
                (hi - lo) / scale, (last - first) / scale);
    EXPECT_LT(std::abs(last - first) / scale, 1e-3);
}

// T-SIGN-3: +M_y (nose down) gives θ > 0 and loads the front; +M_x gives φ > 0 (right side down).
TEST(TSign3, PitchAndRollSigns) {
    const Stage1Params p = stage1(stage1_tv(0.7, 0.7));
    {
        Vehicle v(p, sim());
        TestLoads L;
        L.moment_B_N_m = {0.0, 3000.0, 0.0};
        run_ticks(v, 600, L);
        const Snapshot& sn = v.snapshot();
        EXPECT_GT(sn.euler.pitch, 0.0);
        EXPECT_GT(sn.corner[FL].normal_force_N, p.corner[FL].static_load_N);
        EXPECT_LT(sn.corner[RL].normal_force_N, p.corner[RL].static_load_N);
        std::printf("[T-SIGN-3] My=+3000 N*m: pitch = %+.5f rad (nose down)\n", sn.euler.pitch);
    }
    {
        Vehicle v(p, sim());
        TestLoads L;
        L.moment_B_N_m = {3000.0, 0.0, 0.0};
        run_ticks(v, 600, L);
        const Snapshot& sn = v.snapshot();
        EXPECT_GT(sn.euler.roll, 0.0);
        EXPECT_GT(sn.corner[FR].normal_force_N, p.corner[FR].static_load_N);
        EXPECT_LT(sn.corner[FL].normal_force_N, p.corner[FL].static_load_N);
        std::printf("[T-SIGN-3] Mx=+3000 N*m: roll = %+.5f rad (right side down)\n", sn.euler.roll);
    }
}

// T-NUM-9 (stage-1 part): parked on flat ground for 60 s.
TEST(TNum9, ParkedNoDrift) {
    const Stage1Params p = stage1(stage1_tv());
    Vehicle v(p, sim());
    const VehicleState s0 = v.design_pose_state();
    v.reset(s0);
    run_ticks(v, 240);
    const Vec3 p2 = v.state().p_E;
    double osc = 0;
    for (int t = 240; t < 7200; ++t) {
        v.step_tick();
        osc = std::max(osc, norm(v.state().p_E - p2));
    }
    const double drift = norm(v.state().p_E - s0.p_E);
    std::printf("[T-NUM-9] parked 60 s: drift %.3e m, max motion after 2 s %.3e m\n", drift, osc);
    EXPECT_LT(drift, 1e-3);
    EXPECT_LT(osc, 1e-6);
}

// T-NUM-6 (stage-1 form): energy bookkeeping. Residual = ΔE − Σ dt·(P_ext + P_nc); it must be
// ≤ 0.5 % of the energy throughput and shrink ∝ dt.
TEST(TNum6, EnergyBookkeepingConverges) {
    const Stage1Params p = stage1(stage1_tv(0.5, 0.7, 20000.0, 8000.0));
    double rel[3];
    for (int k = 0; k < 3; ++k) {
        Vehicle v(p, sim(960 << k));
        VehicleState s = v.design_pose_state();
        s.p_E.z += 0.08;  // drop onto the corners
        v.reset(s);
        const double E0 = v.mechanical_energy(s);
        double work = 0, throughput = 0;
        for (int t = 0; t < 600; ++t) {  // 5 s with load pulses
            TestLoads L;
            if (t >= 120 && t < 240) L.moment_B_N_m = {1500.0, -2500.0, 400.0};
            if (t >= 300 && t < 360) L.force_E_N = {0.0, 0.0, -6000.0};
            v.set_test_loads(L);
            v.step_tick([&](const SubstepDiagnostics& d, const VehicleState&) {
                work += v.dt() * (d.power_external_W + d.power_nonconservative_W);
                throughput += v.dt() * (std::abs(d.power_external_W) + std::abs(d.power_nonconservative_W));
            });
        }
        const double resid = v.mechanical_energy(v.state()) - E0 - work;
        rel[k] = std::abs(resid) / throughput;
        std::printf("[T-NUM-6] dt=1/%d: residual %.4e J, throughput %.3f J, relative %.4e\n", 960 << k, resid,
                    throughput, rel[k]);
    }
    EXPECT_LE(rel[0], 5e-3);
    EXPECT_NEAR(rel[0] / rel[1], 2.0, 0.4);
    EXPECT_NEAR(rel[1] / rel[2], 2.0, 0.4);
}

// T-NUM-8 (stage-1 subset): drops onto the bump stop and from full droop at three dt values:
// no NaN, bounded, and no numerical (dt-dependent) high-frequency content in the corner load.
TEST(TNum8, StabilitySweepStage1) {
    const Stage1Params p = stage1(stage1_tv(0.5, 0.7, 20000.0, 8000.0, 0.015, 10.0));
    for (int hz : {480, 960, 1920}) {
        for (double drop : {0.10, 0.50}) {
            Vehicle v(p, sim(hz));
            VehicleState s = v.design_pose_state();
            s.p_E.z += drop;
            s.w_B = {0.2, -0.1, 0.0};
            v.reset(s);
            std::vector<double> fn;
            bool finite = true, bump = false;
            for (int t = 0; t < 600; ++t) {
                v.step_tick([&](const SubstepDiagnostics& d, const VehicleState& st) {
                    finite = finite && std::isfinite(st.p_E.z) && std::isfinite(st.w_B.x);
                    bump = bump || d.corner[FL].delta_m > p.corner[FL].bump_onset_m;
                    fn.push_back(d.corner[FL].normal_force_N);
                });
            }
            ASSERT_TRUE(finite) << hz << " " << drop;
            EXPECT_LT(std::abs(v.state().p_E.z - v.design_pose_state().p_E.z), 1e-3);
            // Spectral energy share above the limit (200 Hz at 1/960, 400 Hz at 1/1920) over the first
            // second after the first contact.
            std::size_t start = 0;
            while (start < fn.size() && fn[start] == 0.0) ++start;
            const std::size_t n = std::min<std::size_t>(hz, fn.size() - start);
            double mean = 0;
            for (std::size_t k = 0; k < n; ++k) mean += fn[start + k];
            mean /= n;
            double total = 0, high = 0;
            const double f_lim = hz >= 1920 ? 400.0 : 200.0;
            for (std::size_t b = 1; b <= n / 2; ++b) {
                std::complex<double> acc = 0;
                for (std::size_t k = 0; k < n; ++k)
                    acc += (fn[start + k] - mean) * std::polar(1.0, -2 * units::kPi * double(b * k) / double(n));
                const double e = std::norm(acc);
                total += e;
                if (b * double(hz) / n > f_lim) high += e;
            }
            const double share = total > 0 ? high / total : 0;
            std::printf("[T-NUM-8] dt=1/%d drop %.2f m: bump stop reached %d, HF share %.3e\n", hz, drop, bump ? 1 : 0,
                        share);
            if (hz >= 960) EXPECT_LT(share, 0.01) << hz << " " << drop;
        }
    }
}
