#include "mx5/parameter_db.hpp"

#include <cmath>
#include <cstdio>
#include <fstream>
#include <limits>

namespace mx5 {

using nlohmann::json;
using units::Dim;

namespace {

std::string join_lines(const std::vector<std::string>& v) {
    std::string s = "parameter load refused (" + std::to_string(v.size()) + " problem(s)):";
    for (const auto& line : v) s += "\n  - " + line;
    return s;
}

std::string fmt(double x) {
    char buf[64];
    std::snprintf(buf, sizeof buf, "%.17g", x);
    return buf;
}

bool is_status(const std::string& s) {
    return s == "VERIFIED" || s == "PUBLISHED-INCOMPLETE" || s == "ESTIMATED" || s == "ASSUMED" ||
           s == "UNKNOWN";
}

bool all_numbers(const json& v) {
    if (v.is_number()) return true;
    if (!v.is_array() || v.empty()) return false;
    for (const auto& e : v)
        if (!all_numbers(e)) return false;
    return true;
}

bool all_positive_integers(const json& v) {
    if (v.is_number_integer() || v.is_number_unsigned()) return v.get<long long>() > 0;
    if (v.is_number_float()) return false;  // "14.0" or "14.5" is a transcription error, not a count
    if (!v.is_array() || v.empty()) return false;
    for (const auto& e : v)
        if (!all_positive_integers(e)) return false;
    return true;
}

// Validates a value against its unit string. Returns an empty string if fine.
std::string check_value(const json& value, const std::string& unit) {
    if (auto tbl = units::parse_table_unit(unit)) {
        if (!value.is_array() || value.empty()) return "table value must be a non-empty array of rows";
        for (const auto& row : value)
            if (!row.is_array() || row.size() != tbl->size() || !all_numbers(row))
                return "table row must hold " + std::to_string(tbl->size()) + " numbers";
        return {};
    }
    auto u = units::find_unit(unit);
    if (!u) return "unknown unit '" + unit + "' (PHYSICS_MODEL §1.2.1)";
    if (u->dim == Dim::Text) return value.is_string() ? std::string{} : "unit 'text' needs a string value";
    if (u->dim == Dim::Count)
        return all_positive_integers(value) ? std::string{} : "unit 'teeth' needs positive integers";
    return all_numbers(value) ? std::string{} : "numeric unit '" + unit + "' needs a number or array of numbers";
}

}  // namespace

LoadError::LoadError(std::vector<std::string> p) : std::runtime_error(join_lines(p)), problems(std::move(p)) {}

const char* source_name(Source s) {
    switch (s) {
        case Source::Database: return "database";
        case Source::TestValue: return "test value";
        case Source::TestOverride: return "test override of database value";
    }
    return "?";
}

ParameterDb ParameterDb::load_file(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    if (!in) throw LoadError({"cannot open parameter database '" + path + "'"});
    json doc;
    try {
        doc = json::parse(in);
    } catch (const std::exception& e) {
        throw LoadError({"parameter database '" + path + "' is not valid JSON: " + e.what()});
    }
    return from_json(doc);
}

ParameterDb ParameterDb::from_json(const json& doc) {
    ParameterDb db;
    std::vector<std::string> problems;
    if (doc.contains("schema_version") && doc["schema_version"].is_string())
        db.schema_version_ = doc["schema_version"].get<std::string>();
    else
        problems.push_back("schema_version missing");
    if (!doc.contains("parameters") || !doc["parameters"].is_object()) {
        problems.push_back("'parameters' object missing");
        throw LoadError(problems);
    }
    for (const auto& [group, entries] : doc["parameters"].items()) {
        if (!entries.is_object()) {
            problems.push_back(group + ": group is not an object");
            continue;
        }
        for (const auto& [name, e] : entries.items()) {
            const std::string path = group + "." + name;
            if (!e.is_object() || !e.contains("value") || !e.contains("unit") || !e.contains("status")) {
                problems.push_back(path + ": entry needs value, unit and status");
                continue;
            }
            RawParam p;
            p.path = path;
            p.value = e["value"];
            p.unit = e["unit"].is_string() ? e["unit"].get<std::string>() : "";
            p.status = e["status"].is_string() ? e["status"].get<std::string>() : "";
            if (e.contains("ref") && e["ref"].is_string()) p.ref = e["ref"].get<std::string>();
            if (!is_status(p.status)) {
                problems.push_back(path + ": status '" + p.status + "' not in the ADR-018 vocabulary");
                continue;
            }
            const bool is_null = p.value.is_null();
            if ((p.status == "UNKNOWN") != is_null) {
                problems.push_back(path + ": value must be null exactly when status is UNKNOWN");
                continue;
            }
            if (!units::find_unit(p.unit) && !units::parse_table_unit(p.unit)) {
                problems.push_back(path + ": unknown unit '" + p.unit + "' (PHYSICS_MODEL §1.2.1)");
                continue;
            }
            if (!is_null) {
                const std::string err = check_value(p.value, p.unit);
                if (!err.empty()) {
                    problems.push_back(path + ": " + err);
                    continue;
                }
            }
            db.params_.emplace(path, std::move(p));
        }
    }
    if (!problems.empty()) throw LoadError(problems);
    return db;
}

const RawParam* ParameterDb::find(const std::string& path) const {
    auto it = params_.find(path);
    return it == params_.end() ? nullptr : &it->second;
}

TestValues parse_test_values(const json& obj) {
    TestValues tv;
    std::vector<std::string> problems;
    if (obj.is_null()) return tv;
    if (!obj.is_object()) throw LoadError({"test_values must be an object"});
    for (const auto& [path, e] : obj.items()) {
        if (!e.is_object() || !e.contains("value") || !e.contains("unit")) {
            problems.push_back("test value " + path + ": needs value and unit");
            continue;
        }
        if (!e.contains("test_value") || !e["test_value"].is_boolean() || !e["test_value"].get<bool>()) {
            problems.push_back("test value " + path + ": not marked \"test_value\": true");
            continue;
        }
        TestValue t;
        t.value = e["value"];
        t.unit = e["unit"].is_string() ? e["unit"].get<std::string>() : "";
        if (e.contains("note") && e["note"].is_string()) t.note = e["note"].get<std::string>();
        if (e.contains("overrides_database") && e["overrides_database"].is_boolean())
            t.overrides_database = e["overrides_database"].get<bool>();
        const std::string err = check_value(t.value, t.unit);
        if (!err.empty() || t.value.is_null()) {
            problems.push_back("test value " + path + ": " + (err.empty() ? "value is null" : err));
            continue;
        }
        tv.emplace(path, std::move(t));
    }
    if (!problems.empty()) throw LoadError(problems);
    return tv;
}

ParamReader::ParamReader(const ParameterDb& db, const TestValues& tv) : db_(db), tv_(tv) {}

bool ParamReader::resolve(const std::string& path, Resolved& out) {
    const RawParam* p = db_.find(path);
    auto t = tv_.find(path);
    const bool known = p != nullptr && p->status != "UNKNOWN";
    if (known) {
        if (t != tv_.end()) {
            if (!t->second.overrides_database) {
                problems_.push_back(path + ": test value given for a known database value (" + p->status +
                                    ") without \"overrides_database\": true");
                return false;
            }
            out = {&t->second.value, t->second.unit, "TEST", "", Source::TestOverride};
            return true;
        }
        out = {&p->value, p->unit, p->status, p->ref, Source::Database};
        return true;
    }
    if (t != tv_.end()) {
        out = {&t->second.value, t->second.unit, "TEST", "", Source::TestValue};
        return true;
    }
    if (p)
        problems_.push_back(path + ": UNKNOWN in the database (value null) and no test value supplied");
    else
        problems_.push_back(path + ": not in the database and no test value supplied");
    return false;
}

void ParamReader::record(const std::string& path, const Resolved& r, const std::string& si_text) {
    used_.push_back({path, r.status, r.ref, r.source, si_text, r.unit});
}

double ParamReader::scalar(const std::string& path, Dim dim) {
    const double nan = std::numeric_limits<double>::quiet_NaN();
    Resolved r;
    if (!resolve(path, r)) return nan;
    auto u = units::find_unit(r.unit);
    if (!u) {
        problems_.push_back(path + ": unknown unit '" + r.unit + "'");
        return nan;
    }
    if (u->dim != dim) {
        problems_.push_back(path + ": unit '" + r.unit + "' is " + units::dim_name(u->dim) + ", field needs " +
                            units::dim_name(dim));
        return nan;
    }
    if (!r.value->is_number()) {
        problems_.push_back(path + ": expected a single number");
        return nan;
    }
    const double si = units::to_si(r.value->get<double>(), *u);
    record(path, r, fmt(si));
    return si;
}

std::vector<double> ParamReader::vector(const std::string& path, Dim dim) {
    Resolved r;
    if (!resolve(path, r)) return {};
    auto u = units::find_unit(r.unit);
    if (!u || u->dim != dim) {
        problems_.push_back(path + ": unit '" + r.unit + "' does not have dimension " + units::dim_name(dim));
        return {};
    }
    if (!r.value->is_array()) {
        problems_.push_back(path + ": expected an array of numbers");
        return {};
    }
    std::vector<double> out;
    std::string text = "[";
    for (const auto& e : *r.value) {
        if (!e.is_number()) {
            problems_.push_back(path + ": expected an array of numbers");
            return {};
        }
        out.push_back(units::to_si(e.get<double>(), *u));
        text += (out.size() > 1 ? ", " : "") + fmt(out.back());
    }
    record(path, r, text + "]");
    return out;
}

std::vector<std::vector<double>> ParamReader::table(const std::string& path, const std::vector<Dim>& dims) {
    Resolved r;
    if (!resolve(path, r)) return {};
    auto cols = units::parse_table_unit(r.unit);
    if (!cols || cols->size() != dims.size()) {
        problems_.push_back(path + ": unit '" + r.unit + "' is not a " + std::to_string(dims.size()) + "-column table");
        return {};
    }
    for (std::size_t c = 0; c < dims.size(); ++c)
        if ((*cols)[c].dim != dims[c]) {
            problems_.push_back(path + ": table column " + std::to_string(c) + " has dimension " +
                                units::dim_name((*cols)[c].dim) + ", needs " + units::dim_name(dims[c]));
            return {};
        }
    std::vector<std::vector<double>> rows;
    for (const auto& row : *r.value) {
        std::vector<double> out;
        for (std::size_t c = 0; c < dims.size(); ++c) out.push_back(units::to_si(row[c].get<double>(), (*cols)[c]));
        rows.push_back(std::move(out));
    }
    record(path, r, std::to_string(rows.size()) + " rows");
    return rows;
}

std::vector<std::pair<int, int>> ParamReader::teeth_pairs(const std::string& path) {
    Resolved r;
    if (!resolve(path, r)) return {};
    if (r.unit != "teeth" || !r.value->is_array()) {
        problems_.push_back(path + ": expected unit 'teeth' with [[drive, driven], ...]");
        return {};
    }
    std::vector<std::pair<int, int>> out;
    std::string text;
    for (const auto& pr : *r.value) {
        if (!pr.is_array() || pr.size() != 2 || !all_positive_integers(pr)) {
            problems_.push_back(path + ": each entry must be a pair of positive integers");
            return {};
        }
        out.emplace_back(pr[0].get<int>(), pr[1].get<int>());
        text += std::to_string(out.back().first) + "/" + std::to_string(out.back().second) + " ";
    }
    record(path, r, text);
    return out;
}

std::vector<int> ParamReader::teeth_list(const std::string& path) {
    Resolved r;
    if (!resolve(path, r)) return {};
    if (r.unit != "teeth" || !r.value->is_array() || !all_positive_integers(*r.value)) {
        problems_.push_back(path + ": expected unit 'teeth' with a list of positive integers");
        return {};
    }
    std::vector<int> out;
    std::string text;
    for (const auto& e : *r.value) {
        if (!e.is_number_integer()) {
            problems_.push_back(path + ": expected a flat list of tooth counts");
            return {};
        }
        out.push_back(e.get<int>());
        text += std::to_string(out.back()) + " ";
    }
    record(path, r, text);
    return out;
}

void ParamReader::finish() const {
    if (!problems_.empty()) throw LoadError(problems_);
}

}  // namespace mx5
