# Mods screen: implementation plan (PAUSED 2026-12-26)

Written before the owner's research specification arrived. **Nothing in this file is implemented.** It is kept so the work can restart after the research is approved.
Game code is unchanged from v0.1.0-alpha (0bf1684).

## Notes from the agents that had started reading
**Analyzer**
- `TyreManoeuvres.Skidpad` already is the skid pad; the recorded 0.950 / 1.054 g use `startMs: 13, rampMs2: 0.025, maxS: 400`. Reuse it. It will dominate the run time.
- `GarageService` fills `BaseSpec` in a plain dictionary: build variants on one thread, run only the vehicles in parallel.
- `mass_composition` changes always carry range [0, 0]: take mass bands from `MassItem.Range`. `engine_curve` has no range in the model type. An end-of-range car can be refused: say so, never drop it silently.
- `RoadTestRunner` always ramps to full pedal, so the no-ABS stop needs its own driver. Recorded checks are 60 mph based, with 1 ft rollout.

**Build store and bridge**
- `Resolve` hides a missing model when the part is also not Cup-legal: test `locked` from `ModelRequirements` directly. `Check` sentences contain raw ids and need plain wording.
- `WeakestStatus`/`HasEstimates` cover only entries; include mass items and model inputs. A default part with no entries shows "VERIFIED", which is misleading (KL-041).
- Build id pattern `\Ab-[0-9a-f]{8,32}\z`, id inside the file must match its name. Legacy import needs a tolerant reader and a marker file. The self-test needs its own builds folder.

**Mods screen**
- `Game._input` catches `ui_cancel` first, so `back()` must work in stages (dialog, name edit, unapplied changes, leave). A wheel only gives up/down/left/right/accept/back and cannot type: suggest a build name.
- Let the player select an illegal setup, show why, disable Apply (as the garage does), otherwise parts that need another part first are a dead end.
- Add the menu buttons last, so no unfinished screen can be reached.

**Handbrake control**
- Suggested: Space, pad X (button 2), wheel unbound until the TMX button numbers are measured.
- Old configs must be migrated in both `ControlsStore.open()` and `ControlsConfig.load_file`. Space also triggers `ui_accept`. A separate USB lever would be taken for a wheel by `MenuInput.is_wheel()`.

**Found in existing data (to fix with the research)**
- The catalogue note cites RR-099 for the wheel-inertia annulus method, but RR-099 is a brake caliper listing.
- RR-124, 160, 166, 167, 170 and 171 are all "not read"; clutches and the angle kit already offered in the garage rest on them.
- Swift Sport (268/134 lb/in) and Swift Spec-R (4.8/2.4 kg/mm) are the same rates: one product or two?

## Shared contract as drafted
### Mods option: shared contract (written by the Project Director, 2026-12-26)

Goal: a **Mods** entry in the main menu and pause menu (brief stages MB 4-7), on top of the existing garage backend.
One backend, one selection: Mods and Garage both edit the same `Game.garage_selection`. No parallel system.
Design references: docs/MODIFICATION_BRIEF.md (MB), docs/MODIFICATION_ARCHITECTURE.md (§6-8, §11, §12, §13), docs/GARAGE.md,
docs/research/mod_catalogue_drift_race.md, DECISIONS ADR-033/034/039, CLAUDE.md.

### House rules for every agent
- Work in the shared tree `/home/user/mx-5-racing` unless told otherwise. **Edit only the files you own** (table below).
- Do not commit, push, create branches, stash, reset or checkout. Do not start further agents.
- Never invent a number. Every value has a tag and an RR id already in docs/RESEARCH_REGISTER.md. No multipliers, no bonuses.
- Do not edit config/vehicle/*, docs/RESEARCH_REGISTER.md, docs/*.md. Put proposals in your report.
- The stock car must stay bit-identical. Do not change sim/Model/*.
- .NET: `export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1`. Build and test with your own output folder so agents do not
  clash: `dotnet test tests/Mx5.Sim.Tests --artifacts-path build/art_<you> --filter "FullyQualifiedName~YourTests"`.
  `/build/` is git-ignored. Run only filtered tests that concern you (the machine has 4 cores and is shared);
  the director runs the full suite at the end. If the build breaks in a file you do not own, wait a minute and retry; do not fix it.
- `godot` (4.8 .NET) is on PATH. Only the Mods-UI agent runs `godot` in the shared tree.
- Match the surrounding style: short XML doc comments, plain English, code cites its spec (e.g. MB §H, PM §7.9).
- Baselines before this work: `dotnet test` 363 tests, 361 pass, 2 known failures (T-NUM-11, T-NUM-9 slow full lock);
  game self-test 119 PASS, 0 failures.
- Final report format: CLAUDE.md "Agent report format". State what you did not test.

### Ownership
| Agent | Files |
|---|---|
| analyzer | sim/Garage/BuildAnalyzer.cs, sim/Garage/BuildFigures.cs, sim/Garage/GarageService.Variants.cs, sim/Headless/SkidPad.cs (+ other new files in sim/Headless), tests/.../BuildAnalyzerTests.cs |
| builds | sim/Garage/BuildStore.cs, sim/Garage/GarageService.Catalogue.cs, godot/scripts/garage/GarageBridge.cs, tests/.../BuildStoreTests.cs, tests/.../CatalogueViewTests.cs |
| parts | config/garage/components/** (new files), config/garage/presets/** (new files), tests/.../PresetTests.cs, tests/.../DriftHoldTests.cs, sim/Headless/DriftController.cs |
| modsui | godot/ui/menus/mods_screen.gd (+ helper scripts mods_*.gd), main_menu.gd, pause_menu.gd, garage_screen.gd (small link only), godot/game/game.gd |
| handbrake | (own worktree) godot/input/*, config/controls/*, godot/scenes/drive_test.gd, godot/scripts/SimVehicleAdapter.cs, wheel_setup_screen.gd, settings_screen.gd, tests/godot/test_input_layer.gd |

`GarageService` is now `partial`. New methods go in your own partial file; `GarageService.cs` itself is read-only for everyone.
(If you find you need a change there, message the director.)

### C# contract
`sim/Garage/BuildFigures.cs` and the stub `sim/Garage/BuildAnalyzer.cs` hold the analyzer signatures. Do not change them.

`GarageService.Catalogue.cs` (builds):
```csharp
public sealed record CatalogueItem(ComponentInfo Component, GarageOption Option, string Slot, string SlotTitle,
    string State, bool IsDefault, IReadOnlyList<string> Reasons);
public IReadOnlyList<CatalogueItem> CatalogueFor(GarageSelection selection);
```
Every component compatible with the selection's base, one item per slot, offered or not. State:
- `fitted`: active in its slot now;
- `available`: fitting it on this selection gives a legal car (Check is empty);
- `blocked`: its models exist, but the car would be refused; Reasons = the sentences from Check (not Cup-legal, needs X, excluded by Y ...);
- `locked`: a sim model it needs is not built; Reasons name the model in plain words.

`BuildStore` (sim/Garage/BuildStore.cs), files `<dir>/<build_id>.json`, schema `mx5-build/1` (architecture §8.1): Load all,
Save (new or overwrite by id), Duplicate, Rename, Delete, ImportLegacy(garage_setups.json).

### Bridge contract (GarageBridge.cs, called from GDScript)
All existing methods keep their names, arguments and results. A selection `sel` stays `{"base", "mode", "options": {slot or setup id: value}}`.
`Evaluate(sel)` gains `"warnings": [String]`. SavedSetups/SaveSetup/DeleteSetup now read and write BuildStore, same shapes (plus "id").

| Method | Returns |
|---|---|
| `ModCategories(sel)` | Array, the 17 MB §E categories in that order (setup excluded: 16 with parts): `{id, title, fitted_title, changed: bool, items: [Item], note}` ; empty categories are listed with a `note` that says why (e.g. no sourced mass) |
| `Fit(sel, slot, option_id)` | new sel (does not modify the argument); choosing the default removes the key; setup values are kept |
| `Unfit(sel, slot)` | new sel with the slot back at its default |
| `SetupParameters(sel)` | Array of `{id, label, kind: "discrete"/"continuous", state: "active"/"dormant"/"locked", reason, unit, value, default, min, max, step, limits_text, range_basis, exposed_by, options: [{id, title, is_default, allowed: bool, reason, estimate: bool, weakest, caveat}]}`; discrete: value/default are option ids; continuous: numbers |
| `SetSetup(sel, id, value: String)` | new sel; the default removes the key |
| `Builds()` | Array of `{id, name, preset: bool, notes, selection, setup_id, changed: bool, modified: String, ok: bool, errors, badge, hud_flag}`; presets first (cup_spec first of all) |
| `SaveBuild(name, sel, id, notes)` | `{ok, error, id}`; id "" = new; refuses an illegal build |
| `DuplicateBuild(id)` | `{ok, error, id}`; also works on a preset (gives a user copy) |
| `RenameBuild(id, name)` / `DeleteBuild(id)` | "" or the reason; presets are refused |
| `Figures(sel)` | `{ok, errors, figures: [Fig]}` from BuildAnalyzer.Quick |
| `CompareBuilds(sel_a, sel_b)` | `{ok, errors, figures: [{id, group, label, unit, a, b, delta, delta_low, delta_high, verdict, status, method, note}], parts: [{slot, title, a, b, same: bool}], setup: [{id, title, a, b, same: bool}]}`; includes cached measured figures when both are measured |
| `Curves(sel)` | `{ok, rpm, torque, power, gears: [{gear, speed, force}], resistance_speed, resistance, traction_limit}` (PackedFloat64Array) |
| `StartMeasure(sel, with_bands: bool)` | setup id; starts one background task (cancels a running one); cached per setup id |
| `MeasureStatus(setup_id)` | `{state: "none"/"running"/"done"/"failed"/"cancelled", progress: 0..1, stage: String, figures: [Fig], error}` |
| `CancelMeasure()` | void; also called on exit |

`Item` = `{id, slot, slot_title, option_id, name, description, state, reasons, is_default, cup_legal, estimate, weakest, caveat, cost, install,
performance, affects: [String], effects: [{key, op, value, unit, range, status, ref, notes, estimate, text}], mass_items: [{name, mass_kg, mass_text, position_text,
status, position_status, ref, notes}], model_inputs: [{name, text, value, unit, range, status, ref}], engine_curve: bool, requires, excludes, file}`
`Fig` = `{id, group, label, unit, value, low, high, status, method, note}` (low/high NaN when null).

Figure ids that must exist. Quick: mass, front_fraction, cg_height, izz, peak_power, peak_power_rpm, peak_torque, peak_torque_rpm, power_to_weight,
clutch_margin (capacity / peak torque), final_drive, first_gear_overall, top_gear_speed_at_limiter, diff_lock_accel, diff_lock_decel, mu_y_front, mu_y_rear,
mu_x_rear, cornering_stiffness_front, cornering_stiffness_rear, wheel_rate_front, wheel_rate_rear, ride_freq_front, ride_freq_rear, roll_stiffness_front_share,
roll_gradient, ride_height_front, ride_height_rear (change from base), brake_torque_front, brake_torque_rear, handbrake_torque, steer_lock, steering_ratio,
drag_area, drag_200, traction_ratio (peak wheel force in 2nd gear / rear traction limit). Measured: t_0_100, t_quarter_mile, v_quarter_mile, d_100_0, lateral_g, top_speed.

### BuildFigures.cs / BuildAnalyzer.cs as drafted
```csharp
using System.Collections.Generic;

namespace Mx5.Sim.Garage;

/// <summary>
/// One figure of a build (MODIFICATION_ARCHITECTURE §11). Always computed from the derived CarSpec, never read from a component file.
/// </summary>
/// <param name="Id">Stable id, e.g. "mass", "peak_power", "t_0_100".</param>
/// <param name="Group">mass | engine | drivetrain | tyres | suspension | brakes | steering | aero | performance.</param>
/// <param name="Unit">Display unit of <paramref name="Value"/>: kg, %, m, N*m, kW, rpm, deg, g, s, km/h, N/mm, Hz, kg*m^2, N, none.</param>
/// <param name="Value">NaN = could not be computed (<paramref name="Note"/> says why).</param>
/// <param name="Low">Band from the estimated inputs of the build's parts, one at a time (tornado); null = not computed.</param>
/// <param name="Status">Weakest tag (ADR-018) of the inputs that determine the figure.</param>
/// <param name="Method">One short line: how it was computed.</param>
public sealed record BuildFigure(
    string Id, string Group, string Label, string Unit, double Value, double? Low, double? High,
    string Status, string Method, string? Note = null);

/// <summary>The same figure of two builds. Verdict: "same" (bitwise or no change), "within_uncertainty" (|delta| smaller than its band), "higher", "lower", "unknown" (a NaN).</summary>
public sealed record FigureComparison(
    BuildFigure A, BuildFigure B, double Delta, double? DeltaLow, double? DeltaHigh, string Verdict);

/// <summary>Curves of a build for plotting: engine at full load over speed, and driven-wheel force over road speed per gear with the resistance.</summary>
public sealed record BuildCurves(
    double[] Rpm, double[] TorqueNm, double[] PowerKw,
    IReadOnlyList<(int Gear, double[] SpeedKmh, double[] ForceN)> WheelForce,
    double[] ResistanceSpeedKmh, double[] ResistanceN, double RearTractionLimitN);
using System;
using System.Collections.Generic;
using System.Threading;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Garage;

/// <summary>Performance figures and comparison of builds (MODIFICATION_ARCHITECTURE §11, MB §H). STUB: contract only.</summary>
public sealed class BuildAnalyzer(GarageService garage, SimSettings settings)
{
    /// <summary>Figures from the CarSpec by hand calculation (milliseconds), with bands. Throws GarageRuleException for a refused selection.</summary>
    public IReadOnlyList<BuildFigure> Quick(GarageSelection selection) => throw new NotImplementedException($"{garage} {settings}");

    /// <summary>Figures from headless runs (seconds): t_0_100, t_quarter_mile, v_quarter_mile, d_100_0, lateral_g, top_speed. Thread-safe.</summary>
    public IReadOnlyList<BuildFigure> Measure(GarageSelection selection, bool withBands, Action<double, string>? progress = null, CancellationToken ct = default) =>
        throw new NotImplementedException();

    /// <summary>Pairs figures by id (order of <paramref name="a"/>, then the rest of <paramref name="b"/>).</summary>
    public static IReadOnlyList<FigureComparison> Compare(IReadOnlyList<BuildFigure> a, IReadOnlyList<BuildFigure> b) => throw new NotImplementedException();

    public BuildCurves Curves(GarageSelection selection) => throw new NotImplementedException();
}
```
