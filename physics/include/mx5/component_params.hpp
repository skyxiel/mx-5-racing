// Loaders for the component models (B1). Each throws LoadError listing every missing value.
#pragma once
#include "mx5/brakes.hpp"
#include "mx5/drivetrain.hpp"
#include "mx5/engine.hpp"
#include "mx5/parameter_db.hpp"
#include "mx5/tyre_mx5t1.hpp"
#include "mx5/wheel_block.hpp"

namespace mx5 {

TyreParams load_tyre_params(const ParameterDb& db, const TestValues& tv);
EngineParams load_engine_params(const ParameterDb& db, const TestValues& tv);
DrivetrainParams load_drivetrain_params(const ParameterDb& db, const TestValues& tv);
BrakeParams load_brake_params(const ParameterDb& db, const TestValues& tv);
// I_w is per wheel in the database (tyre.wheel_spin_inertia, UNKNOWN). Corner mass is not loaded
// here (it is a stage-1 derived value); the caller passes it.
WheelBlockParams load_wheel_params(const ParameterDb& db, const TestValues& tv, double corner_mass_kg,
                                   std::vector<UsedParam>* provenance = nullptr);

}  // namespace mx5
