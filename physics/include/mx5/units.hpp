// Boundary B1 unit conversions (PHYSICS_MODEL §1.2, §1.2.1). Each factor is defined ONCE here.
// All factors are EXACT by definition (no research id needed).
#pragma once
#include <numbers>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace mx5::units {

inline constexpr double kPi = std::numbers::pi;
inline constexpr double kStandardGravity_m_s2 = 9.80665;  // §1.1, ASSUMPTION (exact by definition)

// Rows of the §1.2 table (C-number in the comment). to-SI factors.
inline constexpr double kKmh_to_m_s = 1.0 / 3.6;                       // C1 (inverse C2)
inline constexpr double kMph_to_m_s = 0.44704;                         // C3
inline constexpr double kRpm_to_rad_s = 2.0 * kPi / 60.0;              // C4 (inverse C5)
inline constexpr double kDeg_to_rad = kPi / 180.0;                     // C6 (inverse C7)
inline constexpr double kIn_to_m = 0.0254;                             // C8
inline constexpr double kLb_to_kg = 0.45359237;                        // C9
inline constexpr double kLbf_to_N = 4.4482216152605;                   // C10
inline constexpr double kLbfPerIn_to_N_m = kLbf_to_N / kIn_to_m;       // C11 = 175.126835246...
inline constexpr double kPsi_to_Pa = kLbf_to_N / (kIn_to_m * kIn_to_m);// C12 = 6894.75729317...
inline constexpr double kBar_to_Pa = 1.0e5;                            // C13
inline constexpr double kKPa_to_Pa = 1.0e3;                            // C13
inline constexpr double kHp_to_W = 745.69987158227;                    // C14 (mechanical hp)
inline constexpr double kPS_to_W = 735.49875;                          // C15
inline constexpr double kKW_to_W = 1.0e3;                              // C16
inline constexpr double kDegC_offset_K = 273.15;                       // C17 (offset, not factor)
inline constexpr double kG_to_m_s2 = kStandardGravity_m_s2;            // C18 (display "g")
inline constexpr double kMm_to_m = 1.0e-3;                             // C23
inline constexpr double kLbfFt_to_N_m = kLbf_to_N * 0.3048;            // C24 = 1.3558179483314004

// Physical dimension of a unit (used to reject a valid unit on the wrong field, §1.2.1).
enum class Dim {
    Length, Area, Volume, Mass, Inertia, Time, Force, LinStiffness, LinDamping, Torque,
    TorsStiffness, TorsDamping, TorsQuadDamping, Angle, InvAngle, InvAngleSq, AngVel, Speed,
    Accel, Pressure, Power, Temperature, Density, Dimensionless, Count, Text
};
const char* dim_name(Dim d);

struct UnitDef {
    std::string_view name;   // exact config spelling
    Dim dim;
    double factor;           // si = value * factor + offset
    double offset;
    bool in_physics_model;   // false: accepted extension listed only in the database conventions
};

// Looks up an exact unit string; nullopt if unknown (caller rejects with the parameter name).
std::optional<UnitDef> find_unit(std::string_view name);
const std::vector<UnitDef>& all_units();

double to_si(double value, const UnitDef& u);
double from_si(double si_value, const UnitDef& u);

// Table units of the form "table[<unit>, <unit>]" (database conventions, e.g. the torque curve).
// Returns the column units, or nullopt if the string is not a well-formed table unit.
std::optional<std::vector<UnitDef>> parse_table_unit(std::string_view name);

}  // namespace mx5::units
