# Next tasks

**Since 2027-01-02 the order of work is [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md).** Done: 2.1 (measuring bench), 2.2 (vehicle model in parts), 2.3 (wheels with mass on springy tyres), 2.4 (suspension movement and wheel lean of the MX-5s), 2.8 (missing numbers), 4.1 and 4.2 (Daytona, without kerbs). Next in the core lane: 2.6, once the owner has tried the force feedback on the wheel. Beside it 2.5, which shapes the kerbs so that 2.3 is felt on the circuits. The list below is older; its open points still hold where the roadmap does not mention them.

## Overhaul (owner's brief, 2026-12-27; ADR-043)
Each stage ends with a report and waits for the owner's approval.
1. **Protect and tidy:** personal details, README, changelog, guides, pull request to `main`. Done, merged.
2. **Real builds:** done (ADR-044). Waiting for the owner to try the Windows download and publish the draft release.
3. **Baseline on the owner's PC:** done 2026-12-28 on a GTX 1060 3GB at 2560x1440 (ADR-091): 88 fps freshly started, but 23 fps once after 17 minutes (KL-101, open).
4. **Foundations:** done (ADR-045). `drive_test.gd` and `settings_screen.gd` are split.
5. **Design system:** done on all menus (ADR-047). The reference board still needs screenshots from the owner. Old colours remain in the force-feedback panel and graph, the minimap and the engine plot.
6. **Handbrake and input core:** done (ADR-046). Not tried on a real wheel, pad or lever.
7. **Control settings and calibration:** partly done with stage 6 (axis tuning, presets, clash warnings). Left: separate pages, live calibration view. 8. **Graphics settings.** 9. **Main menu and garage.** 10. **Vehicle setup.**
11. **HUD layouts.** 12. **Lap graphs.** 13. **Time trial results and statistics.** 14. **New launcher:** built (ADR-072); needs the first published release with a download. 15. **Optimise and full regression.**

**Extra, asked for by the owner:** rally stage on the dirt trails, done (ADR-051). Waiting for the owner to drive it. About 1.1 km of western trails are still free for a second stage.

**Extra, asked for by the owner (2026-12-28):** British hill climbs and rally stages, first 11 done (ADR-084). Waiting for the owner to drive them. Next: Prescott, Harewood, Doune, Loton Park, Gurston Down and Wiscombe, once the OpenStreetMap server can be reached (KL-098); spectators and a service area.

**Now, in the owner's order (2026-12-27):**
1. British circuits: done to Vale's level (ADR-055, ADR-057). Later, per circuit: laser heights, real widths, open pit lanes, raised kerbs. Saved lap times: done (ADR-059).
2. **Caterham Seven:** done (ADR-056, KL-072), with parts to the MX-5's level (ADR-058, KL-073). Waiting for the owner to drive it.
3. **Vale polish:** done. Waiting for the owner to look at it.

## Week 2
1. **Sound:** done 2026-12-27, second pass with kerbs and hits 2026-12-28 (ADR-053), except menus.
2. **Wheels:** dial in all the wheel types already in the garage.
3. **Car modding:** start from what the garage already has (`GARAGE.md`, `MODIFICATION_ARCHITECTURE.md`). Research is written (`research/modifications/`); the first ND parts are in the garage (ADR-040); the Mods screen is built (ADR-041). Still open: uncertainty bands, checking the drift build, ABS on gravel (KL-063), older semi-slicks on gravel (KL-064). Suggested order: `PHYSICS_INTEGRATION.md` section 6.
4. **Rain, first step:** done 2026-12-27 (ADR-053).
   - Medium effort. Published wet asphalt peak is 0.50-0.70 (RR-140, PUBLISHED-INCOMPLETE); wet tyre data is missing.
   - Lap records need a wet/dry tag. The drying line is built (ADR-067); standing water and aquaplaning are open.

5. **Day-night cycle:** built 2026-12-27 (ADR-054). Asked for on 2026-12-25: time-of-day setting (day, sunset, night, sunrise) plus an option for time to pass, through `sky.gdshader` and the sun in `drive_test.tscn`, with working headlights. Display only, separate from physics (PROJECT_BIBLE 12.2).

6. **Racetrack feel on Vale** (owner, 2026-12-25; keep it a test facility, no grandstands or sponsors):
   - Move the time-trial start/finish to a better straight, with a small gantry, chequered line and grid marks. Show the owner the spot first. Keep old laps, stored apart from new ones.
   - Catch fencing on fast corners and by the start/finish, red and white kerbs, steel barriers, corner-number boards, marshal posts, cones.
7. **Finish the parts work:** camber, brakes, collisions inside the physics, physics on its own thread. Show garage warnings on screen (the turbo slips the stock clutch with no message).

## Career (ADR-080)
Circuit racing and rally are done. Next, in this order: hill climb seasons (rivals' times as for rally, ADR-094) with a top-12 run-off, drift seasons, then touring cars.

## Future
- **Optimised AI lap** (owner, 2026-12-25): done 2026-12-28 on the British circuits (ADR-069). Open: learn the line as well as the speeds, and the Vale circuit.
- Gravel that slows and traps the car (KL-034), drift and race builds, full-screen map, other cars.

## To check
- **Phantom road near the main bowl** (owner saw it 2026-12-25): not reproduced. The minimap uses the same road file as the world and all 173 roads have a surface. Needs an F10 screenshot with the minimap showing.
- **Force feedback cut-out:** the force stopped and did not come back. The game now restarts it after a pause and when the wheel drops it, and logs "FFB dropout". Not yet tried on the wheel. If it still stops with no dropout line in the log, suspect the wheel overheating.

## Waiting for the owner
- Test drive on the real wheel: button setup, reverse, the smoother roads.
