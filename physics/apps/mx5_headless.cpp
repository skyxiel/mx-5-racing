// Headless runner: mx5_headless <scenario.json> [--out telemetry.csv]
// Loads the vehicle database and scenario, runs the stage-1 model with the same step function the
// game will use, writes telemetry CSV (SI, ISO axes). Exit code 0 on success, 2 on a refused load.
#include <cstdio>
#include <cstring>
#include <exception>
#include <string>

#include "mx5/parameter_db.hpp"
#include "mx5/runner.hpp"
#include "mx5/scenario.hpp"
#include "mx5/telemetry.hpp"

int main(int argc, char** argv) {
    if (argc < 2) {
        std::fprintf(stderr, "usage: mx5_headless <scenario.json> [--out telemetry.csv]\n");
        return 1;
    }
    try {
        mx5::Scenario sc = mx5::load_scenario(argv[1]);
        for (int i = 2; i + 1 < argc; ++i)
            if (std::strcmp(argv[i], "--out") == 0) sc.output_path = argv[i + 1];
        const mx5::ParameterDb db = mx5::ParameterDb::load_file(sc.vehicle_config_path);
        mx5::RunResult r;
        if (!sc.output_path.empty()) {
            mx5::TelemetryWriter out(sc.output_path);
            r = mx5::run_scenario(sc, db, &out);
        } else {
            r = mx5::run_scenario(sc, db, nullptr);
        }
        const auto& s = r.final_snapshot;
        std::printf("ok: %lld substeps, t = %.6f s, CG z = %.6f m, pitch = %.6e rad, roll = %.6e rad\n",
                    static_cast<long long>(s.step_count), s.time_s, s.p_E.z, s.euler.pitch, s.euler.roll);
        std::printf("corner loads N: FL %.3f FR %.3f RL %.3f RR %.3f\n", s.corner[0].normal_force_N,
                    s.corner[1].normal_force_N, s.corner[2].normal_force_N, s.corner[3].normal_force_N);
        if (!sc.output_path.empty()) std::printf("telemetry: %s\n", sc.output_path.c_str());
        return 0;
    } catch (const mx5::LoadError& e) {
        std::fprintf(stderr, "%s\n", e.what());
        return 2;
    } catch (const std::exception& e) {
        std::fprintf(stderr, "error: %s\n", e.what());
        return 1;
    }
}
