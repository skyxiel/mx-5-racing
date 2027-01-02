# Validation results

The game's cars against real figures (directive section 14). The tables at the end are written by the measuring bench (roadmap package 2.1):

```
dotnet run -c Release --project tools/Mx5.Sim.Runner -- bench --write
```

It takes about two minutes on a four-core cloud machine, and the same build gives the same tables every time. Run it before and after every physics package.

**Physics version 4 (package 2.4, 2027-01-02): suspension movement and wheel lean of the MX-5s (ADR-324).** Against version 3:

| | Cup before | Cup now | Road car before | Road car now |
|---|---|---|---|---|
| Cornering, slow circle / quick ramp | 1.062 / 1.039 g | 1.092 / 1.069 g | 0.949 / 0.877 g | 0.950 / 0.884 g (fitted) |
| Understeer | 0.29 °/g | 0.35 °/g | 0.28 °/g | 0.72 °/g |
| Stop from 60 mph, full pedal / best pedal | 34.0 / 31.1 m | 34.3 / 31.0 m | 34.0 m | 34.1 m (fitted) |
| Steering step to 0.4 g: time, overshoot | 0.25 s, 2 % | 0.23 s, 3 % | 0.28 s, 0 % | 0.18 s, 7 % |
| Lean at 0.4 g | 1.04° | 0.97° | 3.63° | 2.64° |
| Dip of the nose, braking at about 0.5 g (test) | 0.74° | 0.45° | 2.14° | 1.21° |
| Slow weaving (0.2 Hz): car behind the wheel by | 108 ms | 93 ms | 126 ms | 65 ms |
| Lap of Brands Hatch, first / second | 120.36 / 114.30 s | 119.67 / 113.60 s | 125.98 / 120.02 s | 125.34 / 119.38 s |

- **Why the Cup car is quicker:** its tyre follows the refitted road tyre, and its static camber now pays. No measured lap or cornering figure stands behind that.
- **Why the road car answers sooner:** firmer springs from better sources, and roll centres above the road, which carry part of the load at once.
- **Camber has a best value now:** −2° of the four tried, on both cars. Before, all four gave the same.
- **Braking hard in a turn,** the Cup car swings round less (30° instead of 53° in 1.5 s), because the links hold its tail down as Mazda's own figures say.
- **The estimates mostly decide understeer:** see the table "Suspension cases".
- **Other cars** keep their physics, but their wheels are round on every road and lean as they steer: laps within 0.07 s, cornering within 0.004 g. Karts are bit-identical. The best 0 to 60 of the Caterham and the Escort changed by 0.3 and 0.2 s, because the test driver changes up with spinning wheels (KL-321); starts without wheelspin agree within 0.04 s.

The tables of version 3 are in Git at a170bb4.

**Physics version 3 (package 2.3, 2027-01-02): wheels with mass on springy tyres.** Nothing was refitted. Against version 2, which was still the physics of 0.3.3:
- **Both MX-5s on a flat road:** cornering and braking within 1 %, lap times within 0.02 s, acceleration within 0.02 s.
- **Other cars:** mostly within 1 to 2 %. More for the Mini in the slow circle (+4 %: its inside front wheel spins a little later) and the single-seater's stop (+3 %). Best 0 to 60 up to 0.1 s slower where the launch spins the tyres (KL-323).
- **Lean:** cars now also lean by the give of their tyres, the Cup car 1.04° at 0.4 g (0.80 before).
- **Kerbs:** the peak load on a 50 mm kerb is 3.6 to 6.4 times the standing load (4.3 to 17 before). The wheel then leaves the ground for 35 to 82 ms, as a wheel with mass must (5 ms before, the single-seater 138).
- **Loose ground**, which the bench does not drive on: the wheel loads vary more, on the road MX-5 by 24 % of the resting load at 25 m/s on gravel (8 % before), on the Cup car as before (KL-323).
- **Computer drivers** no longer change up while the wheels only spin (ADR-323 item 11): first lap of the Caterham and the Mustang 0.5 s quicker, the single-seater's laps within 0.12 s either way, all others unchanged.
- **Karts:** same model as before; their laps are shorter because Daytona was rebuilt (ADR-342).

The old tables are in Git at f186199.

Test history is in [TEST_RESULTS](TEST_RESULTS.md); sources are in [RESEARCH_REGISTER](RESEARCH_REGISTER.md).

**How to read it.** *Fitted* means the game was adjusted to that figure, so agreement proves nothing. Confidence is in the published value. Published road-test figures are measured by instruments, maker and rule-book figures are sourced.

## What the bench cannot check

| Subject | State |
|---|---|
| Weight of both MX-5s | Input: Cup at least 1123 kg with driver (RR-001), road car 1061 kg kerb. Confidence high |
| Road car turning circle, 9.39 m kerb to kerb | Published, not measured by the bench |
| Cup car cornering, braking and 0 to 60 mph | No published figures found. Cornering is scaled from the road car |
| A Cup car without ABS stops about as short as the road car with it | Not known whether this is right |
| Road car ride frequency, 1.09 Hz front and 1.23 Hz rear on its springs (1.01 and 1.01 before ADR-324) | Springs from two weak sources; nobody measured one |
| SR5 power | Venue page says 10 hp, the game has 9 hp (package 5.1) |
| Kart lap times against the SR5 record of 71.6 s (RR-333) | The circuit has its measured length since ADR-342 (1129 m). The comparison belongs to package 5.3, and the karts are not fitted to it |
| Loads on slopes, banking, crests and dips | Agree with hand calculations within 0.15 % (TEST_RESULTS) |
| Cup 0 to 60 mph against a separate point-mass calculation | Within 5 % |

<!-- bench:begin (written by `Mx5.Sim.Runner bench --write`; do not edit by hand) -->
## Measured by the bench

Physics version 4. Every car as it comes, on a flat, dry reference surface, by the same test drivers. Settings and targets: `config/sim/bench.json`.

### Against published figures

| Car | Quantity | Target | Game | Difference | Source | Fitted |
|---|---|---|---|---|---|---|
| MX-5 ND2 road car, Club 6MT soft top | Cornering | 0.95 g | 0.95 g | inside | RR-059 | **Yes** |
| MX-5 ND2 road car, Club 6MT soft top | 60 to 0 mph | 34.1 m | 34.1 m | inside | RR-059 | **Yes** |
| MX-5 ND2 road car, Club 6MT soft top | 0 to 60 mph, rollout | 5.40 to 5.90 s | 5.95 s | +1 % | RR-059, RR-060 | No |
| MX-5 ND2 road car, Club 6MT soft top | Quarter mile, rollout | 14.20 to 14.50 s | 14.34 s | inside | RR-059, RR-060 | No |
| MX-5 ND2 road car, Club 6MT soft top | Quarter mile speed | 94.1 to 97.0 mph | 96.1 mph | inside | RR-059, RR-060 | No |
| MX-5 Cup ND2, 2026 IMSA rules | Top speed | at most 146.0 mph | 142.6 mph | inside | RR-064 (in a draft) | No |
| Sodi SR5 hire kart | Top speed | 50.0 mph | 51.5 mph | +3 % | RR-330 | **Yes** |
| Daytona DMAX race kart | Top speed | 70.0 mph | 70.3 mph | inside | RR-331 | **Yes** |

### Cornering (100 ft radius circle)

Slow: speed raised very gently, the limit as published tests find it. Quick: the ramp that also gives understeer and wheel torque.

| Car | Slow g | Quick g | Understeer °/g | Wheel torque at 0.4 g, Nm |
|---|---|---|---|---|
| Caterham Seven 420R | 1.110 | 1.097 | -0.00 | 3.2 |
| MX-5 Cup ND2, 2026 IMSA rules | 1.092 | 1.069 | 0.35 | 8.6 |
| Daytona DMAX race kart | 1.792 | 1.787 | -0.63 | 9.4 |
| Ford Escort RS1800 | 0.999 | 0.983 | 0.16 | 6.6 |
| Mitsubishi Lancer Evolution VI | 0.944 | 0.898 | 0.21 | 11.7 |
| Porsche 911 GT3 Cup | 1.124 | 1.102 | -0.18 | 6.3 |
| Peugeot 205 GTI 1.9 | 0.973 | 0.898 | 0.08 | 4.9 |
| Mini Cooper S 1275 | 0.949 | 0.883 | 0.36 | 3.6 |
| Ford Mustang GT | 0.894 | 0.867 | 0.28 | 11.4 |
| MX-5 NA 1.6 (drives like the ND) | 0.942 | 0.868 | 0.78 | 9.1 |
| MX-5 NB 1.8 (drives like the ND) | 0.942 | 0.870 | 0.77 | 9.0 |
| MX-5 NC 2.0 (drives like the ND) | 0.951 | 0.884 | 0.71 | 8.9 |
| MX-5 ND2 road car, Club 6MT soft top | 0.950 | 0.884 | 0.72 | 8.9 |
| Nissan Silvia S15 | 0.929 | 0.878 | 0.34 | 8.5 |
| Hill climb single-seater | 1.661 | 1.646 | -0.12 | 3.2 |
| Sodi SR5 hire kart | 1.153 | 1.124 | -0.41 | 8.5 |

### Camber sweep (cornering limit, all four wheels)

Minus = the tops lean in. Columns equal within 0.003: the car's tyres have no camber numbers yet, and leaning wheels only stand a little further apart.

| Car | 0°, g | -2°, g | -4°, g | -6°, g |
|---|---|---|---|---|
| Caterham Seven 420R | 1.111 | 1.112 | 1.112 | 1.113 |
| MX-5 Cup ND2, 2026 IMSA rules | 1.083 | 1.091 | 1.086 | 1.065 |
| Daytona DMAX race kart | 1.792 | 1.792 | 1.792 | 1.792 |
| Ford Escort RS1800 | 0.999 | 0.999 | 0.999 | 1.000 |
| Mitsubishi Lancer Evolution VI | 0.942 | 0.942 | 0.942 | 0.943 |
| Porsche 911 GT3 Cup | 1.122 | 1.122 | 1.122 | 1.123 |
| Peugeot 205 GTI 1.9 | 0.966 | 0.966 | 0.966 | 0.966 |
| Mini Cooper S 1275 | 0.947 | 0.947 | 0.947 | 0.947 |
| Ford Mustang GT | 0.893 | 0.893 | 0.893 | 0.893 |
| MX-5 NA 1.6 (drives like the ND) | 0.938 | 0.951 | 0.947 | 0.924 |
| MX-5 NB 1.8 (drives like the ND) | 0.939 | 0.951 | 0.947 | 0.924 |
| MX-5 NC 2.0 (drives like the ND) | 0.947 | 0.956 | 0.945 | 0.926 |
| MX-5 ND2 road car, Club 6MT soft top | 0.945 | 0.953 | 0.943 | 0.925 |
| Nissan Silvia S15 | 0.926 | 0.927 | 0.927 | 0.927 |
| Hill climb single-seater | 1.660 | 1.661 | 1.661 | 1.662 |
| Sodi SR5 hire kart | 1.151 | 1.151 | 1.151 | 1.151 |

### Suspension cases

The way the wheels move is estimated, with a low, a middle and a high case (PHYSICS_MODEL §7.20). Every car here comes with the middle one. Roll centres are at rest, above the road. Nose dip after a second at a quarter of the brake pedal.

| Car | Roll centre front, mm | Rear, mm | Quick g | Understeer °/g | Step steer roll ° | Nose dip ° | 60–0 mph, m | Lap 2, s |
|---|---|---|---|---|---|---|---|---|
| MX-5 Cup ND2, 2026 IMSA rules, low | -3 | 48 | 1.069 | 0.20 | 1.01 | 0.50 | 34.3 | 113.59 |
| MX-5 Cup ND2, 2026 IMSA rules, middle | 17 | 87 | 1.069 | 0.35 | 0.97 | 0.51 | 34.3 | 113.60 |
| MX-5 Cup ND2, 2026 IMSA rules, high | 37 | 97 | 1.067 | 0.50 | 0.95 | 0.51 | 34.3 | 113.62 |
| MX-5 NA 1.6 (drives like the ND), low | 14 | 61 | 0.857 | 0.26 | 3.08 | 1.41 | 34.4 | 119.43 |
| MX-5 NA 1.6 (drives like the ND), middle | 32 | 99 | 0.868 | 0.78 | 2.90 | 1.41 | 34.4 | 119.45 |
| MX-5 NA 1.6 (drives like the ND), high | 51 | 109 | 0.871 | 1.29 | 2.83 | 1.41 | 34.9 | 119.53 |
| MX-5 NB 1.8 (drives like the ND), low | 13 | 61 | 0.858 | 0.25 | 3.06 | 1.42 | 34.4 | 119.43 |
| MX-5 NB 1.8 (drives like the ND), middle | 32 | 99 | 0.870 | 0.77 | 2.88 | 1.41 | 34.4 | 119.46 |
| MX-5 NB 1.8 (drives like the ND), high | 51 | 109 | 0.873 | 1.28 | 2.81 | 1.42 | 34.9 | 119.54 |
| MX-5 NC 2.0 (drives like the ND), low | 20 | 70 | 0.873 | 0.21 | 2.82 | 1.21 | 34.1 | 119.36 |
| MX-5 NC 2.0 (drives like the ND), middle | 40 | 110 | 0.884 | 0.71 | 2.65 | 1.22 | 34.1 | 119.38 |
| MX-5 NC 2.0 (drives like the ND), high | 60 | 120 | 0.887 | 1.19 | 2.58 | 1.24 | 34.1 | 119.44 |
| MX-5 ND2 road car, Club 6MT soft top, low | 20 | 70 | 0.873 | 0.22 | 2.80 | 1.24 | 34.1 | 119.35 |
| MX-5 ND2 road car, Club 6MT soft top, middle | 40 | 110 | 0.884 | 0.72 | 2.64 | 1.25 | 34.1 | 119.38 |
| MX-5 ND2 road car, Club 6MT soft top, high | 60 | 120 | 0.887 | 1.20 | 2.56 | 1.26 | 34.1 | 119.44 |

### Braking in a turn

Brakes and steering held together for 1.5 s, from a straight at 67 mph (karts 29 mph): how far the car turned.

| Car | Pedal 0.3, 15 % of the steering lock, ° | Pedal 0.5, 15 % of the steering lock, ° | Pedal 0.5, 8 % of the steering lock, ° |
|---|---|---|---|
| Caterham Seven 420R | 58.6 | 31.7 | 31.3 |
| MX-5 Cup ND2, 2026 IMSA rules | 67.7 | 30.4 | 27.9 |
| Daytona DMAX race kart | 42.4 | 37.4 | 16.9 |
| Ford Escort RS1800 | 45.1 | 19.6 | 21.9 |
| Mitsubishi Lancer Evolution VI | 42.1 | 20.4 | 22.2 |
| Porsche 911 GT3 Cup | 54.2 | 22.5 | 25.6 |
| Peugeot 205 GTI 1.9 | 48.6 | 17.1 | 19.4 |
| Mini Cooper S 1275 | 50.3 | 18.0 | 21.8 |
| Ford Mustang GT | 37.5 | 21.3 | 22.2 |
| MX-5 NA 1.6 (drives like the ND) | 54.7 | 42.8 | 37.2 |
| MX-5 NB 1.8 (drives like the ND) | 56.0 | 42.8 | 37.2 |
| MX-5 NC 2.0 (drives like the ND) | 60.5 | 42.6 | 35.9 |
| MX-5 ND2 road car, Club 6MT soft top | 60.9 | 43.1 | 36.4 |
| Nissan Silvia S15 | 47.1 | 22.5 | 25.1 |
| Hill climb single-seater | 46.7 | 43.0 | 23.4 |
| Sodi SR5 hire kart | 44.2 | 40.3 | 19.1 |

### Braking to a stop

From 60 mph, or the speed shown if the car is slower. Full: pedal on the floor. Best: the pedal position that stops shortest.

| Car | From mph | Full pedal, m | Best, m | Best pedal |
|---|---|---|---|---|
| Caterham Seven 420R | 60 | 32.0 | 31.7 | 0.75 |
| MX-5 Cup ND2, 2026 IMSA rules | 60 | 34.3 | 31.0 | 0.75 |
| Daytona DMAX race kart | 60 | 56.6 | 56.6 | 1.00 |
| Ford Escort RS1800 | 60 | 35.4 | 35.4 | 1.00 |
| Mitsubishi Lancer Evolution VI | 60 | 34.4 | 34.4 | 1.00 |
| Porsche 911 GT3 Cup | 60 | 30.0 | 29.8 | 0.95 |
| Peugeot 205 GTI 1.9 | 60 | 38.3 | 38.3 | 1.00 |
| Mini Cooper S 1275 | 60 | 37.2 | 35.8 | 0.70 |
| Ford Mustang GT | 60 | 34.6 | 34.6 | 1.00 |
| MX-5 NA 1.6 (drives like the ND) | 60 | 34.4 | 34.4 | 1.00 |
| MX-5 NB 1.8 (drives like the ND) | 60 | 34.4 | 34.4 | 1.00 |
| MX-5 NC 2.0 (drives like the ND) | 60 | 34.1 | 34.1 | 1.00 |
| MX-5 ND2 road car, Club 6MT soft top | 60 | 34.1 | 34.1 | 1.00 |
| Nissan Silvia S15 | 60 | 33.9 | 33.9 | 1.00 |
| Hill climb single-seater | 60 | 22.3 | 22.3 | 1.00 |
| Sodi SR5 hire kart | 46 | 38.6 | 38.6 | 1.00 |

### Acceleration, cars

Best of several launches, no rollout unless said.

| Car | 0–60 mph, s | 0–100 mph, s | 0–60 with rollout, s | Quarter mile with rollout, s | Trap mph | Top speed mph |
|---|---|---|---|---|---|---|
| Caterham Seven 420R | 4.46 | 10.57 | 3.98 | 12.59 | 109.5 | 135.4 |
| MX-5 Cup ND2, 2026 IMSA rules | 6.64 | 15.08 | 6.23 | 14.63 | 99.1 | 142.6 |
| Ford Escort RS1800 | 4.65 | 11.12 | 4.31 | 12.85 | 108.0 | 114.9 |
| Mitsubishi Lancer Evolution VI | 4.76 | 11.64 | 4.46 | 12.91 | 105.7 | 151.4 |
| Porsche 911 GT3 Cup | 2.98 | 6.30 | 2.69 | 10.58 | 130.3 | 176.3 |
| Peugeot 205 GTI 1.9 | 7.01 | 19.24 | 6.64 | 15.20 | 90.3 | 129.4 |
| Mini Cooper S 1275 | 9.12 | – | 8.76 | 16.74 | 79.6 | 97.6 |
| Ford Mustang GT | 6.16 | 11.22 | 5.75 | 13.58 | 115.3 | 179.7 |
| MX-5 NA 1.6 (drives like the ND) | 6.39 | 15.63 | 5.91 | 14.34 | 96.6 | 139.6 |
| MX-5 NB 1.8 (drives like the ND) | 6.39 | 15.62 | 5.91 | 14.34 | 96.6 | 139.8 |
| MX-5 NC 2.0 (drives like the ND) | 6.29 | 15.65 | 5.95 | 14.34 | 96.1 | 140.2 |
| MX-5 ND2 road car, Club 6MT soft top | 6.29 | 15.65 | 5.95 | 14.34 | 96.1 | 140.3 |
| Nissan Silvia S15 | 5.84 | 13.52 | 5.49 | 14.08 | 102.9 | 162.1 |
| Hill climb single-seater | 3.77 | 5.54 | 3.50 | 10.06 | 160.6 | 179.9 |

### Acceleration, karts

| Car | 0–30 mph, s | 0–45 mph, s | Top speed mph |
|---|---|---|---|
| Daytona DMAX race kart | 6.80 | 9.83 | 70.3 |
| Sodi SR5 hire kart | 9.20 | 17.68 | 51.5 |

### Coast down in neutral

From 100 km/h (less for slow cars) to half that speed.

| Car | From km/h | Time, s | Distance, m |
|---|---|---|---|
| Caterham Seven 420R | 100 | 31.6 | 621 |
| MX-5 Cup ND2, 2026 IMSA rules | 100 | 51.9 | 1035 |
| Daytona DMAX race kart | 91 | 17.6 | 314 |
| Ford Escort RS1800 | 100 | 44.0 | 874 |
| Mitsubishi Lancer Evolution VI | 100 | 55.8 | 1116 |
| Porsche 911 GT3 Cup | 100 | 46.5 | 924 |
| Peugeot 205 GTI 1.9 | 100 | 48.8 | 972 |
| Mini Cooper S 1275 | 100 | 36.3 | 717 |
| Ford Mustang GT | 100 | 60.8 | 1221 |
| MX-5 NA 1.6 (drives like the ND) | 100 | 52.3 | 1044 |
| MX-5 NB 1.8 (drives like the ND) | 100 | 52.3 | 1044 |
| MX-5 NC 2.0 (drives like the ND) | 100 | 52.1 | 1039 |
| MX-5 ND2 road car, Club 6MT soft top | 100 | 52.1 | 1039 |
| Nissan Silvia S15 | 100 | 58.2 | 1166 |
| Hill climb single-seater | 100 | 22.2 | 434 |
| Sodi SR5 hire kart | 66 | 20.1 | 265 |

### Step steer

The wheel turned in 0.1 s to the angle for 0.4 g, at 60 mph (karts 29 mph).

| Car | Reached g | Steering wheel ° | 90 % of turn after, s | Overshoot % | Roll ° |
|---|---|---|---|---|---|
| Caterham Seven 420R | 0.40 | 12.2 | 0.26 | 0 | 2.07 |
| MX-5 Cup ND2, 2026 IMSA rules | 0.40 | 16.3 | 0.23 | 3 | 0.97 |
| Daytona DMAX race kart | 0.40 | 6.4 | 0.06 | 1 | 0.17 |
| Ford Escort RS1800 | 0.40 | 12.4 | 0.27 | 0 | 1.42 |
| Mitsubishi Lancer Evolution VI | 0.40 | 16.5 | 0.25 | 4 | 1.60 |
| Porsche 911 GT3 Cup | 0.40 | 12.0 | 0.33 | 0 | 0.60 |
| Peugeot 205 GTI 1.9 | 0.40 | 18.3 | 0.23 | 3 | 2.13 |
| Mini Cooper S 1275 | 0.40 | 13.8 | 0.18 | 6 | 2.07 |
| Ford Mustang GT | 0.40 | 20.5 | 0.28 | 4 | 1.77 |
| MX-5 NA 1.6 (drives like the ND) | 0.40 | 18.1 | 0.19 | 8 | 2.90 |
| MX-5 NB 1.8 (drives like the ND) | 0.40 | 18.1 | 0.19 | 7 | 2.88 |
| MX-5 NC 2.0 (drives like the ND) | 0.40 | 18.3 | 0.18 | 7 | 2.65 |
| MX-5 ND2 road car, Club 6MT soft top | 0.40 | 18.3 | 0.18 | 7 | 2.64 |
| Nissan Silvia S15 | 0.40 | 16.6 | 0.27 | 1 | 1.73 |
| Hill climb single-seater | 0.40 | 10.0 | 0.13 | 1 | 0.21 |
| Sodi SR5 hire kart | 0.40 | 6.3 | 0.06 | 0 | 0.19 |

### Slow sine steer

The same angle, side to side at 0.2 Hz.

| Car | Cornering g | Car behind the wheel, ms | Peak wheel torque, Nm |
|---|---|---|---|
| Caterham Seven 420R | 0.40 | 112 | 3.0 |
| MX-5 Cup ND2, 2026 IMSA rules | 0.40 | 93 | 8.3 |
| Daytona DMAX race kart | 0.39 | 16 | 8.2 |
| Ford Escort RS1800 | 0.40 | 118 | 6.0 |
| Mitsubishi Lancer Evolution VI | 0.39 | 95 | 11.3 |
| Porsche 911 GT3 Cup | 0.39 | 140 | 6.0 |
| Peugeot 205 GTI 1.9 | 0.40 | 97 | 4.8 |
| Mini Cooper S 1275 | 0.41 | 83 | 3.6 |
| Ford Mustang GT | 0.39 | 112 | 10.8 |
| MX-5 NA 1.6 (drives like the ND) | 0.40 | 65 | 8.7 |
| MX-5 NB 1.8 (drives like the ND) | 0.40 | 65 | 8.6 |
| MX-5 NC 2.0 (drives like the ND) | 0.40 | 64 | 8.5 |
| MX-5 ND2 road car, Club 6MT soft top | 0.40 | 65 | 8.5 |
| Nissan Silvia S15 | 0.40 | 118 | 8.1 |
| Hill climb single-seater | 0.40 | 57 | 3.2 |
| Sodi SR5 hire kart | 0.40 | 17 | 7.6 |

### Kerb strike

50 mm kerb under the left wheels at 67 mph (karts 29 mph). The size of the peak rests on estimated tyre stiffness: about 15 % either way (package 2.3). Karts have no wheel mass or tyre spring in the model, so theirs are not to be trusted.

| Car | Peak load, front left, kN | × standing load | Off the ground, ms | Peak roll ° | Turned off line ° |
|---|---|---|---|---|---|
| Caterham Seven 420R | 9.3 | 6.3 | 83 | 1.1 | 0.3 |
| MX-5 Cup ND2, 2026 IMSA rules | 13.6 | 4.8 | 48 | 0.6 | 0.0 |
| Daytona DMAX race kart | 9.2 | 20.7 | 218 | 4.2 | 1.3 |
| Ford Escort RS1800 | 12.7 | 4.7 | 53 | 0.9 | 0.1 |
| Mitsubishi Lancer Evolution VI | 15.1 | 3.6 | 35 | 0.4 | 0.1 |
| Porsche 911 GT3 Cup | 15.0 | 5.6 | 40 | 0.6 | 0.1 |
| Peugeot 205 GTI 1.9 | 12.5 | 4.5 | 53 | 0.7 | 0.1 |
| Mini Cooper S 1275 | 10.3 | 5.0 | 57 | 0.9 | 0.2 |
| Ford Mustang GT | 16.8 | 3.6 | 35 | 0.4 | 0.1 |
| MX-5 NA 1.6 (drives like the ND) | 13.3 | 4.7 | 56 | 0.8 | 0.0 |
| MX-5 NB 1.8 (drives like the ND) | 13.4 | 4.7 | 56 | 0.8 | 0.0 |
| MX-5 NC 2.0 (drives like the ND) | 13.4 | 4.7 | 57 | 0.8 | 0.0 |
| MX-5 ND2 road car, Club 6MT soft top | 13.4 | 4.7 | 57 | 0.8 | 0.0 |
| Nissan Silvia S15 | 13.9 | 4.0 | 41 | 0.5 | 0.1 |
| Hill climb single-seater | 8.0 | 5.1 | 35 | 0.6 | 0.1 |
| Sodi SR5 hire kart | 9.8 | 19.7 | 203 | 3.8 | 1.4 |

### 3 laps by the computer driver

Cars on `track/geometry/uk_brands_hatch.csv`, karts on `track/geometry/kt_daytona_mk.csv`, from a standing start, driver pace 0.9. Not lap records.

| Car | Lap 1, s | Lap 2, s | Lap 3, s |
|---|---|---|---|
| Caterham Seven 420R | 113.99 | 108.72 | 108.72 |
| MX-5 Cup ND2, 2026 IMSA rules | 119.67 | 113.60 | 113.60 |
| Daytona DMAX race kart | 71.96 | 66.56 | 66.56 |
| Ford Escort RS1800 | 118.11 | 112.51 | 112.51 |
| Mitsubishi Lancer Evolution VI | 121.89 | 117.00 | 117.00 |
| Porsche 911 GT3 Cup | 104.57 | 100.32 | 100.32 |
| Peugeot 205 GTI 1.9 | 127.64 | 121.35 | 121.35 |
| Mini Cooper S 1275 | 134.28 | 127.28 | 127.29 |
| Ford Mustang GT | 120.59 | 115.30 | 115.30 |
| MX-5 NA 1.6 (drives like the ND) | 125.41 | 119.45 | 119.45 |
| MX-5 NB 1.8 (drives like the ND) | 125.41 | 119.46 | 119.46 |
| MX-5 NC 2.0 (drives like the ND) | 125.34 | 119.38 | 119.37 |
| MX-5 ND2 road car, Club 6MT soft top | 125.34 | 119.38 | 119.37 |
| Nissan Silvia S15 | 123.46 | 117.79 | 117.79 |
| Hill climb single-seater | 80.89 | 75.71 | 75.72 |
| Sodi SR5 hire kart | 84.81 | 78.88 | 78.88 |

### Fingerprints

A short code of each run. The same code means the physics did exactly the same thing (the test for package 2.2).

| Car | acceleration | skidpad | braking | step steer | sine steer | kerb | camber sweep | braking in a turn | coast down | laps |
|---|---|---|---|---|---|---|---|---|---|---|
| Caterham Seven 420R | 4999c027 | 522e9872 | 999a1c68 | a73339f9 | 1f3fd929 | 758c76d0 | 474be17a | 5bb3a819 | 611fb223 | fabfe784 |
| MX-5 Cup ND2, 2026 IMSA rules | 59e864d2 | f8fb5f0d | e03d172e | 0dd3b311 | df455bc8 | 52ad6854 | 0b76ecaa | 7dc775e1 | 3831ea3e | 2a3fb067 |
| Daytona DMAX race kart | 91197f9b | d203b58e | 321a4013 | 75ea9a01 | f0d90bde | ab28c3e3 | 5769ead6 | ebd3ea50 | 884be57f | 6920cc8a |
| Ford Escort RS1800 | 07d40cd2 | 31f91e3d | d55ed5b6 | 0d3fc6b2 | 727f0920 | 9a9b190f | b848ee25 | 6cb1456f | 418aa356 | 61bf3817 |
| Mitsubishi Lancer Evolution VI | 3ab6fd8b | 811224b9 | 4cf3f93a | 1e5e9baf | 3a20d152 | e7dc1653 | 1e59b465 | 1e22d719 | 7bb80b93 | 3f50ebca |
| Porsche 911 GT3 Cup | 8d49d146 | 4ea11e1a | 5c4a66d2 | 90a8fb3c | 38753aaf | 032142cb | c5a822ce | f418df17 | c16b14e4 | 3d8216c8 |
| Peugeot 205 GTI 1.9 | c599a0a0 | 328a29c4 | 5022da74 | 36bb25a1 | a61fe4a9 | 3f45e587 | f0d698cc | 65bda5ff | 2a616de5 | fbd293ab |
| Mini Cooper S 1275 | 8e350b89 | 2925d8c1 | 1b7ecd6f | 119ccf95 | ec774678 | bf91b6e8 | 3fd0ba49 | 0cf555db | 2a582e78 | 2e54d60c |
| Ford Mustang GT | 2c273183 | dce8f0b0 | 0cd7858e | 669f459a | e4e25006 | 190aae5d | 6891159d | cd00c9a5 | 294766c0 | 80197c38 |
| MX-5 NA 1.6 (drives like the ND) | 8f874ef8 | c0d6cdcc | 33b58552 | 0b7b74b2 | f2543bce | fac00c29 | 0373eec5 | b7550bb2 | 2f0f5d38 | 6572516e |
| MX-5 NB 1.8 (drives like the ND) | 59a8c19b | c23f096f | e87879b3 | 619ac994 | 49c53b10 | 19ea1ea2 | d5670536 | 8939f809 | 84fe654c | 00f76c04 |
| MX-5 NC 2.0 (drives like the ND) | a2f949f6 | 0c091b1b | feb23477 | f2f5f9e6 | 88bd7a9d | 29275c85 | b668b4a9 | fd1294cb | 8a1ef7ca | 4c7339bd |
| MX-5 ND2 road car, Club 6MT soft top | b5c52b2c | d3480072 | 411e190d | e1289aca | c2ae1379 | f436f1cb | 72b1cabf | 0642ad14 | 455aa504 | 4f537b0c |
| Nissan Silvia S15 | 69b18eb4 | a5cb0b42 | 67749c8b | 89260c65 | afd5d7ce | cc79b5cb | 0accd69a | ffd7d692 | 77d84e97 | 0d5c886e |
| Hill climb single-seater | 69715b35 | 22cd45e4 | a1b9075d | 01729616 | c1c7b717 | fea48bba | af850d84 | ad9fe783 | 764d8d79 | d4926830 |
| Sodi SR5 hire kart | d3818458 | 49b3fae0 | 2329b9d4 | 490f512e | 8643d77a | 9941701b | 7686bba7 | da96ec83 | e5f2ba7a | 65d9aacb |
<!-- bench:end -->
