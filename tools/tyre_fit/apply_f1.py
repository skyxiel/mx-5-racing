"""ADR-037 P-1 (F1): write both base DBs about the project reference load 2750 N, behaviour-neutral.

Run once from the repo root:  python -I tools/tyre_fit/apply_f1.py
Same algebra as sim/Tyres/TyreReference.cs (same operation order, so the doubles agree):
  mu0' = mu0 (1 + p (Fr - F0)/F0),  p' = mu0 p Fr / (F0 mu0')       (x and y; also K_x/F_N with p_Kx)
  k_y0' = k_y0 F0 / Fr,              p_Ky' = p_Ky F0 / Fr
Values are stored as shortest round-trip doubles so T-TC-01 holds to 1e-12. Refuses to run twice.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dbedit import Db  # noqa: E402

FR = 2750.0
DATE = "2026-12-24"
WHY = ("ADR-037 F1 (P-1): re-expressed about the project reference load 2750 N; forces unchanged (T-TC-01). "
       "Previous reference: {f0:g} N (this car's static corner load).")


def lin(v, pv, f0):
    v0 = v * (1.0 + pv * (FR - f0) / f0)
    return v0, (0.0 if v0 == 0 else v * pv * FR / (f0 * v0))


def apply(path):
    db = Db(path)
    t = lambda k: db.entry("tyre." + k)
    f0 = float(t("load_nominal")["value"])
    if f0 == FR:
        print(path, "already at", FR); return
    why = WHY.format(f0=f0)
    for ax in ("x", "y"):
        mu, p = lin(t(f"mu_{ax}_peak_nominal")["value"], t(f"mu_load_sensitivity_{ax}")["value"], f0)
        for key, val in ((f"mu_{ax}_peak_nominal", mu), (f"mu_load_sensitivity_{ax}", p)):
            e = t(key)
            e["notes"] = (e.get("notes") or "") + f" [{why} Was {e['value']}.]"
            e["value"] = val
    kx, pkx = lin(t("slip_stiffness_x_normalised")["value"], t("slip_stiffness_x_load_factor")["value"], f0)
    for key, val in (("slip_stiffness_x_normalised", kx), ("slip_stiffness_x_load_factor", pkx)):
        e = t(key)
        if e["value"] != val:
            e["notes"] = (e.get("notes") or "") + f" [{why} Was {e['value']}.]"
            e["value"] = val
    for key in ("cornering_stiffness_y_normalised", "load_at_max_cornering_stiffness_factor"):
        e = t(key)
        e["notes"] = (e.get("notes") or "") + f" [{why} Was {e['value']}.]"
        e["value"] = e["value"] * f0 / FR
    e = t("load_nominal")
    e.update(value=FR, status="ASSUMED", ref="ADR-037", confidence="high",
             notes=("Tyre reference load F_ref, a property of the tyre model, the same for every tyre in the project "
                    f"(ADR-037 F1, numerical reference, not a measured load). Was {f0:g} N = this car's static corner load "
                    f"({e.get('notes') or ''}); mu0, p and the K references were re-expressed so forces are unchanged."))
    e.pop("url", None)
    db.log({"schema_version": db.data["schema_version"], "definition": db.data["vehicle"].get("definition_version", ""),
            "date": DATE, "decision": "ADR-037 P-1",
            "summary": f"Tyre reference load 2750 N (was {f0:g} N); mu_*_peak_nominal, mu_load_sensitivity_*, "
                       "cornering_stiffness_y_normalised, load_at_max_cornering_stiffness_factor re-expressed exactly; "
                       "behaviour unchanged (T-TC-01)."})
    db.save()
    print(path, "done")


for p in ("config/vehicle/mx5_cup_2026.json", "config/vehicle/validation/nd2_road_club_6mt.json"):
    apply(p)
