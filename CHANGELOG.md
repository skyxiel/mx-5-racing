# Changelog

Newest first. Versions follow MAJOR.MINOR.PATCH; everything so far is alpha. Entries for released versions come from their [release notes](https://github.com/skyxiel/mx-5-racing/releases).

## 0.2.0-alpha (not published yet): Mods and a normal Windows download

### New
- **A normal Windows download:** unzip it and run the program. Git, Godot and .NET are no longer needed to play
- **Mods screen** in place of the old garage: parts, paint, setup, saved builds, and a comparison with the standard car
- Live 3D car in the Mods screen. Highlighted parts show on the car before you fit them
- Road car look: no cage, number or stripes, with two seats and a folded or hard roof
- 15 body colours and 8 wheel colours
- Five wheel designs, each with its own width
- Coilovers lower the car where the maker publishes a figure, and a coilover height setting
- Front lip, splitter, boot spoiler, rear wing, carbon bonnet and roll bar
- 13 researched parts for the fourth-generation (ND) MX-5
- Three ready-made builds: fast road, open-class race, drift starter
- Research database of MX-5 modifications, with sources

### Improved
- All menus redesigned to match
- Player guides in `docs/`
- A clear message if the game is started without its data folder, for example from inside the zip
- Automatic checks on GitHub for every change

### Fixed
- The turbo kit used figures for a smaller engine. It now uses the published 184 PS kit figures

### Known issues
- The body parts add no downforce. The wing, bonnet and roll bar change only the car's weight
- The drift build has not been shown to hold a drift
- The handbrake has no key or button yet
- The download is not signed, so Windows may warn that the publisher is unknown
- Two physics tests fail: T-NUM-11 (KL-020) and T-NUM-9 at slow full lock (KL-022)

## 0.1.0-alpha (2026-12-25): Visual Update, week 1

### New
- Reverse gear, a set-up screen for the wheel's buttons, and a Windows launcher
- Car park start in the middle of the map, trackside boards, signs, tyre walls and gravel
- Garage options for ride height, dampers, engine, gearbox, final drive and clutch

### Improved
- Cleaner low-poly world with about 12 times as many trees; new cockpit, mirrors, lights and wheels
- Roads 0.6 m wider and smoother, and all 173 can be reached
- Toe angles, steering geometry and differential types

### Fixed
- Force feedback restarts after a pause or when the wheel drops it (not yet tried on a real wheel)
- Steering force when driving backwards

## 0.0.1-alpha (2026-12-24): before the Visual Update

- C# physics, the Vale Proving Ground map, time trial, garage, five cameras and force feedback
