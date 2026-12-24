"""ADR-037 stage 4: P-5 (Cup mu from the F2 chain) and P-7 (track tyres reference the chain root).

Chain (Tyre_Calibration_Report §4 F2): OE road tyre (root, fitted, P-3/P-4) -> extreme-performance summer (M-03 = 1.0, ASSUMED,
missing link) -> R-compound (x 1/0.917, RR-110 same test) -> Cup slick (x 1/0.96, RR-111/112). Cup factor = 1/(0.917*0.96).
P-6 not met (RR-028 not read): Cup p_mu = road p_mu (ADR-037 item 4).
P-7: r_compound / tw200 take `reference_base` road_nd2_club; their mu ratio becomes (old ratio to the Cup slick) x Cup factor,
so on the Cup base every value is unchanged relative to the Cup tyre, and on the road base they sit above the OE tyre by the
evidence chain. Their peak-slip effects keep their value (both bases have equal alpha_m, kappa_m; T-TC-15 notes this).
Run once from the repo root after P-3/P-4:  python -I tools/tyre_fit/apply_stage4.py
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dbedit import Db  # noqa: E402

DATE = "2026-12-24"
M03 = 1.0
R_OVER_EPS = 1 / 0.917
CUP_OVER_R = 1 / 0.96
CUP_FACTOR = M03 * R_OVER_EPS * CUP_OVER_R
ROAD = "config/vehicle/validation/nd2_road_club_6mt.json"
CUP = "config/vehicle/mx5_cup_2026.json"
COMP = "config/garage/components/tyres/"


class Json:
    """Format-preserving JSON file (same rules as dbedit.Db)."""
    def __init__(self, path):
        self.path = path
        raw = open(path, encoding="utf-8", newline="").read()
        self.crlf, self.trailing = "\r\n" in raw, raw.endswith("\n")
        self.data = json.loads(raw)

    def save(self):
        t = json.dumps(self.data, indent=2, ensure_ascii=False)
        if self.crlf:
            t = t.replace("\n", "\r\n")
        if self.trailing:
            t += "\r\n" if self.crlf else "\n"
        open(self.path, "w", encoding="utf-8", newline="").write(t)


road = Db(ROAD)
cup = Db(CUP)
if "ADR-037 P-5" in json.dumps(cup.data["vehicle"]):
    sys.exit("stage 4 already applied")
rt = lambda k: road.entry("tyre." + k)
if "P-3" not in rt("mu_y_peak_nominal").get("notes", ""):
    sys.exit("road fit (P-3/P-4) not applied yet")

chain_note = ("ADR-037 P-5 (F2 chain, ESTIMATED low, NOT calibrated): road OE root {root:.6g} (P-3/P-4 fit) x M-03 1.0 (ASSUMED, "
              "missing same-test link S001 class -> extreme summer) x 1/0.917 (extreme summer -> R-compound, RR-110) x 1/0.96 "
              "(R-compound -> slick, range 0.835-1.018, RR-111/112) = x{f:.4f}. Chained range x1.03-1.36. M-03 can only raise it "
              "under its assumption. Replaced by option B (Cup logged data) if found. Was {old:.6g} (ASSUMED placeholder).")
for k in ("mu_y_peak_nominal", "mu_x_peak_nominal"):
    root = float(rt(k)["value"])
    e = cup.entry("tyre." + k)
    old = float(e["value"])
    e["value"] = root * CUP_FACTOR
    e["status"] = "ESTIMATED"
    e["confidence"] = "low"
    e["ref"] = "RR-059, RR-110, RR-111, RR-112; ADR-037"
    e["range"] = [round(root * 1.03, 4), round(root * 1.36, 4)]
    e["range_ref"] = "chain range (Tyre_Calibration_Report §4 F2): road root x 1.03-1.36"
    e["notes"] = chain_note.format(root=root, f=CUP_FACTOR, old=old)
for k in ("mu_load_sensitivity_y", "mu_load_sensitivity_x"):
    e = cup.entry("tyre." + k)
    old = float(e["value"])
    e["value"] = float(rt(k)["value"])
    e["notes"] = (e.get("notes", "") + f" [ADR-037 item 4 / P-6 not met (RR-028 not read): equal to the road tyre's value "
                  f"(comparable assumptions, F3). Was {old:.6g}.]").strip()
cup.log({"schema_version": "1.3.0", "definition": "v1.2", "date": DATE, "decision": "ADR-037 P-5",
         "summary": f"Cup tyre mu_x/mu_y from the F2 chain: road root x {CUP_FACTOR:.4f} (ESTIMATED low, never 'calibrated'); "
                    "mu_load_sensitivity_x/y equal to the road tyre's (P-6 not met)."})
cup.save()

for name in ("r_compound", "tw200"):
    c = Json(COMP + name + ".json")
    d = c.data
    assert d["reference_base"] == "cup_2026"
    d["reference_base"] = "road_nd2_club"
    for e in d["effects"]:
        if e["key"] in ("tyre.mu_y_peak_nominal", "tyre.mu_x_peak_nominal"):
            old = e["value"]
            e["value"] = old * CUP_FACTOR  # full precision: ratio to the Cup slick stays exactly `old` (TGar6)
            e["range"] = [round(r / old * e["value"], 4) for r in e["range"]]
            e["ref"] = e["ref"] + "; ADR-037 P-7"
            e["notes"] += (f" [ADR-037 P-7: ratio now to the chain root (road OE tyre) = old ratio to the Cup slick {old} x chain "
                           f"factor {CUP_FACTOR:.4f} (M-03 = 1.0 ASSUMED); range keeps the old relative width.]")
        else:
            e["notes"] += (" [ADR-037 P-7: reference base is now road_nd2_club; value unchanged because both bases have the same "
                           "peak slip (0.1). Defined as the ratio to the Cup tyre's shape; revisit if F3 gives the Cup tyre its own.]")
    pi = d["performance_implications"]
    pending = pi.pop("direction_pending", None)
    if pending:
        pi["direction"]["road_nd2_club"] = {"lateral_grip": "+", "longitudinal_grip": "+"}
    d["caveat"] = ("Absolute grip = road OE tyre (fitted, RR-059) x class chain (ADR-037 F2/P-7); ESTIMATED low. "
                   "The order OE < 200TW < R-compound < Cup follows from the chain, not from a gain (T-TC-15).")
    c.save()

for name, ratio, txt in (("oe_road_summer", 1.0, "root of the F2 chain (fitted at vehicle level, P-3/P-4)"),
                         ("cup_slick_h", CUP_FACTOR, "Cup base value = root x chain, stored in the Cup DB (P-5)")):
    c = Json(COMP + name + ".json")
    c.data.setdefault("metadata", {})["mu_chain"] = {
        "ratio_to_root": round(ratio, 6), "root": "tyres.oe_road_summer", "decision": "ADR-037 P-7", "notes": txt}
    c.data["caveat"] = ("Root tyre of the grip chain; mu fitted to RR-059 (0.95 g skidpad, 112 ft with idealised ABS), ADR-037."
                        if name == "oe_road_summer" else
                        "Cup slick; mu = road root x 1.136 by the class chain (ADR-037 P-5): ESTIMATED low, never calibrated.")
    c.save()
print(f"stage 4 applied; Cup factor {CUP_FACTOR:.6f}")
