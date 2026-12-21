#include "mx5/units.hpp"

namespace mx5::units {

const char* dim_name(Dim d) {
    switch (d) {
        case Dim::Length: return "length";
        case Dim::Area: return "area";
        case Dim::Volume: return "volume";
        case Dim::Mass: return "mass";
        case Dim::Inertia: return "inertia";
        case Dim::Time: return "time";
        case Dim::Force: return "force";
        case Dim::LinStiffness: return "linear stiffness";
        case Dim::LinDamping: return "linear damping";
        case Dim::Torque: return "torque";
        case Dim::TorsStiffness: return "torsional stiffness";
        case Dim::TorsDamping: return "torsional damping";
        case Dim::TorsQuadDamping: return "quadratic torsional damping";
        case Dim::Angle: return "angle";
        case Dim::InvAngle: return "1/angle";
        case Dim::InvAngleSq: return "1/angle^2";
        case Dim::AngVel: return "angular velocity";
        case Dim::Speed: return "speed";
        case Dim::Accel: return "acceleration";
        case Dim::Pressure: return "pressure";
        case Dim::Power: return "power";
        case Dim::Temperature: return "temperature";
        case Dim::Density: return "density";
        case Dim::Dimensionless: return "dimensionless";
        case Dim::Count: return "count";
        case Dim::Text: return "text";
    }
    return "?";
}

const std::vector<UnitDef>& all_units() {
    // §1.2.1 table, in order, then the extensions the database conventions declare
    // (in_physics_model = false; proposed for addition to §1.2.1 in the cpp-developer report).
    static const std::vector<UnitDef> table = {
        {"m", Dim::Length, 1.0, 0.0, true},
        {"mm", Dim::Length, kMm_to_m, 0.0, true},
        {"in", Dim::Length, kIn_to_m, 0.0, true},
        {"m^2", Dim::Area, 1.0, 0.0, true},
        {"m^3", Dim::Volume, 1.0, 0.0, true},
        {"kg", Dim::Mass, 1.0, 0.0, true},
        {"lb", Dim::Mass, kLb_to_kg, 0.0, true},
        {"kg*m^2", Dim::Inertia, 1.0, 0.0, true},
        {"s", Dim::Time, 1.0, 0.0, true},
        {"N", Dim::Force, 1.0, 0.0, true},
        {"N/m", Dim::LinStiffness, 1.0, 0.0, true},
        {"lbf/in", Dim::LinStiffness, kLbfPerIn_to_N_m, 0.0, true},
        {"N*s/m", Dim::LinDamping, 1.0, 0.0, true},
        {"N*m", Dim::Torque, 1.0, 0.0, true},
        {"lbf*ft", Dim::Torque, kLbfFt_to_N_m, 0.0, true},
        {"N*m/rad", Dim::TorsStiffness, 1.0, 0.0, true},
        {"N*m*s/rad", Dim::TorsDamping, 1.0, 0.0, true},
        {"rad", Dim::Angle, 1.0, 0.0, true},
        {"deg", Dim::Angle, kDeg_to_rad, 0.0, true},
        {"rad/s", Dim::AngVel, 1.0, 0.0, true},
        {"rpm", Dim::AngVel, kRpm_to_rad_s, 0.0, true},
        {"m/s", Dim::Speed, 1.0, 0.0, true},
        {"km/h", Dim::Speed, kKmh_to_m_s, 0.0, true},
        {"mph", Dim::Speed, kMph_to_m_s, 0.0, true},
        {"m/s^2", Dim::Accel, 1.0, 0.0, true},
        {"Pa", Dim::Pressure, 1.0, 0.0, true},
        {"kPa", Dim::Pressure, kKPa_to_Pa, 0.0, true},
        {"bar", Dim::Pressure, kBar_to_Pa, 0.0, true},
        {"psi", Dim::Pressure, kPsi_to_Pa, 0.0, true},
        {"W", Dim::Power, 1.0, 0.0, true},
        {"kW", Dim::Power, kKW_to_W, 0.0, true},
        {"hp", Dim::Power, kHp_to_W, 0.0, true},
        {"PS", Dim::Power, kPS_to_W, 0.0, true},
        {"K", Dim::Temperature, 1.0, 0.0, true},
        {"degC", Dim::Temperature, 1.0, kDegC_offset_K, true},
        {"kg/m^3", Dim::Density, 1.0, 0.0, true},
        {"none", Dim::Dimensionless, 1.0, 0.0, true},
        {"teeth", Dim::Count, 1.0, 0.0, true},
        {"text", Dim::Text, 1.0, 0.0, true},
        // Extensions used by config/vehicle/mx5_cup_2026.json "conventions.units" (SI, factor 1).
        {"1/rad", Dim::InvAngle, 1.0, 0.0, false},
        {"1/rad^2", Dim::InvAngleSq, 1.0, 0.0, false},
        {"N*m*s^2/rad^2", Dim::TorsQuadDamping, 1.0, 0.0, false},
    };
    return table;
}

std::optional<UnitDef> find_unit(std::string_view name) {
    for (const auto& u : all_units())
        if (u.name == name) return u;
    return std::nullopt;
}

double to_si(double value, const UnitDef& u) { return value * u.factor + u.offset; }
double from_si(double si_value, const UnitDef& u) { return (si_value - u.offset) / u.factor; }

std::optional<std::vector<UnitDef>> parse_table_unit(std::string_view name) {
    constexpr std::string_view prefix = "table[";
    if (name.size() < prefix.size() + 2 || name.substr(0, prefix.size()) != prefix || name.back() != ']')
        return std::nullopt;
    std::string_view inner = name.substr(prefix.size(), name.size() - prefix.size() - 1);
    std::vector<UnitDef> cols;
    while (true) {
        const auto comma = inner.find(',');
        std::string_view part = inner.substr(0, comma);
        while (!part.empty() && part.front() == ' ') part.remove_prefix(1);
        while (!part.empty() && part.back() == ' ') part.remove_suffix(1);
        auto u = find_unit(part);
        if (!u || u->dim == Dim::Text) return std::nullopt;
        cols.push_back(*u);
        if (comma == std::string_view::npos) break;
        inner.remove_prefix(comma + 1);
    }
    if (cols.size() < 2) return std::nullopt;
    return cols;
}

}  // namespace mx5::units
