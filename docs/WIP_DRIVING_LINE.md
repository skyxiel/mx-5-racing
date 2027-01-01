# Paused work: driving line and tips (2027-01-01)

Paused by Charlie. Delete this file when the work is finished.

**Done and tested:** `sim/Race/DrivingCoach.cs` with `DrivingCoachTests` (corners, line colours from the car's speed, faults per corner).
The plan at pace 0.94 was 5 % quicker to 1 % slower than the computer's practised laps (4 car and circuit pairs).

**Written, never run:** `DrivingLine.cs` (built once, edited since), `driving_line.gdshader`, `coach_session.gd`, `coach_panel.gd`,
`review_screen.gd`, `driving_tips.gd`, `selftest_coach.gd`, and the hooks in the drive scene, settings and menus.

**To do**
1. In `Game.run_flow_selftest` and `drive_test.gd` `_setup`, start part `coach` on a circuit (Brands Hatch), then also a stage and Vale.
2. Build, `--import`, run `--selftest --part=coach`, then the other parts. Commit the new `.uid` files.
3. Pictures with `--coach-shots=DIR`; cost with `--budget`.
4. Debug menu button, workflow part list, ADR-180, KL entry, CHANGELOG, CURRENT_STATUS. Then a pull request into `unfinished2`.
