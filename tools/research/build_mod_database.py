"""Checks and builds the MX-5 modification research database (research/modifications/README.md).

    python tools/research/build_mod_database.py            check, then write the generated deliverables
    python tools/research/build_mod_database.py --check    check only (exit code 1 on errors)
    python tools/research/build_mod_database.py --check --only C    only fragments whose file name starts with C

Checks that a published number appears in a quote of its source, that the unit conversion is right, that every
reference resolves, and that the stated confidence is not higher than the evidence allows. No network access.
"""
from __future__ import annotations

import argparse
import csv
import json
import math
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "research" / "modifications"
GENS = ["NA", "NB", "NC", "ND"]
EVIDENCE = {"measured", "manufacturer_claim", "published_estimate", "owner_report", "engineering_assumption"}
ACCESS = {"read", "excerpt", "repo"}
CONF = ["low", "medium", "high"]
BASIS = {"manufacturer_stated", "retailer_stated", "owner_report", "unknown"}
COMPLEXITY = {"low", "medium", "high", "specialist", "unknown"}
COVERAGE = {"entries", "none_found", "not_applicable", "not_searched"}
G = 9.80665

# published unit (lower case, no spaces) -> (canonical unit, factor, offset)
UNITS: dict[str, tuple[str, float, float]] = {
    "kg": ("kg", 1, 0), "kgs": ("kg", 1, 0), "g": ("kg", 1e-3, 0), "lb": ("kg", 0.45359237, 0), "lbs": ("kg", 0.45359237, 0),
    "pounds": ("kg", 0.45359237, 0), "oz": ("kg", 0.028349523, 0),
    "m": ("m", 1, 0), "mm": ("m", 1e-3, 0), "cm": ("m", 1e-2, 0), "in": ("m", 0.0254, 0), "inch": ("m", 0.0254, 0),
    "inches": ("m", 0.0254, 0), '"': ("m", 0.0254, 0), "”": ("m", 0.0254, 0), "ft": ("m", 0.3048, 0),
    "n/mm": ("N/m", 1e3, 0), "n/m": ("N/m", 1, 0), "kn/m": ("N/m", 1e3, 0), "kg/mm": ("N/m", G * 1e3, 0), "kgf/mm": ("N/m", G * 1e3, 0),
    "k": ("N/m", G * 1e3, 0), "lb/in": ("N/m", 175.126835, 0), "lbs/in": ("N/m", 175.126835, 0), "lbf/in": ("N/m", 175.126835, 0), "lb/inch": ("N/m", 175.126835, 0),
    "nm": ("N*m", 1, 0), "n*m": ("N*m", 1, 0), "n·m": ("N*m", 1, 0), "lb-ft": ("N*m", 1.355818, 0), "lbft": ("N*m", 1.355818, 0),
    "ft-lb": ("N*m", 1.355818, 0), "ft-lbs": ("N*m", 1.355818, 0), "ftlb": ("N*m", 1.355818, 0), "ftlbs": ("N*m", 1.355818, 0),
    "lb.ft": ("N*m", 1.355818, 0), "lbs-ft": ("N*m", 1.355818, 0), "lb/ft": ("N*m", 1.355818, 0), "ft/lbs": ("N*m", 1.355818, 0),
    "kgm": ("N*m", G, 0), "kg-m": ("N*m", G, 0), "kgf-m": ("N*m", G, 0), "kgf.m": ("N*m", G, 0),
    "kw": ("W", 1e3, 0), "hp": ("W", 745.699872, 0), "bhp": ("W", 745.699872, 0), "whp": ("W", 745.699872, 0), "rwhp": ("W", 745.699872, 0),
    "ps": ("W", 735.49875, 0), "cv": ("W", 735.49875, 0),
    "psi": ("Pa", 6894.757, 0), "bar": ("Pa", 1e5, 0), "kpa": ("Pa", 1e3, 0), "pa": ("Pa", 1, 0),
    "°c": ("K", 1, 273.15), "c": ("K", 1, 273.15), "degc": ("K", 1, 273.15), "ºc": ("K", 1, 273.15),
    "°f": ("K", 5 / 9, 273.15 - 32 * 5 / 9), "f": ("K", 5 / 9, 273.15 - 32 * 5 / 9), "degf": ("K", 5 / 9, 273.15 - 32 * 5 / 9), "ºf": ("K", 5 / 9, 273.15 - 32 * 5 / 9),
    "rpm": ("rpm", 1, 0), "deg": ("deg", 1, 0), "°": ("deg", 1, 0), "degrees": ("deg", 1, 0), "degree": ("deg", 1, 0), "º": ("deg", 1, 0),
    "l": ("m^3", 1e-3, 0), "litres": ("m^3", 1e-3, 0), "litre": ("m^3", 1e-3, 0), "liters": ("m^3", 1e-3, 0), "cc": ("m^3", 1e-6, 0),
    "qt": ("m^3", 9.46352946e-4, 0), "quart": ("m^3", 9.46352946e-4, 0), "quarts": ("m^3", 9.46352946e-4, 0),
    "n": ("N", 1, 0), "lbf": ("N", 4.4482216, 0), "kgf": ("N", G, 0), "m^2": ("m^2", 1, 0), "m²": ("m^2", 1, 0),
    "£": ("GBP", 1, 0), "gbp": ("GBP", 1, 0), "$": ("USD", 1, 0), "usd": ("USD", 1, 0), "€": ("EUR", 1, 0), "eur": ("EUR", 1, 0),
    "%": ("%", 1, 0), "horsepower": ("W", 745.699872, 0), "second": ("s", 1, 0), "usqt": ("m^3", 9.46352946e-4, 0), "ml": ("m^3", 1e-6, 0), "nm/deg": ("N*m/deg", 1, 0), "usquarts": ("m^3", 9.46352946e-4, 0), "usquart": ("m^3", 9.46352946e-4, 0), "usgallon": ("m^3", 3.785411784e-3, 0), "usgallons": ("m^3", 3.785411784e-3, 0), "mph": ("m/s", 0.44704, 0), "km/h": ("m/s", 1 / 3.6, 0), "kph": ("m/s", 1 / 3.6, 0), "s": ("s", 1, 0), "sec": ("s", 1, 0),
    "seconds": ("s", 1, 0), "": ("none", 1, 0), "none": ("none", 1, 0), ":1": ("none", 1, 0), "kg*m^2": ("kg*m^2", 1, 0), "cfm": ("m^3/s", 4.71947443e-4, 0),
}
CANON = {u[0] for u in UNITS.values()} | {"text", "kg*m^2", "USD", "JPY", "AUD", "EUR", "GBP", "J/K", "N*m/deg", "N*m/rad", "N/m", "table", "K_diff"}
NUM = re.compile(r"[-+−–]?\d[\d,]*(?:\.\d+)?|[-+−–]?\.\d+")
FRACTION = re.compile(r"(\d+)[- ](\d+)/(\d+)|(?<![\d.])(\d+)/(\d+)(?![\d/])")


def norm(s: str) -> str:
    s = s.lower().replace("−", "-").replace("–", "-").replace("—", "-").replace("\u00a0", " ").replace("’", "'").replace("“", '"').replace("”", '"')
    return re.sub(r"\s+", "", s)


def num(s: str) -> float:
    return float(s.replace(",", "").replace("−", "-").replace("–", "-").replace("+", ""))


def parse_published(text: str) -> tuple[list[float], str, bool]:
    """Numbers and the unit in a published string: '10 kg/mm' -> ([10], 'kg/mm', True), '8-10 kg' -> ([8, 10], 'kg', True).
    False = the unit is not printed right after the number (table heading, or words in between)."""
    t = text.strip()
    f = FRACTION.search(t)
    if f and "/" in f.group(0) and re.search(r'(in|inch|inches|")\s*$', t.lower().replace("”", '"')):
        v = float(f.group(1)) + float(f.group(2)) / float(f.group(3)) if f.group(1) else float(f.group(4)) / float(f.group(5))
        return [v], "in", True
    if re.match(r"^\s*\d+(\.\d+)?\s*:\s*1\s*$", t):
        return [float(t.split(":")[0])], "", True
    m = list(NUM.finditer(t))
    if not m:
        return [], "", True
    vals = [num(m[0].group())]
    unit = t[m[-1].end():].strip()
    for x in m[1:]:
        v = num(x.group())
        vals.append(abs(v) if t[x.start()] in "-–−" and vals[0] >= 0 else v)   # the dash of a range, not a sign
    head = t[: m[0].start()].strip()
    if head and head[-1] in "£$€":
        unit = head[-1]
    unit = unit.lstrip("+-–|· ").replace("′", " ")
    whole = re.sub(r"\s+", "", unit.lower()).rstrip(".")
    if whole not in UNITS:   # "4.5 US quarts with filter", "7.5 kg |": the unit is the first word or two after the number
        words = re.sub(r"[|·,;()\[\]]", " ", unit.lower()).split()
        for n in (2, 1):
            if len(words) >= n and "".join(words[:n]).rstrip(".") in UNITS:
                return vals, "".join(words[:n]).rstrip("."), False
        if not words or words[0] in ("x", "×", "/", "and"):
            return vals, "", False
    return vals, whole, whole != ""


class Checker:
    def __init__(self) -> None:
        self.errors: list[str] = []
        self.warnings: list[str] = []
        self.unparsed = 0
        self.checked_numbers = 0

    def err(self, where: str, msg: str) -> None:
        self.errors.append(f"{where}: {msg}")

    def warn(self, where: str, msg: str) -> None:
        self.warnings.append(f"{where}: {msg}")

    def value(self, where: str, v: dict, sources: dict[str, dict], want_unit: str | None = None) -> None:
        for k in ("parameter", "unit"):
            if k not in v:
                self.err(where, f"value without '{k}'")
                return
        where = f"{where}.{v['parameter']}"
        unit, val = v["unit"], v.get("value")
        if unit not in CANON:
            self.err(where, f"unit '{unit}' is not a database unit")
        if want_unit and unit != want_unit:
            self.err(where, f"unit must be {want_unit}")
        if v.get("evidence") not in EVIDENCE:
            self.err(where, f"evidence '{v.get('evidence')}' is not one of {sorted(EVIDENCE)}")
        if val is None:
            self.err(where, "null value: leave the value out and add a line to 'gaps'")
            return
        pub = v.get("as_published")
        if pub is None:
            if v.get("evidence") != "engineering_assumption" or not v.get("derived_from"):
                self.err(where, "no as_published text: only an engineering_assumption with 'derived_from' may omit it")
            return
        src = sources.get(v.get("source") or "")
        if src is None:
            self.err(where, f"source '{v.get('source')}' not found")
            return
        if not any(norm(str(pub)) in norm(q) for q in src.get("quotes", [])):
            self.err(where, f"'{pub}' does not appear in any quote of {src['id']}")
        if unit in ("text", "table"):
            return
        self.checked_numbers += 1
        if v.get("hand_checked"):   # a form the parser cannot read; the field says how it was converted
            self.unparsed += 1
            return
        nums, pu, exact = parse_published(str(pub))
        if not nums or pu not in UNITS:
            self.unparsed += 1
            self.warn(where, f"could not parse '{pub}' (unit '{pu}'): conversion not checked")
            return
        canon, f, off = UNITS[pu]
        if canon == "K" and unit == "K_diff":
            off = 0.0
        elif canon == "kg" and unit == "N":   # "193 lbs of downforce": pounds of force
            f *= G
        elif canon != unit:
            got = val if isinstance(val, list) else [val]
            fits = [u for u, (c2, f2, o2) in UNITS.items() if c2 == unit and all(any(abs(abs(n) * f2 + o2 - abs(x)) <= 0.006 * abs(x) for n in nums) for x in got)]
            if exact or not fits:
                self.err(where, f"'{pub}' is {canon}, the entry says {unit}" + ("" if exact else " and no known unit gives the stored value"))
            else:
                self.unparsed += 1
                self.warn(where, f"'{pub}': unit not printed beside the number; the stored value fits '{fits[0]}'")
            return
        want = [n * f + off for n in nums]
        got = val if isinstance(val, list) else [val]
        if len(got) != len(want) and len(got) == 1:
            self.err(where, f"'{pub}' has {len(want)} numbers, value has one: use a range [lo, hi] or quote one number")
            return
        for a, b in zip(sorted(map(abs, got)), sorted(map(abs, want))):
            if abs(a - b) > max(0.006 * abs(b), 1e-9):
                self.err(where, f"'{pub}' converts to {b:.6g} {unit}, the entry says {a:.6g}")


def load(folder: str, key: str, only: str | None) -> list[tuple[str, dict]]:
    out = []
    for f in sorted((ROOT / "data" / folder).glob("*.json")):
        if only and not f.stem.upper().startswith(only.upper()):
            continue
        out += [(f.stem, x) for x in json.loads(f.read_text(encoding="utf-8"))[key]]
    return out


NOT_PHYSICAL = {"text", "USD", "EUR", "GBP", "AUD", "JPY"}


def real_curves(e: dict) -> list[dict]:
    """Curves with enough points to be one; a lone peak is a figure, not a curve."""
    return [c for c in (e.get("performance_effect") or {}).get("curves", []) if len(c.get("points", [])) >= 5]


def physical_values(e: dict) -> list[dict]:
    """The numbers of an entry that describe the part or its effect (not words, not prices)."""
    vs = e.get("modified_spec", []) + (e.get("performance_effect") or {}).get("values", [])
    if e.get("mass_change"):
        vs = vs + [e["mass_change"]]
    return [v for v in vs if "baseline" not in v and v.get("unit") not in NOT_PHYSICAL]


def max_confidence(e: dict, sources: dict[str, dict]) -> str:
    """high = every physical number comes from an opened (or registered) page, and from the maker or two independent publishers;
    medium = at least one physical number (or, without numbers, the product itself) comes from an opened page; low = the rest."""
    used = [sources[s] for s in e.get("sources", []) if s in sources]
    read = [s for s in used if s["access"] == "read"]
    nums = [v for v in physical_values(e) if v.get("source") in sources]
    opened = bool(nums) and all(sources[v["source"]]["access"] in ("read", "repo") for v in nums)
    if read and opened and (any(s["type"] <= 3 for s in read) or len({s["publisher"].strip().lower() for s in read}) >= 2):
        return "high"
    some = any(sources[v["source"]]["access"] in ("read", "repo") for v in nums)
    return "medium" if read and (some or not nums) else "low"


# For each parameter the physics uses today: the published figure it needs. Everything else is not enough to build the part.
USABLE = [
    (r"NEW:mass_item$", r"^mass_change$|^part_mass$"),
    (r"engine\.wot_torque_curve", r"^CURVE$"),
    (r"engine\.rev_limit", r"^rev_limit"),
    (r"engine\.rotating_inertia", r"moment_of_inertia"),
    (r"transmission\.clutch_torque_capacity", r"^clutch_torque_capacity"),
    (r"transmission\.ring_and_pinion", r"final_drive"),
    (r"transmission\.gear_ratios", r"^gear_ratio_1$"),
    (r"transmission\.lsd_", r"^lsd_locking|^torque_bias_ratio|^initial_torque"),
    (r"suspension\.spring_rate_front", r"^spring_rate_front"),
    (r"suspension\.arb_", r"^bar_diameter"),
    (r"NEW:suspension\.ride_height_change", r"^drop"),
    (r"tyre\.wheel_spin_inertia", r"^mass_per_wheel$"),
    (r"tyre\.radius_unloaded", r"^overall_diameter"),
    (r"dimensions_mass\.track_", r"^track_change"),
    (r"aero\.drag_area_CdA", r"^delta_CdA"),
]
PARTLY = [(r"engine\.wot_torque_curve", r"^peak_(power|torque)|_gain|^torque_plateau"), (r"engine\.rotating_inertia", r"^flywheel_mass|^rod_mass|^mass_change")]
# Engine parts bought for something else than a new torque curve; every other engine part is unusable without its curve.
NOT_FOR_POWER = {"exhaust_systems", "catalytic_converters", "rpm_limit", "connecting_rods", "engine_balancing", "crankshafts", "valve_springs", "engine_management", "intercoolers"}
# The figure a topic is about. None = its main effect has no model yet, so no entry can be usable however much else is known.
MAIN: dict[str, str | None] = {
    "lowering_springs": r"^spring_rate_front", "coilovers": r"^spring_rate_front", "performance_dampers": None, "anti_roll_bars": r"^bar_diameter",
    "lightweight_flywheels": r"moment_of_inertia",
    "lightweight_alloy_wheels": r"^mass_per_wheel$", "forged_wheels": r"^mass_per_wheel$", "wheel_width": r"^mass_per_wheel$",
    **{t: None for t in ("road_tyres", "track_tyres", "semi_slick_tyres", "racing_slicks", "wet_tyres", "tyre_construction")},          # grip
    **{t: None for t in ("front_strut_braces", "rear_strut_braces", "frame_rail_braces", "underbody_bracing", "subframe_reinforcement")},  # stiffness
    "intercoolers": None, "engine_management": None, "engine_balancing": None, "connecting_rods": None, "valve_springs": None,             # heat, strength
}
NO_MODEL_CATEGORIES = {"D", "G", "H"}   # brakes from hardware and heat, downforce, engine heat: not modelled
READY = ["usable now", "peak figures only", "figure, but no model that uses it", "no physical figure found"]


def readiness(e: dict, sims: dict[str, dict]) -> str:
    """Could this entry become a part today? "usable now" = it has a figure that a working part of the physics reads (for a
    generation that has a vehicle file); it does not mean the figure is good: see its confidence."""
    names = [v.get("parameter", "mass_change") for v in physical_values(e)] + ["CURVE"] * len(real_curves(e))
    if e["performance_effect"].get("curves") and "CURVE" not in names:
        names.append("peak_power")   # printed peaks without a curve
    if not names:
        return READY[3]
    acting = [p["parameter"] for p in e["physics"] if sims[p["parameter"]]["model"] == "acts"]
    needs_curve = e["category"] == "A" and e["topic"] not in NOT_FOR_POWER and "CURVE" not in names
    main = MAIN.get(e["topic"], "")
    blocked = needs_curve or main is None or e["category"] in NO_MODEL_CATEGORIES or (main and not any(re.search(main, n) for n in names))
    for label, rules in ((READY[0], [] if blocked else USABLE), (READY[1], PARTLY)):
        if any(re.search(a, q) and re.search(b, n) for a, b in rules for q in acting for n in names):
            return label
    return READY[2]


def check(only: str | None = None):
    c = Checker()
    topics = json.loads((ROOT / "data" / "topics.json").read_text(encoding="utf-8"))
    sims = {p["parameter"]: p for p in json.loads((ROOT / "data" / "sim_parameters.json").read_text(encoding="utf-8"))["parameters"]}
    sources: dict[str, dict] = {}
    for stem, s in load("sources", "sources", only):
        w = f"sources/{stem}/{s.get('id')}"
        for k in ("id", "title", "publisher", "type", "url", "published", "accessed", "access", "quotes"):
            if k not in s:
                c.err(w, f"missing '{k}'")
        if s.get("id") in sources:
            c.err(w, "id used twice")
        if s.get("access") not in ACCESS:
            c.err(w, f"access '{s.get('access')}'")
        if s.get("access") == "repo" and not s.get("rr_id"):
            c.err(w, "a repo source needs its rr_id")
        if not isinstance(s.get("type"), int) or not 1 <= s["type"] <= 7:
            c.err(w, "type must be 1..7")
        if not str(s.get("url", "")).startswith("http") and s.get("access") != "repo":
            c.err(w, "url must start with http")
        if not s.get("quotes"):
            c.err(w, "no quotes")
        s.setdefault("quotes", [])
        s.setdefault("publisher", "?")
        sources[s.get("id", "?")] = s

    bpath = ROOT / "data" / "baselines.json"
    baselines = json.loads(bpath.read_text(encoding="utf-8")) if bpath.exists() else {"generations": {}}
    base_keys: set[str] = set()
    check_base = not only or only.upper().startswith("Z")   # the baseline fragment is Z
    engines: dict[str, set[str]] = {}
    for g, gd in baselines["generations"].items():
        engines[g] = {x["code"] for x in gd.get("engines", [])}
        for v in gd.get("values", []):
            base_keys.add(f"{g}.{v['parameter']}")
            if check_base:
                c.value(f"baselines/{g}", v, sources)
        for x in gd.get("engines", []):
            for v in x.get("values", []):
                base_keys.add(f"{g}.{x['code']}.{v['parameter']}")
                if check_base:
                    c.value(f"baselines/{g}/{x['code']}", v, sources)

    limits = {f"{g}.{x['code']}": v["value"] for g, gd in baselines["generations"].items() for x in gd.get("engines", []) for v in x.get("values", [])
              if v["parameter"] == "rev_limit" and isinstance(v["value"], (int, float))}
    entries = load("entries", "entries", only)
    seen: set[str] = set()
    for stem, e in entries:
        w = f"entries/{stem}/{e.get('id')}"
        for k in ("id", "name", "category", "topic", "generations", "engines", "compatibility", "manufacturer", "product", "part_number", "stock_spec",
                  "modified_spec", "performance_effect", "mass_change", "cost_gbp", "installation", "dependencies", "interactions", "physics",
                  "sources", "confidence", "confidence_reason", "gaps"):
            if k not in e:
                c.err(w, f"missing '{k}'")
        if any(k not in e for k in ("id", "category", "topic", "generations", "sources", "confidence")):
            continue
        if e["id"] in seen:
            c.err(w, "id used twice")
        seen.add(e["id"])
        cat = topics["categories"].get(e["category"])
        if cat is None or e["topic"] not in cat["topics"]:
            c.err(w, f"topic '{e['topic']}' is not in category {e['category']}")
        elif not re.fullmatch(cat["prefix"] + r"-\d{3}", e["id"]):
            c.err(w, f"id must look like {cat['prefix']}-001")
        if not e["generations"] or any(g not in GENS for g in e["generations"]):
            c.err(w, f"generations {e['generations']}")
        if not e.get("engines") and not (e.get("compatibility") or {}).get("notes"):
            c.err(w, "no engine listed: compatibility.notes must say what is unconfirmed")
        for x in e.get("engines", []):
            if x != "all" and engines and not any(x in engines.get(g, set()) for g in e["generations"]):
                c.err(w, f"engine '{x}' is not in data/baselines.json for {e['generations']}")
        comp = e.get("compatibility") or {}
        if comp.get("basis") not in BASIS:
            c.err(w, f"compatibility basis '{comp.get('basis')}'")
        elif comp["basis"] != "unknown" and comp.get("source") not in sources:
            c.err(w, "compatibility needs a source")
        for s in e["sources"]:
            if s not in sources:
                c.err(w, f"source '{s}' not found")
        vals = [("stock", v) for v in e.get("stock_spec", [])] + [("modified", v) for v in e.get("modified_spec", [])]
        perf = e.get("performance_effect") or {}
        vals += [("effect", v) for v in perf.get("values", [])]
        for part, v in vals:
            if "baseline" in v:
                if base_keys and v["baseline"] not in base_keys:
                    c.err(w, f"baseline '{v['baseline']}' not in data/baselines.json")
            else:
                c.value(f"{w}.{part}", v, sources)
                if v.get("source") and v["source"] not in e["sources"]:
                    c.err(w, f"source {v['source']} is used but not listed in 'sources'")
        for cv in perf.get("curves", []):
            if cv.get("source") not in sources or cv.get("evidence") not in EVIDENCE or not cv.get("points"):
                c.err(w, "curve needs points, evidence and a known source")
            elif [p[0] for p in cv["points"]] != sorted(p[0] for p in cv["points"]):
                c.err(w, "curve points must be in ascending order")
        for v in e.get("stock_spec", []):
            if "baseline" not in v and base_keys and any(f"{g}{x}.{v.get('parameter')}" in base_keys for g in e["generations"] for x in [""] + [f".{n}" for n in e.get("engines", [])]):
                c.warn(f"{w}.stock.{v.get('parameter')}", "data/baselines.json has this stock value: refer to it")
        nums = {v.get("parameter"): v["value"] for v in physical_values(e) if isinstance(v.get("value"), (int, float))}
        words = " ".join(e["gaps"] + e["interactions"] + [d["what"] for k in e["dependencies"].values() for d in k]).lower()
        for cv in real_curves(e):
            if cv.get("quantity") == "torque" and cv.get("basis") == "crank" and nums.get("peak_power") and cv.get("points"):
                top = max(t * n * math.pi / 30 for n, t in cv["points"])
                if abs(top / nums["peak_power"] - 1) > 0.05:
                    c.warn(w, f"the torque curve peaks at {top / 745.7:.0f} bhp, the printed peak is {nums['peak_power'] / 745.7:.0f} bhp")
        for x in e.get("engines", []):
            for g in e["generations"]:
                lim = limits.get(f"{g}.{x}")
                if lim and nums.get("peak_power_rpm", 0) > lim * 1.001 and "rev_limit" not in nums and "limit" not in words:
                    c.warn(w, f"peak power at {nums['peak_power_rpm']:.0f} rpm is above the stock limit of {lim:.0f} rpm ({x}): say what the limiter is")
        if e.get("mass_change"):
            c.value(f"{w}.mass_change", {"parameter": "mass_change", **e["mass_change"]}, sources, "kg")
        cost = e.get("cost_gbp")
        if cost:
            if cost.get("converted"):
                c.err(w, "converted prices are not allowed in cost_gbp: record the foreign price in modified_spec")
            c.value(f"{w}.cost", {"parameter": "cost", "unit": "GBP", "evidence": "manufacturer_claim", **{k: cost.get(k) for k in ("as_published", "value", "source")}}, sources, "GBP")
        if (e.get("installation") or {}).get("complexity") not in COMPLEXITY:
            c.err(w, "installation complexity")
        dep = e.get("dependencies") or {}
        for kind in ("mandatory", "recommended", "optional"):
            for d in dep.get(kind, []):
                if not d.get("what") or not d.get("why") or d.get("basis") not in ("source", "engineering"):
                    c.err(w, f"{kind} dependency needs what, why and basis source|engineering")
                elif d["basis"] == "source" and d.get("source") not in sources:
                    c.err(w, f"{kind} dependency '{d['what']}' says it has a source but names none")
        if not e.get("physics"):
            c.err(w, "no physics parameters (use NEW:none when there is no effect)")
        for p in e.get("physics", []):
            if p.get("parameter") not in sims:
                c.err(w, f"physics parameter '{p.get('parameter')}' is not in data/sim_parameters.json")
        if e["confidence"] not in CONF:
            c.err(w, f"confidence '{e['confidence']}'")
        else:
            cap = max_confidence(e, sources)
            if CONF.index(e["confidence"]) > CONF.index(cap):
                c.err(w, f"confidence '{e['confidence']}' is higher than its sources allow ('{cap}')")

    coverage: dict[tuple[str, str], dict] = {}
    by_topic = Counter((e["topic"], g) for _, e in entries for g in e.get("generations", []))
    for stem, r in load("coverage", "coverage", only):
        w = f"coverage/{stem}/{r.get('topic')}/{r.get('generation')}"
        if r.get("status") not in COVERAGE:
            c.err(w, f"status '{r.get('status')}'")
        n = by_topic[(r.get("topic"), r.get("generation"))]
        if r.get("status") == "entries" and n == 0:
            c.err(w, "says 'entries' but there are none")
        if r.get("status") in ("none_found", "not_applicable") and n:
            c.err(w, f"says '{r['status']}' but there are {n} entries")
        if r.get("status") != "entries" and not r.get("note"):
            c.err(w, "needs a note: what was searched, or why it does not apply")
        coverage[(r.get("topic"), r.get("generation"))] = r
    if not only:
        for cat in topics["categories"].values():
            for t in cat["topics"]:
                for g in GENS:
                    if (t, g) not in coverage:
                        c.warn("coverage", f"{t}/{g} has no coverage row")
    return c, topics, sims, sources, baselines, [e for _, e in entries], coverage


# ------------------------------------------------------------------ output

def fmt(v: dict) -> str:
    if "baseline" in v:
        return f"stock value `{v['baseline']}`"
    name = v["parameter"].replace("_", " ")
    if v["unit"] == "text":
        body = str(v["value"])
    else:
        val = v["value"]
        si = " to ".join(f"{x:.4g}" for x in val) if isinstance(val, list) else f"{val:.4g}" if isinstance(val, (int, float)) else str(val)
        body = f"{v['as_published']} ({si} {v['unit']})" if v.get("as_published") else f"{si} {v['unit']} (derived: {v.get('derived_from')})"
    src = f", {v['source']}" if v.get("source") else ""
    note = f". {v['note']}" if v.get("note") else ""
    return f"{name}: {body} [{v['evidence'].replace('_', ' ')}{src}]{note}"


def cell(s: str) -> str:
    return str(s).replace("|", "\\|").replace("\n", " ")


def csv_rows(entries: list[dict], sources: dict[str, dict], sims: dict[str, dict]):
    for e in entries:
        dep = e["dependencies"]
        cost = e["cost_gbp"]
        mass = e["mass_change"]
        yield {
            "Modification ID": e["id"], "Name": e["name"], "Category": e["category"], "Topic": e["topic"], "Generation": " ".join(e["generations"]),
            "Compatible engine": "; ".join(e["engines"]) or "unconfirmed", "Compatibility basis": e["compatibility"]["basis"], "Manufacturer": e["manufacturer"] or "unknown", "Product": e["product"] or "unknown",
            "Part number": e["part_number"] or "unknown",
            "Stock specification": "; ".join(map(fmt, e["stock_spec"])) or "unknown", "Modified specification": "; ".join(map(fmt, e["modified_spec"])) or "unknown",
            "Performance effect": " ".join([e["performance_effect"].get("text", "")] + [fmt(v) + "." for v in e["performance_effect"].get("values", [])]).strip() or "unknown",
            "Mass change (kg)": mass["value"] if mass else "unknown", "Mass evidence": mass["evidence"] if mass else "",
            "Cost (GBP)": cost["value"] if cost else "unknown", "Cost basis": f"{cost.get('vat', 'unknown')} VAT, {cost.get('date', '')}" if cost else "",
            "Installation": f"{e['installation']['complexity']}: {e['installation'].get('requirements') or 'requirements unknown'}",
            "Mandatory dependencies": "; ".join(d["what"] for d in dep.get("mandatory", [])), "Recommended": "; ".join(d["what"] for d in dep.get("recommended", [])),
            "Optional": "; ".join(d["what"] for d in dep.get("optional", [])),
            "Physics parameters": "; ".join(p["parameter"] for p in e["physics"]), "Source": "; ".join(f"{s} {sources[s]['url']}" for s in e["sources"]),
            "Readiness": readiness(e, sims), "Confidence": e["confidence"], "Confidence reason": e["confidence_reason"], "Unknown": "; ".join(e["gaps"]),
        }


def between(path: Path, marker: str, body: str, fallback: str) -> None:
    """Replaces the generated block between markers and keeps the hand-written text around it."""
    a, b = f"<!-- generated:{marker} -->", f"<!-- /generated:{marker} -->"
    text = path.read_text(encoding="utf-8") if path.exists() else fallback + f"\n{a}\n{b}\n"
    if a not in text or b not in text:
        text += f"\n{a}\n{b}\n"
    head, rest = text.split(a, 1)
    path.write_text(head + a + "\n" + body.strip() + "\n" + b + rest.split(b, 1)[1], encoding="utf-8")


def build(topics, sims, sources, baselines, entries, coverage, checker) -> None:
    entries.sort(key=lambda e: e["id"])
    dump = lambda p, o: p.write_text(json.dumps(o, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    dump(ROOT / "modification_database.json", {"schema": "mx5-modification-research/1", "_note": "Generated by tools/research/build_mod_database.py from data/. Research only: not used by the game.",
                                              "baselines": baselines["generations"], "modifications": entries, "sources": list(sources.values())})
    rows = list(csv_rows(entries, sources, sims))
    if rows:
        with (ROOT / "modification_database.csv").open("w", newline="", encoding="utf-8-sig") as f:
            w = csv.DictWriter(f, fieldnames=list(rows[0]))
            w.writeheader()
            w.writerows(rows)

    # Specification library.
    out = ["# Technical specification library", "", "Generated from `data/` by `tools/research/build_mod_database.py`. Do not edit by hand.", "",
           "Each value shows the published figure, its SI value, its evidence class and its source (see [SOURCE_LIBRARY.md](SOURCE_LIBRARY.md)). Anything not listed under a part was not found.", ""]
    for k, cat in topics["categories"].items():
        out += [f"## {k}. {cat['title']}", ""]
        for t in cat["topics"]:
            es = [e for e in entries if e["topic"] == t]
            out += [f"### {t.replace('_', ' ').capitalize()}", ""]
            if not es:
                out += ["No usable product data found. " + " ".join(f"{g}: {coverage[(t, g)]['note']}" for g in GENS if (t, g) in coverage and coverage[(t, g)].get("note")), ""]
            for e in es:
                out += [f"#### {e['id']} {e['name']}", "", f"{e['manufacturer'] or 'Maker unknown'}, {e['product'] or 'product unknown'}, part {e['part_number'] or 'number unknown'}. Fits {', '.join(e['generations'])} ({', '.join(e['engines']) or 'engine unconfirmed'}; {e['compatibility']['basis'].replace('_', ' ')}). Confidence **{e['confidence']}**: {e['confidence_reason'].rstrip('. ')}. Simulator: {readiness(e, sims)}.", ""]
                for title, vs in (("Stock", e["stock_spec"]), ("Modified", e["modified_spec"]), ("Effect", e["performance_effect"].get("values", []))):
                    out += [f"- {title}: {fmt(v)}" for v in vs]
                if e["performance_effect"].get("text"):
                    out.append(f"- Expected change: {e['performance_effect']['text']}")
                for cv in e["performance_effect"].get("curves", []):
                    out.append(f"- {'Curve' if len(cv['points']) >= 5 else 'Printed point'}, {cv['quantity']} ({cv['basis']}, {cv['evidence'].replace('_', ' ')}, {cv['source']}): " + ", ".join(f"{x:g}: {y:g}" for x, y in cv["points"]) + f" [{cv['x_unit']}, {cv['y_unit']}] {cv.get('conditions', '')}")
                out.append(f"- Mass change: {fmt({'parameter': 'mass', **e['mass_change']})}" if e["mass_change"] else "- Mass change: unknown")
                out.append(f"- UK price: {e['cost_gbp']['as_published']} ({e['cost_gbp'].get('vat', 'unknown')} VAT, {e['cost_gbp'].get('date', '')}, {e['cost_gbp']['source']})" if e["cost_gbp"] else "- UK price: unknown")
                out.append(f"- Installation ({e['installation']['complexity']}): {e['installation'].get('requirements') or 'unknown'}")
                if e["gaps"]:
                    out.append(f"- Unknown: {'; '.join(e['gaps'])}")
                out.append("")
    (ROOT / "TECHNICAL_SPECIFICATION_LIBRARY.md").write_text("\n".join(out), encoding="utf-8")

    # Sources.
    kinds = {1: "Vehicle manufacturer", 2: "Parts manufacturer", 3: "Engineering paper", 4: "Dyno or controlled test", 5: "Motorsport build documentation", 6: "Specialist workshop or retailer", 7: "Owner or forum"}
    used = Counter(s for e in entries for s in e["sources"])
    out = ["# Research source library", "", "Generated from `data/sources/`. Do not edit by hand.", "",
           "**Access:** `read` = the page was opened; `excerpt` = only seen in search results, so it still has to be read; `repo` = already in `docs/RESEARCH_REGISTER.md`.", ""]
    for k, title in kinds.items():
        ss = sorted((s for s in sources.values() if s["type"] == k), key=lambda s: s["id"])
        if not ss:
            continue
        out += [f"## {k}. {title}", "", "| Id | Source | Published | Access | Quoted specification | Used by |", "|---|---|---|---|---|---|"]
        for s in ss:
            link = f"[{cell(s['title'])}]({s['url']})" if str(s["url"]).startswith("http") else cell(s["title"])
            rr = f" ({s['rr_id']})" if s.get("rr_id") else ""
            out.append(f"| {s['id']} | {link}, {cell(s['publisher'])}{rr} | {cell(s['published'])} | {s['access']}, {s['accessed']} | {cell(' / '.join(s['quotes']))} | {used[s['id']]} |")
        out.append("")
    (ROOT / "SOURCE_LIBRARY.md").write_text("\n".join(out), encoding="utf-8")

    # Compatibility matrix.
    out = ["A question mark means that no source confirms the fitment for an MX-5 of that generation.", "", "| Category | Modification | " + " | ".join(GENS) + " |", "|---|---|" + "---|" * 4]
    by = defaultdict(lambda: defaultdict(list))
    for e in entries:
        for g in e["generations"]:
            by[e["topic"]][g].append(e["id"] + ("?" if e["compatibility"]["basis"] == "unknown" else ""))
    words = {"none_found": "none found", "not_applicable": "n/a", "not_searched": "not searched"}
    for k, cat in topics["categories"].items():
        for t in cat["topics"]:
            cells = []
            for g in GENS:
                ids = by[t][g]
                cells.append(", ".join(ids) if ids else words.get(coverage.get((t, g), {}).get("status"), "not searched"))
            out.append(f"| {k} | {t.replace('_', ' ')} | " + " | ".join(cells) + " |")
    shared = [e for e in entries if len(e["generations"]) > 1]
    out += ["", f"**Products a source states for more than one generation ({len(shared)}):**", ""]
    out += [f"- {e['id']} {e['name']}: {', '.join(e['generations'])} ({e['compatibility']['basis'].replace('_', ' ')}) {e['compatibility'].get('notes', '')}".rstrip() for e in shared]
    between(ROOT / "GENERATION_COMPATIBILITY_MATRIX.md", "matrix", "\n".join(out), "# Generation compatibility matrix\n")

    # Dependencies.
    out = ["| Id | Modification | Mandatory | Recommended | Optional |", "|---|---|---|---|---|"]
    show = lambda ds: "; ".join(f"{d['what']} ({d['why']}{'' if d['basis'] == 'source' else ', our reasoning'})" for d in ds) or "-"
    for e in entries:
        d = e["dependencies"]
        if any(d.get(k) for k in ("mandatory", "recommended", "optional")):
            out.append(f"| {e['id']} | {cell(e['name'])} | {cell(show(d.get('mandatory', [])))} | {cell(show(d.get('recommended', [])))} | {cell(show(d.get('optional', [])))} |")
    between(ROOT / "UPGRADE_DEPENDENCIES.md", "table", "\n".join(out), "# Upgrade dependencies and interactions\n")
    dump(ROOT / "upgrade_dependencies.json", {"_note": "Generated from data/entries.", "modifications": {e["id"]: {**e["dependencies"], "interactions": e["interactions"]} for e in entries}})

    # Physics table.
    state = {"acts": "yes", "reference_only": "stored only", "not_modelled": "no"}
    users = defaultdict(list)
    for e in entries:
        for p in e["physics"]:
            users[p["parameter"]].append(e["id"])
    out = ["| Simulator parameter | Unit | Acts today | Modifications | Note |", "|---|---|---|---|---|"]
    for k in sorted(users):
        p = sims[k]
        out.append(f"| `{k}` | {p['unit']} | {state[p['model']]} | {', '.join(sorted(set(users[k])))} | {cell(p.get('note', ''))} |")
    between(ROOT / "PHYSICS_INTEGRATION.md", "parameters", "\n".join(out), "# Physics integration\n")

    # Validation numbers.
    def ready(es: list[dict]) -> str:
        n = Counter(readiness(e, sims) for e in es)
        return ", ".join(f"{n[k]} {k}" for k in READY)

    acc = Counter(s["access"] for s in sources.values())
    ev = Counter(v["evidence"] for e in entries for v in e["stock_spec"] + e["modified_spec"] + e["performance_effect"].get("values", []) if "evidence" in v)
    conf = Counter(e["confidence"] for e in entries)
    out = ["| Check | Result |", "|---|---|", f"| Entries | {len(entries)} |", f"| Sources | {len(sources)} ({', '.join(f'{v} {k}' for k, v in acc.items())}) |",
           f"| Confidence | {', '.join(f'{conf[k]} {k}' for k in reversed(CONF))} |", f"| Could become a part (all generations) | {ready(entries)} |", f"| Could become a part (ND only, the one car in the game) | {ready([e for e in entries if 'ND' in e['generations']])} |", f"| Values by evidence | {', '.join(f'{v} {k.replace(chr(95), chr(32))}' for k, v in ev.most_common())} |",
           f"| Published numbers found in their quote and converted correctly | {checker.checked_numbers - checker.unparsed} of {checker.checked_numbers} ({checker.unparsed} in a form the checker cannot convert) |",
           f"| Entries with a UK price | {sum(1 for e in entries if e['cost_gbp'])} |", f"| Entries with a mass change | {sum(1 for e in entries if e['mass_change'])} |",
           f"| Entries with a real curve (five points or more) | {sum(1 for e in entries if real_curves(e))} |",
           f"| Topic and generation pairs with no product found | {sum(1 for r in coverage.values() if r['status'] == 'none_found')} of {sum(len(x['topics']) for x in topics['categories'].values()) * 4} |",
           f"| Errors / warnings | {len(checker.errors)} / {len(checker.warnings)} |"]
    between(ROOT / "VALIDATION_REPORT.md", "numbers", "\n".join(out), "# Validation report\n")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--only", help="only fragments whose file name starts with this")
    a = ap.parse_args()
    c, topics, sims, sources, baselines, entries, coverage = check(a.only)
    for x in c.errors:
        print("ERROR  ", x)
    for x in c.warnings if a.only else c.warnings[:40]:
        print("warning", x)
    print(f"{len(entries)} entries, {len(sources)} sources, {c.checked_numbers} numbers checked, {len(c.errors)} errors, {len(c.warnings)} warnings")
    if c.errors:
        return 1
    if not a.check and not a.only:
        build(topics, sims, sources, baselines, entries, coverage, c)
        print(f"written to {ROOT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
