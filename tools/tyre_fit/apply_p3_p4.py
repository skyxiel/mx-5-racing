"""ADR-037 P-3/P-4: road OE tyre mu_y0 / mu_x0 from the C2 vehicle-level fit (road_fit.csv, case fit_current_p).

Usage (repo root):  python -I tools/tyre_fit/apply_p3_p4.py
Reads docs/phase2/Tyre_Validation_Graphs/road_fit.csv; stores the fit at the CURRENT load sensitivities (no p change was
approved); the band over p_mu and the ABS target slip fraction goes into `range`. Refuses to run twice.
"""
import csv
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dbedit import Db  # noqa: E402

DATE = "2026-12-24"
ROAD = "config/vehicle/validation/nd2_road_club_6mt.json"
rows = list(csv.DictReader(open("docs/phase2/Tyre_Validation_Graphs/road_fit.csv", encoding="utf-8")))
fits = [r for r in rows if r["case"].startswith("fit")]
if any(r["note"] for r in fits):
    sys.exit("a fit case ended on a bound or failed; not accepted (ADR-037 item 5)")
cur = next(r for r in fits if r["case"] == "fit_current_p")
db = Db(ROAD)
if "P-3" in db.entry("tyre.mu_y_peak_nominal").get("notes", ""):
    sys.exit("P-3/P-4 already applied")


def band(col):
    v = [float(r[col]) for r in fits]
    return [round(min(v), 4), round(max(v), 4)]


common = ("Fit: quasi-steady 200 ft skidpad (T-TC-12, ramp 0.025 m/s^2) to 0.95 g and 60-0 mph with the IDEALISED ABS "
          "(T-TC-13, target slip 0.8 kappa_m) to 112 ft, jointly (RR-059, MotorTrend 2019 Club, one test). "
          "Residuals a_y {ra} g, stop {rs} m. Band = range over p_muy -0.05..-0.20, p_mux 0..-0.15, ABS target fraction 0.6..1.0 "
          "(road_fit.csv). It is a calibration to the car as modelled (LLTD, aero, brake balance, ABS): a model error elsewhere "
          "moves it. RT-4 and the skidpad are calibration checks now, not validation (ADR-037 item 6).")
for key, col, extra in (
    ("mu_y_peak_nominal", "mu_y0", "Correlates with p_muy (strongest), alpha_m and the LLTD; weakly with mu_x0."),
    ("mu_x_peak_nominal", "mu_x0", "Depends on the idealised ABS efficiency: at target fraction 0.6 it rises to the top of the band. "
                                   "Correlates with p_mux and kappa_m; independent of mu_y0."),
):
    e = db.entry("tyre." + key)
    old = float(e["value"])
    e["value"] = float(cur[col])
    e["status"] = "ESTIMATED"
    e["confidence"] = "medium"
    e["ref"] = "RR-059; ADR-037"
    e["range"] = band(col)
    e["range_ref"] = "C2 fit band (road_fit.csv): p_mu and ABS-efficiency dependence"
    e["notes"] = (f"ADR-037 P-{'3' if col == 'mu_y0' else '4'} (calibrated at vehicle level, ESTIMATED): "
                  + common.format(ra=cur["res_ay_g"], rs=cur["res_stop_m"]) + " " + extra + f" Was {old:.6g} (ASSUMED placeholder).")
db.log({"schema_version": "1.3.0", "definition": "v1.2", "date": DATE, "decision": "ADR-037 P-3/P-4",
        "summary": f"Road tyre mu_y0 {float(cur['mu_y0']):.4f}, mu_x0 {float(cur['mu_x0']):.4f} from the RR-059 fit (ESTIMATED, bands in range)."})
db.save()
print("P-3/P-4 applied:", cur["mu_y0"], cur["mu_x0"])
