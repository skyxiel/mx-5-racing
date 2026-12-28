# Style guide: how the game should look

Owner, 2026-12-28: "an Art of Rally type look", "the Art of Rally nature and overall look should be the goal for the game", "make the cars look more realistic than the game Art of Rally", "do not add full black tinted windows". Art of Rally is the direction, not a source: none of its assets, names or tracks are copied. Decision: ADR-081.

## In one line
A simple, bright, sunlit model world with a believable car driving through it.

## Two levels of detail
| | World (land, plants, buildings, crowds, props) | Cars and track layout |
|---|---|---|
| Shape | Few large faces, clear outline, facets may show | True proportions, smooth panels, real gaps, lamps, wheels and cabin |
| Colour | One flat colour per part, lighter at the top | Paint with a clear highlight, rubber, metal and trim that differ |
| Texture | None, or large soft patches | Only what is really there: numbers, stripes, stitching |
| Glass | Dark glass is fine on buildings | Clear or lightly tinted, the cabin visible. Never solid black |

## Light
- **Sun:** warm (1.00, 0.90, 0.74), 33 degrees above the horizon by day, so trees and cars throw a long, readable shadow.
- **Shade:** cool. The ambient light is a pale blue (0.76, 0.81, 0.93) and the colour grade tips the darkest tones towards blue.
- **Leaves** use wrapped light (`_foliage_material`): a crown never has a black side.
- Do not brighten or darken a material to make up for the light. Report it instead.

## Sky and haze
- Pale sea-green horizon (0.82, 0.92, 0.90) to teal blue (0.09, 0.45, 0.74), with a few large flat clouds.
- Haze has nearly the colour of the horizon, so far woods and hills fade into the sky in steps. If one changes, change the other.
- Sunset and sunrise are peach and violet; night is deep blue. `day_cycle.gd` (`PAL`) holds those colours, `drive_weather.gd` (`LOOKS`) those of cloud and rain.

## Palette
sRGB, 0 to 1, as written in the shaders.

| Use | Colour |
|---|---|
| Grass, dark and light | 0.38, 0.49, 0.20 and 0.51, 0.59, 0.25 |
| Dry grass | 0.73, 0.63, 0.31 |
| Mown strip beside a circuit | 0.46, 0.56, 0.24 |
| Soil | 0.52, 0.41, 0.30 |
| Woodland floor | 0.25, 0.32, 0.18 |
| Warm crowns | About 9 % gold and 4 % copper of the round trees. The tint reaches the trunk as well, so not for birches |

Strong colour is for what the driver should notice: cars, kerbs, flags, signs, flowers in small drifts.

## Cost
The owner's card is a GTX 1060 with 3 GB, at 2560x1440.
- No new full-screen effects, no large textures, no larger shadow maps.
- The sky shader has no TIME: its light map is baked once.
- At most a few noise calls per pixel on ground and road. Large soft patches, no fine grain far away.
- Colour grading is a 1D gradient inside the tone mapping step (`grade` in `drive_test.tscn`).

## Where it is
| What | File |
|---|---|
| Sun, haze, ambient light, colour grade | `godot/scenes/drive_test.tscn` |
| Sky | `godot/assets/track/sky.gdshader` |
| Land | `terrain.gdshader` (Vale), `circuit_ground.gdshader` (British circuits), `grass.gdshader` |
| Trees and bushes | `godot/scripts/track/vale_scenery.gd`, `nature_features.gd` |
