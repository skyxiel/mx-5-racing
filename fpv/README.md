# FPV Practice

A small drone game of its own, for working on the flying alone. It shares nothing with MX-5 Racing: own Godot project, no C#,
and the racing game's exports leave this folder out (Godot skips a folder that has its own `project.godot`).

- Made to run on Intel UHD 620 graphics: one unlit mesh with a grid on it, no shadows, Compatibility renderer. If it still
  runs below 50 FPS, the 3D picture gets coarser by itself (menu: Picture).
- Open `fpv/project.godot` in Godot 4.8 (the normal build will do), or run a build from `dist/`.

| File | What it does |
|---|---|
| `flight.gd` | How the drone flies, and the feels (`FEELS`). No scene or input in it, so it can go back into the racing game. |
| `world.gd` | The field, the blocks and the ten gates |
| `main.gd` | Input, camera, lap times, settings, sound |
| `hud.gd`, `menu.gd` | What is written on the picture; the menu |
| `tests.gd` | The checks below |

```
godot --headless --path fpv --import                      # once
godot --headless --path fpv -- --selftest                 # flying, walls, gates, menu with a pad
godot --path fpv --windowed -- --shots=FOLDER             # pictures
godot --path fpv --resolution 1920x1080 -- --bench        # time per picture
godot --headless --path fpv --export-release Windows      # dist/FPV-Practice.exe (make dist/ first)
```

Feels: **Floaty** is the drone of the racing game (ADR-098), for comparison; **Real** has real gravity and the power of a
5-inch freestyle drone; **Heavy** is the same with 1.5 times the gravity. Once the owner says it is good, the chosen figures and
`flight.gd` replace the real-FPV half of `godot/cameras/drone_flight.gd`.
