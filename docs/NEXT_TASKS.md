# Next tasks

## Overhaul (owner's brief, 2026-12-27; ADR-043)
Each stage ends with a report and waits for the owner's approval.
1. **Protect and tidy:** personal details, README, changelog, guides, pull request to `main`. Done, merged.
2. **Real builds:** done (ADR-044). Waiting for the owner to try the Windows download and publish the draft release.
3. **Baseline on the owner's PC:** the speed test is built (Settings > Graphics > Run speed test). Waiting for the owner to run it and send the result. Do not start stage 8 or 15 without it.
4. **Foundations:** done (ADR-045). `drive_test.gd` and `settings_screen.gd` are split.
5. **Design system:** done on all menus (ADR-047). The reference board still needs screenshots from the owner. Old colours remain in the force-feedback panel and graph, the minimap and the engine plot.
6. **Handbrake and input core:** done (ADR-046). Not tried on a real wheel, pad or lever.
7. **Control settings and calibration:** partly done with stage 6 (axis tuning, presets, clash warnings). Left: separate pages, live calibration view. 8. **Graphics settings.** 9. **Main menu and garage.** 10. **Vehicle setup.**
11. **HUD layouts.** 12. **Lap graphs.** 13. **Time trial results and statistics.** 14. **New launcher.** 15. **Optimise and full regression.**

**Extra, asked for by the owner:** rally stage on the dirt trails, done (ADR-051). Waiting for the owner to drive it. About 1.1 km of western trails are still free for a second stage.

**Now, in the owner's order (2026-12-27):**
1. British circuits, first sketches: done (ADR-055). Later, per circuit: laser heights, real widths and kerbs, pit lane, run-off, buildings and trees, saved lap times.
2. **Caterham Seven**, same level of detail as the MX-5: sourced figures, model, physics, sound, choice in the menu (ADR-056).
3. **Vale polish** (ADR-054): look at dust, spray, smoke, marks and sunrise in pictures; small dark triangles in hedges at night; checks for the new parts.

## Week 2
1. **Sound:** done 2026-12-27 (ADR-053), except kerbs, wall hits and menus.
2. **Wheels:** dial in all the wheel types already in the garage.
3. **Car modding:** start from what the garage already has (`GARAGE.md`, `MODIFICATION_ARCHITECTURE.md`). Research is written (`research/modifications/`); the first ND parts are in the garage (ADR-040); the Mods screen is built (ADR-041). Still open: uncertainty bands, checking the drift build, ABS on gravel (KL-063), older semi-slicks on gravel (KL-064). Suggested order: `PHYSICS_INTEGRATION.md` section 6.
4. **Rain, first step:** done 2026-12-27 (ADR-053).
   - Medium effort. Published wet asphalt peak is 0.50-0.70 (RR-140, PUBLISHED-INCOMPLETE); wet tyre data is missing.
   - Lap records need a wet/dry tag. Standing water, aquaplaning and a drying line are hard: later.

5. **Day-night cycle:** built 2026-12-27 (ADR-054). Asked for on 2026-12-25: time-of-day setting (day, sunset, night, sunrise) plus an option for time to pass, through `sky.gdshader` and the sun in `drive_test.tscn`, with working headlights. Display only, separate from physics (PROJECT_BIBLE 12.2).

6. **Racetrack feel on Vale** (owner, 2026-12-25; keep it a test facility, no grandstands or sponsors):
   - Move the time-trial start/finish to a better straight, with a small gantry, chequered line and grid marks. Show the owner the spot first. Keep old laps, stored apart from new ones.
   - Catch fencing on fast corners and by the start/finish, red and white kerbs, steel barriers, corner-number boards, marshal posts, cones.
7. **Finish the parts work:** camber, brakes, collisions inside the physics, physics on its own thread. Show garage warnings on screen (the turbo slips the stock clutch with no message).

## Future
- **Optimised AI lap** (owner, 2026-12-25): the computer drives the fastest lap it can in the player's own car and setup.
  1. Work out the racing line from the track shape and width.
  2. Work out the highest speed at each point from the car's real grip, power and braking in `sim/`.
  3. Have an AI driver follow it through the normal controls (no extra grip), then improve braking points and line lap by lap.
  4. Use it as a ghost to race, a target time and a coaching aid.
  - Starting point: the self-test's autopilot already completes a valid time-trial lap (362.40 s, slow and safe). Do it after the start/finish move, because that changes the lap.
- Gravel that slows and traps the car (KL-034), drift and race builds, full-screen map, other cars.

## To check
- **Phantom road near the main bowl** (owner saw it 2026-12-25): not reproduced. The minimap uses the same road file as the world and all 173 roads have a surface. Needs an F10 screenshot with the minimap showing.
- **Force feedback cut-out:** the force stopped and did not come back. The game now restarts it after a pause and when the wheel drops it, and logs "FFB dropout". Not yet tried on the wheel. If it still stops with no dropout line in the log, suspect the wheel overheating.

## Waiting for the owner
- Test drive on the real wheel: button setup, reverse, the smoother roads.
