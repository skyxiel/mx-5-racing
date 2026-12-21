// Parameter database loader (boundary B1, PHYSICS_MODEL §1.2.1; ADR-016, ADR-018, ADR-019).
// Reads config/vehicle/mx5_cup_2026.json read-only, validates every entry, converts to SI on
// request, refuses UNKNOWN values the model needs (reporting every missing name at once), and
// records the provenance (status, register id, source) of every value it hands out.
#pragma once
#include <map>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

#include <nlohmann/json.hpp>

#include "mx5/units.hpp"

namespace mx5 {

struct LoadError : std::runtime_error {
    std::vector<std::string> problems;  // one line per refused / missing / invalid parameter
    explicit LoadError(std::vector<std::string> p);
};

struct RawParam {
    std::string path;    // "<group>.<name>", e.g. "suspension.spring_rate_front"
    nlohmann::json value;
    std::string unit;
    std::string status;  // VERIFIED / PUBLISHED-INCOMPLETE / ESTIMATED / ASSUMED / UNKNOWN
    std::string ref;     // RESEARCH_REGISTER id(s), may be empty
};

class ParameterDb {
public:
    static ParameterDb load_file(const std::string& path);
    static ParameterDb from_json(const nlohmann::json& doc);  // throws LoadError on any invalid entry
    const RawParam* find(const std::string& path) const;
    const std::string& schema_version() const { return schema_version_; }
    std::size_t size() const { return params_.size(); }

private:
    std::string schema_version_;
    std::map<std::string, RawParam> params_;  // ordered: deterministic iteration
};

// A value supplied by a headless scenario for a parameter that is UNKNOWN in (or absent from) the
// database. It must carry "test_value": true; overriding a known database value additionally needs
// "overrides_database": true. Test values never come from Godot (ADR-028 rule, applied here too).
struct TestValue {
    nlohmann::json value;
    std::string unit;
    std::string note;
    bool overrides_database = false;
};
using TestValues = std::map<std::string, TestValue>;
TestValues parse_test_values(const nlohmann::json& obj);  // throws LoadError if not marked

enum class Source { Database, TestValue, TestOverride };
const char* source_name(Source s);

struct UsedParam {
    std::string path;
    std::string status;  // database status, or "TEST" for test values
    std::string ref;
    Source source;
    std::string si_value;  // human-readable SI value (for telemetry headers and reports)
    std::string unit_in;   // unit as written in the source
};

// Reads parameters for one model. Missing / refused values are collected; finish() throws one
// LoadError listing all of them, so a single run reports every gap.
class ParamReader {
public:
    ParamReader(const ParameterDb& db, const TestValues& tv);

    double scalar(const std::string& path, units::Dim dim);
    std::vector<double> vector(const std::string& path, units::Dim dim);
    // Table with one unit per column (e.g. table[rpm, N*m]); returns rows in SI.
    std::vector<std::vector<double>> table(const std::string& path, const std::vector<units::Dim>& dims);
    // Gear tooth pairs [[drive, driven], ...] (unit "teeth", positive integers).
    std::vector<std::pair<int, int>> teeth_pairs(const std::string& path);
    std::vector<int> teeth_list(const std::string& path);

    void finish() const;  // throws LoadError if anything was missing or invalid
    const std::vector<UsedParam>& used() const { return used_; }
    const std::vector<std::string>& problems() const { return problems_; }

private:
    struct Resolved {
        const nlohmann::json* value = nullptr;
        std::string unit;
        std::string status;
        std::string ref;
        Source source = Source::Database;
    };
    bool resolve(const std::string& path, Resolved& out);
    void record(const std::string& path, const Resolved& r, const std::string& si_text);

    const ParameterDb& db_;
    TestValues tv_;  // owned copy: callers may pass a temporary
    std::vector<UsedParam> used_;
    std::vector<std::string> problems_;
};

}  // namespace mx5
