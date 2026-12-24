"""ADR-037 P-2 (D-2): add `range` [lo, hi] and `range_ref` to every MX5-T1 force target in both base DBs.

Values are NOT changed. Ranges are the Tyre_Calibration_Report §3.1 (Cup) / §3.2 (road) plausible bands, expressed about
the project reference load 2750 N (F1). `range_ref` names the evidence; a judgement band says so.
Run once from the repo root:  python -I tools/tyre_fit/apply_p2_ranges.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dbedit import Db  # noqa: E402

DATE = "2026-12-24"
J = "judgement band (Tyre_Calibration_Report §3)"
COMMON = {
    "mu_load_sensitivity_x": ([-0.15, 0.0], "RR-180 pp.38, 50 (mu 'depends very little' on load); " + J),
    "slip_stiffness_x_normalised": (None, "not independent: tied to mu_x0 and kappa_m (brush theory); RR-180 p.53"),
    "cornering_stiffness_y_normalised": (None, "not independent: tied to mu_y0 and alpha_m (alpha_sl = atan(3 mu F/K_y)); RR-180 p.53"),
    "load_at_max_cornering_stiffness_factor": (None, "UNKNOWN (MF default form); no evidence"),
    "slip_stiffness_x_load_factor": (None, "UNKNOWN; no evidence"),
    "sliding_ratio_x": ([0.6, 0.9], "RR-180 p.43 (heating lowers sliding mu); " + J),
    "sliding_ratio_y": ([0.6, 0.9], "RR-180 p.43; " + J),
    "camber_mu_loss": (None, "UNKNOWN (camber known to matter, RR-004 camber table); not modelled (ADR-034 item 5)"),
    "camber_stiffness": (None, "UNKNOWN; not modelled (ADR-034 item 5)"),
    "relaxation_length_long": ([0.12, 0.45], "RR-022; racing shorter; " + J),
    "relaxation_length_lat": ([0.12, 0.45], "RR-022; racing shorter; " + J),
    "rolling_resistance_coeff": ([0.010, 0.020], "RR-100, RR-180 p.43"),
}
CUP = {
    "mu_y_peak_nominal": ([1.0, 1.4], "derived: lower end ordering >= road OE (RR-059 bound); upper end R-compound 1.09 g (RR-110) / slick ratio 0.83 (RR-111/112)"),
    "mu_x_peak_nominal": ([1.0, None], "derived as mu_y0; >= mu_y0 likely by analogy with the road tyre (RR-059); upper end open"),
    "mu_load_sensitivity_y": ([-0.25, -0.10], "RR-183 (Milliken fig. 2.9 via Wikipedia; racing example -0.18), RR-180 p.50; RR-028 not read"),
    "slip_angle_at_peak": ([0.05, 0.12], "RR-180 p.50; RR-183 (5.6-6.7 deg, F1 ~3 deg): racing tyres peak at smaller angles"),
    "slip_ratio_at_peak": ([0.03, 0.10], "RR-180 pp.39, 44 (racing 2-3 %, car 5-15 %); " + J),
}
ROAD = {
    "mu_y_peak_nominal": ([0.95, 1.12], "lower bound from RR-059 0.95 g skidpad (vehicle_bounds.py; LLTD 0.55-0.65, p_muy); superseded by the C2 fit band when P-3 lands"),
    "mu_x_peak_nominal": ([1.075, 1.34], "lower bound from RR-059 112 ft 60-0 (1.075 g mean; ABS efficiency 0.85-1.0, p_mux); superseded by the C2 fit band when P-4 lands"),
    "mu_load_sensitivity_y": ([-0.20, -0.05], "RR-180 (road tyres load-sensitive too); " + J),
    "slip_angle_at_peak": ([0.07, 0.17], "RR-180 p.50; RR-183 (production tyres 6-10 deg)"),
    "slip_ratio_at_peak": ([0.05, 0.15], "RR-180 p.39 (car tyres 5-15 %)"),
}


def apply(path, own):
    db = Db(path)
    if "range_ref" in db.entry("tyre.mu_y_peak_nominal"):
        sys.exit(f"{path}: P-2 already applied")
    for key, (rng, ref) in {**COMMON, **own}.items():
        e = db.entry("tyre." + key)
        e["range"] = rng
        e["range_ref"] = ref
    db.log({"schema_version": "1.3.0", "definition": "v1.2", "date": DATE, "decision": "ADR-037 P-2",
            "summary": "Tyre force targets: `range` [lo, hi] (null = UNKNOWN / not independent) and `range_ref` added per "
                       "Tyre_Calibration_Report §3 (ESTIMATED ranges, about the 2750 N reference load). No value changed."})
    db.save()


apply("config/vehicle/mx5_cup_2026.json", CUP)
apply("config/vehicle/validation/nd2_road_club_6mt.json", ROAD)
print("P-2 applied")
