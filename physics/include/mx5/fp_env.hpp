// Floating-point environment check (PHYSICS_MODEL §2.6): round-to-nearest, FTZ and DAZ off.
// x64 builds use SSE2 only (no x87), so the SSE control register is what matters.
#pragma once
#include <string>

namespace mx5 {

// Returns true if the FP control state is what the physics requires; otherwise fills `why`.
bool fp_environment_ok(std::string* why = nullptr);

// Text describing compiler, flags and FP settings, for telemetry headers and TEST_RESULTS.
std::string build_description();

}  // namespace mx5
