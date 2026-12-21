// Telemetry CSV writer: SI units, ISO axes (PHYSICS_MODEL §1.2: telemetry is data, not display).
// Header lines start with '#'. Values printed with 17 significant digits (exact round trip).
#pragma once
#include <cstdio>
#include <string>
#include <vector>

#include "mx5/vehicle.hpp"

namespace mx5 {

class TelemetryWriter {
public:
    explicit TelemetryWriter(const std::string& path);  // throws std::runtime_error
    ~TelemetryWriter();
    TelemetryWriter(const TelemetryWriter&) = delete;
    TelemetryWriter& operator=(const TelemetryWriter&) = delete;

    void comment(const std::string& line);
    void write_column_header();
    // One row: state after the substep, diagnostics (forces from the state before it), and the
    // test loads in force during it.
    void write_row(const Vehicle& v, const SubstepDiagnostics& d, const VehicleState& s, const TestLoads& loads);

private:
    std::FILE* f_ = nullptr;
};

}  // namespace mx5
