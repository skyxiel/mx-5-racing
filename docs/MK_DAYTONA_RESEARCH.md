# Daytona Milton Keynes: measured for the rebuild (roadmap package 4.1)

Research of 2027-01-02. Package 4.2 builds from this file. Register entries: RR-330 to RR-333 and RR-400 to RR-405.

**Tags:** VERIFIED (measured or read from the source, and checked a second way), PUBLISHED-INCOMPLETE (published, but partly), ESTIMATED (our figure, judged from evidence), ASSUMED (a choice with no evidence), UNKNOWN. Confidence is given as high, medium or low.

**Positions** are written as `s`, metres along the measured middle of the tarmac from our start line, in the driving direction. "Left" and "right" are as the driver sees them. Corner numbers T1 to T13 are this file's (section 4).

## 1. Length: build about 1,130 m

| Measure | Value | Source | Tag, confidence |
|---|---|---|---|
| Middle of the tarmac, from aerial pictures | 1,129 m (1,122 m smoothed harder) | RR-402 | VERIFIED, high (about 1 %) |
| OpenStreetMap drawing | 1,121 m | RR-332 | PUBLISHED-INCOMPLETE, medium |
| A third-party listing | 1.13 km | RR-332 | PUBLISHED-INCOMPLETE, low |
| Driven, DMAX GPS (29 laps) | 1,082 to 1,097 m | RR-403 | VERIFIED, medium |
| Driven, Sodi GPS (14 laps) | 1,075 to 1,084 m | RR-403 | VERIFIED, medium |
| What the game has now | 1,158 m, 7.5 m wide | `build_kart_tracks.py` | ESTIMATED |
| The venue's figure ("International") | 1,360 m | RR-400 | PUBLISHED, not supported |

- The owner asked for the measured length on 2027-01-02 ("build whatever the daytona map data tells you"). Recorded in ADR-341.
- A driven line cuts corners, so GPS reads shorter than the middle of the road. It still rules out 1,360 m: two karts, two days, 43 laps.
- It is also ruled out by speed. An SR5 lap of 1:14.341 over 1,360 m averages 66 km/h, and the same data shows a top speed of 72 km/h.
- Why the venue says 1,360 m is **UNKNOWN**. Another site lists 8 layouts from 300 m to 1,380 m, so it may belong to a different layout or be an old figure. Neither is confirmed.
- Our 1,158 m is too long because the builder pushes the OpenStreetMap line outwards in corners by 1.9 m.

| `WIDER` in the builder | Built length | Distance from the measured line, median / 90 % |
|---|---|---|
| 0 | 1,114 m | 0.55 / 1.43 m |
| 0.5 | 1,125 m | 0.53 / 1.53 m |
| 1.0 | 1,136 m | 0.54 / 1.66 m |
| 1.9 (now) | 1,157 m | 0.64 / 1.99 m |

**For 4.2:** set `WIDER` between 0.5 and 0.75, which gives about 1,130 m.

## 2. Direction

**Anticlockwise** seen from above. VERIFIED, high: the owner's marked-up aerial picture, the painted grid, both onboard videos and the GPS agree. The pit straight heads south-west, T1 turns left, the lap runs down the A5 side, and it comes back north-west up the straight beside the railway. A listing that says clockwise is wrong. The game already goes this way.

## 3. Width

Median **6.5 m**, 10 % to 90 % between 5.8 and 8.9 m (RR-402, ESTIMATED, medium). The larger values include paved aprons. Hand checks on straights give 6.1 to 6.8 m. **For 4.2:** 6.5 m instead of 7.5 m, widening at corners where the pictures show paving.

## 4. Corners

The venue says 11, a timing site 14, a driving guide numbers 12, the current build finds 14. Counting every bend of more than 30° with a radius under 45 m on the measured line gives **13**. The numbering matched the owner's own account (section 10). VERIFIED shape from RR-402, medium. Radius is the average over the bend, ±2 m or so.

| T | Way | s (m) | Apex s | Turn | Radius | Slowest DMAX / Sodi, km/h |
|---|---|---|---|---|---|---|
| 1 | L | 3–36 | 27 | 73° | 26 m | 76 / 60 |
| 2 | L | 89–116 | 103 | 84° | 18 m | 50 / 50 |
| 3 | R | 122–143 | 135 | 81° | 15 m | 53 / 48 |
| 4 | L | 174–207 | 187 | 186° | 10 m | 35 / 33 |
| 5 | R | 265–321 | 290 | 215° | 15 m | 43 / 37 |
| 6 | R | 397–443 | 422 | 133° | 20 m | 54 / 53 |
| 7 | L | 487–526 | 495 | 185° | 12 m | 40 / 38 |
| 8 | L | 616–645 | 619 | 58° | 28 m | 78 / 66 |
| 9 | L | 672–695 | 685 | 117° | 11 m | 41 / 38 |
| 10 | L | 879–929 | 886 | 91° | 31 m | 68 / 66 |
| 11 | R | 950–980 | 963 | 177° | 10 m | 35 / 30 |
| 12 | R | 1006–1022 | 1014 | 46° | 20 m | 56 / 41 (a kink) |
| 13 | L | 1029–1076 | 1069 | 216° | 12 m | 40 / 38 |

## 5. Heights and bumps

From Terrain Tiles (about 2.9 m per pixel, made from Environment Agency laser data; RR-332). ESTIMATED, medium. The 1 m laser service answered "too many requests" every time, so it was **not** used.

- Range **4.2 m**. Lowest near s 632, highest near s 815.
- The real climb is the railway straight, about 4 m from s 650 to s 815, steepest 4.2 % near s 754. The steepest descent is 4.3 % near s 408.
- Height every 50 m from the start, in metres: 0.0, -0.3, 0.6, 1.4, 1.8, 1.5, 1.3, 2.0, 1.3, 0.7, 1.1, 0.2, -1.2, -1.4, -0.5, 1.3, 2.6, 2.4, 1.7, 0.5, 0.6, 1.7, 0.7 (the last is s 1100).
- Bumps: "the whole course isn't very bumpy" (owner's memory). Small bumps are **UNKNOWN**; build the surface smooth.
- Banking and camber: **UNKNOWN**. Keep flat.

## 6. Pit lane

From the owner's red line and the pictures. The route is VERIFIED, high. The in and out direction is Claude's reading from the lap direction, medium.

- **Entry** leaves at the end of the railway straight (s ≈ 873) and goes straight on where the track turns left at T10.
- It goes round the loop by the tent at the north-west corner, down through a chicane of barriers into the paddock, past the pit building, and **rejoins** on the A5 side after T1 (s ≈ 36).
- Length about **220 m**. Width UNKNOWN; 4 m is a fair first figure (ASSUMED).
- Limit **2 mph**, with white lines marking its start and end (RR-401).
- OpenStreetMap already has the first part: ways **333967033** (46 m, off the main line) and **333967037** (91 m, round the loop). They lie within 0.5 m (median) of the pit route measured from the pictures, so 4.2 can build from them. The paddock part from there to the exit is not mapped.
- The other short `highway=raceway` ways there (333967032, 034, 038, 043) are inner link roads for other layouts. The International lap does not use them.
- The full traced route is kept outside the public repository, in the project's files (`daytona/pit_lane.csv`).

**Correction (owner, 2027-01-02, with a picture from a video):** the entry is at the **final turn**, not at the end of the railway straight. A white line on the road leads into it. The exit after T1 is confirmed. The game is built that way (ADR-342).

## 7. Kerbs and surfaces

Seen in pictures and videos (RR-402, RR-404). Where they are is ESTIMATED, medium. **Heights and profiles are UNKNOWN.**

- Flat red and white (or grey) kerb blocks at apexes and exits.
- Ribbed concrete strips outside the white edge lines.
- Raised coloured concrete beyond some exit kerbs.
- Rough concrete on the inside of T4 and before the final turn.
- Track limits are the coloured kerbs (RR-401).

## 8. Things beside the track

RR-402 and RR-404. Positions ±5 m, ESTIMATED, medium. Nothing from the pictures or videos is stored in the repository.

| Thing | Where |
|---|---|
| Floodlight | s 865, 8 m to the left (near the railway straight) |
| Floodlight | s 648, 16 m to the left |
| Lamp by the start | s 1128, 7 m to the right |
| Small hut | s 281, 16 m to the left, in the middle of the site |
| Start gantry: truss with lights | across the pit straight, just after the start line |
| Tyre walls, mostly black, some white or red | along most edges; stacks and horseshoes inside hairpins |
| White fence or wall | along the A5 side and the railway side |
| Red "Daytona" banner pylons | inside T1 |
| Pit building, two storeys with a tower at each end | north-west side of the pit straight |
| Gazebos, red and white plastic barriers | along the pit wall and in the paddock |
| Large round striped tent, car park | north-west of the pits |
| North Junior Circuit (small, separate) | west of the tent |
| Railway with overhead gantries; A5 road | north-east; south-west |

**Start line:** the builder's own point (52.040215 N, 0.784688 W), ESTIMATED. The videos show the gantry just after the painted line. The GPS timing site's lap line sits about 11 m before it. Pole is on the inside (left) for the first corner (RR-401).

## 9. Driving line, speeds and lap times

**Line.** Distance of the GPS line from the middle of the tarmac at turn-in, apex and exit, + to the left, metres. GPS is good to 1 to 2 m, so read this as a shape (ESTIMATED, medium).

| T | DMAX in / apex / out | Sodi in / apex / out |
|---|---|---|
| 1 | -1.6 / +2.2 / -1.9 | -1.0 / +2.5 / -1.5 |
| 2 | -3.2 / +1.2 / -0.9 | -2.7 / +2.7 / 0.0 |
| 3 | +0.8 / -2.2 / +0.5 | +1.1 / -1.7 / +1.1 |
| 4 | -1.7 / +2.4 / -0.8 | -1.1 / +3.0 / -0.2 |
| 5 | +2.7 / -3.1 / +1.1 | +2.0 / -2.6 / -0.1 |
| 6 | +1.1 / -3.1 / +1.1 | -0.4 / -4.0 / +0.6 |
| 7 | -1.5 / +1.5 / -2.9 | -1.1 / +2.1 / -1.5 |
| 8 | -4.0 / -1.4 / +0.2 | -3.9 / -1.4 / -0.1 |
| 9 | -2.0 / +2.0 / -0.4 | -1.7 / +2.4 / -0.2 |
| 10 | +0.3 / +3.6 / +2.1 | +0.4 / +3.3 / +2.5 |
| 11 | +2.3 / -2.4 / +2.5 | +2.3 / -2.9 / +1.6 |
| 12 | +2.3 / -1.8 / -2.2 | +0.4 / -3.5 / -2.7 |
| 13 | -2.3 / +2.7 / -2.0 | -3.2 / +3.8 / -0.5 |

**Speeds at each corner,** km/h, fastest in the 60 m before / slowest / 30 m after, with the time into the lap at the apex (RR-403; the GPS logs run at 8 to 10 Hz, so peaks and braking are lower bounds).

| T | DMAX | Sodi |
|---|---|---|
| 1 | 76 / 76 / 80 at 1 s | 60 / 60 / 65 at 2 s |
| 2 | 80 / 50 / 53 at 5 s | 67 / 50 / 48 at 6 s |
| 3 | 80 / 53 / 58 at 7 s | 67 / 48 / 50 at 8 s |
| 4 | 60 / 35 / 61 at 11 s | 52 / 33 / 45 at 12 s |
| 5 | 67 / 43 / 71 at 19 s | 54 / 37 / 51 at 21 s |
| 6 | 77 / 54 / 64 at 26 s | 61 / 53 / 54 at 31 s |
| 7 | 64 / 40 / 65 at 31 s | 55 / 38 / 50 at 36 s |
| 8 | 82 / 78 / 51 at 39 s | 65 / 66 / 53 at 45 s |
| 9 | 82 / 41 / 61 at 42 s | 67 / 38 / 45 at 49 s |
| 10 | 86 / 68 / 35 at 53 s | 71 / 66 / 34 at 62 s |
| 11 | 81 / 35 / 56 at 57 s | 70 / 30 / 41 at 67 s |
| 12 | 57 / 56 / 40 at 61 s | 55 / 41 / 40 at 72 s |
| 13 | 61 / 40 / 69 at 65 s | 46 / 38 / 52 at 77 s |

- Top speed: DMAX 87 km/h, Sodi 72 km/h. The venue claims 113 and 80 km/h (RR-400).
- Hardest braking seen: DMAX about 0.62 g, Sodi 0.48 g. Drive: 0.30 and 0.15 g. All lower bounds.

**Lap times**

| Kart | Time | Date and conditions | Source |
|---|---|---|---|
| SR5 record | 1:11.602 | 1 March 2025 | RR-333 |
| DMAX | 1:04.196 | 4 October 2026, 18 °C, cloudy | RR-403 |
| DMAX, others | 1:05.533, 1:07.914 | listed | RR-403 |
| DMAX, onboard video | 1:04.373 | dry, low evening sun | RR-404 |
| Sodi | 1:14.341 | 26 November 2026, 1 °C, overcast | RR-403 |
| Sodi, others | 1:16.183 (28 August 2026), 1:17.856 | listed | RR-403 |
| SR5, onboard video | 1:13.897 | grey, dry | RR-404 |

Best six sectors as listed by the timing site (its own sector splits): DMAX 11.209, 10.149, 10.940, 11.517, 10.243, 9.342 s; Sodi 12.419, 11.147, 11.589, 13.679, 12.065, 10.420 s.

**Left out as anomalies:** DMAX sector times of 2.067, 4.190, 8.793 and 8.275 s (not possible); a Sodi session best of 1:21.412 on 9 October 2026 (far off the rest); stops of 538, 101 and 93 s inside a DMAX session.

## 10. The owner's memory of driving it

Driver's memory, not measurement. RR-405.

**What the track needs**

| Corner | Note |
|---|---|
| T2 | A heavy kerb |
| T3 | No kerb leaving the chicane |
| T4 | A kerb to hit on the way in, other coloured concrete beyond it that should be avoided, then a kerb on the right at the exit |
| T6 | A tyre wall close on the right-hander, easy to hit |
| T10 | A kerb at the apex that can be clipped |
| T13 | Concrete that is driven over |
| All | Not very bumpy |

**What the karts should do** (checks for stage 5)

| Corner | Sodi | Against the GPS |
|---|---|---|
| T1 | Flat out | Agrees: no slowing |
| T5 | Understeer; the tyres let go, so more steering is needed | Cannot be checked |
| T6 | Flat out if brave, very frightening | Differs: the logged lap slows from 61 to 53 km/h |
| T7 to T9 | Nothing much happens | Cannot be checked |
| T10 | Flat out, clipping the kerb | Agrees: 71 to 66 km/h |
| T11 | Very heavy braking | Agrees: 70 to 30 km/h |
| T13 | Use the concrete | Cannot be checked |

The DMAX is "too quick" to be flat out anywhere. The one DMAX log shows no slowing at T1.

## 11. Overtaking and defending (for the AI, stage 8)

From one 24-minute Sodi race video (RR-404), judged from sampled frames. ESTIMATED, low. Where on the lap each moment happened was not pinned down.

- Bunching and contact at the hairpins in the first laps.
- Passes are made up the inside on the way into a hairpin.
- Karts often go through a hairpin side by side, and the passed kart often takes the place back on the exit.
- Defending means taking the inside line before a hairpin.

## 12. For the kart stage

- The venue's championship rules (RR-401) give minimum weights, kart plus driver: Sodi Light 227 kg, Heavy 247 kg; DMAX Light 207 kg, Heavy 227 kg. They put the karts alone at about 167 kg (Sodi) and 137 kg (DMAX).
- Layouts named there: International, Linkback, Cliff Drop, Bus Stop, and pairs of these. Only International is covered here.

## 13. What package 4.2 should change

1. `WIDER` 1.9 → 0.5 to 0.75 (length about 1,130 m). Check it against 1,129 m.
2. Width 7.5 → 6.5 m.
3. Add the pit lane (section 6).
4. Kerbs where sections 7 and 10 put them. Their height waits for the kerb physics (2.5).
5. Tyre walls, fence, gantry, floodlights, pit building, tent and banners (section 8).
6. Keep heights and direction. No banking.

## 13a. As built (package 4.2, 2027-01-02)

Items 1 to 3, 5 and 6 are built (ADR-342): 1129 m, 13 corners, a 203 m pit lane from the final turn. Item 4: the kerb places are in `kt_daytona_mk.json` under `kerbs`, without a shape. The game still paints its general red and white kerbs by curvature.

## 14. Still unknown

Kerb heights and shapes; banking and camber; the 1 m laser heights; small bumps; pit lane width; the exact timing line; why the venue says 1,360 m. A walk-round photo set from a visit would settle most of the kerb and object questions.

## Appendix: what the venue says

1,360 m "International" circuit, 11 corners with hairpins and chicanes, an "uphill straight", said to be designed by James Hunt. A 400 m, 10-corner North Junior Circuit. SR5: Honda GX270, 10 hp, 165 kg, 50 mph. DMAX: Birel ART frame, 125 cc Junior Rotax, 23 hp, 140 kg, 70 mph. The SR5 was upgraded in February 2024 (about 2 s a lap from the engine, about 1 s from softer Heidenau tyres).
