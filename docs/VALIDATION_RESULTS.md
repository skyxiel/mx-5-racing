# Validation results

The game's cars against real figures (directive section 14). The tables at the end are written by the measuring bench (roadmap package 2.1):

```
dotnet run -c Release --project tools/Mx5.Sim.Runner -- bench --write
```

It takes about a minute and a half on a four-core cloud machine, and the same build gives the same tables every time. Run it before and after every physics package.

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
| Road car ride frequency 0.95/0.94 Hz | May be too soft |
| SR5 power | Venue page says 10 hp, the game has 9 hp (package 5.1) |
| Kart lap times against the SR5 record of 71.6 s (RR-333) | The circuit has its measured length since ADR-342 (1129 m). The comparison belongs to package 5.3, and the karts are not fitted to it |
| Loads on slopes, banking, crests and dips | Agree with hand calculations within 0.15 % (TEST_RESULTS) |
| Cup 0 to 60 mph against a separate point-mass calculation | Within 5 % |

<!-- bench:begin (written by `Mx5.Sim.Runner bench --write`; do not edit by hand) -->
## Measured by the bench

Physics version 3. Every car as it comes, on a flat, dry reference surface, by the same test drivers. Settings and targets: `config/sim/bench.json`.

### Against published figures

| Car | Quantity | Target | Game | Difference | Source | Fitted |
|---|---|---|---|---|---|---|
| MX-5 ND2 road car, Club 6MT soft top | Cornering | 0.95 g | 0.95 g | inside | RR-059 | **Yes** |
| MX-5 ND2 road car, Club 6MT soft top | 60 to 0 mph | 34.1 m | 34.0 m | inside | RR-059 | **Yes** |
| MX-5 ND2 road car, Club 6MT soft top | 0 to 60 mph, rollout | 5.40 to 5.90 s | 5.94 s | +1 % | RR-059, RR-060 | No |
| MX-5 ND2 road car, Club 6MT soft top | Quarter mile, rollout | 14.20 to 14.50 s | 14.33 s | inside | RR-059, RR-060 | No |
| MX-5 ND2 road car, Club 6MT soft top | Quarter mile speed | 94.1 to 97.0 mph | 96.2 mph | inside | RR-059, RR-060 | No |
| MX-5 Cup ND2, 2026 IMSA rules | Top speed | at most 146.0 mph | 142.6 mph | inside | RR-064 (in a draft) | No |
| Sodi SR5 hire kart | Top speed | 50.0 mph | 51.5 mph | +3 % | RR-330 | **Yes** |
| Daytona DMAX race kart | Top speed | 70.0 mph | 70.3 mph | inside | RR-331 | **Yes** |

### Cornering (100 ft radius circle)

Slow: speed raised very gently, the limit as published tests find it. Quick: the ramp that also gives understeer and wheel torque.

| Car | Slow g | Quick g | Understeer °/g | Wheel torque at 0.4 g, Nm |
|---|---|---|---|---|
| Caterham Seven 420R | 1.111 | 1.097 | 0.02 | 3.2 |
| MX-5 Cup ND2, 2026 IMSA rules | 1.062 | 1.039 | 0.29 | 8.6 |
| Daytona DMAX race kart | 1.792 | 1.787 | -0.63 | 9.4 |
| Ford Escort RS1800 | 0.998 | 0.982 | 0.17 | 6.6 |
| Mitsubishi Lancer Evolution VI | 0.943 | 0.897 | 0.22 | 11.7 |
| Porsche 911 GT3 Cup | 1.123 | 1.101 | -0.18 | 6.3 |
| Peugeot 205 GTI 1.9 | 0.973 | 0.895 | 0.11 | 4.9 |
| Mini Cooper S 1275 | 0.948 | 0.879 | 0.39 | 3.6 |
| Ford Mustang GT | 0.893 | 0.865 | 0.30 | 11.4 |
| MX-5 ND2 road car, Club 6MT soft top | 0.949 | 0.877 | 0.28 | 8.8 |
| Nissan Silvia S15 | 0.929 | 0.876 | 0.36 | 8.5 |
| Hill climb single-seater | 1.660 | 1.646 | -0.12 | 3.2 |
| Sodi SR5 hire kart | 1.153 | 1.124 | -0.41 | 8.5 |

### Camber sweep (cornering limit, all four wheels)

Equal columns mean camber has no effect in the physics (roadmap package 2.4).

| Car | 0°, g | -2°, g | -4°, g | -6°, g |
|---|---|---|---|---|
| Caterham Seven 420R | 1.110 | 1.110 | 1.110 | 1.110 |
| MX-5 Cup ND2, 2026 IMSA rules | 1.061 | 1.061 | 1.061 | 1.061 |
| Daytona DMAX race kart | 1.792 | 1.792 | 1.792 | 1.792 |
| Ford Escort RS1800 | 0.998 | 0.998 | 0.998 | 0.998 |
| Mitsubishi Lancer Evolution VI | 0.941 | 0.941 | 0.941 | 0.941 |
| Porsche 911 GT3 Cup | 1.122 | 1.122 | 1.122 | 1.122 |
| Peugeot 205 GTI 1.9 | 0.966 | 0.966 | 0.966 | 0.966 |
| Mini Cooper S 1275 | 0.945 | 0.945 | 0.945 | 0.945 |
| Ford Mustang GT | 0.893 | 0.893 | 0.893 | 0.893 |
| MX-5 ND2 road car, Club 6MT soft top | 0.949 | 0.949 | 0.949 | 0.949 |
| Nissan Silvia S15 | 0.926 | 0.926 | 0.926 | 0.926 |
| Hill climb single-seater | 1.660 | 1.660 | 1.660 | 1.660 |
| Sodi SR5 hire kart | 1.151 | 1.151 | 1.151 | 1.151 |

### Braking to a stop

From 60 mph, or the speed shown if the car is slower. Full: pedal on the floor. Best: the pedal position that stops shortest.

| Car | From mph | Full pedal, m | Best, m | Best pedal |
|---|---|---|---|---|
| Caterham Seven 420R | 60 | 32.0 | 31.7 | 0.75 |
| MX-5 Cup ND2, 2026 IMSA rules | 60 | 34.0 | 31.1 | 0.75 |
| Daytona DMAX race kart | 60 | 56.6 | 56.6 | 1.00 |
| Ford Escort RS1800 | 60 | 35.5 | 35.5 | 1.00 |
| Mitsubishi Lancer Evolution VI | 60 | 34.4 | 34.4 | 1.00 |
| Porsche 911 GT3 Cup | 60 | 30.0 | 29.9 | 0.95 |
| Peugeot 205 GTI 1.9 | 60 | 38.2 | 38.2 | 1.00 |
| Mini Cooper S 1275 | 60 | 37.1 | 35.8 | 0.70 |
| Ford Mustang GT | 60 | 34.7 | 34.7 | 1.00 |
| MX-5 ND2 road car, Club 6MT soft top | 60 | 34.0 | 34.0 | 1.00 |
| Nissan Silvia S15 | 60 | 33.9 | 33.9 | 1.00 |
| Hill climb single-seater | 60 | 22.3 | 22.3 | 1.00 |
| Sodi SR5 hire kart | 46 | 38.6 | 38.6 | 1.00 |

### Acceleration, cars

Best of several launches, no rollout unless said.

| Car | 0–60 mph, s | 0–100 mph, s | 0–60 with rollout, s | Quarter mile with rollout, s | Trap mph | Top speed mph |
|---|---|---|---|---|---|---|
| Caterham Seven 420R | 4.12 | 10.24 | 3.81 | 12.44 | 109.6 | 135.4 |
| MX-5 Cup ND2, 2026 IMSA rules | 6.64 | 15.08 | 6.23 | 14.63 | 99.1 | 142.6 |
| Ford Escort RS1800 | 4.46 | 10.94 | 4.13 | 12.71 | 108.1 | 114.9 |
| Mitsubishi Lancer Evolution VI | 4.76 | 11.64 | 4.46 | 12.91 | 105.7 | 151.4 |
| Porsche 911 GT3 Cup | 2.98 | 6.30 | 2.69 | 10.58 | 130.3 | 176.3 |
| Peugeot 205 GTI 1.9 | 7.03 | 19.26 | 6.66 | 15.22 | 90.3 | 129.4 |
| Mini Cooper S 1275 | 9.13 | – | 8.76 | 16.75 | 79.6 | 97.6 |
| Ford Mustang GT | 6.14 | 11.20 | 5.72 | 13.57 | 115.3 | 179.7 |
| MX-5 ND2 road car, Club 6MT soft top | 6.29 | 15.61 | 5.94 | 14.33 | 96.2 | 140.3 |
| Nissan Silvia S15 | 5.82 | 13.51 | 5.48 | 14.07 | 102.9 | 162.1 |
| Hill climb single-seater | 3.77 | 5.54 | 3.49 | 10.06 | 160.6 | 179.9 |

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
| MX-5 Cup ND2, 2026 IMSA rules | 100 | 51.8 | 1033 |
| Daytona DMAX race kart | 91 | 17.6 | 314 |
| Ford Escort RS1800 | 100 | 44.0 | 874 |
| Mitsubishi Lancer Evolution VI | 100 | 55.8 | 1116 |
| Porsche 911 GT3 Cup | 100 | 46.5 | 924 |
| Peugeot 205 GTI 1.9 | 100 | 48.8 | 972 |
| Mini Cooper S 1275 | 100 | 36.3 | 717 |
| Ford Mustang GT | 100 | 60.8 | 1221 |
| MX-5 ND2 road car, Club 6MT soft top | 100 | 52.3 | 1043 |
| Nissan Silvia S15 | 100 | 58.2 | 1166 |
| Hill climb single-seater | 100 | 22.2 | 434 |
| Sodi SR5 hire kart | 66 | 20.1 | 265 |

### Step steer

The wheel turned in 0.1 s to the angle for 0.4 g, at 60 mph (karts 29 mph).

| Car | Reached g | Steering wheel ° | 90 % of turn after, s | Overshoot % | Roll ° |
|---|---|---|---|---|---|
| Caterham Seven 420R | 0.40 | 12.2 | 0.26 | 0 | 2.07 |
| MX-5 Cup ND2, 2026 IMSA rules | 0.40 | 15.6 | 0.25 | 2 | 1.04 |
| Daytona DMAX race kart | 0.40 | 6.4 | 0.06 | 1 | 0.17 |
| Ford Escort RS1800 | 0.40 | 12.4 | 0.27 | 0 | 1.43 |
| Mitsubishi Lancer Evolution VI | 0.40 | 16.5 | 0.25 | 4 | 1.61 |
| Porsche 911 GT3 Cup | 0.40 | 12.0 | 0.33 | 0 | 0.60 |
| Peugeot 205 GTI 1.9 | 0.40 | 18.3 | 0.23 | 3 | 2.13 |
| Mini Cooper S 1275 | 0.40 | 13.8 | 0.18 | 6 | 2.07 |
| Ford Mustang GT | 0.40 | 20.5 | 0.28 | 4 | 1.78 |
| MX-5 ND2 road car, Club 6MT soft top | 0.40 | 15.0 | 0.28 | 0 | 3.63 |
| Nissan Silvia S15 | 0.40 | 16.7 | 0.27 | 1 | 1.73 |
| Hill climb single-seater | 0.40 | 10.0 | 0.13 | 1 | 0.21 |
| Sodi SR5 hire kart | 0.40 | 6.3 | 0.06 | 0 | 0.19 |

### Slow sine steer

The same angle, side to side at 0.2 Hz.

| Car | Cornering g | Car behind the wheel, ms | Peak wheel torque, Nm |
|---|---|---|---|
| Caterham Seven 420R | 0.40 | 112 | 3.0 |
| MX-5 Cup ND2, 2026 IMSA rules | 0.40 | 108 | 8.3 |
| Daytona DMAX race kart | 0.39 | 16 | 8.2 |
| Ford Escort RS1800 | 0.40 | 118 | 6.0 |
| Mitsubishi Lancer Evolution VI | 0.39 | 95 | 11.3 |
| Porsche 911 GT3 Cup | 0.39 | 140 | 6.0 |
| Peugeot 205 GTI 1.9 | 0.40 | 96 | 4.8 |
| Mini Cooper S 1275 | 0.41 | 82 | 3.6 |
| Ford Mustang GT | 0.39 | 112 | 10.8 |
| MX-5 ND2 road car, Club 6MT soft top | 0.40 | 126 | 8.4 |
| Nissan Silvia S15 | 0.40 | 118 | 8.1 |
| Hill climb single-seater | 0.40 | 57 | 3.2 |
| Sodi SR5 hire kart | 0.40 | 17 | 7.6 |

### Kerb strike

50 mm kerb under the left wheels at 67 mph (karts 29 mph). The size of the peak rests on estimated tyre stiffness: about 15 % either way (package 2.3). Karts have no wheel mass or tyre spring in the model, so theirs are not to be trusted.

| Car | Peak load, front left, kN | × standing load | Off the ground, ms | Peak roll ° | Turned off line ° |
|---|---|---|---|---|---|
| Caterham Seven 420R | 9.3 | 6.4 | 82 | 1.1 | 0.3 |
| MX-5 Cup ND2, 2026 IMSA rules | 13.6 | 4.8 | 47 | 0.6 | 0.1 |
| Daytona DMAX race kart | 9.2 | 20.7 | 218 | 4.2 | 1.3 |
| Ford Escort RS1800 | 12.7 | 4.7 | 52 | 0.9 | 0.1 |
| Mitsubishi Lancer Evolution VI | 15.1 | 3.6 | 35 | 0.4 | 0.1 |
| Porsche 911 GT3 Cup | 15.0 | 5.6 | 40 | 0.6 | 0.1 |
| Peugeot 205 GTI 1.9 | 12.5 | 4.5 | 53 | 0.7 | 0.1 |
| Mini Cooper S 1275 | 10.3 | 5.0 | 57 | 0.9 | 0.2 |
| Ford Mustang GT | 16.8 | 3.6 | 35 | 0.4 | 0.1 |
| MX-5 ND2 road car, Club 6MT soft top | 13.4 | 4.7 | 57 | 0.9 | 0.1 |
| Nissan Silvia S15 | 13.9 | 4.0 | 41 | 0.5 | 0.1 |
| Hill climb single-seater | 8.0 | 5.1 | 35 | 0.6 | 0.1 |
| Sodi SR5 hire kart | 9.8 | 19.7 | 203 | 3.8 | 1.4 |

### 3 laps by the computer driver

Cars on `track/geometry/uk_brands_hatch.csv`, karts on `track/geometry/kt_daytona_mk.csv`, from a standing start, driver pace 0.9. Not lap records.

| Car | Lap 1, s | Lap 2, s | Lap 3, s |
|---|---|---|---|
| Caterham Seven 420R | 114.00 | 108.74 | 108.74 |
| MX-5 Cup ND2, 2026 IMSA rules | 120.36 | 114.30 | 114.30 |
| Daytona DMAX race kart | 71.96 | 66.56 | 66.56 |
| Ford Escort RS1800 | 118.12 | 112.52 | 112.51 |
| Mitsubishi Lancer Evolution VI | 121.90 | 117.00 | 117.00 |
| Porsche 911 GT3 Cup | 104.57 | 100.32 | 100.32 |
| Peugeot 205 GTI 1.9 | 127.65 | 121.38 | 121.38 |
| Mini Cooper S 1275 | 134.29 | 127.28 | 127.27 |
| Ford Mustang GT | 120.58 | 115.30 | 115.30 |
| MX-5 ND2 road car, Club 6MT soft top | 125.98 | 120.02 | 120.02 |
| Nissan Silvia S15 | 123.45 | 117.79 | 117.79 |
| Hill climb single-seater | 80.94 | 75.64 | 75.75 |
| Sodi SR5 hire kart | 84.81 | 78.88 | 78.88 |

### Fingerprints

A short code of each run. The same code means the physics did exactly the same thing (the test for package 2.2).

| Car | acceleration | skidpad | braking | step steer | sine steer | kerb | camber sweep | coast down | laps |
|---|---|---|---|---|---|---|---|---|---|
| Caterham Seven 420R | 31fb5e48 | e17b9702 | 741f20c1 | 04945478 | d88b5954 | a05511ec | de799b15 | 4bc34c87 | 4ed4912b |
| MX-5 Cup ND2, 2026 IMSA rules | 64109d84 | 5d0e1813 | f7e3245d | 4ddb75ba | 71c1d574 | f5c0fdd3 | 86480064 | 7f8d2528 | d886ade5 |
| Daytona DMAX race kart | 91197f9b | d203b58e | 321a4013 | 75ea9a01 | f0d90bde | ab28c3e3 | 5769ead6 | 884be57f | 6920cc8a |
| Ford Escort RS1800 | a56e04f0 | 1dc9e3e9 | 7869b1e6 | b6238904 | 3137a4ea | a669f987 | 8daa59e6 | 257cc09c | 93c75128 |
| Mitsubishi Lancer Evolution VI | 6f4ce098 | 61bf94f9 | 57319c09 | 9761b0af | 050d29fd | 8163dab0 | 7c4c702e | 4364630a | d341e672 |
| Porsche 911 GT3 Cup | cd08067a | e8af756e | ee42fd1e | 686812db | dff4493d | cfdf07ba | 749c62b0 | 32b74d8c | fea1afd9 |
| Peugeot 205 GTI 1.9 | f5637696 | 97d3ba68 | 6754ae07 | 75dbc6ee | 14a4d1e5 | cee33dfa | ffb7cbc1 | 0693b0af | fe51ec06 |
| Mini Cooper S 1275 | ce5c5576 | 57482acb | 5763f3bc | 4cca042b | 45f1c5e2 | c2291b66 | 18a5a5f6 | 3f9e0183 | 00de873a |
| Ford Mustang GT | 2991887b | 0fb79763 | 3ac4bbd6 | 758f9d4d | bff89ade | c41fc019 | fe2c9613 | 3bd918db | b83fb563 |
| MX-5 ND2 road car, Club 6MT soft top | 0bd639a2 | 9fad4924 | 59c3c62a | 17b53f2b | 66eec37a | 6c3eb3a1 | 07ef3328 | 2d3d382b | 5990e3cf |
| Nissan Silvia S15 | 9a5804ba | 44bbbc8a | 31096504 | e81311b9 | 5ee35138 | 8c5fa340 | aca5d78c | 7bf3c5e7 | ed4b2a5a |
| Hill climb single-seater | c9ce0357 | d8140a79 | 687f0d62 | 70787b8f | 93842bd0 | 2ce8697a | 6d87e10f | cfb54b7a | f2543148 |
| Sodi SR5 hire kart | d3818458 | 49b3fae0 | 2329b9d4 | 490f512e | 8643d77a | 9941701b | 7686bba7 | e5f2ba7a | 65d9aacb |
<!-- bench:end -->
