# Vale Proving Ground (working title): design v0

This is the design step for PROJECT_BRIEF Stage 3: "First, show me a design". Nothing is built in Godot yet. The layout is *inspired by* Millbrook Proving Ground, and every name is our own.

## Sheets
| Sheet | File |
|---|---|
| (a) Top-down map, every road named, bowl at origin | `vale_pg_v0_map.png` |
| (b) Height map with 5 m contours | `vale_pg_v0_heights.png` |
| (c) Hill-route profile and gradients | `vale_pg_v0_hill_profile.png`, `vale_pg_v0_hill_grades.json` |
| (d) Predicted main-lap time (estimate) | `vale_pg_lap_estimate.png`, `vale_pg_lap_estimate.json` |
| Size check against the owner's measurements | `vale_pg_size_check.md` |
| Design data (roads, junctions, routes, bowl lanes) | `track/design/vale_pg_v0.json` |

Scripts are in `tools/track/` and run with `python -I`. Run them in this order: `osm_site_extract.py` → `check_site_sizes.py` → `design_vale_pg.py` (uses `design_vale_pg_routes.py`) → `plot_vale_pg_design.py` → `lap_estimate.py`.

## Data
- **Roads:** OpenStreetMap, from an OSM API 0.6 `map` call (bbox −0.565, 52.015, −0.495, 52.06), saved as `track/source/osm/vale_pg_area.osm`. **© OpenStreetMap contributors, ODbL 1.0.** The site is way 4941210 (`alt_name` Millbrook Proving Ground). The test roads are mapped and named in OSM. We do not use those names.
- **Heights:** Environment Agency LIDAR Composite DTM 1 m, from the EA WCS. The file is `track/source/terrain/ea_dtm_1m_vale_pg.tif`: E498900–501550, N238100–240750, 2650 × 2650 px, 27.8–132.8 m OD, no gaps. **Contains Environment Agency information © Environment Agency copyright and/or database right 2026. Open Government Licence v3.0.**
- No satellite imagery was used.

## Frame
- Axes: x east, y north, z up, in metres.
- Origin: the bowl centre, at BNG **E500669.0 N239562.0**. This is a least-squares circle through the OSM bowl centre line.
- z is in metres above Ordnance Datum.
- Bank sign: + means the left edge is higher, as in `sim/Road/RoadSurface.cs`.

## Size check (detail in `vale_pg_size_check.md`)
| Item | Owner | Measured | Verdict |
|---|---|---|---|
| Bowl outer edge | 520 m | 524 m (LIDAR top of bank); inside edge 498 m | agrees |
| Bowl centre line | 2 miles (published) | 3221 m; r = 513.4 m | agrees |
| Mile straight | 1.6 km, SW→NE, NW of bowl | straight 1755 m, bearing 44°, NW of bowl | agrees |
| SW corner → bowl west edge | 1.44 km | 1.41 km | agrees |
| Area | 3.1 km² | 2.49 km² (OSM fence) | differs (−20%) |
| Boundary sides | 0.67/2.12/1.21/1.24/1.87 km | Fence's own corners: W side ≈0.63, S side ≈1.91 km agree; NE + E sides ≈0.7 km shorter | differs |

**Decision (director): the map follows the OSM fence, not the measured sides.** The owner's outline seems to run outside the fence on the north-east and east, possibly along Station Road. Everything that has to be recognisable agrees with the owner's measurements: the bowl, the mile straight and the distance to the hill route.

## Road network
I simplified the OSM network:
- I kept every test road.
- I added only the service roads needed to join the test roads into one network. This was a greedy shortest-connection search from the bowl.
- I dropped dead-end yard roads and off-road stubs under 50 m.
- The result is 170 road pieces and 120 junctions. The pieces are split only at real junctions.

Each road has a name, group, surface, width with status, OSM way ids, and centre line points (x, y, z) every 5 m.

| Our name | What it is | Surface | Width (status) | Length |
|---|---|---|---|---|
| Vale Bowl | 5-lane banked oval | asphalt | 26 m (ESTIMATED, LIDAR edges) | 3.22 km |
| Long Mile | mile straight + turning loop | asphalt | 12.2 m (PUBLISHED-INCOMPLETE, 40 ft) | 2.57 km incl. ends |
| Beacon Hill Route | hill route, 3 loops | asphalt | 7 m (ASSUMED) | 5.91 km all pieces |
| Kestrel Circuit | outer handling track (in the bowl) | concrete | 10 m (ASSUMED) | 1.35 km lap |
| Merlin Loop | handling track west of the bowl | asphalt | 9 m (ASSUMED) | 1.52 km lap |
| Harrier Loop | infield road round the north of the bowl | asphalt | 8 m (ASSUMED) | 1.57 km |
| Townscape Loop | city course | asphalt | 7 m (ASSUMED) | 1.26 km lap |
| Round Pad | round test pad in the bowl, 137 m dia. | concrete | — (diameter PUBLISHED-INCOMPLETE) | — |
| Hush Straight | quiet pass-by straight | asphalt | 10 m (ASSUMED) | 0.59 km |
| Gradient Ramps | short test slopes | concrete | 6 m (ASSUMED) | 0.26 km |
| Scrubland Trails | off-road tracks to the south | dirt/gravel | 4 m (ASSUMED) | 5.67 km |
| Hub, Mile, Ramps, Ramps Top, Bowl Gate, Pad, North, East, Hush, South Gate Roundabouts | junctions | asphalt | 8 m (ASSUMED) | — |
| Link 1…22 | joining roads | asphalt | 6 m (ASSUMED) | 1.81 km |

Routes in the file: `bowl_lap`, `long_mile`, `hill_main`, `hill_loop1_west`, `hill_loop2_south`, `hill_loop3_east`, `kestrel_lap`, `merlin_lap`, `town_lap` and `offroad_network`. Each route is a list of [road, direction], and the generator checks that it joins up and is closed.

## Vale Bowl banking: hand calculation
I worked from tan θ = v² / (g r), with g = 9.81 m/s².

Worked example, lane 3: v = 60 mph = 26.82 m/s, r = 511.0 m.
- v² = 719.4 m²/s².
- g r = 5013 m²/s².
- tan θ = 0.1435, so θ = **8.2°**.

**Option A: published neutral speeds (director's choice for v0).** The speeds 40/50/60/75/100 mph come from automotivetribune.com (2011, secondary, PUBLISHED-INCOMPLETE). Five lanes of 5.2 m sit between the LIDAR edges at r = 498 m and r = 524 m.

| Lane | Centre r (m) | Neutral speed | Bank from formula | LIDAR cross-slope | Neutral speed implied by LIDAR |
|---|---|---|---|---|---|
| 1 (inside) | 500.6 | 40 mph | 3.7° | 0.7° | 17 mph |
| 2 | 505.8 | 50 mph | 5.8° | 4.1° | 42 mph |
| 3 | 511.0 | 60 mph | 8.2° | 7.3° | 57 mph |
| 4 | 516.2 | 75 mph | 12.5° | 14.2° | 80 mph |
| 5 (outside) | 521.4 | 100 mph | 21.3° | 17.8° | 91 mph |

The LIDAR is a 1 m bare-earth model, measured across each 5.2 m lane. It reproduces the published lane speeds to within about 10 mph on lanes 2–5. Lane 1 sits at the drain or toe, where LIDAR reads almost flat. Lane 5's slope is diluted where the bank rounds over at the top.

No published bank angles, radius or lane widths were found.

**Option B: the brief's table** (r = 515 m): 50 mph 5.6°, 75 mph 12.5°, 100 mph 21.6°, 125 mph 31.7°. This table is **steeper**: its top lane is about 10° steeper than both the published speeds and the LIDAR. The design file currently uses Option A. Switching means changing `BOWL_NEUTRAL_MPH` in `design_vale_pg.py`. **The owner chooses.**

## Hill route: three loops
Grades are the height change over 20 m on the design profile. The design profile is the LIDAR smoothed with σ 2 m, then with σ 8 m along the road, with no cut or fill yet.

| Loop | Length | Max grade (20 m) | Steepest 100 m | Heights |
|---|---|---|---|---|
| Loop 1 West | 1.24 km | 11.0% | 8.2% | 82–117 m OD |
| Loop 2 South | 0.65 km | 12.4% | 11.8% | 77–99 m OD |
| Loop 3 East | 1.47 km | 22.3% | 21.4% | 69–131 m OD |
| Cut-through inside Loop 3 (road R059, 207 m) | — | 26.8% (5 m) | — | — |

The loops get steeper in order, as the brief says. I compared these with the published figures:
- **Max ~22% on Loop 3, and 26.8% on the R059 cut-through,** against the published maximum of **26%**. Sources: the Millbrook test-track page (6.5–26%) and Commercial Motor 1980 (6.7–26%), both PUBLISHED-INCOMPLETE because I only saw search snippets.
- **The gentle climbs on Loops 1 and 2 (~6–8%),** against the published minimum of **6.5%**.
- **No published figure exists for each loop.**
- **Length:** the published hill route is 6.5 km. Our main lap is 4.44 km, and all hill pieces together are 5.91 km.

**Main timed lap** (`hill_main`, 4.44 km):
- Route: from the Hub Roundabout, Loop 1 → Loop 2 → Loop 3, in order of increasing steepness, using no road twice.
- Climb: 164 m in total, between 57 and 131 m OD.

## Predicted lap time: ESTIMATE
I used a point-mass speed-profile method (`tools/track/lap_estimate.py`). Corner limits come from μ g cos(grade). The forward pass is limited by power or rear-tyre traction, and the backward pass by braking within the friction circle. I timed a flying lap.

| Route | Length | Estimated time | Avg | Max |
|---|---|---|---|---|
| **Beacon Hill Route main lap** | 4.44 km | **2:48.8** | 94.6 km/h | 157 km/h |
| Kestrel Circuit | 1.35 km | 0:52.6 | 92 km/h | 140 km/h |
| Merlin Loop | 1.52 km | 0:55.7 | 98 km/h | 158 km/h |
| Townscape Loop | 1.26 km | 1:18.3 | 58 km/h | 119 km/h |
| Vale Bowl (flat-road limit) | 3.23 km | 0:49.3 | 236 km/h | 236 km/h |

Inputs from `config/vehicle/mx5_cup_2026.json` (read only):
- mass 2475 lb = 1123 kg (ASSUMED, RR-001)
- WOT torque curve (ESTIMATED/ASSUMED)
- overall ratios 8.287…3.455 (ESTIMATED)
- rev limit 7500 rpm (VERIFIED)
- r = 0.300 m (ESTIMATED)
- μ = 1.0 (ASSUMED)
- CdA = 0.7 m² (ASSUMED)
- front weight 0.52
- gear-mesh 0.98 and hypoid 0.96 efficiencies (ASSUMED)

My own assumptions: Crr 0.012 (the DB value is UNKNOWN) and ρ 1.225 kg/m³.

The model ignores load transfer, tyre load sensitivity, shift time and banking. It also drives the road centre line rather than a racing line, and there is no driver. A racing line would make the lap faster, and load transfer and shift time would make it slower. **Treat ±10% as the honest range.** This number is to be checked against the real simulator once the hill route is built.

The hill loops are not timed on their own: they close through T-junction kinks that are not real corners.

## Overlap with custom circuit v1
The owner's separate circuit (`track/geometry/custom_circuit_v1.*`, BNG E499283–500175 N238459–239242) lies entirely over the hill-route woods, and its line follows several hill-route roads. It is drawn faintly on the map. **Decision (director): they stay separate maps.** I left its files untouched.

## Known limits of v0
- Heights are smoothed ground. There is no cut or fill and no grade limit, and junction heights are matched with no vertical-curve design.
- Widths are mostly ASSUMED. Bank is zero everywhere except the bowl.
- The bowl is stored as a centre circle plus a lane table. Its single `bank_rad` per point is lane 3's value.
- Road ids (R000…) depend on the generator version. The routes module checks that they still join.
- Off-road trails are a network rather than a lap, and some of them end in dead ends.
