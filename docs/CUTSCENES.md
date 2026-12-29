# Cutscenes

`godot/scripts/cinema/`: `Cutscene` plays shots, `Opening` is the scene at the start of the game, `MapIntro` the one before driving, `CarPuppet` moves a drawn car along a road for looks. Decision: ADR-105.

## A new map
Nothing to do: the shots come from its road (`MapIntro.auto_shots`): over the highest part, low through the best corner, in over the start (a stage: the finish), then up and over the car.

To place shots by hand, add the map's id to `track/geometry/intro_shots.json`. They replace the first three; the car shot is always added.

```json
"uk_brooklands": [
  {"seconds": 3.5, "at": [[3250, 0, 12], [3330, 4, 6]], "look": [[3368, 0, 4]], "fov": [50, 44]},
  {"on": "map", "seconds": 3, "at": [[120, -40, 30]], "look": [[0, 0, 0]]}
]
```
- `on: "road"` (standard): metres along the road, metres left of it, metres above it.
- `on: "map"`: metres east, metres north, metres above the ground.
- `at` is the camera's way and `look` what it looks at, both travelled in `seconds`. One point = it stands still.

## Another opening
`opening.gd`: `ROAD` is any stage of `UkStages`; `PASS`, `CHASE` and `COAST` say where the car drives; `_shots()` is the list. The car is the player's own.

## Looking at it
- Debug menu > Go to: "Opening scene", and "Show this map" while driving.
- Pictures: `-- --cutscenes --cutscene-shots=FOLDER,2,5,9 [--circuit=uk_brands_hatch]`.
- Test: `-- --selftest --part=cinema`.
- Developer options and tests play no cutscenes unless `--cutscenes` is given.
