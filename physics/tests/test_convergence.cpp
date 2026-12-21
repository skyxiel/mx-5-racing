// T-NUM-2 (stage-1 form, numerical_simulation.md §9.1): the same smooth scenario at dt = 1/480 …
// 1/7680 s against a 1/15360 s reference. Observed order p = log2(e(h)/e(h/2)) must lie in
// [0.8, 1.2] for the three smallest steps; the error at 1/960 s is reported (stage-1 quantities:
// heave, pitch, roll; the vehicle-level thresholds of §9.1 need stage-2/3 models).
#include <gtest/gtest.h>

#include <cmath>
#include <cstdio>
#include <vector>

#include "test_helpers.hpp"

using namespace mx5;

namespace {

struct Trace {
    std::vector<double> z, pitch, roll;
};

// Smooth scenario: stays in contact, below the bump stop; dampers on; moment pulses (held per
// tick, so the input sequence is identical for every dt).
Trace run(int hz) {
    static const Stage1Params p = mx5test::stage1(mx5test::stage1_tv(0.3, 0.4, 20000.0, 8000.0));
    Vehicle v(p, mx5test::sim(hz));
    VehicleState s = v.design_pose_state();
    s.p_E.z += 0.004;
    s.q_EB = from_euler_zyx(0.0, 0.004, -0.003);
    v.reset(s);
    Trace tr;
    for (int t = 0; t < 360; ++t) {  // 3 s
        TestLoads L;
        const double ts = t / 120.0;
        L.moment_B_N_m = {800.0 * std::sin(2 * units::kPi * 1.3 * ts), 1500.0 * std::sin(2 * units::kPi * 0.9 * ts), 0.0};
        v.set_test_loads(L);
        v.step_tick();
        const Snapshot& sn = v.snapshot();
        tr.z.push_back(sn.p_E.z);
        tr.pitch.push_back(sn.euler.pitch);
        tr.roll.push_back(sn.euler.roll);
        for (const auto& c : sn.corner) EXPECT_TRUE(c.contact);
    }
    return tr;
}

double rms_err(const std::vector<double>& a, const std::vector<double>& ref) {
    double s = 0;
    for (std::size_t i = 0; i < a.size(); ++i) s += (a[i] - ref[i]) * (a[i] - ref[i]);
    return std::sqrt(s / a.size());
}
double peak(const std::vector<double>& a) {
    double z0 = a.front(), m = 0;
    for (double x : a) m = std::max(m, std::abs(x - z0));
    return m;
}

}  // namespace

// The observed order needs a reference much finer than the smallest step: against a reference at
// h_ref the measured error is C·(h − h_ref), which biases the last ratio to log2(3) = 1.585 when
// h_ref = h/2. The doc's 1/15360 s reference is reported; the pass uses 1/61440 s.
TEST(TNum2, ConvergenceStage1) {
    {
        const Trace ref_doc = run(15360);
        const Trace a = run(1920), b = run(3840), c = run(7680);
        std::printf("[T-NUM-2] with the doc reference 1/15360 s, pitch orders 1920->3840->7680: %.3f %.3f "
                    "(biased by the reference)\n",
                    std::log2(rms_err(a.pitch, ref_doc.pitch) / rms_err(b.pitch, ref_doc.pitch)),
                    std::log2(rms_err(b.pitch, ref_doc.pitch) / rms_err(c.pitch, ref_doc.pitch)));
    }
    const Trace ref = run(61440);
    const int rates[] = {480, 960, 1920, 3840, 7680};
    double e[5][3];
    for (int k = 0; k < 5; ++k) {
        const Trace t = run(rates[k]);
        e[k][0] = rms_err(t.z, ref.z);
        e[k][1] = rms_err(t.pitch, ref.pitch);
        e[k][2] = rms_err(t.roll, ref.roll);
    }
    const char* names[3] = {"heave z", "pitch", "roll"};
    const double peaks[3] = {peak(ref.z), peak(ref.pitch), peak(ref.roll)};
    for (int q = 0; q < 3; ++q) {
        std::printf("[T-NUM-2] %-7s RMS error:", names[q]);
        for (int k = 0; k < 5; ++k) std::printf(" 1/%d %.3e;", rates[k], e[k][q]);
        std::printf(" orders:");
        for (int k = 0; k < 4; ++k) std::printf(" %.3f", std::log2(e[k][q] / e[k + 1][q]));
        std::printf("; error at 1/960 = %.4f %% of peak\n", 100 * e[1][q] / peaks[q]);
        // Three smallest steps: orders between 1/1920→1/3840 and 1/3840→1/7680.
        for (int k = 2; k < 4; ++k) {
            const double pord = std::log2(e[k][q] / e[k + 1][q]);
            EXPECT_GE(pord, 0.8) << names[q] << " step " << rates[k];
            EXPECT_LE(pord, 1.2) << names[q] << " step " << rates[k];
        }
        EXPECT_LT(e[1][q] / peaks[q], 0.01) << names[q] << ": error at 1/960 s above 1 % of peak (proposed)";
    }
}
