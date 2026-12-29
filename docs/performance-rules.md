# Speed rules for new tracks and cars

Owner, 2026-12-28: optimise before and while making any new track or car, not afterwards. Decision: ADR-100.
Target: steady 60 fps, slowest 1 % above 50 fps, on a GTX 1060 with **3 GB** at 2560x1440 with shadows and foliage on High.

## Limits
Counted with shadows included, at the heaviest place. The camera stands at eye height.

| | Limit | Today |
|---|---|---|
| Track without rivals | 1.5 M triangles, 800 draw calls | Brands Hatch: 1.1 to 1.6 M, 400 to 700 |
| Track with a full race | 2.5 M triangles, 1500 draw calls | Checked at the start, where all cars are in view |
| One car, close up | 70,000 triangles, 60 surfaces in sight | MX-5 Cup: about 67,000, 90 surfaces (too many) |
| One car beyond 22 m | 12,000 triangles, 4 surfaces | Made automatically for rivals (`CarFar`), and coarser still further off |
| Graphics memory, map loaded, 320x180 window | 350 MB | Brands Hatch: 255 MB |
| New textures of one map or car | 20 MB together, none above 1024 px | Most things have none |

## Check it, more than once while building
`godot --path . --resolution 320x180 -- --circuit=NAME --budget`, and again with `--race`. It prints triangles and draw calls along the lap, what the heaviest place is spent on, and OK or OVER. No graphics card needed. Put the last line in the pull request. OVER needs a reason and a time measured on the owner's PC.

## Tracks
1. **Cut long things into pieces.** A mesh that runs all round the lap is always drawn in full, in every shadow pass. Barriers, fences, verges, walls, tunnels and ground: one mesh per 200 to 250 m.
2. **Repeat with MultiMesh**, one per square of 50 to 250 m (`PropMesh.spread`, `TrackMesh.scatter`). No node per post, lamp, window, tree or cone.
3. **Give everything a distance** (`visibility_range_end`): props 150 to 400 m, buildings by size. Above 300 triangles it also needs a plain far version (`PropMesh.spread` takes `near` and `far`).
4. **Few materials.** Merge what stands together into one mesh with vertex colours. Every material on every node is a draw call, again in each shadow pass.
5. **Shadows only from what throws a visible one.** Never from roads, paint, kerbs, verges, flat ground, nets, wires, text or anything under 0.5 m. Far versions: none.
6. **City and mountain maps:** build only what the road can see. No backs, insides or roofs nobody sees, no second row hidden by the first. Windows are a shader or vertex colours, not geometry.

## Night maps
1. A lamp is a glowing material plus a pale pool painted on the road (vertex colour or a flat additive quad). That costs next to nothing.
2. Real lights: at most 16 in view, **no shadows**, range up to 25 m, `distance_fade_enabled` on. Only the sun or moon and the player's own headlamps may cast shadows.
3. Neon and signs glow; they do not light the street.
4. No extra reflection probes (`reflection_count` is 2, ADR-091), no SDFGI, SSR, volumetric fog or other full-screen effects.

## Cars
1. Build with `CarMeshKit` and show parts through `share()`, so ten equal cars hold one mesh in memory and get coarser versions by themselves.
2. Merge parts that never move against each other and share a material. Few material keys: reuse body, trim, rubber, metal, glass, lamps.
3. Detail goes where the driver sees it. Hidden sides, bolts, brake internals and stitched seams of a rival cost the same as the player's.
4. Interior, small parts, stickers and letters need a distance.
5. No textures for paint: `livery.gdshader` and vertex shapes.
