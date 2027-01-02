"""Writes the fitted grip of the road MX-5's tyre into the car data, and the Cup tyre's through the chain of ADR-037 P-5.

The fit itself is TyreCalibrationTests.TTC_FitRoadTyre (MX5_TTC_FIT=1), which writes road_fit.csv. The range of each value is the
spread over all its cases. Garage tyres hold ratios only, so they need no edit.
Usage (repo root):  python -I tools/tyre_fit/apply_fit.py ADR-324 "why it was fitted again"
"""
import csv
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dbedit import Db  # noqa: E402

CHAIN, LOW, HIGH = 1 / (0.917 * 0.96), 1.03, 1.36     # road tyre -> Cup slick (RR-110 to RR-112), and the range of that factor
AY_G, STOP_M = 0.0005, 0.02                           # how close a case must come to 0.95 g and 34.14 m


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    adr, why = sys.argv[1:]
    rows = list(csv.DictReader(open("docs/phase2/Tyre_Validation_Graphs/road_fit.csv", encoding="utf-8")))
    fits = [r for r in rows if r["case"].startswith("fit")]
    bad = [r for r in fits if "bracket" in r["note"] or abs(float(r["res_ay_g"])) > AY_G or abs(float(r["res_stop_m"])) > STOP_M]
    if bad:
        sys.exit(f"{len(bad)} cases ended on a bound or missed the two figures; not accepted (ADR-037 item 5)")
    now = next(r for r in fits if r["case"] == "fit_current_p")
    road, cup = Db("config/vehicle/validation/nd2_road_club_6mt.json"), Db("config/vehicle/mx5_cup_2026.json")
    mark = f"[{adr} refit"
    if mark in road.entry("tyre.mu_x_peak_nominal")["notes"]:
        sys.exit(f"the refit of {adr} is already in the data")
    for key, col in (("mu_y_peak_nominal", "mu_y0"), ("mu_x_peak_nominal", "mu_x0")):
        new, all_of = float(now[col]), [float(r[col]) for r in fits]
        e = road.entry("tyre." + key)
        e["notes"] += f" {mark}, {why}: {e['value']:.6g} -> {new:.6g}; residuals a_y {now['res_ay_g']} g, stop {now['res_stop_m']} m.]"
        e["value"], e["range"] = new, [min(all_of), max(all_of)]
        e["range_ref"] = f"Spread of the {len(fits)} cases in road_fit.csv: load sensitivity, ABS, camber numbers, suspension geometry"
        c = cup.entry("tyre." + key)
        c["notes"] += f" {mark} of the road root: {c['value']:.6g} -> {new * CHAIN:.6g}.]"
        c["value"], c["range"] = new * CHAIN, [round(new * LOW, 4), round(new * HIGH, 4)]
        print(f"{key}: road {new} {e['range']}, Cup {c['value']:.5f} {c['range']}")
    road.save()
    cup.save()


main()
