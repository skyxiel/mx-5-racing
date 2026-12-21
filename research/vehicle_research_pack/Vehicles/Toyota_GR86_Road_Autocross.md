# Toyota GR86 Road Car — Autocross Reference

**Discipline:** Autocross / cone course  
**Specification:** Second-generation GR86, use the UK/market-specific year and trim selected for the game. Values below follow Toyota's published launch specification and may differ by market.

## Published baseline
| Item | Value |
|---|---|
| Engine | FA24 2.4 L naturally aspirated flat-four |
| Power | 231 bhp / 172 kW at 7,000 rpm in Toyota UK launch data |
| Torque | 250 Nm at 3,700 rpm |
| Transmission | Six-speed manual or automatic |
| Drivetrain | Rear-wheel drive |
| Suspension | MacPherson strut front; double wishbone rear |
| Wheelbase | 2,575 mm |
| Track | 1,520 mm front / 1,550 mm rear |
| Kerb mass | Approximately 1,275–1,314 kg, transmission dependent |
| Tyres | 215/40 R18 in the cited UK specification |

## Simulation identity
Road-going counterpart to the GR86 Cup race car. It should not inherit the Cup car's SADEV sequential gearbox, slick tyres, race brakes, cage or aero. Start from the road-car configuration, then apply only class-legal autocross modifications.

## Physics implementation
Use the FA24 engine curve and road-car clutch/gearbox. Model the production suspension geometry and street tyre behaviour. Autocross places emphasis on transient response: steering rate, yaw acceleration, front/rear load transfer and cold tyre behaviour. The short run may end before tyres reach stable operating temperature.

## Setup
Tyre category/pressure, alignment, permitted dampers/springs, anti-roll bars and wheel fitment. Keep a class ruleset that checks modifications against a pinned SCCA Solo rulebook year; do not imply all modifications are legal in every class.

## Telemetry and tests
Log steering rate, yaw rate, lateral acceleration, wheel slip, tyre temperatures, cone contacts, penalties and sector times. Test slalom response, tight turnaround, cold first run, cone collision and timing/reset repeatability.

## Unknowns
Exact selected trim, market-specific powertrain calibration, corner weights, CG/inertia, steering ratio, differential calibration, tyre force data and autocross class legality.

## Sources
- https://global.toyota/en/newsroom/toyota/36247827.html
- https://media.toyota.co.uk/toyota-presents-the-new-gr86/
- https://www.scca.com/wp-content/uploads/2026/08/Autocross_Rulebook.pdf
