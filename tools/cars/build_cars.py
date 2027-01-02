#!/usr/bin/env python3
"""Writes the databases, garage parts and builds of the cars in car_data.py (ADR-150),
and the further settings of every car (config/garage/setup/tune_*.json, ADR-280).

Run from the repository root:  python3 tools/cars/build_cars.py
Writes config/vehicle/cars/*.json, config/garage/components/*/car_*.json, config/garage/presets/car_*.json,
config/garage/setup/car_*.json, and adds the cars to the shared lists. Running it twice changes nothing."""
import glob, json, math, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from car_data import CARS, ENGINES, OLD_MX5, YEARS, V, I, E, A, ROAD

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
G0, RHO, DRIVER = 9.80665, 1.225, 77.1
TEMPLATE = json.load(open(os.path.join(ROOT, "config/vehicle/caterham/seven_420r.json")))
KARTS = [b for b in CARS if CARS[b].get("kart")]
ALL = [b for b in CARS if b not in KARTS] + list(OLD_MX5)            # cars with springs, bars and a gearbox to set
ROADCARS = [b for b in ALL if not CARS.get(b, {}).get("race")]


def path(*p): return os.path.join(ROOT, *p)


def save(rel, data):
    os.makedirs(os.path.dirname(path(rel)), exist_ok=True)
    text = json.dumps(data, indent=2, ensure_ascii=False)
    text = re.sub(r"\[\s*((?:-?[\d.e+-]+,?\s*)+)\]", lambda m: "[" + " ".join(m.group(1).split()) + "]", text)   # short number lists on one line
    open(path(rel), "w", encoding="utf-8").write(text + "\n")


def tyre_stiffness(width, radius, name, kpa):
    """Vertical stiffness of a radial tyre from its size and pressure (RR-341, coefficients as quoted in RR-367). [N/m]"""
    rim = float(re.search(r"[R-](\d+)( class)?$", name).group(1)) * 0.0254
    aspect = 100 * (radius - rim / 2) / width
    return 9806.65 * (0.00028 * kpa * math.sqrt((1.03 - 0.004 * aspect) * width * 2 * radius * 1e6) + 3.45)


def database(b, c):
    doc = {k: v for k, v in TEMPLATE.items() if k not in ("parameters", "vehicle", "_note")}
    pars = {}
    conf = {V: "high", I: "medium", E: "low", A: "low"}

    def put(key, value, unit, status, note="", src=None, ref=None, span=None):
        """span: lowest and highest believable value, as shares of the value."""
        group, name = key.split(".")
        src = status != A if src is None else src
        pars.setdefault(group, {})[name] = {"value": value, "unit": unit, "status": status, "ref": ref or (c["ref"] if src else None),
            "url": c["url"] if src and status in (V, I) else None, "confidence": conf.get(status, "none"), "notes": note}
        if span: pars[group][name]["range"] = [round(value * s, -len(str(int(value))) + 2) for s in span]

    # What is not this car's own: model settings, as every other car has them.
    for g, group in TEMPLATE["parameters"].items():
        for k, v in group.items():
            if str(v["notes"]).startswith("Model setting") and not (c.get("closed") and k.startswith("closed_throttle")):
                pars.setdefault(g, {})[k] = dict(v)
    # Engine
    curve = [list(x) for x in c["curve"]]
    put("engine.layout", c["engine"], "text", V)
    put("engine.peak_power_road", c["power"][0], "hp", c["power"][2]); put("engine.peak_power_rpm_road", c["power"][1], "rpm", c["power"][2])
    put("engine.peak_torque_road", c["torque"][0], "N*m", c["torque"][2]); put("engine.peak_torque_rpm_road", c["torque"][1], "rpm", c["torque"][2])
    put("engine.rev_limit", c["rev"][0], "rpm", c["rev"][1], c["rev"][2])
    note = "Goes through the published peaks; the shape between and below them is ours. The key name comes from the MX-5."
    put("engine.wot_torque_curve_4000_7500", [x for x in curve if x[0] >= 4000], "table[rpm, N*m]", E, note)
    put("engine.wot_torque_curve_below_4000", [x for x in curve if x[0] < 4000], "table[rpm, N*m]", A, note)
    put("engine.rotating_inertia", c["inertia"], "kg*m^2", A, "Not published."); put("engine.idle_speed", c["idle"], "rpm", A)
    put("engine.idle_throttle_max", 0.35, "none", A, "How far the idle control may open the throttle. With the MX-5's 0.15 the Mini's engine died away at idle.")
    put("engine.stall_speed", round(c["idle"] / 3, -1), "rpm", A, "A third of the idle speed, as the MX-5.")
    if "closed" in c:
        for k, v, unit in zip(("c0", "c1", "c2"), (*c["closed"], 0), ("N*m", "N*m*s/rad", "N*m*s^2/rad^2")):
            put("engine.closed_throttle_" + k, v, unit, A, "Scaled down from a car engine to one small cylinder.")
    # Transmission
    peak = c["torque"][0]
    put("transmission.driven_axles", c["drive"], "none", V, "0 rear, 1 front, 2 all four (ADR-150).")
    put("transmission.ring_and_pinion", *[c["final"][0], "none", c["final"][1], c["final"][2]])
    put("transmission.gear_ratios_1st_to_6th", c["gears"][0], "none", c["gears"][1], c["gears"][2])
    put("transmission.reverse_gear_ratio", c["reverse"], "none", c["gears"][1])
    put("transmission.lsd_preload", c["lsd"][0], "N*m", A, c["lsd"][2])
    for side in ("accel", "decel"):
        put(f"transmission.lsd_locking_coefficient_{side}", c["lsd"][1], "none", A, c["lsd"][2])
    if c.get("kart"):
        put("transmission.solid_axle", 1, "none", V, "Karts have no differential (ADR-270).")
        put("transmission.centrifugal_clutch_start", c["clutch"][0], "rpm", c["clutch"][2], c["clutch"][3]); put("transmission.centrifugal_clutch_full", c["clutch"][1], "rpm", c["clutch"][2], c["clutch"][3])
    if c["drive"] == 2:
        put("transmission.front_lsd_preload", c["front_lsd"][0], "N*m", A); put("transmission.front_lsd_locking_coefficient", c["front_lsd"][1], "none", A)
        put("transmission.centre_coupling_preload", c["centre"][0], "N*m", A, "The torque is shared equally; the coupling resists a speed difference.")
        put("transmission.centre_coupling_locking_coefficient", c["centre"][1], "none", A)
    put("transmission.clutch_torque_capacity", round(1.5 * peak), "N*m", A, "1.5 x peak engine torque, the rule used for the other cars.")
    for d in ("up", "down"):
        put(f"transmission.shift_time_{d}", c["shift"], "s", A, "By kind of gearbox: road 0.32 to 0.40 s, dog box 0.18 s, paddles about 0.05 s.")
    # Mass and size
    m = c["kerb"][0] + DRIVER; L = c["L"][0]; tf, tr = c["tf"][0], c["tr"][0]; h = c["h"][0]
    f = (c["front"][0] * c["kerb"][0] + c["driver_x"] * DRIVER) / m
    f = next(x for x in (round(f, 4) + k * 1e-4 for k in range(50)) if L - (L - round(x, 4) * L) == round(x, 4) * L)   # so that a + b = L holds to the last bit
    f = round(f, 4); a, bb = L * (1 - f), L * f
    put("dimensions_mass.wheelbase_max", L, "m", c["L"][1], c["L"][2])
    put("dimensions_mass.track_front_max", tf, "m", c["tf"][1], c["tf"][2]); put("dimensions_mass.track_rear_max", tr, "m", c["tr"][1], c["tr"][2])
    for k, v in zip(("length_max", "width_max_outer_rim", "height_road"), c["size"]):
        put("dimensions_mass." + k, v, "m", I if b != "single" else E)
    put("dimensions_mass.curb_weight_road", c["kerb"][0], "kg", c["kerb"][1], c["kerb"][2])
    put("dimensions_mass.sim_total_mass", round(m, 1), "kg", A, f"{c['kerb'][0]} kg car + {DRIVER} kg driver, the same driver as in the other cars.")
    put("dimensions_mass.front_weight_fraction_road", c["front"][0], "none", c["front"][1], c["front"][2])
    put("dimensions_mass.front_weight_fraction_cup", round(f, 4), "none", E, "With the driver. The key name comes from the Cup car.")
    put("dimensions_mass.fuel_capacity_road", c["tank"][0] / 1000, "m^3", c["tank"][1], c["tank"][2])
    put("dimensions_mass.cg_height", h, "m", A, c["h"][2] or "Not published; by the car's height and kind.")
    for i, ax in enumerate(("front", "rear")):
        put(f"dimensions_mass.unsprung_mass_{ax}", c["unsprung"][i], "kg", A, "Not weighed: by the size of the wheel, the brake and the axle.", span=(0.8, 1.2))
    t = (tf + tr) / 2
    put("dimensions_mass.inertia_roll_Ixx", c.get("Ixx", round(410 * (m / 1138) * (t / 1.5) ** 2)), "kg*m^2", A, "Mostly the seated driver." if "Ixx" in c else "The MX-5's, scaled with mass and track.")
    put("dimensions_mass.inertia_pitch_Iyy", round(0.93 * c["kI"] * m * a * bb), "kg*m^2", A, "A little under yaw.")
    put("dimensions_mass.inertia_yaw_Izz", round(c["kI"] * m * a * bb), "kg*m^2", A, f"{c['kI']} x m a b, by how far the heavy parts sit from the middle.")
    # Springs from the ride frequency, bars from the roll per g and the front share of it.
    kw = [(2 * math.pi * c["hz"][0]) ** 2 * m * f / 2, (2 * math.pi * c["hz"][1]) ** 2 * m * (1 - f) / 2]
    sp = "Not published. At the wheel (motion ratio 1), from an assumed ride frequency of {} Hz" + ("." if c.get("kart") else " on the springs alone; the tyres add their own give.")
    for i, ax in enumerate(("front", "rear")):
        put(f"suspension.spring_rate_{ax}", round(kw[i], -1), "N/m", A, sp.format(c["hz"][i])); put(f"suspension.motion_ratio_{ax}", 1, "none", A, "The spring rate is given at the wheel.")
        put(f"suspension.damping_ratio_bump_{ax}", c["zeta"][0], "none", A); put(f"suspension.damping_ratio_rebound_{ax}", c["zeta"][1], "none", A)
        if "knee" in c:
            put(f"suspension.damper_knee_speed_{ax}", c["knee"][0], "m/s", A, "At the wheel. Racing dampers are firm for slow body movement and give way over kerbs; proportions after the Cup car's published Penske curve (RR-097, ADR-250).")
            put(f"suspension.damper_high_speed_ratio_{ax}", c["knee"][1], "none", A, "Slope beyond the knee as a share of the slope below it (ADR-250).")
        if "camber" in c: put(f"suspension.static_camber_{ax}", c["camber"][0], "deg", c["camber"][1], c["camber"][2])
    total = m * G0 * h / math.radians(c["roll"]); ks = [kw[0] * tf ** 2 / 2, kw[1] * tr ** 2 / 2]
    # The model's bar: K = k t^2, and the wheel pair adds half of it to roll per side pair (CarSpecAssembler).
    arb = [max(0.15 * ks[0], c["share"] * total - ks[0]), max(0.15 * ks[1], (1 - c["share"]) * total - ks[1])]
    for i, ax in enumerate(("front", "rear")):
        put(f"suspension.arb_{ax}_stiffness", round(arb[i], -1), "N*m/rad", A, f"Not published. For about {c['roll']} deg of roll at 1 g with {c['share']:.0%} of it held at the front.")
    put("suspension.bump_stop_gap_from_static", c["gap"], "m", A)
    # Steering
    lock, ratio = c["lock"][0], c["ratio"]
    put("steering.steering_ratio", ratio, "none", A, "Not published in the sources read."); put("steering.mean_road_wheel_lock", lock, "deg", c["lock"][1], c["lock"][2])
    put("steering.steering_wheel_lock_each_side", round(lock * ratio, 1), "deg", E, "Lock x ratio.")
    caster = c.get("caster", 5); R, W = c["tyre"][1], c["tyre"][2]
    put("steering.caster_angle", caster, "deg", V if "caster" in c else A)
    put("steering.mechanical_trail", round(R * math.tan(math.radians(caster)), 4), "m", E, "Radius x tan(caster)."); put("steering.scrub_radius", 0.015 if c["drive"] == 0 else 0.0, "m", A)
    if c.get("kart"):
        put("steering.ackermann_fraction", 0.6, "none", A, "Karts turn the inner wheel further; how much is not published.")
        put("steering.jacking_arm", round(0.09 * math.sin(math.radians(caster)), 4), "m", A, "Kingpin offset of about 0.09 m x sin(caster): steering lowers the inner front wheel and lifts the outer one.")
    # Tyres
    mu = c["mu"]; nominal = c.get("load", 2750)
    put("tyres_wheels.tyre_dry", c["tyre"][0], "text", I if b != "single" else E)
    put("tyre.load_nominal", nominal, "N", A, "Project reference load (ADR-037)." if nominal == 2750 else "What a kart's front tyre carries in a corner; the grip class is meant at this load.")
    put("tyre.load_max", c["tyre"][3], "N", E); put("tyre.load_clamp_model", round(1.5 * c["tyre"][3]), "N", A, "1.5 x rated load.")
    put("tyre.radius_unloaded", R, "m", E, "From the size."); put("tyre.radius_effective_rolling", round(R * 0.984, 4), "m", E, "0.984 x unloaded."); put("tyre.width", W, "m", E)
    put("tyre.contact_pressure", c["pressure"] if "pressure" in c else 180000 if not c.get("race") else (180000 if b == "gt3" else 120000), "Pa", A)
    put("tyre.mu_y_peak_nominal", mu, "none", E, "Grip class only, not this tyre's data."); put("tyre.mu_x_peak_nominal", round(mu * 1.0727, 4), "none", E, "As sideways grip x 1.07, the project's proportion.")
    put("tyre.wheel_spin_inertia", c["spin"], "kg*m^2", A)
    if not c.get("race") and not c.get("kart") and b != "escort":   # road tyres slide more gradually than racing tyres (ADR-250)
        put("tyre.slip_angle_at_peak", c.get("peak", 0.12), "rad", A, "Production tyres peak at 6 to 10 deg (RR-180, RR-183): tall old sidewalls late, low-profile ones early (ADR-250).")
    if c.get("kart"):
        for k in ("long", "lat"): put("tyre.relaxation_length_" + k, 0.15, "m", A, "Small, stiff tyre: half the project's value for a car tyre.")
        put("tyre.rolling_resistance_coeff", 0.02, "none", A, "Small wheel, low pressure.")
    if "rear" in c:
        n, r, w, mx, ln, js = c["rear"]
        put("tyres_wheels.tyre_dry_rear", n, "text", I if b != "single" else E)
        put("tyre_rear.radius_unloaded", r, "m", E, "From the size."); put("tyre_rear.radius_effective_rolling", round(r * 0.984, 4), "m", E); put("tyre_rear.width", w, "m", E)
        put("tyre_rear.load_nominal", ln, "N", A, "A wider tyre loses less grip under load: scaled with the width."); put("tyre_rear.load_clamp_model", round(1.5 * mx), "N", A)
        put("tyre_rear.wheel_spin_inertia", js, "kg*m^2", A)
    # The tyre as a spring (PHYSICS_MODEL §7.16, ADR-323), at its warm pressure.
    if c.get("kart"):
        put("tyre.vertical_stiffness", None, "N/m", "UNKNOWN", "Left empty on purpose: a kart's spring rates already stand for the give of its tyres and frame (KL-270), so its wheels keep no mass of their own (KL-323).")
    else:
        kpa = c.get("kpa", 220)
        for i, (t, (n, r, w)) in enumerate((("tyre", c["tyre"][:3]), ("tyre_rear", c["rear"][:3] if "rear" in c else c["tyre"][:3]))):
            if i and "rear" not in c: break
            k = round(tyre_stiffness(w, r, n, kpa), -3)
            put(f"{t}.vertical_stiffness", k, "N/m", E, f"Not published. A formula for radial tyres (RR-341) with this size at {kpa} kPa.", ref="RR-341", span=(0.75, 1.25))
            put(f"{t}.vertical_damping", round(0.07 * math.sqrt(k * c["unsprung"][i]), -1), "N*s/m", A, "The same share of critical damping as the MX-5's rolling tyre, 3.5 %.", ref="RR-342, RR-345", span=(0.25, 2.5))
    # Brakes: enough at the front to lock it a quarter beyond the grip; the rear so that the front always goes first.
    d = mu * 1.08; Nf, Nr = m * G0 * (f + d * h / L) / 2, m * G0 * (1 - f - d * h / L) / 2; Rr = c["rear"][1] if "rear" in c else R
    grip = mu * 1.0727
    put("brakes.abs_enabled", c["abs"], "none", I if c["abs"] else A); put("brakes.ebd_enabled", c["abs"], "none", A, "Goes with ABS.")
    put("brakes.brake_torque_max_front_per_wheel", round(1.25 * grip * Nf * R, -1), "N*m", A, "Not published. A quarter above what locks the front wheels on dry tarmac.")
    put("brakes.brake_torque_hardware_rear_per_wheel", round((1.25 if not c["abs"] else 2.0) * 0.92 * grip * max(Nr, 0.055 * m * G0) * Rr, -1), "N*m", A, "Not published. Set so that the front wheels lock first.")
    if "brakes" in c:
        put("brakes.brake_torque_max_front_per_wheel", 0, "N*m", V, "One disc on the rear axle, no front brakes.")
        put("brakes.brake_torque_hardware_rear_per_wheel", round(c["brakes"][1] * grip * m * G0 * (1 - f - 0.6 * d * h / L) / 2 * Rr, -1), "N*m", A, "Not published. Just enough to lock the rear axle on dry tarmac.")
    put("brakes.handbrake_torque_max_per_wheel", c.get("handbrake", 0), "N*m", A, "A lever that can lock the rear wheels." if "handbrake" in c else "As the MX-5: the lever holds the parked car.")
    # Air
    cl = c.get("ClA", (0, 0, "None assumed: no figure found."))
    put("aero.drag_area_CdA", c["CdA"][0], "m^2", c["CdA"][1], c["CdA"][2])
    put("aero.lift_area_ClA_front", cl[0], "m^2", A, cl[2] + " Positive presses down."); put("aero.lift_area_ClA_rear", cl[1], "m^2", A, cl[2] + " Positive presses down.")
    adr = "ADR-270" if c.get("kart") else "ADR-150"
    doc = {"_note": f"{c['title']} ({adr}). Written by tools/cars/build_cars.py from tools/cars/car_data.py: change it there. Every value is tagged (ADR-018).",
        "schema_version": TEMPLATE["schema_version"],
        "vehicle": {"name": c["name"], "base_id": b, "definition_version": f"{b} v1" if c.get("kart") else f"{b} v1.1", "purpose": "A car for the other series (ADR-150)." if adr == "ADR-150" else "A hire kart of Daytona Milton Keynes (ADR-270).", "owner": "technical-researcher (edits with director approval, ADR-019)",
            "decision": adr, "register": "docs/RESEARCH_REGISTER.md", "created": "2026-12-28" if adr == "ADR-150" else "2027-01-01", "updated": "2027-01-02",
            "not_yet_car_data": "Tyre and frame stiffness, centre of gravity height, inertias, brake torque, clutch speeds, steering and tyre force data. See KNOWN_LIMITATIONS KL-270." if c.get("kart") else "Springs, bars, dampers, centre of gravity height, inertias, brake torque, differential locking and tyre force data. See KNOWN_LIMITATIONS KL-150."},
        "conventions": TEMPLATE["conventions"], "parameters": pars}
    save(f"config/vehicle/cars/{b}.json", doc)


def old_mx5(b, c):
    """An older MX-5 (ADR-155): the ND road car's database with this car's published sizes. Nothing else is its own yet."""
    doc = json.load(open(path("config/vehicle/validation/nd2_road_club_6mt.json")))
    doc.pop("reference_results", None)
    doc["_note"] = f"PROVISIONAL (ADR-155, KL-155). {c['name']}: only wheelbase, tracks, height and tyre size are this car's ({c['ref']}). Engine, gearbox, mass, suspension, steering, brakes, air and tyre grip are the ND road car's. Written by tools/cars/build_cars.py."
    doc["vehicle"] = {"name": c["name"], "base_id": b, "definition_version": "sizes only", "physics_from": "road_nd2_club", "final": False, "purpose": "A body to look at and drive until the car has its own physics.",
        "owner": "tools/cars/build_cars.py", "decision": "ADR-155", "register": "docs/RESEARCH_REGISTER.md", "size_length_width_height_m": list(c["size"]), "not_yet_car_data": "Everything but the sizes. See KNOWN_LIMITATIONS KL-155."}
    def put(key, value, unit, status, note):
        g, k = key.split("."); d = doc["parameters"][g][k]
        d.update(value=value, unit=unit, status=status, ref=c["ref"], url=c["url"], confidence="medium" if status == I else "low", notes=note)
    size, radius, width, rim_w, rim_d = c["tyre"]
    for k, v in (("wheelbase_max", c["L"]), ("track_front_max", c["tf"]), ("track_rear_max", c["tr"]), ("height_road", c["size"][2])):
        put(f"dimensions_mass.{k}", round(v / 0.0254, 4), "in", I, f"Published {v:.3f} m, one secondary source.")
    put("tyres_wheels.tyre_dry", size, "text", I, "Size only; the grip is the ND road tyre's.")
    put("tyres_wheels.rim_width", rim_w, "in", I, "Published."); put("tyres_wheels.rim_diameter", rim_d, "in", I, "Published.")
    put("tyres_wheels.wheel", f"Standard {rim_d} x {rim_w} alloy", "text", I, "Size only; the mass is the ND wheel's.")
    put("tyre.radius_unloaded", radius, "m", E, "From the size."); put("tyre.radius_effective_rolling", round(radius - 0.005, 4), "m", E, "5 mm less, as the ND."); put("tyre.width", width, "m", E, "From the size.")
    put("steering.kingpin_track", round(c["tf"] - 0.030, 4), "m", E, "Front track less twice the ND's scrub radius of 0.015 m.")
    save(f"config/vehicle/cars/{b}.json", doc)


LIKE = {"road_nd2_club": ("config/vehicle/validation/nd2_road_club_6mt.json", "ND road car"), "s15": ("config/vehicle/cars/s15.json", "Silvia S15")}


def year(b, c):
    """A further year or model (ADR-156): the database of the car it is like, with its own published sizes."""
    f, label = LIKE[c["like"]]
    doc = json.load(open(path(f)))
    doc.pop("reference_results", None)
    own = "nothing is this car's own yet: its published sizes are those of the car it is like" if c["L"] is None else "only wheelbase, tracks, height and tyre size are this car's"
    doc["_note"] = f"PROVISIONAL (ADR-156, KL-156). {c['name']}: {own} ({c['ref']}). Everything else is the {label}'s. Written by tools/cars/build_cars.py."
    doc["vehicle"] = {"name": c["name"], "base_id": b, "definition_version": "sizes only", "physics_from": c["like"], "final": False, "purpose": "A body to look at and drive until the car has its own physics.",
        "owner": "tools/cars/build_cars.py", "decision": "ADR-156", "register": "docs/RESEARCH_REGISTER.md", "size_length_width_height_m": list(c["size"]), "not_yet_car_data": "Everything but the sizes. See KNOWN_LIMITATIONS KL-156."}
    def put(key, value, si, status, note):
        g, k = key.split("."); d = doc["parameters"].get(g, {}).get(k)
        if d is None: return                    # the car it is like does not list this one
        if si is not None: value = round(value / 0.0254, 4) if d["unit"] == "in" else value
        d.update(value=value, status=status, ref=c["ref"], url=c["url"], confidence="medium" if status == I else "low", notes=note)
    if c["L"] is not None:
        size, radius, width, rim_w, rim_d = c["tyre"]
        for k, v in (("wheelbase_max", c["L"]), ("track_front_max", c["tf"]), ("track_rear_max", c["tr"]), ("height_road", c["size"][2])):
            put(f"dimensions_mass.{k}", v, "m", I, f"Published {v:.3f} m, one source." + (" Tracks as the 1994 car's." if b == "s14k" and "track" in k else ""))
        put("tyres_wheels.tyre_dry", size, None, I, f"Size only; the grip is the {label}'s.")
        put("tyres_wheels.rim_width", rim_w, None, I, "Published."); put("tyres_wheels.rim_diameter", rim_d, None, I, "Published.")
        put("tyres_wheels.wheel", f"Standard {rim_d} x {rim_w} alloy", None, I, f"Size only; the mass is the {label}'s.")
        put("tyre.radius_unloaded", radius, "m", E, "From the size."); put("tyre.radius_effective_rolling", round(radius - 0.005, 4), "m", E, "5 mm less."); put("tyre.width", width, "m", E, "From the size.")
        put("steering.kingpin_track", round(c["tf"] - 0.030, 4), "m", E, "Front track less twice the ND's scrub radius of 0.015 m.")
    save(f"config/vehicle/cars/{b}.json", doc)


AFFECTS = {"suspension.spring": "Corners", "suspension.damping": "Corners", "suspension.arb_front": "ArbFrontNPerM", "suspension.arb_rear": "ArbRearNPerM", "engine.rev_limit": "Engine.RevLimitRadS",
    "transmission.lsd_locking_coefficient_accel": "Drivetrain.LsdLockingAccel", "transmission.lsd_locking_coefficient_decel": "Drivetrain.LsdLockingDecel", "transmission.lsd_preload": "Drivetrain.LsdPreloadNm",
    "transmission.clutch": "Drivetrain.ClutchCapacityNm", "transmission.shift_time_up": "Drivetrain.ShiftTimeUpS", "transmission.shift_time_down": "Drivetrain.ShiftTimeDownS",
    "aero.lift_area_ClA_front": "Aero.LiftAreaFrontM2", "aero.lift_area_ClA_rear": "Aero.LiftAreaRearM2", "aero.drag": "Aero.DragAreaM2", "engine.rotating": "Engine.InertiaKgM2", "brakes.brake_torque_max_front": "BrakeTorqueMaxNm", "steering.steering_ratio": "SteeringRatio", "steering.mean": "RoadWheelLockRad", "steering.steering_wheel": "SteeringWheelLockRad", "tyre.mu_x": "Tyre.MuX0", "tyre.mu_y": "Tyre.MuY0", "tyre.slip_angle_at": "Tyre.SlipAngleAtPeakRad", "tyre.slip_ratio_at": "Tyre.SlipRatioAtPeak"}


def part(cat, id, name, text, bases, slot, effects=(), says="", direction=None, caveat="", mass=None, drop=None, curve=None, setup=(), needs=(), looks=False, requires=()):
    aff = []
    for e in effects:
        aff += [v for k, v in AFFECTS.items() if e[0].startswith(k)]
    if curve: aff += ["Engine.WotTorqueNm", "Engine.WotSpeedRadS"]
    if mass or drop: aff += ["Corners", "CgHeightM"]
    if drop: aff += ["Movement"]            # where in its suspension movement the car stands, for cars that have a table of it
    if mass: aff += ["MassKg", "InertiaB", "UnsprungMassKg", "CgToFrontAxleM", "CgToRearAxleM"]
    pi = {"text": says or text, "affects": sorted(set(aff))}
    if direction:
        pi["direction"] = {"*": direction}; pi["direction_basis"] = "Engineering expectation relative to the base car with this slot at its default (checked by T-MOD-CAT-2)."
    if looks: caveat = "Looks only: " + (caveat or "its weight and drag are not known.")
    d = {"schema": "mx5-component/2", "id": f"{cat}.{id}", "name": name, "description": text, "category": cat, "slot": slot,
        "compatible": {"bases": list(bases), "classes": ["open"]}, "requires": list(requires), "requires_any": [], "excludes": [], "provides": [], "model_requirements": list(needs),
        "effects": [{"key": k, "op": op, "value": v, "range": [round(min(v, v * lo), 4), round(max(v, v * hi), 4)], "unit": u, "status": A, "ref": "RR-309", "confidence": "low", "notes": n}
                    for k, op, v, u, n, lo, hi in [(*e, 0.8, 1.25)[:7] if len(e) == 5 else e for e in effects]],
        "mass_items": [] if not mass else [{"name": name.lower(), "mass": mass, "mass_unit": "kg", "mass_class": "sprung", "corner": None, "position": None, "position_unit": "m", "own_inertia": None,
            "status": A, "position_status": "UNKNOWN", "range": sorted([mass * 0.6, mass * 1.4]), "ref": "RR-309", "confidence": "low", "notes": "By the kind of part; no weight was found for this car."}],
        "setup_parameters": list(setup), "constraints": [], "cost": {"value": None, "currency": None, "status": "UNKNOWN", "ref": None},
        "installation": {"requires_alignment": bool(drop), "labour_hours": None, "notes": ""}, "performance_implications": pi, "caveat": caveat or "All sizes are assumed: directions hold, amounts are a guess.", "metadata": {}}
    if curve:
        d["engine_curve"] = {"kind": "table", "points": [list(x) for x in curve], "unit": "rpm, N*m", "status": A, "ref": "RR-309", "notes": "Shape and size assumed from what tuners of this engine commonly quote; no single source."}
    if drop:
        d["model_inputs"] = {f"ride_height_delta_{ax}": {"value": drop, "unit": "mm", "status": A, "ref": "RR-309", "range": sorted([drop * 0.6, drop * 1.4])} for ax in ("front", "rear")}
    save(f"config/garage/components/{cat}/car_{id}.json", d)


SETUP = ["car_ride_height", "car_springs", "car_front_bar", "car_rear_bar", "car_dampers", "car_brakes", "car_fuel"]
SUSP = ("std", "sport", "gravel")


def parts():
    n = "Assumed step."
    part("tyres", "road_std", "Standard road tyre", "What the car came with.", [b for b in ROADCARS if b != "escort"], "tyre", says="Changes nothing (as delivered).", caveat="Grip is an estimated tyre class.")
    part("tyres", "tarmac_rally", "Tarmac rally tyre", "Cut slick for closed roads.", ["escort"], "tyre", says="Changes nothing (as delivered).", caveat="Grip is an estimated tyre class.")
    part("tyres", "race_slick", "Race slick", "Dry-weather racing tyre in this car's own sizes.", ["gt3", "single"], "tyre", says="Changes nothing (as delivered).", caveat="Grip is an estimated tyre class.")
    part("tyres", "race_wet", "Race rain tyre", "Deep grooves and soft rubber: for a wet track, soon worn in the dry.", ["gt3", "single"], "tyre",
        [("tyre.mu_x_peak_nominal", "scale", 0.88, "none", n), ("tyre.mu_y_peak_nominal", "scale", 0.88, "none", n)], says="Less grip in the dry, much more in the wet.", direction={"lateral_grip": "-", "longitudinal_grip": "-"})
    dz = [(f"suspension.damping_ratio_{w}_{ax}", "set", v, "none", n) for ax in ("front", "rear") for w, v in (("bump", 0.45), ("rebound", 0.62))]
    ks = lambda k: [(f"suspension.spring_rate_{ax}", "scale", k, "none", n) for ax in ("front", "rear")]
    bars = lambda k: [(f"suspension.arb_{ax}_stiffness", "scale", k, "none", n) for ax in ("front", "rear")]
    part("suspension", "std", "Standard springs and dampers", "As delivered.", ALL, "springs", says="Changes nothing (as delivered).", setup=SETUP)
    part("suspension", "sport", "Sports coilovers, 25 mm lower", "Stiffer springs and dampers and thicker bars, for fast roads and track days.", ROADCARS, "springs", ks(1.7) + dz + bars(1.3), direction={"roll_stiffness": "+", "cg_height": "-"},
        drop=-25, setup=SETUP, needs=["ride_height_v1"], says="Less roll and quicker answers, a harder ride.")
    dz = [(k, op, v2, u, n_) for (k, op, _, u, n_), v2 in zip(dz, (0.42, 0.62, 0.42, 0.62))]
    part("suspension", "gravel", "Long-travel gravel suspension", "Tall springs and dampers for unsealed roads. The car sits 45 mm higher.", ["mini", "gti", "escort", "evo"], "springs", ks(1.1) + dz + bars(0.6), direction={"cg_height": "+"},
        drop=45, setup=SETUP, needs=["ride_height_v1"], says="Keeps the wheels on rough ground, with a higher centre of gravity.")
    for g, name, k, text in (("plate", "Plate differential", 0.45, "Sends power to the wheel with grip out of corners."), ("plate_2way", "Plate differential, 2-way", 0.7, "Locks hard both on and off the throttle: the usual drift differential.")):
        part("differential", g, name, text, ["mini", "gti", "evo", "mustang", "s15"] if g == "plate" else ["s15", "mustang", "escort"], "differential",
            [("transmission.lsd_preload", "set", 90, "N*m", n)] + [(f"transmission.lsd_locking_coefficient_{s}", "set", k, "none", n, 0.8, 1.15) for s in ("accel", "decel")], direction={"lsd_lock_accel": "+"})
    part("clutch", "race", "Race clutch", "Holds up to 1100 N m, for tuned engines.", [b for b in ROADCARS if b != "escort"], "clutch", [("transmission.clutch_torque_capacity", "set", 1100, "N*m", n)], direction={"clutch_capacity": "+"}, needs=["clutch_v1"])
    part("gearbox", "dog", "Dog gearbox", "Straight-cut dogs in place of synchronisers: shifts in half the time.", [b for b in ROADCARS if b != "escort"], "gearbox",
        [(f"transmission.shift_time_{d}", "set", 0.15, "s", n) for d in ("up", "down")], direction={"shift_time": "-"})
    part("gearbox", "sequential", "Sequential gearbox", "One lever or paddles, and hardly a gap between gears.", ["escort", "evo", "s15", "mustang"], "gearbox",
        [(f"transmission.shift_time_{d}", "set", 0.06, "s", n) for d in ("up", "down")], direction={"shift_time": "-"})
    part("steering", "drift_lock", "Drift steering kit", "New front arms for 55 degrees of steering lock.", ["s15", "mustang"], "steering",
        [("steering.mean_road_wheel_lock", "set", 55, "deg", n, 0.8, 1.15), ("steering.steering_wheel_lock_each_side", "set", 700, "deg", "At about the standard ratio.", 0.8, 1.2)], direction={"steer_lock": "+"}, needs=["steer_geometry_v1"])
    part("chassis", "race_shell", "Stripped cabin and roll cage", "Out with the trim and the rear seats, in with a cage, a race seat and a harness.", [b for b in ROADCARS if b != "escort" and b not in OLD_MX5], "roof", mass=-55, direction={"mass": "-"}, needs=["mass_composition_v1"], says="About 55 kg lighter.")
    for id, name, text, bases, slot in (("street_kit", "Street body kit", "A deeper front lip, side skirts and a rear lip. Mild, in the car's own colour.", ["gti", "evo", "s15", "mustang"], "front_splitter"),
            ("wide_arches", "Bolt-on wide arches", "Riveted arch covers over the wheels.", ["mini", "s15", "evo", "gti"], "side_skirts"), ("big_wing", "Tall rear wing", "A flat wing on two stands.", ["evo", "s15", "mustang", "gti"], "rear_wing")):
        air = {"big_wing": [("aero.lift_area_ClA_rear", "add", 0.35, "m^2", "Assumed: a flat wing of about 0.3 m^2."), ("aero.drag_area_CdA", "add", 0.05, "m^2", n)],
               "street_kit": [("aero.lift_area_ClA_front", "add", 0.06, "m^2", n), ("aero.drag_area_CdA", "add", 0.01, "m^2", n)]}.get(id, [])
        part("aerodynamics", id, name, text, bases, slot, air, looks=not air, direction={"big_wing": {"downforce_rear": "+", "drag": "+"}, "street_kit": {"downforce_front": "+"}}.get(id), says={"big_wing": "Presses the rear down at speed, with a little more drag.", "street_kit": "Presses the nose down a little at speed."}.get(id, ""))
    # A wider choice for the road cars (ADR-280).
    some = [b for b in ROADCARS if b != "escort"]
    part("brakes", "big_kit", "Big brake kit", "Larger discs and four-piston calipers at the front.", ROADCARS, "brake_front", [("brakes.brake_torque_max_front_per_wheel", "scale", 1.25, "none", n)], direction={"front_brake": "+"}, says="A quarter more brake at the front for the same pedal.")
    part("steering", "quick_rack", "Quick steering rack", "Fewer turns of the wheel from lock to lock.", ROADCARS, "steering",
        [("steering.steering_ratio", "scale", 0.8, "none", n), ("steering.steering_wheel_lock_each_side", "scale", 0.8, "none", n)], direction={"steering_ratio": "-"}, says="The car answers the wheel a quarter faster.")
    part("clutch", "light_flywheel", "Race clutch and light flywheel", "The engine spins up and down faster, and the clutch holds tuned engines.", some, "clutch",
        [("transmission.clutch_torque_capacity", "set", 1100, "N*m", n), ("engine.rotating_inertia", "scale", 0.75, "none", n)], direction={"clutch_capacity": "+"}, needs=["clutch_v1"])
    part("weight_reduction", "light_panels", "Light panels and windows", "Thin doors, bonnet and boot lid, with plastic side windows.", ROADCARS, "weight_reduction", mass=-30, direction={"mass": "-"}, needs=["mass_composition_v1"], says="About 30 kg lighter.")
    part("tyres", "track_slick", "Track day slick", "Soft and smooth: the most grip on a dry track once warm, and very little in the rain.", ROADCARS, "tyre",
        [(f"tyre.mu_{x}_peak_nominal", "scale", 1.16, "none", n) for x in "xy"] + [(f"tyre.slip_{x}_at_peak", "scale", 0.94, "none", n) for x in ("angle", "ratio")], direction={"lateral_grip": "+", "longitudinal_grip": "+"})
    for b, k, limit, name, text in (("mini", 1.08, None, "Twin carburettors and exhaust", "The classic first step for a small engine."), ("gti", 1.08, None, "Exhaust and engine map", "Breathes more freely, above all in the middle."),
            ("evo", 1.10, None, "Exhaust and engine map", "A little more boost and a freer exhaust."), ("mustang", 1.06, None, "Air filter, exhaust and map", "More air in and out of the big V8.")):
        e = json.load(open(path(f"config/vehicle/cars/{b}.json")))["parameters"]["engine"]
        curve = [(r, round(t * (1 + (k - 1) * min(1, r / 3000)), 1)) for r, t in e["wot_torque_curve_below_4000"]["value"] + e["wot_torque_curve_4000_7500"]["value"]]
        hp = max(r * t * math.pi / 30 / 745.7 for r, t in curve if r <= e["rev_limit"]["value"])
        part("engine", f"{b}_road_tune", name, text, [b], "engine", [], says=f"About {round(hp, -1):.0f} hp.", direction={"peak_engine_torque": "+"}, curve=curve, needs=["engine_curve_mods_v1"])
    part("chassis", "lamp_pod", "Rally lamps", "Four round lamps ahead of the grille.", ["mini", "escort", "evo", "gti"], "light_pod", looks=True)
    part("chassis", "flaps", "Mud flaps", "Rubber flaps behind each wheel.", ["mini", "escort", "evo", "gti"], "mud_flaps", looks=True)
    for id, (b, name, text, limit, curve) in ENGINES.items():
        hp = max(r * t * math.pi / 30 / 745.7 for r, t in curve if r <= limit)
        part("engine", id, name, text, [b], "engine", [("engine.rev_limit", "set", limit, "rpm", n, 0.95, 1.05)], says=f"About {round(hp, -1):.0f} hp.", direction={"peak_engine_torque": "+"}, curve=curve, needs=["engine_curve_mods_v1"])
    for id, name, text in (("six_spoke", "Six-spoke wheels", "Plain forged six-spoke wheels in bronze."), ("deep_dish", "Deep-dish wheels", "Polished lips and a deep centre."), ("mesh", "Mesh wheels", "Fine crossed spokes in silver.")):
        part("wheels", id, name, text, [b for b in ROADCARS if b not in ("mini", "escort")], "wheels", looks=True, caveat="same size and weight as the standard wheels.")


def kart_parts():
    n = "Assumed step."
    part("suspension", "kart_frame", "Kart frame", "No springs: the tyres and the steel tubes do the work.", KARTS, "springs", says="Changes nothing (as delivered).")
    part("tyres", "kart_hard", "Hire kart tyre", "Hard rubber that lasts for months and slides early.", ["sr5"], "tyre", says="Changes nothing (as delivered).", caveat="Grip is an estimated tyre class.")
    part("tyres", "kart_slick", "Kart racing slick", "Soft dry-weather tyre.", ["dmax"], "tyre", says="Changes nothing (as delivered).", caveat="Grip is an estimated tyre class.")
    part("tyres", "kart_wet", "Kart rain tyre", "Grooved and soft, for a wet track.", KARTS, "tyre",
        [("tyre.mu_x_peak_nominal", "scale", 0.88, "none", n), ("tyre.mu_y_peak_nominal", "scale", 0.88, "none", n)], says="Less grip in the dry, much more in the wet.", direction={"lateral_grip": "-", "longitudinal_grip": "-"})


def setup():
    one = lambda key, v, unit, op="scale": {"key": key, "op": op, "value": v, "range": [min(v, 0.5 * v), 1.5 * v], "unit": unit, "status": A, "ref": "RR-309", "confidence": "low", "notes": "Assumed step."}
    base = lambda id, label, layer, opts, cap=None: save(f"config/garage/setup/{id}.json", {"schema": "mx5-setup-parameter/1", "id": id, "label": label, "category": "setup", "layer": layer,
        "exposed_by": [f"suspension.{s}" for s in SUSP], "requires_capability": cap, "kind": "discrete", "range_basis": "Assumed sensible limits (ADR-150).",
        "options": [{"id": o[0], "title": o[1], "bases": ALL, "modes": ["open"], "default_on": ALL if o[0] == "std" else [], "entries": o[2] if len(o) > 2 else [], **(o[3] if len(o) > 3 else {})} for o in opts]})
    scale = lambda keys, k: [one(x, k, "none") for x in keys]
    def steps(id, label, layer, keys, soft=(0.7, 0.85), hard=(1.2, 1.4), words=("Softest", "Softer", "Standard", "Stiffer", "Stiffest")):
        base(id, label, layer, [("m2", words[0], scale(keys, soft[0])), ("m1", words[1], scale(keys, soft[1])), ("std", words[2]), ("p1", words[3], scale(keys, hard[0])), ("p2", words[4], scale(keys, hard[1]))])
    rh = lambda v: {"model_inputs": {f"ride_height_delta_{ax}": {"value": v, "unit": "mm", "status": A, "ref": "RR-309", "range": [v, v]} for ax in ("front", "rear")}}
    base("car_ride_height", "Ride height", 75, [("down20", "20 mm lower", [], rh(-20)), ("down10", "10 mm lower", [], rh(-10)), ("std", "As fitted"), ("up10", "10 mm higher", [], rh(10)), ("up20", "20 mm higher", [], rh(20))], "ride_height_v1")
    steps("car_springs", "Springs", 74, ["suspension.spring_rate_front", "suspension.spring_rate_rear"])
    steps("car_front_bar", "Front anti-roll bar", 70, ["suspension.arb_front_stiffness"], (0.4, 0.7), (1.3, 1.6))
    steps("car_rear_bar", "Rear anti-roll bar", 71, ["suspension.arb_rear_stiffness"], (0.4, 0.7), (1.3, 1.6))
    steps("car_dampers", "Dampers", 78, [f"suspension.damping_ratio_{w}_{ax}" for ax in ("front", "rear") for w in ("bump", "rebound")])
    steps("car_brakes", "Brake balance", 79, ["brakes.brake_torque_hardware_rear_per_wheel"], (0.7, 0.85), (1.08, 1.16), ("Most to the front", "More to the front", "Standard", "More to the rear", "Most to the rear"))
    fuel = lambda l: {"mass_items": [{"name": "fuel", "mass": round(l * 0.745, 2), "mass_unit": "kg", "mass_class": "sprung", "corner": None, "position": None, "position_unit": None, "own_inertia": None, "status": A,
        "position_status": "UNKNOWN", "ref": "RR-309", "range": sorted([round(l * 0.72, 2), round(l * 0.77, 2)]), "confidence": "low", "notes": f"{l:+d} L x 0.745 kg/L."}]}
    base("car_fuel", "Fuel against half a tank", 72, [("minus10l", "10 L less", [], fuel(-10)), ("std", "Half a tank"), ("plus10l", "10 L more", [], fuel(10))])


KART_TYRES = {"sr5": "tyres.kart_hard", "dmax": "tyres.kart_slick"}


def slot_ids(slot, skip=()):
    """Every part of a slot, for a setting that is always there."""
    out = []
    for f in sorted(glob.glob(path("config/garage/components/*/*.json"))):
        d = json.load(open(f))
        if d["slot"] == slot and d["id"] not in skip: out.append(d["id"])
    return out


def tuning():
    """Further settings (ADR-280): round assumed steps on figures the cars already have. Only without race rules."""
    MX5, SEVEN, CUP = "road_nd2_club", "caterham_420r", "cup_2026"
    every = slot_ids("springs", ("suspension.kart_frame",)); susp = [f"suspension.{s}" for s in SUSP]; n = "Assumed step."
    lsd = [b for b in ALL if b not in ("mini", "gti")]
    def write(id, label, layer, bases, by, opts, cap=None):
        save(f"config/garage/setup/tune_{id}.json", {"schema": "mx5-setup-parameter/1", "id": f"tune_{id}", "label": label, "category": "setup", "layer": layer, "exposed_by": by, "requires_capability": cap,
            "kind": "discrete", "range_basis": "Assumed sensible limits (ADR-280).", "options": [{"id": i, "title": t, "bases": bases, "modes": ["open"] + (["cup"] if CUP in bases and i == "std" else []),
            "default_on": bases if i == "std" else [], "entries": e, **x} for i, t, e, x in opts]})
    def one(key, v, op="scale", unit="none"):
        return {"key": key, "op": op, "value": v, "range": sorted([round(0.8 * v, 4), round(1.2 * v, 4)]), "unit": unit, "status": A, "ref": "RR-309", "confidence": "low", "notes": n}
    def scaled(id, label, layer, bases, by, sets, words):
        """sets: [({key: factor}, ...)] with None for standard."""
        k = next(i for i, s in enumerate(sets) if s is None)
        write(id, label, layer, bases, by, [("std" if s is None else f"{'m' if i < k else 'p'}{abs(i - k)}", words[i], [] if s is None else [one(x, v) for x, v in s.items()], {}) for i, s in enumerate(sets)])
    def mass(id, label, layer, bases, by, rows):
        write(id, label, layer, bases, by, [(i, t, [], {} if not kg else {"mass_items": [{"name": label.lower(), "mass": kg, "mass_unit": "kg", "mass_class": "sprung", "corner": None, "position": None, "position_unit": None,
            "own_inertia": None, "status": A, "position_status": "UNKNOWN", "ref": "RR-309", "range": [kg, kg], "confidence": "low", "notes": "Chosen by the player; taken to sit at the centre of gravity."}]}) for i, t, kg in rows])
    def inputs(id, label, layer, bases, by, rows, cap):
        write(id, label, layer, bases, by, [(i, t, [], {} if not m else {"model_inputs": {k: {"value": v, "unit": u, "status": A, "ref": "RR-309", "range": [v, v]} for k, v, u in m}}) for i, t, m in rows], cap)
    fd = "transmission.ring_and_pinion"
    scaled("final_drive", "Final drive", 80, ALL + [MX5, SEVEN, CUP], every, [{fd: v} if v else None for v in (0.80, 0.86, 0.93, None, 1.07, 1.14, 1.22)],
        ["Longest", "Longer", "A little longer", "Standard", "A little shorter", "Shorter", "Shortest"])
    for way, key in (("power", "accel"), ("coast", "decel")):
        sets = [{f"transmission.lsd_locking_coefficient_{key}": v} if v else None for v in (0.4, 0.7, None, 1.15, 1.3)]; w = ["Most open", "More open", "Standard", "Tighter", "Tightest"]
        scaled(f"diff_{way}", f"Differential lock, {way}", 81, lsd, susp, sets, w)
        scaled(f"diff_{way}_plate", f"Differential lock, {way}", 81, ["mini", "gti", SEVEN, CUP], ["differential.plate", "differential.seven_plate", "differential.seven_lsd", "differential.plate_lsd_2way", "differential.plate_lsd_1way"], sets, w)
    b1, b2 = "brakes.brake_torque_max_front_per_wheel", "brakes.brake_torque_hardware_rear_per_wheel"
    scaled("brake_force", "Brake strength", 82, ALL + [MX5, SEVEN, CUP], every, [{b1: v, b2: v} if v else None for v in (0.7, 0.85, None, 1.15, 1.3)], ["Lightest", "Lighter", "Standard", "Stronger", "Strongest"])
    scaled("brakes", "Brake balance", 83, [MX5, CUP], every, [{b2: v} if v else None for v in (0.7, 0.85, None, 1.08, 1.16)], ["Most to the front", "More to the front", "Standard", "More to the rear", "Most to the rear"])
    s1, s2 = "steering.steering_ratio", "steering.steering_wheel_lock_each_side"
    scaled("steering", "Steering speed", 84, ALL + [MX5, SEVEN, CUP], every, [{s1: v, s2: v} if v else None for v in (1.3, 1.15, None, 0.88, 0.76)], ["Slowest", "Slower", "Standard", "Quicker", "Quickest"])
    toe = lambda ax, rows: [(i, t, None if not v else [(f"toe_{ax}", v, "deg")]) for i, t, v in rows]
    inputs("toe_front", "Toe, front", 85, ALL + [MX5, SEVEN], every, toe("front", [("out2", "0.20 deg out", -0.2), ("out1", "0.10 deg out", -0.1), ("std", "Straight", 0), ("in1", "0.10 deg in", 0.1), ("in2", "0.20 deg in", 0.2)]), "toe_v1")
    inputs("toe_rear", "Toe, rear", 85, ALL + [MX5, SEVEN], every, toe("rear", [("out1", "0.10 deg out", -0.1), ("std", "Straight", 0), ("in1", "0.10 deg in", 0.1), ("in2", "0.20 deg in", 0.2), ("in3", "0.30 deg in", 0.3)]), "toe_v1")
    ks = ["suspension.spring_rate_front", "suspension.spring_rate_rear"]
    scaled("spring_balance", "Spring balance", 86, ALL, susp, [{ks[0]: v, ks[1]: 2 - v} if v else None for v in (1.2, 1.1, None, 0.9, 0.8)], ["Much stiffer front", "Stiffer front", "Standard", "Stiffer rear", "Much stiffer rear"])
    for w, t in (("bump", "Compression"), ("rebound", "Rebound")):
        scaled(f"{w}_all", t, 87, ALL, susp, [{f"suspension.damping_ratio_{w}_{ax}": v for ax in ("front", "rear")} if v else None for v in (0.7, 0.85, None, 1.15, 1.3)], ["Softest", "Softer", "Standard", "Harder", "Hardest"])
    rake = lambda f, r: [("ride_height_delta_front", f, "mm"), ("ride_height_delta_rear", r, "mm")]
    inputs("rake", "Nose up or down", 88, ALL, susp, [("down2", "20 mm nose down", rake(-10, 10)), ("down1", "10 mm nose down", rake(-5, 5)), ("std", "Level", None), ("up1", "10 mm nose up", rake(5, -5)), ("up2", "20 mm nose up", rake(10, -10))], "ride_height_v1")
    for ax in ("front", "rear"):
        scaled(f"{ax}_bar", f"{ax.title()} anti-roll bar", 89, [MX5], slot_ids("sway_bars", ("suspension.cup_arbs", "suspension.sway_bars_oem")), [{f"suspension.arb_{ax}_stiffness": v} if v else None for v in (0.8, 0.9, None, 1.1, 1.2)], ["Softest", "Softer", "Standard", "Stiffer", "Stiffest"])
    wing = [{"aero.lift_area_ClA_rear": v, "aero.drag_area_CdA": d} if v else None for v, d in ((0.5, 0.95), (0.75, 0.975), (None, 1), (1.2, 1.03), (1.4, 1.07))]; w = ["Flattest", "Flatter", "Standard", "Steeper", "Steepest"]
    scaled("wing_rear", "Rear wing angle", 90, ["gt3", "single"], susp, wing, w)
    scaled("wing_rear_tall", "Rear wing angle", 90, ["evo", "s15", "mustang", "gti"], ["aerodynamics.big_wing"], wing, w)
    scaled("wing_front", "Front wing angle", 90, ["single"], susp, [{"aero.lift_area_ClA_front": v, "aero.drag_area_CdA": d} if v else None for v, d in ((0.5, 0.97), (0.75, 0.985), (None, 1), (1.2, 1.015), (1.4, 1.03))], w)
    mass("ballast", "Extra weight", 91, ALL + [MX5, SEVEN], every, [("std", "None", 0)] + [(f"kg{k}", f"{k} kg", k) for k in (10, 20, 30, 40, 50)])
    mass("fuel", "Fuel against the standard load", 92, [MX5], every, [("minus15l", "15 L less", -11.18), ("std", "Standard", 0), ("plus15l", "15 L more", 11.18)])


PRESETS = [
    ("mini_road", "mini", "Mini Cooper S, standard", {}, "76 hp and 650 kg, driven by the front wheels."),
    ("mini_club", "mini", "Mini Cooper S, club racer", {"engine": "engine.mini_club", "clutch": "clutch.race", "gearbox": "gearbox.dog", "differential": "differential.plate", "springs": "suspension.sport", "tyre": "tyres.r_compound", "roof": "chassis.race_shell", "side_skirts": "aerodynamics.wide_arches"}, "About 100 hp and hardly any weight: for autotests, sprints and club races."),
    ("gti_road", "gti", "Peugeot 205 GTI, standard", {}, "130 hp hot hatch. Lift off in a corner and the back comes round."),
    ("gti_street", "gti", "Peugeot 205 GTI, street build", {"springs": "suspension.sport", "tyre": "tyres.tw200", "front_splitter": "aerodynamics.street_kit", "wheels": "wheels.mesh"}, "The standard engine with lower springs, better tyres and a mild body kit."),
    ("gti_club", "gti", "Peugeot 205 GTI, club racer", {"engine": "engine.gti_club", "clutch": "clutch.race", "gearbox": "gearbox.dog", "differential": "differential.plate", "springs": "suspension.sport", "tyre": "tyres.r_compound", "roof": "chassis.race_shell"}, "About 150 hp with a cage and track tyres."),
    ("escort_tarmac", "escort", "Ford Escort RS1800, tarmac rally", {}, "245 hp, rear-wheel drive and a 9200 rpm limit."),
    ("escort_gravel", "escort", "Ford Escort RS1800, gravel rally", {"springs": "suspension.gravel", "tyre": "tyres.gravel_rally", "light_pod": "chassis.lamp_pod", "mud_flaps": "chassis.flaps", "differential": "differential.plate_2way"}, "The same car set up for the forest."),
    ("evo_road", "evo", "Lancer Evolution VI, standard", {}, "280 hp and four-wheel drive."),
    ("evo_street", "evo", "Lancer Evolution VI, street build", {"engine": "engine.evo_tuned", "clutch": "clutch.race", "springs": "suspension.sport", "tyre": "tyres.tw200", "front_splitter": "aerodynamics.street_kit", "wheels": "wheels.six_spoke"}, "About 340 hp with lower springs and better tyres."),
    ("evo_gravel", "evo", "Lancer Evolution VI, gravel rally", {"engine": "engine.evo_tuned", "clutch": "clutch.race", "gearbox": "gearbox.dog", "differential": "differential.plate", "springs": "suspension.gravel", "tyre": "tyres.gravel_rally", "handbrake": "brakes.hydraulic_handbrake", "roof": "chassis.race_shell", "light_pod": "chassis.lamp_pod", "mud_flaps": "chassis.flaps"}, "Four-wheel drive for the forest, with a cage, lamps and a handbrake."),
    ("evo_cross", "evo", "Lancer Evolution VI, rallycross", {"engine": "engine.evo_cross", "clutch": "clutch.race", "gearbox": "gearbox.sequential", "differential": "differential.plate", "springs": "suspension.gravel", "tyre": "tyres.gravel_rally", "handbrake": "brakes.hydraulic_handbrake", "roof": "chassis.race_shell", "side_skirts": "aerodynamics.wide_arches", "rear_wing": "aerodynamics.big_wing", "mud_flaps": "chassis.flaps"}, "About 500 hp for short races on tarmac and dirt."),
    ("s15_road", "s15", "Nissan Silvia S15, standard", {}, "250 hp, rear-wheel drive."),
    ("s15_street", "s15", "Nissan Silvia S15, street build", {"engine": "engine.s15_street", "clutch": "clutch.race", "springs": "suspension.sport", "tyre": "tyres.tw200", "front_splitter": "aerodynamics.street_kit", "wheels": "wheels.deep_dish"}, "About 300 hp, lower, with a mild body kit."),
    ("s15_drift", "s15", "Nissan Silvia S15, drift car", {"engine": "engine.s15_drift", "clutch": "clutch.race", "gearbox": "gearbox.dog", "differential": "differential.plate_2way", "springs": "suspension.sport", "steering": "steering.drift_lock", "tyre": "tyres.tw200", "tyre_rear": "tyres.drift_street", "handbrake": "brakes.hydraulic_handbrake", "roof": "chassis.race_shell", "front_splitter": "aerodynamics.street_kit", "side_skirts": "aerodynamics.wide_arches", "rear_wing": "aerodynamics.big_wing", "wheels": "wheels.deep_dish"}, "About 400 hp, 55 degrees of lock and a handbrake."),
    ("mustang_road", "mustang", "Ford Mustang GT, standard", {}, "460 hp V8."),
    ("mustang_street", "mustang", "Ford Mustang GT, street build", {"springs": "suspension.sport", "tyre": "tyres.tw200", "front_splitter": "aerodynamics.street_kit", "wheels": "wheels.six_spoke"}, "The standard V8 with lower springs and better tyres."),
    ("mustang_drag", "mustang", "Ford Mustang GT, drag car", {"engine": "engine.mustang_drag", "clutch": "clutch.race", "gearbox": "gearbox.sequential", "differential": "differential.plate_2way", "tyre": "tyres.r_compound", "roof": "chassis.race_shell", "wheels": "wheels.deep_dish"}, "About 700 hp in a straight line."),
    ("gt3_cup", "gt3", "Porsche 911 GT3 Cup", {}, "510 hp, slicks, a big wing and no driver aids."),
    ("kart_sr5", "sr5", "Sodi SR5 hire kart", {}, "9 hp four-stroke hire kart, 50 mph. Rear brakes only and no differential."),
    ("kart_dmax", "dmax", "Daytona DMAX race kart", {}, "23 hp two-stroke, 140 kg and slicks: 70 mph, a few centimetres above the road."),
    ("hill_single", "single", "Hill climb single-seater", {}, "650 hp in 450 kg with big wings. The fastest thing here up a hill."),
]


def shared():
    f = "config/garage/bases.json"; d = json.load(open(path(f)))
    for b, c in CARS.items():
        d["bases"][b] = {"title": c["title"], "database": f"config/vehicle/cars/{b}.json", "test_values": None, "modes": ["open"], "minimum_mass": None}
    for b, c in OLD_MX5.items():
        d["bases"][b] = {"title": c["title"], "database": f"config/vehicle/cars/{b}.json", "test_values": None, "modes": ["open"], "minimum_mass": None}
    for b, c in YEARS.items():
        d["bases"][b] = {"title": c["title"], "database": f"config/vehicle/cars/{b}.json", "test_values": None, "modes": ["open"], "minimum_mass": None, "parts_of": c["parts_of"]}
    save(f, d)
    f = "config/garage/slots.json"; d = json.load(open(path(f)))
    for b in KARTS:
        d["slots"]["springs"]["default"][b] = "suspension.kart_frame"
        d["slots"]["tyre"]["default"][b] = KART_TYRES[b]
    for b in ALL:
        d["slots"]["springs"]["default"][b] = "suspension.std"
        d["slots"]["tyre"]["default"][b] = "tyres.race_slick" if CARS.get(b, {}).get("race") else "tyres.tarmac_rally" if b == "escort" else "tyres.road_std"
    save(f, d)
    for rel, bases in (("tyres/gravel_rally", ["mini", "gti", "escort", "evo"]), ("tyres/r_compound", ROADCARS), ("tyres/tw200", ROADCARS), ("tyres/touring_all_season", ROADCARS), ("tyres/drift_street", ["s15", "mustang", "escort"]),
                       ("brakes/hydraulic_handbrake", ["mini", "gti", "evo", "s15", "mustang"])):
        f = path(f"config/garage/components/{rel}.json"); d = json.load(open(f)); had = d["compatible"]["bases"]; new = [b for b in bases if b not in had]
        if new:
            d["compatible"]["bases"] = had + new
            pi = d["performance_implications"]
            open(f, "w", encoding="utf-8").write(json.dumps(d, indent=2, ensure_ascii=False) + "\n")
    for ax in ("front", "rear"):
        f = path(f"config/garage/setup/tyre_pressure_{ax}.json"); d = json.load(open(f))
        d["exposed_by"] += [x for x in ("tyres.road_std", "tyres.tarmac_rally", "tyres.race_slick", "tyres.race_wet", "tyres.track_slick") if x not in d["exposed_by"]]
        for o in d["options"]:
            o["bases"] += [b for b in ALL if b not in o["bases"]]
            if o["default_on"]: o["default_on"] += [b for b in ALL if b not in o["default_on"]]
            if o["id"] not in ("std",) and not o["modes"]: o["modes"] = ["open"]
        open(f, "w", encoding="utf-8").write(json.dumps(d, indent=2, ensure_ascii=False) + "\n")
    f = path("config/race/ai.json"); t = open(f).read()
    for b in [*CARS, *OLD_MX5, *YEARS]:
        if f'"{b}":' not in t:
            pair = ("oe_road_summer", "touring_all_season") if b.startswith("road_") else (KART_TYRES[b], "tyres.kart_wet") if b in KARTS else ("tyres.race_slick", "tyres.race_wet") if CARS.get(b, {}).get("race") else (("tyres.tarmac_rally" if b == "escort" else "tyres.road_std"), "touring_all_season")
            t = t.replace('"dry": "tyres.seven_zzs",      "wet": "tyres.seven_zzs" }', f'"dry": "tyres.seven_zzs",      "wet": "tyres.seven_zzs" }},\n    "{b}": {{ "dry": "{pair[0]}", "wet": "{pair[1]}" }}', 1)
    open(f, "w").write(t)
    f = path("config/sim/tyre_conditions.json"); t = open(f).read()
    if "tyres.race_slick" not in t:
        rows = {"road_std": (15, 95, 0.05, 1.0, 3), "tarmac_rally": (40, 108, 0.09, 0.85, 1.5), "race_slick": (60, 115, 0.12, 0.62, 1.0), "race_wet": (10, 60, 0.10, 1.15, 0.5)}
        add = "".join(f'    "tyres.{k}": {{"low": {v[0]}, "high": {v[1]}, "loss_at_30": {v[2]}, "wet": {v[3]}, "life": {v[4]}, "status": "ASSUMED", "basis": "By class, as the project\'s other tyres (ADR-150)."}},\n' for k, v in rows.items())
        t = t.replace('    "tyres.gravel_rally":', add + '    "tyres.gravel_rally":', 1)
        open(f, "w").write(t)
    t = open(f).read()
    if "tyres.kart_hard" not in t:
        rows = {"kart_hard": (10, 95, 0.05, 0.85, 8), "kart_slick": (35, 100, 0.10, 0.62, 2), "kart_wet": (5, 55, 0.10, 1.15, 1.0)}
        add = "".join(f'    "tyres.{k}": {{"low": {v[0]}, "high": {v[1]}, "loss_at_30": {v[2]}, "wet": {v[3]}, "life": {v[4]}, "status": "ASSUMED", "basis": "By class, as the project\'s other tyres (ADR-270)."}},\n' for k, v in rows.items())
        t = t.replace('    "tyres.gravel_rally":', add + '    "tyres.gravel_rally":', 1)
        open(f, "w").write(t)
    if "tyres.track_slick" not in t:
        t = t.replace('    "tyres.gravel_rally":', '    "tyres.track_slick": {"low": 50, "high": 110, "loss_at_30": 0.11, "wet": 0.62, "life": 0.9, "status": "ASSUMED", "basis": "By class, as the race slick (ADR-280)."},\n    "tyres.gravel_rally":', 1)
        open(f, "w").write(t)
    f = path("config/sim/fuel.json"); t = open(f).read()
    for b, c in CARS.items():
        if f'"{b}":' not in t:
            t = t.replace('    "road": {', f'    "{b}": {{ "value": {float(c["tank"][0])}, "status": "{c["tank"][1]}", "notes": "{c["tank"][2]}" }},\n    "road": {{', 1)
    for b, c in YEARS.items():
        if c["like"] == "s15" and f'"{b}":' not in t:
            t = t.replace('    "road": {', f'    "{b}": {{ "value": 65.0, "status": "ASSUMED", "notes": "The S15\'s tank, until the car has its own physics (ADR-156)." }},\n    "road": {{', 1)
    for b in [*OLD_MX5, *(b for b in YEARS if b.startswith("mx5"))]:
        if f'"{b}":' not in t:
            t = t.replace('    "road": {', f'    "{b}": {{ "value": 45.0, "status": "ASSUMED", "notes": "The ND\'s tank, until the car has its own physics (ADR-155)." }},\n    "road": {{', 1)
    open(f, "w").write(t)
    s15 = {id: comps for id, b, _, comps, _ in PRESETS if b == "s15"}
    more = [(f"{b}_drift", b, c["preset"][1].replace("standard", "drift car"), s15["s15_drift"], "Set up like the S15 drift car, and drives like it for now.") for b, c in YEARS.items() if c["like"] == "s15"]
    for id, b, name, comps, note in PRESETS + [(c["preset"][0], b, c["preset"][1], {}, c["preset"][2]) for b, c in {**OLD_MX5, **YEARS}.items()] + more:
        save(f"config/garage/presets/{id}.json", {"schema": "mx5-build/1", "preset": True, "build_id": id, "name": name, "base": b, "class": "open", "components": comps, "setup": {}, "notes": note})


for b, c in CARS.items():
    database(b, c)
for b, c in OLD_MX5.items():
    old_mx5(b, c)
for b, c in YEARS.items():
    year(b, c)
parts(); kart_parts(); setup(); shared(); tuning()
print(f"{len(CARS)} cars, {len(PRESETS)} builds")
