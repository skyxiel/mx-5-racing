"""Builds the Phase 2 audit artefacts (docs only, no sim code):
  docs/phase2/Phase_2_Dependency_Graph.png   (dependency graph, same content as the mermaid in the audit)
  docs/phase2/Physics_Defect_Register.xlsx   (defect register)
Run:  python -I docs/phase2/_generators/make_phase2_artifacts.py   (needs matplotlib, openpyxl)
Written by the Phase 2 audit session, 2026-12-20. Edit the tables below, then re-run.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.dirname(HERE)

# ----------------------------------------------------------------------------------------------- graph --
# id: (label, priority column, state)   state: done | wip | todo | research
NODES = {
    "BASE":   ("P0 Baseline snapshot\n+ regression set", 0, "todo"),
    "CPP":    ("P0 Old C++ folder\ndeletion proposal", 0, "done"),
    "MB12":   ("MB stages 1-2\nschema, MassComposer,\ncatalogue (in progress)", 0, "wip"),
    "TYD":    ("Tyre data search\n(Michelin, proxies)", 1, "research"),
    "CUP":    ("Cup tyre provisional\nfit + uncertainty", 1, "todo"),
    "ROAD":   ("Road tyre audit /\ncomparable assumptions", 1, "todo"),
    "K47D":   ("KL-047 diagnosis\n(low-speed tests)", 1, "todo"),
    "K47F":   ("KL-047 fix +\nregression test", 1, "todo"),
    "BRKI":   ("Braking investigation\n(60-0 matrix, lock)", 1, "todo"),
    "EBD":    ("Brake-force distribution\n/ EBD (PM 7.13)", 1, "todo"),
    "ABS":    ("ABS model + tests\n(if Cup uses it)", 1, "todo"),
    "DEC":    ("Test decisions:\nrollback, T-STR-7", 1, "todo"),
    "USP":    ("Unsprung DOF\n(PM 7.16)", 1, "todo"),
    "MB3":    ("MB stage 3: per-axle\ntyres, toe, Ackermann,\naero (in progress)", 2, "wip"),
    "RH":     ("Ride height", 2, "todo"),
    "DMP":    ("Damper clicks\n(bilinear)", 2, "todo"),
    "ENG":    ("Engine curves\nfrom components", 2, "todo"),
    "CLU":    ("Clutch model\n+ heat", 2, "todo"),
    "DIFF":   ("Diff types\n(PM 7.9)", 2, "todo"),
    "TP":     ("Tyre pressure", 2, "todo"),
    "TT":     ("Tyre temperature\n+ cooling", 2, "todo"),
    "CAM":    ("Camber terms\n(KL-016)", 2, "todo"),
    "STK":    ("Stock config\n(reference)", 3, "todo"),
    "DRF":    ("Drift preset", 3, "todo"),
    "RAC":    ("Race preset", 3, "todo"),
    "DTE":    ("Drift test\nenvironment", 3, "todo"),
    "RCT":    ("Race comparison\ntests", 3, "todo"),
    "SET":    ("Setup screen\n(data-driven)", 4, "todo"),
    "BLD":    ("Build management\n(save/dup/rename/\nrestore/compare)", 4, "todo"),
    "EST":    ("Performance\nestimates", 4, "todo"),
    "FFBM":   ("FFB latency baseline\non the wheel", 5, "todo"),
    "THR":    ("Physics thread +\nFFB channel", 5, "todo"),
    "TTR":    ("Time-trial reference\nper setup", 5, "todo"),
    "J32":    ("J032 junction\ngeometry fix", 5, "todo"),
    "COL":    ("Building/tree\ncollision", 5, "todo"),
    "CMP":    ("P6 Compatibility,\ncustom builds", 6, "todo"),
}
EDGES = [
    ("BASE", x) for x in ["K47F", "EBD", "ABS", "USP", "MB3", "CUP", "THR", "DEC"]
] + [
    ("TYD", "CUP"), ("CUP", "ROAD"), ("CUP", "ABS"), ("CUP", "TP"), ("CUP", "CAM"),
    ("K47D", "K47F"), ("K47F", "CLU"), ("K47F", "ABS"),
    ("BRKI", "EBD"), ("EBD", "ABS"), ("BRKI", "DEC"),
    ("MB12", "MB3"), ("MB12", "RH"), ("MB12", "STK"), ("MB12", "SET"),
    ("USP", "RH"), ("USP", "DMP"), ("USP", "TP"),
    ("TP", "TT"),
    ("MB3", "DRF"), ("MB3", "RAC"), ("DIFF", "DRF"), ("CLU", "DRF"), ("CAM", "DRF"),
    ("ENG", "RAC"), ("EBD", "RAC"), ("DMP", "RAC"), ("RH", "RAC"), ("CUP", "RAC"), ("CUP", "DRF"),
    ("STK", "DRF"), ("STK", "RAC"),
    ("DRF", "DTE"), ("RAC", "RCT"),
    ("SET", "BLD"), ("BLD", "EST"), ("STK", "EST"),
    ("BLD", "TTR"),
    ("FFBM", "THR"),
    ("THR", "COL"),
    ("BLD", "CMP"), ("SET", "CMP"),
]
COLOURS = {"done": "#9ad19a", "wip": "#f6d36b", "todo": "#d9e2f2", "research": "#e9c7f2"}


def draw_graph(path):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.patches import FancyBboxPatch

    cols = {}
    for k, (_, c, _) in NODES.items():
        cols.setdefault(c, []).append(k)
    pos = {}
    colw, rowh = 3.3, 1.25
    for c, ks in cols.items():
        n = len(ks)
        for i, k in enumerate(ks):
            pos[k] = (c * colw, (n - 1) / 2 * rowh - i * rowh)
    fig, ax = plt.subplots(figsize=(26, 13))
    bw, bh = 2.55, 0.95
    for a, b in EDGES:
        (x0, y0), (x1, y1) = pos[a], pos[b]
        if x1 == x0:  # same column: arrow down/up beside the boxes
            ax.annotate("", xy=(x1 + bw / 2 - 0.1, y1), xytext=(x0 + bw / 2 - 0.1, y0),
                        arrowprops=dict(arrowstyle="-|>", color="#555", lw=0.9,
                                        connectionstyle="arc3,rad=-0.45", shrinkA=14, shrinkB=14))
        else:
            ax.annotate("", xy=(x1 - bw / 2, y1), xytext=(x0 + bw / 2, y0),
                        arrowprops=dict(arrowstyle="-|>", color="#555", lw=0.9, shrinkA=0, shrinkB=0))
    for k, (label, _, st) in NODES.items():
        x, y = pos[k]
        ax.add_patch(FancyBboxPatch((x - bw / 2, y - bh / 2), bw, bh, boxstyle="round,pad=0.02",
                                    fc=COLOURS[st], ec="#333", lw=1.0, zorder=3))
        ax.text(x, y, label, ha="center", va="center", fontsize=8.2, zorder=4)
    titles = ["P0 audit & safety", "P1 core physical correctness", "P2 modification physics",
              "P3 vehicle configurations", "P4 user-facing", "P5 infrastructure", "P6 compatibility"]
    top = max(y for _, y in pos.values()) + 1.1
    for c, t in enumerate(titles):
        ax.text(c * colw, top, t, ha="center", va="bottom", fontsize=11, weight="bold")
    from matplotlib.patches import Patch
    ax.legend(handles=[Patch(fc=COLOURS[s], ec="#333", label=l) for s, l in
                       [("done", "done (this audit)"), ("wip", "in progress (mod-build-core)"),
                        ("research", "research / data"), ("todo", "not started")]],
              loc="lower left", fontsize=9, frameon=True)
    ax.set_xlim(-colw / 2 - 0.2, 6 * colw + colw / 2)
    ys = [y for _, y in pos.values()]
    ax.set_ylim(min(ys) - 1.2, top + 0.8)
    ax.axis("off")
    ax.set_title("Phase 2 dependency graph (arrow = 'must come before'); columns = P2 §12 priority as proposed in the audit",
                 fontsize=13)
    fig.tight_layout()
    fig.savefig(path, dpi=110)
    print("wrote", path)


# ------------------------------------------------------------------------------------------- defects --
HEAD = ["id", "title", "system", "symptom", "evidence", "suspected cause", "severity", "linked KL / test",
        "status", "next step"]
# Severity: Critical = blocks a P2 acceptance test or corrupts the reference car; High = wrong physics a driver
# or a later feature will meet; Medium = accuracy / scope gap with a workaround; Low = cosmetic / process.
DEFECTS = [
    # ---- failing tests (dotnet test 2026-12-20: 166 tests, 161 pass, 5 fail) ----
    ["PD-001", "T-NUM-11 wheel/lagged-slip damping too high", "Numerics / wheel block",
     "Wheel-spin step response damps faster than the continuous model",
     "TyreDrivetrainTests.TNum11: zeta 0.2708 vs 0.2472 analytic (+9.55 %) at 1/1920 s; +21.07 % at 1/960, +3.57 % at 1/3840 (bound 1 %)",
     "First-order numerical damping of the linearly implicit Euler block (matches its own prediction 0.2794)",
     "Medium", "KL-020 / T-NUM-11", "OPEN (failing since 2026-12-18)",
     "Director decision: accept with a documented bound, or dt 1/3840 s (cost ~2x), or a 2nd-order (trapezoidal) block. Decide with KL-047 because both live in the same block."],
    ["PD-002", "Wheels roll back 5.7 mm after a held 50 % brake stop", "Brakes / tyre / contact",
     "After stopping on flat ground with the brake held, wheels rotate backwards 5.687 mm",
     "NumericsTests.TNum9_StopWithoutRollingBack: rollback 5.687 mm (bound 1 mm); rests 14.67 mm behind stop point; max speed last 1 s 8.5e-10 m/s",
     "Stored tread deflection + pitch rebound release; rear holding torque at 50 % pedal = 335 N m (ADR-032 EBD stand-in calibration); static = kinetic brake friction in the stick/slip pair",
     "Medium", "KL-022a / T-NUM-9", "OPEN - decision required (P2 §9.1)",
     "Physics_Test_Decisions.md: define the test physically (stuck-brake instant, holding torque vs spring-back torque), then decide valid / tolerance / defect."],
    ["PD-003", "T-NUM-9 masked assertion: rock-back 20.44 mm > 20 mm", "Tests",
     "Third assertion of TNum9_StopWithoutRollingBack would also fail but is never reached",
     "Test output: 'ground point moved back up to 20.44 mm'; assert rockBack < 0.02 m at NumericsTests.cs line ~325 follows the failing rollback assert",
     "xUnit stops at the first failing Assert; the second failure is hidden",
     "Low", "KL-022a / T-NUM-9", "NEW (this audit)",
     "Report every criterion of a multi-criterion test (collect, then assert once). Include in the §9.1 decision."],
    ["PD-004", "Full-lock circle 11.6 % too wide (parallel steer)", "Steering geometry",
     "Yaw rate at full lock and 0.95 m/s is 11.59 % below the kinematic bicycle; radius 4.49 vs 3.97 m",
     "NumericsTests.TNum9_SlowFullLock (bound 5 %)",
     "Both fronts steered by the same angle (no Ackermann). Being addressed by mod-build-core (Vehicle.WheelAngles, PM 7.5) - not yet active for stock",
     "Medium", "KL-022b / T-NUM-9", "OPEN (fix in progress)",
     "When steer_geometry_v1 lands, re-run; decide whether stock uses published inner/outer lock (RR-072)."],
    ["PD-005", "T-STR-7 car: rim torque not 'already falling' at front-force peak", "Steering torque / FFB",
     "Peak restoring rim torque -18.844 N m at 3.98 s; front F_y peak at 4.47 s; drop only 0.7 % (criterion >= 3 %)",
     "SteeringTorqueTests.TStr7_RimTorquePeaksBeforeFrontAxleForce; KL-030 update",
     "Caster (mechanical) trail 0.044 m ESTIMATED dominates the pneumatic trail; predicted in steering_geometry.md §5.2. Test criterion, not necessarily physics",
     "Medium", "KL-030 / T-STR-7", "OPEN - decision required (P2 §9.2 describes this test wrongly)",
     "Re-state criterion physically (e.g. d|T_sw|/d a_y change), add the missing wheel-load test separately; director decides."],
    ["PD-006", "CT-2 Cup top speed above bound (no aero drag)", "Aero",
     "Solo top speed 67.91 m/s, limiter-bound (bound <= 65.3 m/s)",
     "RoadTestValidationTests.CT2; diagnostic CdA 0.7 gives 64.1 m/s",
     "Vehicle had no drag; ADR-034 item 3 adds it to stock. Code now in Vehicle.cs (aero block) but stock still 67.91 m/s in the 21:25 run",
     "High", "KL-046 / CT-2", "OPEN (fix in progress, mod-build-core)",
     "Verify stock aero activation; re-baseline CT-1/CT-2/RT-1 with director approval (regression baseline changes by decision)."],
    ["PD-007", "Catalogue tests failed during concurrent edit", "Tests / garage",
     "TModCat1/TModCat2 failed in the 21:19 run, passed in the 21:25 run",
     "CatalogueTests; files edited 21:08-21:23 by mod-build-core",
     "Work in progress (MB stages 1-3), not a defect of the stock car",
     "Low", "MB stage 2 tests", "IN PROGRESS",
     "mod-build-core to report final state; testing-engineer re-runs after its hand-over."],
    ["PD-008", "Full-solution test run reported 161 of 166 tests", "Test infrastructure",
     "dotnet test Mx5Racing.sln (21:19) reported Total 161; CT-2, T-NUM-6, T-NUM-9 slope/launch, T-NUM-2 braking absent; they pass/fail normally when run alone",
     "TRX and console of run A vs run B (166)",
     "Most likely the test assembly was rebuilt by a concurrent session during discovery; not proven",
     "Medium", "-", "NEW (this audit)",
     "One build/test owner at a time, or a per-session output dir; CI-style count check (expected test count) in the regression script."],
    # ---- open KL defects ----
    ["PD-010", "Tyre coefficients are dev placeholders (mu 1.0 everywhere)", "Tyres",
     "Absolute grip, balance, braking and lap times are not predictions", "DB tyre.* all ASSUMED (mx5_cup_2026.json); Mx5T1.cs Coefficients()",
     "No Michelin force-and-moment data (G-01)", "Critical", "KL-018", "OPEN",
     "P2 §6.1: data search, uncertainty register, provisional fit; never label as calibrated."],
    ["PD-011", "Track tyres rank below the road tyre on the road base", "Tyres / garage",
     "200TW mu 0.92/0.93 and R-compound 0.96 vs OE road summer 1.00 on road_nd2_club",
     "config/garage/components/tyres/{tw200,r_compound}.json effects scale x Cup-slick placeholder; oe_road_summer has no effects (road DB mu 1.0)",
     "Two independent placeholders (Cup slick 1.0, OE road 1.0) treated as different references; ratios chain to the slick's placeholder", "High",
     "KL-041", "OPEN", "Calibrate from evidence (RR-059 skidpad/braking for OE; Cup C1/C2); not by scaling one tyre (P2 §6)."],
    ["PD-012", "Load sensitivity normalised to each car's static corner load", "Tyres",
     "Tyre mu at a given load depends on which car carries it (nominal 2752 N Cup vs 2790 N road)",
     "Mx5T1.cs line 86 dfz = (fn - NominalLoadN)/NominalLoadN; DB tyre.load_nominal tagged from car mass (RR-001/RR-005)",
     "Nominal load is a car property used as a tyre property", "Medium", "KL-018, KL-041", "NEW (this audit)",
     "tyre-engineer: give each tyre its own F_z0 (tyre-size based) in the calibration."],
    ["PD-013", "Camber has no effect on tyre forces", "Tyres", "Camber setup changes do nothing",
     "Vehicle.cs passes gamma = 0.0 to Evaluate (line ~304); DB camber_* = 0 ASSUMED", "No camber data", "High",
     "KL-016", "OPEN", "tyre-engineer sources a camber coefficient range (ADR-034 item 5) before camber settings are offered."],
    ["PD-014", "No ABS / EBD in the sim although the Cup car has the hardware", "Brakes",
     "Full pedal locks wheels; RT-4 60-0 45.37 m vs 34.1 m (+33 %)",
     "No ABS code anywhere in sim/ or godot/ (grep); DB brakes.abs_active text says 'modelled active' (ASSUMED) - contradicts the code; ADR-024; RT4 test output",
     "Not implemented (stage-1 scope, KL-023)", "Critical", "KL-023, KL-032 / RT-4", "OPEN",
     "P2 §7.1 test matrix (ABS-off baseline, per-wheel lock times, ideal-slip bound), then EBD, then ABS."],
    ["PD-015", "DB says ABS 'modelled active' while the sim has none", "Configuration / docs",
     "Parameter DB describes behaviour the code does not have", "mx5_cup_2026.json brakes.abs_active; nd2_road_club_6mt.json same",
     "Text written at ADR-024 for a future model", "Low", "ADR-024", "NEW (this audit)",
     "technical-researcher (ADR-019): reword to 'hardware present; not modelled yet' until ABS lands."],
    ["PD-016", "Rear brake torque is a calibration standing in for EBD", "Brakes",
     "Rear torque capped at 670 N m (hardware ~1200 N m); bias fixed", "DB brake_torque_max_rear_per_wheel ASSUMED ADR-032",
     "No EBD model", "High", "KL-032", "OPEN", "PM 7.13 EBD model; remove calibration (ADR-034 item 4)."],
    ["PD-017", "Low-speed driven-wheel oscillation (~15 Hz) with clutch slipping", "Wheel dynamics / tyre transient",
     "Wheel spin swings 0-20 rad/s below ~3 m/s when drive torque is modulated",
     "KL-047; road_test_results.md; slip-limited launch driver dropped",
     "Hypothesis H1 (ranked first): wheel + tread torsional mode has a damping valley: zeta = V/(2 sigma w_n) + 0.5 (1 - smoothstep(V/3)) ~ 0.04-0.07 at 2.5-4 m/s (Mx5T1.cs lines 192-204, Vehicle q/kappa relaxation). See audit §KL-047 for H2-H6",
     "Critical", "KL-047 (KL-001, KL-017, KL-021)", "OPEN",
     "KL-047_Investigation: open-loop torque-step / sine-sweep tests at 0.5-5 m/s logging every substep; damping-vs-speed map; then fix."],
    ["PD-018", "Unsprung mass recorded but not simulated", "Suspension / wheel",
     "Wheel mass changes only spin inertia; no wheel hop, no vertical wheel dynamics",
     "CarSpec.cs line ~195 'recorded only: no separate dynamics until PM 7.16'; Vehicle.cs massless corners (fn = spring + damper + ARB)",
     "Stage-1 model (ADR-025)", "High", "KL-014, KL-042(d)", "OPEN", "PM 7.16 unsprung DOF; validate with bump / road-profile tests (P2 §5.8)."],
    ["PD-019", "Linear damper over-damps kerbs and bumps 3-6x", "Suspension", "Harsh kerb response",
     "KL-031; CarSpec DampingBump/Rebound single slope", "No bilinear damper", "Medium", "KL-031", "OPEN",
     "PM 7.8 bilinear damper with click map (needs unsprung DOF to be meaningful at high shaft speed)."],
    ["PD-020", "FFB commands leave in bursts at the render rate", "FFB / threading",
     "~3-4 updates within ~1 ms, then a frame gap (13.3 ms at 75 fps vsync)",
     "drive_test.gd _physics_process -> SimVehicleAdapter.StepTick -> ForceFeedback.OnSimTick (same main thread); project.godot physics_ticks_per_second=240",
     "Godot runs the physics ticks back-to-back once per rendered frame", "High", "KL-028, KL-010", "OPEN",
     "Measure on the wheel first (baseline), then physics thread (P2 §10)."],
    ["PD-021", "FFB latency never measured on hardware", "FFB / test",
     "No latency number exists in the repo", "TEST_RESULTS 2026-12-18: wheel unplugged; LatencyStats logged only at runtime",
     "Owner hands-on step 8 not done", "High", "KL-028", "OPEN", "Owner run with the TMX; record 'FFB latency at exit' line."],
    ["PD-022", "All ticks in a frame use one input sample", "Input / timing",
     "Input age up to one render frame on top of KL-005",
     "drive_test.gd line ~297 mapper.update(delta) inside _physics_process; Godot polls devices once per frame",
     "Godot main-loop design", "Medium", "KL-005", "NEW (this audit)", "Part of the physics-thread design: sample input on the physics thread (SDL) or timestamp it."],
    ["PD-023", "Wheel input while our SDL drives FFB unverified", "Input / FFB", "Wheel may be undrivable with FFB on",
     "KL-027", "Two SDL instances on one device", "High", "KL-027", "OPEN", "Owner hands-on step 0."],
    ["PD-024", "No collision with buildings, trees, hedges", "Track / collision", "Car drives through scenery",
     "ValeWorld.cs builds MeshInstance3D boxes only (line ~598); sim has ground contact only (Vehicle.cs)", "Not built", "Medium",
     "KL-039, KL-044", "OPEN", "Collision proxies separate from visuals + a body-vs-static contact in the sim (architect)."],
    ["PD-025", "Steep gore at Vale junction J032", "Track geometry", "~4 m2 with 90 % cross-slope can upset the car",
     "KL-038; tools/track/build_vale_pg.py (gore comment line ~253)", "Two design roads meeting in a Y with different grades", "Medium",
     "KL-038", "OPEN", "Hand-shape the junction in the builder; validate with a scripted pass logging normals and suspension (P2 §11.1)."],
    ["PD-026", "Time-trial reference shared across setups", "Time trial", "Delta/ghost can come from another setup",
     "drive_test.gd TT_REFERENCE user://tt_reference.json (single file); laps store setup_id but the reference ignores it", "Not built", "Medium",
     "KL-045", "OPEN", "Key the reference by build id + setup id + track version (P2 §11.3)."],
    ["PD-027", "Road mesh linear between 2 m samples vs spline sim road", "Track rendering", "Wheels look a few cm sunk/floating",
     "KL-026 (5.5 cm max)", "Mesh vs surface mismatch", "Low", "KL-026", "OPEN", "Build mesh vertices from the sim surface."],
    ["PD-028", "Vale drive surface is a 1 m heightfield", "Track geometry", "Junction blends up to 0.59 m off road data",
     "KL-037", "Heightfield instead of per-road surface", "Low", "KL-037", "OPEN", "Per-road surface near the car if kerb/crown detail matters."],
    ["PD-029", "Clutch heat not modelled", "Powertrain", "Clutch can slip forever (270 kJ best launch)",
     "KL-048", "No thermal model", "Medium", "KL-048", "OPEN", "Report energy now; thermal limit when a source exists (P2 §5.4)."],
    ["PD-030", "Road ND2 base placeholders", "Configuration", "Road car is a configuration check, not validated",
     "KL-043", "ASSUMED tyre/damping/inertia/CG", "Medium", "KL-043", "OPEN", "RT re-runs after tyre calibration."],
    ["PD-031", "Garage parts change only what CarSpec holds", "Garage", "First-order setup effects only",
     "KL-042 (a)-(f)", "Model scope", "Medium", "KL-042", "OPEN (MB stages 1-3 address parts)", "Per MODIFICATION_ARCHITECTURE §14."],
    ["PD-032", "Loose-surface factors are placeholders", "Surfaces", "Off-road grip/feel uncertain",
     "KL-033, KL-035", "Secondary sources", "Low", "KL-033, KL-034, KL-035", "OPEN", "Primary texts (RR-146)."],
    ["PD-033", "Point contact under-samples short road features", "Contact", "Spiky kerb loads",
     "KL-019", "One query per corner per substep", "Medium", "KL-019", "OPEN", "Enveloping model with the unsprung DOF / tyre pressure work."],
    ["PD-034", "Off-road ground is an extension of the road section (custom/mini)", "Track", "Invisible ground beyond 2 m",
     "KL-025", "Stage-1 simplification", "Low", "KL-025", "ACCEPTED (stage 1)", "Off-road heightfield (as on Vale)."],
    ["PD-035", "Slip-angle sign must be matched per data source", "Tyres", "Mirrored forces if a source uses the opposite sign",
     "KL-012", "Convention risk", "High (when real data arrives)", "KL-012 / T-SIGN-2", "OPEN", "Record each source's convention at import."],
    ["PD-036", "Wheel button numbers are guesses", "Input", "Buttons may do the wrong thing", "KL-029", "Unrecorded", "Low",
     "KL-029", "OPEN", "Owner check in input_debug.tscn."],
    ["PD-037", "C++ folder documented as 'never built' but a Release build exists", "Docs / repo",
     "build/physics/Release has mx5_tests.exe, mx5_headless.exe; telemetry/stage1_*.csv come from it",
     "PROGRESS.md line 91; ADR-030 context vs ADR-029 notes and build/*.log", "Doc drift", "Low", "-", "NEW (this audit)",
     "Correct in the deletion proposal; no code impact."],
    ["PD-038", "No in-game telemetry recorder", "Telemetry", "P2 §2.3/§7.3/§8.2 telemetry needs headless only",
     "TelemetryWriter.cs used by tools/Mx5.Sim.Runner only; no godot/ caller", "Not built", "Medium", "-", "NEW (this audit)",
     "Headless runner covers the P2 tests; in-game recorder with the physics-thread snapshot (P5)."],
]


def write_xlsx(path):
    from openpyxl import Workbook
    from openpyxl.styles import Alignment, Font, PatternFill
    from openpyxl.utils import get_column_letter
    wb = Workbook()
    ws = wb.active
    ws.title = "Defects"
    ws.append(HEAD)
    for r in DEFECTS:
        assert len(r) == len(HEAD), r[0]
        ws.append(r)
    widths = [8, 38, 22, 40, 60, 55, 10, 22, 22, 55]
    for i, w in enumerate(widths, 1):
        ws.column_dimensions[get_column_letter(i)].width = w
    for c in ws[1]:
        c.font = Font(bold=True, color="FFFFFF")
        c.fill = PatternFill("solid", fgColor="34495E")
    fills = {"Critical": "F5B7B1", "High": "FAD7A0", "Medium": "FCF3CF", "Low": "D5F5E3"}
    for row in ws.iter_rows(min_row=2):
        for c in row:
            c.alignment = Alignment(wrap_text=True, vertical="top")
        sev = str(row[6].value).split(" ")[0]
        if sev in fills:
            row[6].fill = PatternFill("solid", fgColor=fills[sev])
    ws.freeze_panes = "C2"
    ws.auto_filter.ref = ws.dimensions
    info = wb.create_sheet("About")
    for line in [
        "Physics_Defect_Register.xlsx - Phase 2 audit, 2026-12-20 (testing-engineer, independent review).",
        "Source of truth for the rows: docs/phase2/_generators/make_phase2_artifacts.py (edit there, re-run).",
        "Test state at audit: dotnet test tests/Mx5.Sim.Tests 166 tests, 161 pass, 5 fail (PD-001,002,004,005,006); Godot self-test 111/111.",
        "Severity: Critical = blocks a P2 acceptance test or the reference car's credibility; High = wrong physics a driver/feature meets;",
        "Medium = accuracy or scope gap with a workaround; Low = cosmetic, docs or process.",
        "Every value quoted keeps the tag it has in the DB / KNOWN_LIMITATIONS (ADR-018); no new data was introduced.",
    ]:
        info.append([line])
    info.column_dimensions["A"].width = 150
    wb.save(path)
    print("wrote", path, len(DEFECTS), "rows")


if __name__ == "__main__":
    draw_graph(os.path.join(OUT, "Phase_2_Dependency_Graph.png"))
    write_xlsx(os.path.join(OUT, "Physics_Defect_Register.xlsx"))
    sys.exit(0)
