// T-UNIT-1 (PHYSICS_MODEL §5): every conversion C1–C18, C23, C24 forward and back; every unit
// string of §1.2.1 accepted; misspelt and wrong-dimension units rejected.
#include <gtest/gtest.h>

#include <cmath>

#include "mx5/parameter_db.hpp"
#include "mx5/units.hpp"
#include "test_helpers.hpp"

using namespace mx5;
using namespace mx5::units;

namespace {
double conv(const char* u, double v) { return to_si(v, *find_unit(u)); }
double back(const char* u, double v) { return from_si(v, *find_unit(u)); }
}  // namespace

TEST(TUnit1, SpotValues) {
    EXPECT_NEAR(conv("km/h", 100.0), 27.7777777777778, 1e-12);       // C1
    EXPECT_NEAR(back("km/h", 27.7777777777777777), 100.0, 1e-12);    // C2
    EXPECT_DOUBLE_EQ(conv("mph", 1.0), 0.44704);                      // C3
    EXPECT_NEAR(conv("rpm", 6000.0), 628.318530717959, 1e-9);        // C4
    EXPECT_NEAR(back("rpm", 628.318530717959), 6000.0, 1e-9);        // C5
    EXPECT_NEAR(conv("deg", 180.0), kPi, 1e-15);                      // C6
    EXPECT_NEAR(back("deg", kPi), 180.0, 1e-12);                      // C7
    EXPECT_DOUBLE_EQ(conv("in", 1.0), 0.0254);                        // C8
    EXPECT_DOUBLE_EQ(conv("lb", 1.0), 0.45359237);                    // C9
    EXPECT_NEAR(kLbf_to_N, 4.4482216152605, 0);                       // C10 (no lbf string in §1.2.1)
    EXPECT_NEAR(conv("lbf/in", 1.0), 175.126835246, 1e-9);           // C11
    EXPECT_NEAR(conv("psi", 1.0), 6894.75729317, 1e-8);              // C12
    EXPECT_DOUBLE_EQ(conv("bar", 1.0), 1e5);                          // C13
    EXPECT_DOUBLE_EQ(conv("kPa", 1.0), 1e3);                          // C13
    EXPECT_DOUBLE_EQ(conv("hp", 1.0), 745.69987158227);               // C14
    EXPECT_DOUBLE_EQ(conv("PS", 1.0), 735.49875);                     // C15
    EXPECT_DOUBLE_EQ(conv("kW", 1.0), 1e3);                           // C16
    EXPECT_DOUBLE_EQ(conv("degC", 25.0), 298.15);                     // C17
    EXPECT_DOUBLE_EQ(back("degC", 298.15), 25.0);                     // C17 back
    EXPECT_DOUBLE_EQ(9.80665 / kG_to_m_s2, 1.0);                      // C18
    EXPECT_DOUBLE_EQ(conv("mm", 1.0), 1e-3);                          // C23
    EXPECT_NEAR(conv("lbf*ft", 1.0), 1.35582, 1e-5);                  // C24
    EXPECT_DOUBLE_EQ(kLbfFt_to_N_m, 1.3558179483314004);
}

TEST(TUnit1, RoundTripEveryUnit) {
    const double samples[] = {-123.456, 0.001, 1.0, 7500.0, 3.3e5};
    for (const auto& u : all_units()) {
        if (u.dim == Dim::Text) continue;
        for (double v : samples) {
            const double r = from_si(to_si(v, u), u);
            EXPECT_NEAR(r, v, 1e-12 * std::max(1.0, std::abs(v))) << u.name;
        }
    }
}

TEST(TUnit1, EveryPhysicsModelUnitStringAccepted) {
    const char* listed[] = {"m",      "mm",     "in",        "m^2",  "m^3",  "kg",   "lb",  "kg*m^2", "s",
                            "N",      "N/m",    "lbf/in",    "N*s/m","N*m",  "lbf*ft","N*m/rad","N*m*s/rad",
                            "rad",    "deg",    "rad/s",     "rpm",  "m/s",  "km/h", "mph", "m/s^2",  "Pa",
                            "kPa",    "bar",    "psi",       "W",    "kW",   "hp",   "PS",  "K",      "degC",
                            "kg/m^3", "none",   "teeth",     "text"};
    for (const char* u : listed) EXPECT_TRUE(find_unit(u).has_value()) << u;
    EXPECT_EQ(std::size(listed), 39u);
}

TEST(TUnit1, MisspeltUnitsRejected) {
    for (const char* u : {"lbf-ft", "lbf.ft", "Nm", "N.m", "RPM", "km/hr", "deg C", "kg m^2", "", "N/mm"})
        EXPECT_FALSE(find_unit(u).has_value()) << u;
}

TEST(TUnit1, DatabaseRejectsUnknownUnitWithName) {
    nlohmann::json doc = {{"schema_version", "t"},
                          {"parameters",
                           {{"engine",
                             {{"peak_torque", {{"value", 150.0}, {"unit", "lbf-ft"}, {"status", "VERIFIED"}}}}}}}};
    try {
        ParameterDb::from_json(doc);
        FAIL() << "expected LoadError";
    } catch (const LoadError& e) {
        ASSERT_EQ(e.problems.size(), 1u);
        EXPECT_NE(e.problems[0].find("engine.peak_torque"), std::string::npos);
        EXPECT_NE(e.problems[0].find("lbf-ft"), std::string::npos);
    }
}

TEST(TUnit1, WrongDimensionRejected) {
    // A valid unit (lbf/in) on a torque field.
    nlohmann::json doc = {{"schema_version", "t"},
                          {"parameters", {{"g", {{"x", {{"value", 10.0}, {"unit", "lbf/in"}, {"status", "ASSUMED"}}}}}}}};
    const ParameterDb d = ParameterDb::from_json(doc);
    ParamReader rd(d, {});
    const double v = rd.scalar("g.x", Dim::Torque);
    EXPECT_TRUE(std::isnan(v));
    ASSERT_EQ(rd.problems().size(), 1u);
    EXPECT_NE(rd.problems()[0].find("g.x"), std::string::npos);
    EXPECT_THROW(rd.finish(), LoadError);
}

TEST(TUnit1, TableUnitParsing) {
    auto t = parse_table_unit("table[rpm, N*m]");
    ASSERT_TRUE(t.has_value());
    EXPECT_EQ((*t)[0].dim, Dim::AngVel);
    EXPECT_EQ((*t)[1].dim, Dim::Torque);
    EXPECT_FALSE(parse_table_unit("table[rpm, Nm]").has_value());
    EXPECT_FALSE(parse_table_unit("table[rpm]").has_value());
}
