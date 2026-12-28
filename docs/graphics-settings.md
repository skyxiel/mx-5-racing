# Graphics settings

Open **Settings > Graphics**. Changes apply at once, except the two marked "next map load".
They are saved when you leave the settings screen.

| Setting | Choices | Default |
|---|---|---|
| Window mode | Windowed, Borderless fullscreen, Exclusive fullscreen | Windowed |
| Window size (windowed) | 1280x720, 1366x768, 1600x900, 1920x1080, 2560x1440, 3840x2160 | 1600x900 |
| V-sync | On, Adaptive, Off | On |
| Frame-rate cap | None, 30, 60, 75, 120, 144, 165, 240 fps | None |
| Frame-rate counter | Off, On, On with details | Off |
| Anti-aliasing | Off, FXAA, MSAA 2x, MSAA 4x, MSAA 8x, TAA | FXAA |
| Shadow quality | Off, Low, Medium, High | Medium |
| Render scale (3D) | 0.50 to 1.00 in steps of 0.05 | 1.00 |
| Woodland and grass on Vale | Low, Medium, High | High |
| Trees and hedges on Vale | On, Off | On |

## What each one does

| Setting | Effect |
|---|---|
| Window mode | How the game fills the screen |
| Window size | Size of the window. Only used in windowed mode, and never larger than your desktop area |
| V-sync | Matches frames to the screen to stop tearing. Adaptive is the third mode Godot offers |
| Frame-rate cap | Limits how many frames are drawn each second |
| Frame-rate counter | A small counter at the top right, also in the menus. F11 switches it while driving. Details add the slowest 1 % of the last 10 seconds, the time per frame and the graphics memory the game uses. Yellow is below 55 fps, red below 30 |
| Anti-aliasing | Smooths jagged edges |
| Shadow quality | Sun shadows: see below |
| Render scale | Below 1.00 the 3D view is drawn smaller and upscaled with AMD FSR 1 |
| Woodland and grass | How dense the woods are and whether there is grass. Low has thin woods and no grass. Next map load |
| Trees and hedges | Shows or hides them. Next map load. With this off there are no trees to hit |

### Shadow quality

| Choice | Shadow detail | Drawn up to | Edges |
|---|---|---|---|
| Off | No sun shadows | - | - |
| Low | 2048 shadow map | 120 m | Hard |
| Medium | 4096 shadow map | 200 m | Slightly soft |
| High | 8192 shadow map | 320 m | Softer |

## Not adjustable yet

Ambient occlusion, bloom (glow) and fog cannot be turned off yet.

## Speed test

1. Close other programs and plug a laptop in.
2. Open **Settings > Graphics** and press **Run speed test**. It takes about a minute, plus loading.
3. The camera flies four places on Vale with your settings. V-sync and the frame-rate cap are off while it runs, then go back.
4. Press **Copy results** to paste them somewhere.

| Column | Meaning |
|---|---|
| Average fps | Frames per second over the whole scene |
| 1 % low fps | The slowest moments. Low numbers here feel like stutter |
| GPU ms / CPU render ms | Whether the graphics card or the processor is the slow part |
| Video memory MB | How much graphics memory is used |

Esc cancels. A value your graphics driver does not give says "not available".
The last 20 results are kept in `speed_tests.json`.

## Good to know

- The physics always runs at 240 Hz, whatever the frame rate.
- If the game gets slow after a while, close browsers and other heavy programs, then restart the game. A card with 3 GB fills up quickly.
- If the PC cannot keep up, the game runs in slow motion. Try lowering the settings above.
- Camera and field of view options are on the **Camera** tab.
- Speed units and what the HUD shows are on the **HUD & units** tab.
