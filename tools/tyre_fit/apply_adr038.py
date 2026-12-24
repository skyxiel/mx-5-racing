"""ADR-038 item 1: refit of the road tyre with air drag in the car (326a58c), same method as ADR-037 P-3/P-4, carried
through the Cup chain (P-5). Garage components hold ratios only, so they need no edit.

mu_y0 refit rule: refitted only if the drag-on skidpad residual is outside the fit tolerance. Fit tolerance = the solver's
mu bracket 0.001, i.e. +/-0.0005 in mu_y0 = +/-0.0004 g at d a_y/d mu_y0 0.852 g. Drag-on residual: 0.9511 - 0.95 = +0.0011 g,
outside, so mu_y0 is refitted too (in the same joint run).
Usage (repo root, after MX5_TTC_FIT=1 wrote road_fit.csv with drag):  python -I tools/tyre_fit/apply_adr038.py
"""
import csv
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dbedit import Db  # noqa: E402

DATE = "2026-12-24"
F = 1 / (0.917 * 0.96)
rows = list(csv.DictReader(open("docs/phase2/Tyre_Validation_Graphs/road_fit.csv", encoding="utf-8")))
fits = [r for r in rows if r["case"].startswith("fit")]
if any(r["note"] for r in fits):
    sys.exit("a fit case ended on a bound or failed; not accepted (ADR-037 item 5)")
cur = next(r for r in fits if r["case"] == "fit_current_p")
road, cup = Db("config/vehicle/validation/nd2_road_club_6mt.json"), Db("config/vehicle/mx5_cup_2026.json")
if "ADR-038" in road.entry("tyre.mu_x_peak_nominal").get("notes", ""):
    sys.exit("ADR-038 refit already applied")
for key, col in (("mu_y_peak_nominal", "mu_y0"), ("mu_x_peak_nominal", "mu_x0")):
    v = [float(r[col]) for r in fits]
    e = road.entry("tyre." + key)
    old = float(e["value"])
    e["value"] = float(cur[col])
    e["range"] = [round(min(v), 4), round(max(v), 4)]
    e["notes"] += (f" [ADR-038 refit with air drag in the car (road CdA 0.7 ASSUMED), same method and band: {old:.6g} -> "
                   f"{float(cur[col]):.6g}; residuals a_y {cur['res_ay_g']} g, stop {cur['res_stop_m']} m. The first fit had no "
                   "drag and carried its ~1 % braking share in mu_x0.]")
    c = cup.entry("tyre." + key)
    cold = float(c["value"])
    c["value"] = float(cur[col]) * F
    c["range"] = [round(float(cur[col]) * 1.03, 4), round(float(cur[col]) * 1.36, 4)]
    c["notes"] += f" [ADR-038: road root refitted with drag; chain value {cold:.6g} -> {c['value']:.6g}.]"
road.log({"schema_version": "1.3.0", "definition": "v1.2", "date": DATE, "decision": "ADR-038 item 1",
          "summary": "Road tyre mu refitted with air drag in the car."})
cup.log({"schema_version": "1.3.0", "definition": "v1.2", "date": DATE, "decision": "ADR-038 item 1",
         "summary": f"Cup mu follows the refitted road root through the F2 chain (x {F:.5f}); ESTIMATED low."})
road.save(); cup.save()
print("ADR-038 applied:", cur["mu_y0"], cur["mu_x0"])
