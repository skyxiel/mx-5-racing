"""How the wheels of a car move in its body: makes the tables of config/vehicle/suspension/*.json from their "inputs".

    python -I tools/suspension/make_tables.py [--check] [file]      --check: change nothing, fail if the tables are not up to date

Seen from the front each wheel hangs on two arms, one above the other. The length of the upper arm and the angles of both are found so
that the wheel leans as the maker's table of camber by ride height says and the roll centre stands at the given height. Seen from the
side the hub carrier turns about one fixed point, which follows from the anti-dive or anti-lift angles. Toe is a straight line.
Equations, and what each input decides: PHYSICS_MODEL 7.20. Only numpy is needed.
"""
import json
import math
import re
import sys
from pathlib import Path

import numpy as np

DEFAULT = Path(__file__).resolve().parents[2] / "config" / "vehicle" / "suspension" / "mx5_nd.json"
COLUMNS = ["height_mm", "out_mm", "forward_mm", "camber_deg", "toe_in_deg", "nose_down_deg"]
CASES = ("low", "middle", "high")


class Arms:
    """Front view of one side. y outward from the plane of the wheel, z up from the road, both at the reference height. [m, rad]"""

    def __init__(self, lower_length, upper_length, lower_angle, upper_angle, lower_joint, upper_joint, radius):
        self.lower_length, self.upper_length = lower_length, upper_length
        self.lower, self.upper, self.centre = np.array(lower_joint), np.array(upper_joint), np.array([0.0, radius])
        self.lower_pivot = self.lower - lower_length * np.array([math.cos(lower_angle), math.sin(lower_angle)])
        self.upper_pivot = self.upper - upper_length * np.array([math.cos(upper_angle), math.sin(upper_angle)])
        self.between = math.hypot(*(self.upper - self.lower))

    def at(self, lower_height):
        """Travel of the wheel's centre, its way outward and the change of camber (top outward +), for heights of the lower joint (an array)."""
        z = np.asarray(lower_height, float)
        y = self.lower_pivot[0] + np.sqrt(self.lower_length ** 2 - (z - self.lower_pivot[1]) ** 2)
        ty, tz = self.upper_pivot[0] - y, self.upper_pivot[1] - z
        d = np.hypot(ty, tz)
        along = (self.between ** 2 - self.upper_length ** 2 + d * d) / (2 * d)
        beside = np.sqrt(self.between ** 2 - along ** 2) * np.where(ty > 0, 1, -1)          # the upper one of the two crossings
        up_y, up_z = (along * ty - beside * tz) / d, (along * tz + beside * ty) / d           # from the lower joint to the upper
        first = self.upper - self.lower
        turn = np.arctan2(up_z, up_y) - math.atan2(first[1], first[0])                       # anticlockwise: the top goes in
        cy, cz = self.centre - self.lower
        return z + np.sin(turn) * cy + np.cos(turn) * cz - self.centre[1], y + np.cos(turn) * cy - np.sin(turn) * cz - self.centre[0], -turn

    def curve(self, travel):
        """Way outward and camber at each travel (an array)."""
        z = self.lower[1] + np.linspace(-0.15, 0.17, 6401)
        travels, out, lean = self.at(z[abs(z - self.lower_pivot[1]) < 0.95 * self.lower_length])
        return np.array([np.interp(travel, travels, out), np.interp(travel, travels, lean)])

    def slopes(self, step=1e-4):
        a, b = self.at(self.lower[1] - step), self.at(self.lower[1] + step)
        return (b[1] - a[1]) / (b[0] - a[0]), (b[2] - a[2]) / (b[0] - a[0])


def fit(axle, roll_centre):
    """The arms that give the maker's camber table (least squares) and the roll centre (exactly)."""
    v = {k: e["value"] for k, e in axle.items()}
    radius, track = v["loaded_radius_mm"] / 1000, v["track_mm"] / 1000
    table = np.array(v["camber_by_height"], float)
    travel, camber = (v["reference_height_mm"] - table[:, 0]) / 1000, np.radians(table[:, 1] / 60)
    lower, upper = np.array(v["lower_joint_mm"]) / 1000, np.array(v["upper_joint_mm"]) / 1000

    def arms(x):
        return Arms(v["lower_arm_mm"] / 1000, x[2], x[0], x[1], lower, upper, radius)

    def misses(x):
        a = arms(x)
        out, lean = a.slopes()
        found = a.curve(travel)[1]
        contact = out - radius * lean                    # the foot of the wheel swings out as its top goes in
        return np.concatenate([[1e3 * (contact - 2 * roll_centre / track)], 1e3 * ((found - found.mean()) - (camber - camber.mean()))])

    x = np.array([0.02, 0.10, 0.22])
    for _ in range(80):
        r = misses(x)
        J = np.array([(misses(x + d) - r) / 1e-5 for d in 1e-5 * np.eye(3)]).T
        step = np.clip(np.linalg.lstsq(J, -r, rcond=None)[0], -0.05, 0.05)
        x = x + step
        if abs(step).max() < 1e-9:
            break
    else:
        raise SystemExit("The arms did not settle on a fit.")
    worst = np.degrees(abs(misses(x)[1:]).max() / 1e3) * 60
    return arms(x), x, worst


def side(axle, case):
    """Slopes of the wheel's centre (forward per up) and of the carrier's nose-down turn [rad/m] at the reference height."""
    radius = axle["loaded_radius_mm"]["value"] / 1000
    braking = math.tan(math.radians(pick(axle["braking_angle_deg"], case)))      # way of a locked wheel's foot, forward +
    if "driving_slope" in axle:
        forward = pick(axle["driving_slope"], case)
        return forward, (forward - braking) / radius
    turn = pick(axle["carrier_turn_rad_per_m"], case)
    return braking + radius * turn, turn


def swing(forward_slope, turn_slope, travel):
    """Way forward and nose-down turn of a carrier that turns about a fixed point with these slopes at travel 0."""
    if turn_slope == 0:
        return forward_slope * travel, 0 * travel
    d = -1 / turn_slope                                  # from the fixed point forward to the wheel's centre
    h = -forward_slope * d                               # and up
    turn = turn_slope * travel
    for _ in range(50):
        turn = turn - (-d * np.sin(turn) + h * (np.cos(turn) - 1) - travel) / (-d * np.cos(turn) - h * np.sin(turn))
    return d * (np.cos(turn) - 1) + h * np.sin(turn), turn


def pick(entry, case):
    if case == "middle" or "range" not in entry:
        return entry["value"]
    return entry["range"][0 if case == "low" else 1]


def tables(data):
    result, notes = {}, []
    for name, axle in data["inputs"].items():
        ref = axle["reference_height_mm"]["value"]
        first, last, step = data["heights_mm"]
        heights = np.arange(first, last - 1e-9, -step, dtype=float)
        travel = (ref - heights) / 1000
        base = np.interp(ref, *np.array(axle["camber_by_height"]["value"], float).T) / 60
        result[name] = {}
        for case in CASES:
            rc = pick(axle["roll_centre_mm"], case) / 1000
            arms, x, worst = fit(axle, rc)
            out, lean = arms.curve(travel)
            forward, turn = swing(*side(axle, case), travel)
            toe = pick(axle["toe_in_deg_per_m"], case) * travel
            rows = np.column_stack([heights, out * 1000, forward * 1000, base + np.degrees(lean), toe, np.degrees(turn)])
            result[name][case] = [[round(float(c), 5) + 0.0 for c in row] for row in rows]
            notes.append(f"{name:5} {case:6} roll centre {rc * 1000:3.0f} mm: upper arm {x[2] * 1000:5.1f} mm, arms at {math.degrees(x[0]):5.2f} and "
                         f"{math.degrees(x[1]):5.2f} deg, camber within {worst:.2f}' of the maker's table; slopes forward {side(axle, case)[0]:+.4f}, turn {side(axle, case)[1]:+.3f} rad/m")
    return result, notes


def dump(data):
    """Like json.dumps with an indent, but one line for each row of numbers and each input."""
    text = json.dumps(data, indent=1, ensure_ascii=False)
    flat = lambda m: re.sub(r"\s*\n\s*", " ", m.group(0)).replace("[ ", "[").replace(" ]", "]").replace("{ ", "{ ")
    text = re.sub(r"\[[^\[\]{}]*\]", flat, text)                                     # innermost lists
    return re.sub(r"\{[^{}]*\}", lambda m: flat(m) if '"status"' in m.group(0) else m.group(0), text) + "\n"


def main():
    args = [a for a in sys.argv[1:] if a != "--check"]
    path = Path(args[0]) if args else DEFAULT
    data = json.loads(path.read_text(encoding="utf-8"))
    made, notes = tables(data)
    print("\n".join(notes))
    if "--check" in sys.argv:
        for name in made:
            for case in CASES:
                if not np.allclose(made[name][case], data["tables"][name][case], atol=2e-5, rtol=0):
                    raise SystemExit(f"{path.name}: the table {name}/{case} does not belong to the inputs. Run this tool without --check.")
        print("The tables belong to the inputs.")
        return
    data["columns"], data["tables"] = COLUMNS, made
    path.write_text(dump(data), encoding="utf-8")
    print(f"Written: {path}")


if __name__ == "__main__":
    main()
