# Vehicle roster selection and research additions

> **Source and status.** The owner's note, pasted in chat on 2026-12-21. This is the **binding vehicle selection** for research dossiers (BIB Part 9). Where it differs from the BIB roster, this selection wins.
>
> **Status of the content.** The tyre and specification facts below are the owner's own research notes. They come with source names but no URLs. Each must be checked and given a RESEARCH_REGISTER entry before it reaches any parameter file (ADR-018/019).

## 1. Selected vehicles

| Discipline | Vehicle | Selected model |
|---|---|---|
| Circuit | Mazda MX-5 Cup | 2025 MX-5 Cup |
| Circuit | Toyota GR86 Cup | 2024 GR86 Cup |
| Circuit | Porsche Cayman | 2019/2020 718 Cayman GT4 Clubsport |
| Rally | Lancia Delta | 1992 Delta HF Integrale 16V |
| Rally | Škoda Fabia | 2023 Fabia RS Rally2 |
| Rally | Toyota GR Yaris | 2024 GR Yaris Rally2 |
| GT racing | Porsche 911 | 2023 911 GT3 R (992) |
| GT racing | BMW M4 | 2025 M4 GT3 EVO |
| Endurance | Porsche Cayman | 2019/2020 718 Cayman GT4 Clubsport |
| Hillclimb | Peugeot 208 | 2013 208 T16 Pikes Peak |
| Hillclimb | Volkswagen ID.R | 2018 ID.R |
| Hillclimb | Ford F-150 | 2024 Lightning SuperTruck |
| Autocross | Subaru BRZ | 2024 BRZ |
| Autocross | Toyota GR86 | 2022 GR86 |
| Autocross | Mazda MX-5 | 2022 MX-5 ND |
| Drift | Nissan Silvia | 1999 S15 |
| Drift | Toyota GR86 | 2022 GR86 drift conversion |
| Drift | Ford Mustang | 2024 Mustang RTR Spec 5-FD |

The GR86 drift conversion is treated as a modified real production car, not a factory drift model.

## 2. Tyre baselines (owner's research notes — to verify)

| Car | Tyre baseline as noted | Owner's source |
|---|---|---|
| 2025 MX-5 Cup | Michelin 215/40 R17, racing slick; Rays forged wheels — **conflict:** ADR-022 / DB use Michelin 20/61-17 (slick size code); WP-1 to reconcile | mx-5cup.com |
| 2024 GR86 Cup | Continental 245/620 R18 slicks; Rotiform forged 18 in wheels | 2024 GR Cup brochure (Segra) |
| 2019/20 718 GT4 Clubsport | Michelin N2 25/64-18 front, 27/68-18 rear; wet Michelin P2L in the same sizes; technical manual has setup data | Porsche technical manual |
| 2023 911 GT3 R | 30/68-18 front, 31/71-18 rear | Porsche Newsroom |
| 2013 208 T16 Pikes Peak | Michelin 31/71 × 18; 18 × 13 in magnesium wheels | technical release (PistonHeads) |
| 1999 S15 (Litteral) | Kumho (no size given); Wisefab and ST Suspension parts | Formula DRIFT driver listing |
| Fabia RS Rally2 / GR Yaris Rally2 | Tarmac 235/40 R18 Pirelli RA7E medium; gravel 205/65 R15 Pirelli K6A medium | FIA 2025 ERC registered tyre supplier info; Toyota |
| Fabia RS Rally2 | Hankook option also listed | Škoda Motorsport |
| Delta Integrale 16V | Period historic rally tyre; size and compound unconfirmed | — |
| Autocross cars | 200-treadwear competition tyre baseline, road tyre as an alternative; no sizes until fitment is checked | — |
| Drift cars | Staggered front/rear setup, with front and rear treated separately; no sizes until fitment is checked | — |

## 3. Component sheet per car

| System | Information to collect |
|---|---|
| Engine | Manufacturer, engine code, displacement, configuration, power, torque, RPM limit, induction |
| Cooling | Radiator, oil cooler, intercooler, cooling ducts |
| Gearbox | Manufacturer, type, ratios, number of gears, shift system |
| Differential | Type, manufacturer, locking characteristics |
| Suspension | Front/rear architecture, springs, dampers, anti-roll bars |
| Steering | Rack, steering ratio, assistance, steering angle |
| Brakes | Calipers, pistons, discs, pads, brake balance, ABS |
| Wheels | Manufacturer, material, dimensions, mass |
| Tyres | Manufacturer, model, size, compound, construction |
| Chassis | Material, roll cage, reinforcement, weight |
| Aerodynamics | Splitter, diffuser, undertray, wing, drag and downforce information |
| Electronics | ECU, ABS, traction control, telemetry, dashboard |

Use actual component manufacturers and part names wherever they are available.

## 4. Real-world calibration information to collect

- Published weights and weight distribution.
- Engine power and torque curves.
- Gear ratios and final drive.
- Tyre dimensions and rolling circumference.
- Suspension architecture and spring/damper specifications.
- Brake dimensions and caliper specifications.
- Wheelbase, track width and CG information.
- Manufacturer setup sheets and racing setup manuals; the GT4 Clubsport technical manual is the model to follow.
- Technical drawings.
- Public motorsport telemetry.

## 5. Planned research-pack structure

```
Vehicle_Research_Pack/
├── 01_Vehicle_Dossiers/{Circuit,Rally,GT_Racing,Endurance,Hillclimb,Autocross,Drift}/
├── 02_Tyre_Engineering/{Tyre_Database,Slick_Tyres,Wet_Tyres,Gravel_Tyres,Tarmac_Rally_Tyres,Autocross_Tyres,Drift_Tyres}/
├── 03_Component_Database/{Engines,Gearboxes,Differentials,Suspension,Brakes,Steering,Wheels,Aerodynamics}/
├── 04_Real_Vehicle_Calibration/{Manufacturer_Data,Motorsport_Manuals,Setup_Sheets,Technical_Drawings,Telemetry_Sources}/
└── 05_Claude_Reference/{Vehicle_Data_Standards,Tyre_Selection_Guide,Component_Selection_Guide,Research_Instructions}.md
```

Never fill a missing value with an invented number: every parameter needs a source, a confidence label and the model year.
