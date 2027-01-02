# tools/tyre_fit — MX5-T1 reference, plots and fitting scaffolding (WP-1)

Owner: `tyre-engineer` / `python-developer`. Method and status: `docs/phase2/Tyre_Calibration_Report.md`.
Read-only on `sim/`. Only the `apply_*.py` scripts write car data, each under its decision record; `apply_fit.py` is the one to use for a new fit, the others are kept as a record.

Run from the repo root (Python 3.12, numpy, matplotlib; always `python -I`):

| Script | What it does | Output |
|---|---|---|
| `selfcheck.py` | Checks `mx5t1.py` against the MX5-T1 construction rules (peak at target slip, slope = K, E < 1, envelope) for both base DBs | console, exit 1 on failure |
| `plot_current.py` | P2 §6.3 graphs of the **current** model (both tyres), the garage μ ladder (KL-041) and a CSV of the plotted values | `docs/phase2/Tyre_Validation_Graphs/01…09_*.png`, `current_model_values.csv` |
| `vehicle_bounds.py` | Quasi-static lower bounds on μ_y0 / μ_x0 implied by the road car's 0.95 g skidpad and 112 ft 60–0 (RR-059), swept over load sensitivity, LLTD and ABS efficiency | `10_vehicle_level_constraints.png`, console |
| `apply_fit.py` | Writes a finished fit (`road_fit.csv`, made by the test `TTC_FitRoadTyre` with `MX5_TTC_FIT=1`) into the road MX-5's data and, through the chain of ADR-037, the Cup car's | both car files |
| `mx5t1.py` | NumPy port of `sim/Tyres/Mx5T1.cs` steady-state forces (no relaxation, low-speed damping or rolling resistance) | library |

`mx5t1.py` must track `Mx5T1.cs`. If the C# model changes, change this file and rerun `selfcheck.py`.

Planned (report §5.4, not written yet): `fit_targets.py` (C1 literature ranges → MF factors + sweep), `fit_vehicle.py`
(C2: headless-sim skidpad/braking scenarios → μ0 and p with bounds, residuals and correlation), `fit_data.py`
(C3: force/slip data → targets; TTC data stays local and is never committed, RR-021 terms).
