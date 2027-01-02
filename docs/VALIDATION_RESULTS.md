# Validation results

The game's cars against real figures (directive section 14). Measured on version 0.3.3 (`344919e`) on 2027-01-02 with the physics test suite and a separate measuring program. Package 2.1 of the [roadmap](DEVELOPMENT_ROADMAP.md) turns this into one command.
Test history is in [TEST_RESULTS](TEST_RESULTS.md); sources are in [RESEARCH_REGISTER](RESEARCH_REGISTER.md).

**How to read it.** *Kind* says where the published value comes from: measured (an instrumented test), sourced (maker or rule book), estimated. *Fitted* means the game was adjusted to that figure, so agreement proves nothing. Confidence is in the published value.

## Road MX-5 ND2 Club, 6-speed manual

| Specification | Source | Target | Game | Difference | Confidence | Kind | Fitted |
|---|---|---|---|---|---|---|---|
| Cornering, 200 ft circle | RR-059 | 0.95 g | 0.951 g | 0 % | Medium | measured | **Yes** |
| 60 to 0 mph | RR-059 | 34.1 m | 34.14 m | 0 % | Medium | measured | **Yes** |
| 0 to 60 mph, one-foot rollout | RR-059, RR-060 | 5.4 to 5.9 s | 5.94 s | +1 % over the slowest | Medium | measured | No |
| Quarter mile, rollout | RR-059, RR-060 | 14.2 to 14.5 s | 14.31 s | inside | Medium | measured | No |
| Quarter mile speed | RR-059, RR-060 | 94.1 to 97.0 mph | 96.3 mph | inside | Medium | measured | No |
| Kerb weight | RR register | 1061 kg | 1061 kg | input | High | sourced | Input |
| Kerb-to-kerb turning circle | RR register | 9.39 m | not measured here | – | High | sourced | No |

The cornering figure depends on how it is measured. Driven slowly up to the limit the car holds 0.951 g. In the quicker ramp test used for understeer it reaches 0.879 g. Published tests use the slow method.

## MX-5 Cup 2026

| Specification | Source | Target | Game | Difference | Confidence | Kind | Fitted |
|---|---|---|---|---|---|---|---|
| Weight with driver | RR-001 | at least 1123 kg | 1123 kg | input | High | sourced | Input |
| Top speed | RR-064 | at most about 146 mph in a draft | 143.4 mph alone | consistent | Low | read from an onboard video | No |
| Cornering, 200 ft circle | none found | unknown | 1.054 g | – | – | – | Scaled from the road car |
| 60 to 0 mph | none found | unknown | 34.0 m | – | – | – | No |
| 0 to 60 mph | none found | unknown | 6.6 s, 6.2 s with rollout | – | – | – | No |

A Cup car without ABS stops in the same distance as the road car with it. Whether that is right is not known.

## Behaviour of both MX-5s, without published figures

| Quantity | Cup | Road | Comment |
|---|---|---|---|
| Understeer gradient | 0.33 °/g | 0.28 °/g | Mild understeer, the expected direction |
| Roll at 0.5 g | 0.9° | 4.0° | Plausible |
| Ride frequency front/rear | 1.85/2.00 Hz | 0.95/0.94 Hz | The road car may be too soft |
| 50 mm kerb at 67 mph, peak wheel load | 10.5 kN | 9.5 kN | **Not trustworthy**: no wheel mass, no tyre spring |
| Effect of −6° camber on cornering | none | none | **Wrong**: camber is not modelled |

## Karts

| Specification | Source | Target | Game | Difference | Confidence | Kind | Fitted |
|---|---|---|---|---|---|---|---|
| SR5 top speed | RR-330, venue | 50 mph | 51.5 mph | +3 % | High | sourced | Gearing chosen for it |
| DMAX top speed | RR-331, venue | 70 mph | 70.5 mph | +1 % | High | sourced | Gearing chosen for it |
| SR5 power | venue page, read 2027-01-02 | 10 hp | 9 hp | −10 % | High | sourced | Input out of date |
| SR5 lap, Daytona Milton Keynes | RR-333 | 71.6 s | 78.4 s (best computer lap) | +9 % | High for the time | measured | Grip raised towards it |
| DMAX lap, Daytona Milton Keynes | none found | unknown | 65.8 s | – | – | – | – |
| Circuit length | venue page | 1360 m | 1158 m | **−15 %** | Medium | sourced | No |

The lap comparison is not valid while the circuit's length is in doubt.

## Hand calculations

Load on slopes, banking, crests and dips agrees within 0.15 % (rows in TEST_RESULTS). Cup 0 to 60 mph agrees within 5 % with a separate point-mass calculation.

<!-- bench:begin (written by `Mx5.Sim.Runner bench --write`; do not edit by hand) -->
## Measured by the bench

Physics version 2. Every car as it comes, on a flat, dry reference surface, by the same test drivers. Settings and targets: `config/sim/bench.json`.

### Against published figures

| Car | Quantity | Target | Game | Difference | Source | Fitted |
|---|---|---|---|---|---|---|
| MX-5 ND2 road car, Club 6MT soft top | Cornering | 0.95 g | 0.95 g | inside | RR-059 | **Yes** |
| MX-5 ND2 road car, Club 6MT soft top | 60 to 0 mph | 34.1 m | 34.1 m | inside | RR-059 | **Yes** |
| MX-5 ND2 road car, Club 6MT soft top | 0 to 60 mph, rollout | 5.40 to 5.90 s | 5.93 s | +1 % | RR-059, RR-060 | No |
| MX-5 ND2 road car, Club 6MT soft top | Quarter mile, rollout | 14.20 to 14.50 s | 14.32 s | inside | RR-059, RR-060 | No |
| MX-5 ND2 road car, Club 6MT soft top | Quarter mile speed | 94.1 to 97.0 mph | 96.2 mph | inside | RR-059, RR-060 | No |
| MX-5 Cup ND2, 2026 IMSA rules | Top speed | at most 146.0 mph | 142.5 mph | inside | RR-064 (in a draft) | No |
| Sodi SR5 hire kart | Top speed | 50.0 mph | 51.5 mph | +3 % | RR-330 | **Yes** |
| Daytona DMAX race kart | Top speed | 70.0 mph | 70.3 mph | inside | RR-331 | **Yes** |

### Cornering (100 ft radius circle)

Slow: speed raised very gently, the limit as published tests find it. Quick: the ramp that also gives understeer and wheel torque.

| Car | Slow g | Quick g | Understeer °/g | Wheel torque at 0.4 g, Nm |
|---|---|---|---|---|
| Caterham Seven 420R | 1.119 | 1.111 | 0.01 | 3.2 |
| MX-5 Cup ND2, 2026 IMSA rules | 1.053 | 1.030 | 0.33 | 8.6 |
| Daytona DMAX race kart | 1.792 | 1.787 | -0.63 | 9.4 |
| Ford Escort RS1800 | 0.985 | 0.967 | 0.21 | 6.6 |
| Mitsubishi Lancer Evolution VI | 0.946 | 0.895 | 0.21 | 11.7 |
| Porsche 911 GT3 Cup | 1.132 | 1.111 | -0.22 | 6.3 |
| Peugeot 205 GTI 1.9 | 0.962 | 0.889 | 0.09 | 4.9 |
| Mini Cooper S 1275 | 0.913 | 0.878 | 0.41 | 3.7 |
| Ford Mustang GT | 0.885 | 0.857 | 0.35 | 11.4 |
| MX-5 ND2 road car, Club 6MT soft top | 0.951 | 0.879 | 0.28 | 8.8 |
| Nissan Silvia S15 | 0.922 | 0.869 | 0.39 | 8.5 |
| Hill climb single-seater | 1.658 | 1.643 | -0.12 | 3.2 |
| Sodi SR5 hire kart | 1.153 | 1.124 | -0.41 | 8.5 |

### Camber sweep (cornering limit, all four wheels)

Equal columns mean camber has no effect in the physics (roadmap package 2.4).

| Car | 0°, g | -2°, g | -4°, g | -6°, g |
|---|---|---|---|---|
| Caterham Seven 420R | 1.120 | 1.120 | 1.120 | 1.120 |
| MX-5 Cup ND2, 2026 IMSA rules | 1.052 | 1.052 | 1.052 | 1.052 |
| Daytona DMAX race kart | 1.792 | 1.792 | 1.792 | 1.792 |
| Ford Escort RS1800 | 0.985 | 0.985 | 0.985 | 0.985 |
| Mitsubishi Lancer Evolution VI | 0.945 | 0.945 | 0.945 | 0.945 |
| Porsche 911 GT3 Cup | 1.130 | 1.130 | 1.130 | 1.130 |
| Peugeot 205 GTI 1.9 | 0.946 | 0.946 | 0.946 | 0.946 |
| Mini Cooper S 1275 | 0.911 | 0.911 | 0.911 | 0.911 |
| Ford Mustang GT | 0.885 | 0.885 | 0.885 | 0.885 |
| MX-5 ND2 road car, Club 6MT soft top | 0.951 | 0.951 | 0.951 | 0.951 |
| Nissan Silvia S15 | 0.919 | 0.919 | 0.919 | 0.919 |
| Hill climb single-seater | 1.658 | 1.658 | 1.658 | 1.658 |
| Sodi SR5 hire kart | 1.151 | 1.151 | 1.151 | 1.151 |

### Braking to a stop

From 60 mph, or the speed shown if the car is slower. Full: pedal on the floor. Best: the pedal position that stops shortest.

| Car | From mph | Full pedal, m | Best, m | Best pedal |
|---|---|---|---|---|
| Caterham Seven 420R | 60 | 32.3 | 31.7 | 0.75 |
| MX-5 Cup ND2, 2026 IMSA rules | 60 | 34.0 | 31.4 | 0.75 |
| Daytona DMAX race kart | 60 | 56.6 | 56.6 | 1.00 |
| Ford Escort RS1800 | 60 | 35.4 | 35.4 | 1.00 |
| Mitsubishi Lancer Evolution VI | 60 | 34.5 | 34.5 | 1.00 |
| Porsche 911 GT3 Cup | 60 | 29.7 | 29.5 | 0.95 |
| Peugeot 205 GTI 1.9 | 60 | 37.9 | 37.5 | 0.70 |
| Mini Cooper S 1275 | 60 | 36.7 | 35.8 | 0.70 |
| Ford Mustang GT | 60 | 34.8 | 34.8 | 1.00 |
| MX-5 ND2 road car, Club 6MT soft top | 60 | 34.1 | 34.1 | 1.00 |
| Nissan Silvia S15 | 60 | 34.0 | 34.0 | 1.00 |
| Hill climb single-seater | 60 | 21.7 | 21.7 | 1.00 |
| Sodi SR5 hire kart | 46 | 38.6 | 38.6 | 1.00 |

### Acceleration, cars

Best of several launches, no rollout unless said.

| Car | 0–60 mph, s | 0–100 mph, s | 0–60 with rollout, s | Quarter mile with rollout, s | Trap mph | Top speed mph |
|---|---|---|---|---|---|---|
| Caterham Seven 420R | 4.12 | 10.25 | 3.82 | 12.45 | 109.6 | 135.4 |
| MX-5 Cup ND2, 2026 IMSA rules | 6.65 | 15.08 | 6.23 | 14.63 | 99.1 | 142.5 |
| Ford Escort RS1800 | 4.36 | 10.83 | 4.03 | 12.63 | 108.2 | 114.9 |
| Mitsubishi Lancer Evolution VI | 4.76 | 11.64 | 4.46 | 12.91 | 105.7 | 151.4 |
| Porsche 911 GT3 Cup | 2.90 | 6.22 | 2.62 | 10.52 | 130.3 | 176.3 |
| Peugeot 205 GTI 1.9 | 6.99 | 19.21 | 6.61 | 15.18 | 90.3 | 129.4 |
| Mini Cooper S 1275 | 9.11 | – | 8.75 | 16.74 | 79.6 | 97.6 |
| Ford Mustang GT | 6.09 | 11.16 | 5.67 | 13.54 | 115.3 | 179.7 |
| MX-5 ND2 road car, Club 6MT soft top | 6.28 | 15.59 | 5.93 | 14.32 | 96.2 | 140.3 |
| Nissan Silvia S15 | 5.77 | 13.45 | 5.43 | 14.01 | 102.9 | 162.1 |
| Hill climb single-seater | 3.73 | 5.50 | 3.45 | 10.03 | 160.3 | 179.9 |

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
| MX-5 Cup ND2, 2026 IMSA rules | 100 | 51.7 | 1031 |
| Daytona DMAX race kart | 91 | 17.6 | 314 |
| Ford Escort RS1800 | 100 | 44.0 | 874 |
| Mitsubishi Lancer Evolution VI | 100 | 55.8 | 1116 |
| Porsche 911 GT3 Cup | 100 | 46.5 | 923 |
| Peugeot 205 GTI 1.9 | 100 | 48.8 | 972 |
| Mini Cooper S 1275 | 100 | 36.3 | 717 |
| Ford Mustang GT | 100 | 60.8 | 1221 |
| MX-5 ND2 road car, Club 6MT soft top | 100 | 52.3 | 1043 |
| Nissan Silvia S15 | 100 | 58.2 | 1166 |
| Hill climb single-seater | 100 | 22.2 | 433 |
| Sodi SR5 hire kart | 66 | 20.1 | 265 |

### Step steer

The wheel turned in 0.1 s to the angle for 0.4 g, at 60 mph (karts 29 mph).

| Car | Reached g | Steering wheel ° | 90 % of turn after, s | Overshoot % | Roll ° |
|---|---|---|---|---|---|
| Caterham Seven 420R | 0.40 | 12.2 | 0.26 | 0 | 1.87 |
| MX-5 Cup ND2, 2026 IMSA rules | 0.40 | 15.8 | 0.24 | 3 | 0.80 |
| Daytona DMAX race kart | 0.40 | 6.4 | 0.06 | 1 | 0.17 |
| Ford Escort RS1800 | 0.40 | 12.5 | 0.26 | 1 | 1.09 |
| Mitsubishi Lancer Evolution VI | 0.40 | 16.5 | 0.25 | 4 | 1.28 |
| Porsche 911 GT3 Cup | 0.40 | 11.9 | 0.33 | 0 | 0.40 |
| Peugeot 205 GTI 1.9 | 0.40 | 18.2 | 0.23 | 3 | 1.84 |
| Mini Cooper S 1275 | 0.40 | 13.8 | 0.18 | 6 | 1.73 |
| Ford Mustang GT | 0.40 | 20.7 | 0.27 | 5 | 1.44 |
| MX-5 ND2 road car, Club 6MT soft top | 0.40 | 14.9 | 0.28 | 0 | 3.37 |
| Nissan Silvia S15 | 0.40 | 16.7 | 0.26 | 2 | 1.41 |
| Hill climb single-seater | 0.40 | 10.0 | 0.13 | 0 | 0.12 |
| Sodi SR5 hire kart | 0.40 | 6.3 | 0.06 | 0 | 0.19 |

### Slow sine steer

The same angle, side to side at 0.2 Hz.

| Car | Cornering g | Car behind the wheel, ms | Peak wheel torque, Nm |
|---|---|---|---|
| Caterham Seven 420R | 0.40 | 112 | 3.0 |
| MX-5 Cup ND2, 2026 IMSA rules | 0.40 | 107 | 8.4 |
| Daytona DMAX race kart | 0.39 | 16 | 8.2 |
| Ford Escort RS1800 | 0.40 | 116 | 6.0 |
| Mitsubishi Lancer Evolution VI | 0.39 | 95 | 11.3 |
| Porsche 911 GT3 Cup | 0.39 | 142 | 6.0 |
| Peugeot 205 GTI 1.9 | 0.40 | 97 | 4.8 |
| Mini Cooper S 1275 | 0.41 | 83 | 3.6 |
| Ford Mustang GT | 0.39 | 111 | 10.8 |
| MX-5 ND2 road car, Club 6MT soft top | 0.40 | 127 | 8.3 |
| Nissan Silvia S15 | 0.40 | 117 | 8.1 |
| Hill climb single-seater | 0.40 | 57 | 3.2 |
| Sodi SR5 hire kart | 0.40 | 17 | 7.6 |

### Kerb strike

50 mm kerb under the left wheels at 67 mph (karts 29 mph). Wheels have no mass and tyres no spring yet (package 2.3), so the loads are not to be trusted.

| Car | Peak load, front left, kN | × standing load | Off the ground, ms | Peak roll ° | Turned off line ° |
|---|---|---|---|---|---|
| Caterham Seven 420R | 11.9 | 8.2 | 5 | 0.9 | 0.3 |
| MX-5 Cup ND2, 2026 IMSA rules | 14.7 | 5.2 | 5 | 0.3 | 0.1 |
| Daytona DMAX race kart | 9.9 | 22.2 | 215 | 4.2 | 1.3 |
| Ford Escort RS1800 | 11.7 | 4.3 | 5 | 0.4 | 0.1 |
| Mitsubishi Lancer Evolution VI | 31.8 | 7.7 | 5 | 0.7 | 0.2 |
| Porsche 911 GT3 Cup | 26.7 | 10.1 | 5 | 0.8 | 0.5 |
| Peugeot 205 GTI 1.9 | 18.6 | 6.7 | 5 | 0.7 | 0.2 |
| Mini Cooper S 1275 | 16.4 | 8.0 | 5 | 0.8 | 0.3 |
| Ford Mustang GT | 32.9 | 7.1 | 5 | 0.6 | 0.2 |
| MX-5 ND2 road car, Club 6MT soft top | 15.1 | 5.3 | 5 | 0.7 | 0.2 |
| Nissan Silvia S15 | 26.4 | 7.5 | 5 | 0.7 | 0.2 |
| Hill climb single-seater | 26.7 | 17.1 | 138 | 1.3 | 0.7 |
| Sodi SR5 hire kart | 9.8 | 19.7 | 203 | 3.8 | 1.3 |

### 3 laps by the computer driver

Cars on `track/geometry/uk_brands_hatch.csv`, karts on `track/geometry/kt_daytona_mk.csv`, from a standing start, driver pace 0.9. Not lap records.

| Car | Lap 1, s | Lap 2, s | Lap 3, s |
|---|---|---|---|
| Caterham Seven 420R | 114.29 | 108.60 | 108.60 |
| MX-5 Cup ND2, 2026 IMSA rules | 120.36 | 114.31 | 114.31 |
| Daytona DMAX race kart | 72.69 | 67.18 | 67.18 |
| Ford Escort RS1800 | 117.96 | 112.42 | 112.42 |
| Mitsubishi Lancer Evolution VI | 121.86 | 117.00 | 117.00 |
| Porsche 911 GT3 Cup | 104.61 | 100.36 | 100.36 |
| Peugeot 205 GTI 1.9 | 127.92 | 121.75 | 121.76 |
| Mini Cooper S 1275 | 134.26 | 127.25 | 127.25 |
| Ford Mustang GT | 120.55 | 115.32 | 115.32 |
| MX-5 ND2 road car, Club 6MT soft top | 125.97 | 120.04 | 120.04 |
| Nissan Silvia S15 | 123.45 | 117.80 | 117.80 |
| Hill climb single-seater | 80.94 | 75.67 | 75.66 |
| Sodi SR5 hire kart | 85.53 | 79.53 | 79.52 |

### Fingerprints

A short code of each run. The same code means the physics did exactly the same thing (the test for package 2.2).

| Car | acceleration | skidpad | braking | step steer | sine steer | kerb | camber sweep | coast down | laps |
|---|---|---|---|---|---|---|---|---|---|
| Caterham Seven 420R | c22a58f9 | 9bacaac5 | f2ece8fe | d6c385b7 | 6094757d | 9c5f8ab4 | bf2e2041 | aca473c1 | 4cebfd00 |
| MX-5 Cup ND2, 2026 IMSA rules | bb975d1c | b0705c98 | 6fa92268 | 45b5fdc1 | ed6d39b5 | ad7c4df7 | 68192500 | 8eb7d678 | a0321e4c |
| Daytona DMAX race kart | 47b0dbc2 | 063fdc34 | 5a46c769 | a6bb54d5 | 4a812982 | 22d3ab55 | 2175914a | be7fa82b | a3bb224d |
| Ford Escort RS1800 | 9bd8c20f | 3809b580 | 41a86654 | f8b2e0ef | 26edbc80 | 650ce061 | 82f9af38 | 83be6d03 | 2014f307 |
| Mitsubishi Lancer Evolution VI | 6f8332db | 6a183bf5 | 8d0fda4c | 02827210 | 582b1540 | 526c4eb1 | 5095d8a7 | 4db7e6a7 | fe22a2ed |
| Porsche 911 GT3 Cup | 1c91ba20 | 98fbedcc | 2436b260 | 417ba9f7 | 1c02cb3e | a6f13244 | e2532677 | ffae332c | 982b45f4 |
| Peugeot 205 GTI 1.9 | 1f4d004c | 17753375 | e21347bd | 508a7a45 | 1a2c2b14 | ba8e10c8 | 8acf4370 | 8d8468a0 | e4e464d0 |
| Mini Cooper S 1275 | 77fe2cd5 | c913bc80 | da4fcb58 | 60bd1c4d | 10b30e97 | 7e9efd9f | 962bc4bd | ef9fe2bc | 94ca7812 |
| Ford Mustang GT | ddc40b13 | e9945f9e | 0e3da046 | 4201d0d6 | 1e8ecab0 | 3562feba | 223d9ce1 | 7f092efb | 8fd7f7ed |
| MX-5 ND2 road car, Club 6MT soft top | cd089926 | cb899b4d | 13cefd92 | de8072ac | 13f525a8 | a4673672 | 1aa3bb38 | 067bf225 | 0b1500e2 |
| Nissan Silvia S15 | ad4cddd4 | 6353a407 | 373cec8a | 4c321da3 | 956742c5 | fcbb48ef | 599d58f7 | 7f21cfc7 | 9b7c29df |
| Hill climb single-seater | c202fcba | 569c9ea9 | 6294c5c1 | 6e3bac2e | 2de81268 | f9c9415a | 29ad75a3 | 774080dd | 881895a9 |
| Sodi SR5 hire kart | e36e191f | bd17b0f3 | c2157be3 | 5408f161 | a924b862 | 36ca5356 | e433fd45 | a10521f8 | f894d4bd |
<!-- bench:end -->
