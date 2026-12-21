# Circuit Time Trial — Vehicle and Mode Design

## Vehicle set
1. Mazda MX-5 Cup ND — primary training and physics-validation platform.
2. Toyota GR86 Cup — one-make comparison with more mass, power, slicks, ABS/TC.
3. Porsche 718 Cayman GT4 Clubsport — mid-engine GT4-style step up.

## Mode requirements
- Solo time trial, practice and engineering test modes first; no AI traffic required.
- Lap timing with sectors, personal best, session best and ghost.
- A record belongs to car build + setup hash + track/layout version + weather + physics build.
- Display lap result as a small unobtrusive banner; do not interrupt driving with a full-screen modal.
- Include track-specific reference line and braking/turn-in markers as optional aids.

## Physics and validation
Circuit mode exposes full telemetry. Validate braking, constant-radius cornering, transient steering, kerb strikes, tyre warm-up, aero sensitivity and repeatability. A setup change creates a new comparison identity; do not compare laps as if the car were unchanged.

## Track programme
Brands Hatch Indy and GP are distinct layouts. Silverstone is a separate reference venue. Treat licensing, accurate geometry and surface data as open research tasks; do not assume public track scans or assets are freely usable.
