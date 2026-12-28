# Troubleshooting

## Starting and building

| Problem | What to do |
|---|---|
| "The game's data folder is missing" | Unzip the whole download, and keep the program and the `data` folder together |
| The game will not run in Steam's Godot | Use Godot 4.8 **.NET**. The Steam version cannot run C# |
| The launcher says the code did not compile | Look in the log box for the first line with `error CS` |
| "A file is in use" | Close the game and the Godot editor, then try again |
| The internet or server could not be reached | Check your connection and try again |
| "The disk is full" | Free some space and try again |
| The Godot download does not match its checksum | It was not unpacked. Try again |
| The first start is slow | This is expected while the game builds and imports |

## The players' launcher

| Problem | What to do |
|---|---|
| "GitHub could not be reached" | Check your connection. You can still play the installed version |
| "The download was damaged" or "stopped" | Try again. It carries on where it stopped when it can |
| "The game is still running" | Close the game, then try again |
| "The game closed straight away" | Press **Repair game** |
| "There is no version to download yet" | No release with a Windows download has been published |

## Updating from the source

| Problem | What to do |
|---|---|
| Update says Git could not read the game folder | A copy from a ZIP cannot be updated. Use a Git copy, see [Installing](installation.md) |
| Not updated because this PC has changes | Commit or remove your changes, then press Update again |
| This PC has commits that GitHub does not | Nothing was changed. It needs sorting out in Git |
| New files would overwrite files on this PC | Move the files listed in the log box, then try again |
| GitHub did not let this PC in | Try again and sign in in the browser window |

## Wheel and controls

| Problem | What to do |
|---|---|
| The wheel pushes hard or will not stop | Press P, Alt-Tab away, or unplug it |
| Buttons do the wrong thing | Run **Set up wheel buttons**, see [Controls](controls.md) |
| A wheel other than the TMX does not work when driving | Set **Controls profile** to **Wheel** |
| Steering is reversed | Tick **Invert** next to Steering |
| Steam takes over the controller or wheel | Do not run the game through Steam's Godot |
| Force feedback stops and does not come back | Pause and resume. A fix is in but not yet tried on a wheel. If there is no "FFB dropout" line in the game's log, check whether the wheel is overheating |
| Start does not pause on a gamepad | You had set your own pad buttons, so they were kept. Bind "Pause menu" in Settings > Controls |

## In the game

| Problem | What to know |
|---|---|
| Everything runs in slow motion | The PC cannot keep up. Lower the [graphics settings](graphics-settings.md) |
| You see a road that is not there near the main bowl | Not yet reproduced. Take a screenshot (F10) with the minimap showing and report it |

## Known limits, not faults

| Limit | Note |
|---|---|
| Handbrake strength | An estimate. It needs the hydraulic handbrake part |
| Camber has no effect on grip | Not modelled yet |
| No downforce | Body parts are looks and weight only |
| Gravel does not trap the car | There is no sinking model |
| Full-lock turning circles are too wide | Known, along with a small roll-back after stopping |
| Cup car tyre grip and drag | Estimates, no measured data |

The full list is in [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md).

## Where your saves are

On Windows:

    %APPDATA%\Godot\app_userdata\MX-5 Racing

Paste that into the File Explorer address bar.

| File or folder | What it holds |
|---|---|
| `settings.json` | Graphics, HUD, units, gameplay and game keys |
| `controls.json`, `keybinds.json` | Wheel, pad and driving key bindings |
| `control_presets.json` | Your saved control presets |
| `ffb_settings.json` | Force feedback |
| `camera_settings.json` | Cameras and field of view |
| `garage_current.json`, `garage_setups.json` | Your current car and saved builds |
| `car_colours.json` | Paint and wheel colours |
| `time_trials.json` | Lap times |
| `speed_tests.json` | Speed test results |
| `screenshots` | F10 screenshots |

A file ending in `.bak` is the previous good copy, used automatically if the main one is damaged.
A damaged file is kept with `.damaged` on the end, and the game tells you.

Some files only appear after you change or save something.

## Back up and restore

1. Close the game.
2. Copy the whole `MX-5 Racing` folder somewhere safe.
3. To restore, close the game and copy it back.

## Still stuck

Report it on [GitHub Issues](https://github.com/skyxiel/mx-5-racing/issues). Say what you did, what you saw and,
if you can, attach an F10 screenshot.
