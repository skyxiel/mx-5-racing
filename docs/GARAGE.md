# Garage backend: data files and C# API

> **Schema v2 (ADR-034, 2026-12-21).** Sections 1–3 below describe the ADR-033 layout, which has been migrated:
> - `config/garage/slots.json`: slots, MB categories, layers, per-base defaults.
> - `components/<category>/<name>.json`: format `mx5-component/2`, with effects, mass items, model inputs, `model_requirements`, `affects`/`direction`, and `legacy_option_id`.
> - `setup/*.json`: discrete or continuous setup parameters, active only while an exposing component is fitted.
> - `presets/*.json`: format `mx5-build/1`.
>
> API additions: `Build`, `ToBuild`/`ToSelection`, `Apply(Build)`, `Components`, `ContinuousSetupFor`, and `Load(dir, settings, capabilities)`.
>
> Rules:
> - Options whose model is not in `SimCapabilities.Implemented` are hidden and refused with "needs the X model (not built yet)".
> - Effects may not write mass/CG/inertia keys; only mass items may (composed by `MassComposer`, PHYSICS_MODEL §7.1).
> - Setup ids are unchanged for migrated content; the RF roof's id changed, because it is now a positioned mass item.
>
> See MODIFICATION_ARCHITECTURE.md.

Owner: csharp-developer (code), technical-researcher (data, ADR-019). Decision: ADR-033 items 1–4. Research: `docs/research/garage_tyres_and_mods.md` (§1.3 tyre ratios, §3 format, §4 first scope). Written 2026-12-19. Tests: `tests/Mx5.Sim.Tests/GarageTests.cs` (T-GAR-1…12).

The garage builds a `CarSpec` from **one base file plus a selection of overlays**. It never writes a base file. Every changed value carries a status tag, a range and an RR id, and the result says how many estimates are active.

## 1. Files (`config/garage/`)

| File | What it holds |
|---|---|
| `bases.json` | The bases: `cup_2026` → `config/vehicle/mx5_cup_2026.json` (modes cup, open; Cup minimum weight 2475 lb enforced in cup mode, RR-001) and `road_nd2_club` → `config/vehicle/validation/nd2_road_club_6mt.json` (mode open). `caterham_420r` → `config/vehicle/caterham/seven_420r.json` (mode open). |
| `tyres/<id>.json` | One tyre each, category `tyre`: `cup_slick_h` (Cup base tyre), `r_compound`, `tw200`, `oe_road_summer` (road base tyre), `winter_dry`. |
| `parts/<category>.json` | One category with its options. Cup-mode setup: `front_arb` (soft/medium/stiff/disconnected), `rear_arb`, `fuel` (−30…+20 L relative to base), `ballast` (0–15 × 10 lb plates). Open mode on the road base: `springs`, `sway_bars`, `wheels`, `ecu`, `roof`. |
| `presets/<id>.json` | Named selections: `cup_spec`, `cup_low_fuel_ballasted`, `road_stock`, `road_track_day`. |

Option fields: `id`, `title`, `bases`, `modes` (`cup` = Cup-legal), `default_on` (the base(s) on which this option is the as-delivered state; it must have no entries), optional `reference_base`, `caveat`, `metadata` (text only), and `entries`. An entry is `{key, op, value, column?, range, unit, status, ref, confidence, notes}`:
- `op` `scale` multiplies (unit `none`; `column` picks a table column, e.g. torque); `add` adds `value` in `unit`; `set` replaces with `value` in `unit`, or a whole list with `values`. Units are converted to the base entry's unit through `Units` (SI rules unchanged).
- `reference_base`: a `scale` reads the value from that base, not the active one. Tyre ratios are defined against the Cup slick (`cup_2026`) or, for the winter tyre, against the OE summer tyre (`road_nd2_club`).
- Result tag of a changed value = the weakest of (base tag, overlay tag) for `scale`/`add`, the overlay tag for `set` (ADR-018 order). A 0.92 ESTIMATED ratio on the ASSUMED placeholder μ stays ASSUMED.
- The loader refuses: an entry without `range` or RR id, an unknown status or unit, a key absent or UNKNOWN in the base, a different dimension, a default option with entries, two defaults per base.

**Damper rule (ADR-033 item 3).** Unless an option sets `suspension.damping_ratio_*` itself, every corner keeps the base car's damping coefficients c (N·s/m). A spring, mass or roof change therefore changes the effective ζ, as it would with the same physical damper.

## 2. C# API (`sim/Garage/`, namespace `Mx5.Sim.Garage`)

Plain .NET, no Godot types; the Godot side calls it directly.

```csharp
var garage = GarageService.LoadDefault();                  // finds config/garage/ above the app folder
// or GarageService.Load(garageDir, SimSettings.LoadDefault())

garage.Bases                                               // GarageBase: Id, Title, Modes, …
garage.CategoriesFor("cup_2026", GarageMode.Cup)           // categories + only the options offered there
garage.Presets / garage.Preset("road_track_day")           // GaragePreset: Id, Title, Selection

var sel = garage.DefaultSelection("cup_2026", GarageMode.Cup)   // current selection = immutable GarageSelection
             .With("front_arb", "soft").With("ballast", "2");
garage.ActiveOption(sel, "front_arb")                      // selected or default option, for the UI highlight
IReadOnlyList<string> why = garage.Check(sel);             // empty = legal; else one plain sentence per reason
GarageResult r = garage.Apply(sel);                        // throws GarageRuleException(Reasons) if refused

r.Spec            // CarSpec for Vehicle / SimVehicleAdapter
r.SetupId         // e.g. "cup_2026-e99c86b28faa": stable, distinct, for time-trial saves and telemetry
r.IsModified      // any non-default item active
r.Badge           // "CUP-SPEC" | "CUP SETUP" | "OPEN"
r.HudFlag         // "" or "MODIFIED · n estimates"
r.Estimates       // EstimateItem: category, option, title, weakest tag, caveat, entries with ranges
r.Changes         // AppliedChange per key: overlay value + range, old/new, result tag, RR id, file + hash
r.ManifestLines() // lines for the telemetry CSV header

GarageSetupStore.Save(userPath, "Sebring low fuel", sel, garage);  // refuses an illegal selection
GarageSetupStore.LoadAll(userPath)                                 // SavedSetup: Name, Selection, SetupIdWhenSaved
GarageSetupStore.Delete(userPath, name)
```

Notes for the UI:
- Categories left out of a selection use the base default; listing a default explicitly gives the same setup id.
- `GarageOption.HasEstimates`, `WeakestStatus`, `Caveat` and each entry's `Range` are what the garage screen shows next to an item (ADR-033 item 2: estimates are offered, always flagged).
- Cup mode refuses non-Cup items with "… is not Cup-legal" and a car under 2475 lb with the shortfall in lb ("add ballast").
- The setups file stores selections only. If `garage.SetupId(saved.Selection) != saved.SetupIdWhenSaved`, the data behind that setup changed since it was saved: show it, and don't compare its old laps with new ones.
- The game passes the user-file path (e.g. `ProjectSettings.GlobalizePath("user://garage_setups.json")`); the sim knows no Godot paths.
- Changing the car needs a new `Vehicle` built from `r.Spec` (the sim has no live part swap).

**Setup id** = `<base id>-` + the first 12 hex digits of SHA-256 over: base id, schema and definition version, and for every non-default option its category, id and a hash of its entries (key, op, value, column, unit, reference base). Notes, titles and caveats are not hashed. Editing a value in an overlay file, or a base version bump, gives a new id.

## 3. What each first-scope item changes in `CarSpec`

| Item | Keys | CarSpec fields |
|---|---|---|
| Tyres | `tyre.mu_x/y_peak_nominal`, `slip_ratio/angle_at_peak` (× f) | `Tyre.MuX0/MuY0`, `SlipRatioAtPeak`, `SlipAngleAtPeakRad` |
| Front/rear ARB | `suspension.arb_*_stiffness` | `ArbFrontNPerM`, `ArbRearNPerM` |
| Fuel, ballast | `dimensions_mass.sim_total_mass` | `MassKg`, corner static loads, design compression, bump-stop start |
| Springs | `suspension.spring_rate_*` | that axle's wheel rate, design compression, bump-stop start and rate (c held) |
| Sway bars | `suspension.arb_*_stiffness` (× geometry ratio) | `ArbFrontNPerM`, `ArbRearNPerM` |
| Wheels | `tyre.wheel_spin_inertia` (add) | `Tyre.WheelSpinInertiaKgM2` |
| ECU tune | both WOT torque tables, torque column × 1.054 | `Engine.WotTorqueNm` |
| Roof (RF) | mass + 113 lb, weight split 0.51, CG + 1.0 in | `MassKg`, `CgHeightM`, a/b, corner positions and loads |

T-GAR-3 checks this table for every option: nothing else moves.

## 4. Limits (see KNOWN_LIMITATIONS KL-041…043)

Tyre classes change grip level and peak slip only (no shape, camber, pressure, temperature or wear). On the road base the R-compound/200TW absolute μ comes from the Cup placeholder while the OE tyre is its own placeholder, so their order is not meaningful yet (KL-041). Ballast, fuel and roof mass do not move the CG or inertia (positions UNKNOWN); aftermarket dampers are not modelled (c held); the tune is a uniform torque scale (KL-042). Deferred items (camber, toe, damper clicks, ride height, pressures, wet tyres, aero, BBK, LSDs, forced induction) are listed in the research note §4.

## Caterham Seven parts (ADR-058)
53 parts with `seven` in their id, base `caterham_420r` only. Sizes belong together: ZZR and slick tyres and the wide rears need the 13-inch wheels, the ZT5 needs the 14-inch ones, the rear wing needs a cage. Ready-made builds: `seven_stock`, `seven_track`, `seven_race`, `seven_cup`, `seven_620`. Setup pages: `seven_*`. Drawn by `godot/assets/car/seven/` (`seven_body.gd`, `seven_parts.gd`, `seven_cockpit.gd`).
