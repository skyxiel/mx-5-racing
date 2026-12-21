# Mazda MX-5 ND Road Car — Autocross Reference

**Discipline:** Autocross / cone course  
**Specification:** 2025 UK technical information; separate 1.5 and 2.0 variants.

## Published baseline
| Item | Value |
|---|---|
| Engine choices | 1.5 SKYACTIV-G 132 PS or 2.0 SKYACTIV-G 184 PS in cited UK data |
| Drivetrain | Front engine, rear-wheel drive |
| Transmission | Manual |
| Wheelbase | 2,310 mm |
| Length / width | 3,915 / 1,735 mm |
| Track | 1,495 mm front / 1,505 mm rear |
| Brakes | Ventilated front / solid rear; 2.0 version lists 280 mm discs front and rear |
| Suspension | Double-wishbone front / multi-link rear (ND architecture; exact trim data to verify) |

## Simulation identity
This is the road-going ND MX-5, not the MX-5 Cup race car. It provides a low-mass, low-power rear-wheel-drive autocross comparison. Pick either the 1.5 or 2.0 engine as a fixed variant; do not combine the 132 PS and 184 PS specifications.

## Physics implementation
Use road tyres, production brakes, production gearbox and production suspension settings as the baseline. The low mass should make transient response, tyre load sensitivity and weight transfer important. Model differential type by exact trim/market; do not assume every version has the same LSD.

## Setup
Tyres, pressures, alignment, permitted suspension changes, wheel fitment and class-legal modifications. Keep the stock road configuration available as an immutable reference.

## Telemetry and tests
Steering rate, yaw response, lateral acceleration, tyre temperatures, wheel slip, cone penalties and run timing. Test slalom, 180-degree turnaround, cold tyres, braking and reset repeatability.

## Unknowns
Selected engine/trim, exact market equipment, curb mass, CG/inertia, steering ratio, gearbox ratios, differential specification, tyre model and SCCA class legality.

## Sources
- https://autocatalogarchive.com/wp-content/uploads/2025/08/Mazda-MX-5-2025-UK.pdf
- https://www.mazdausa.com/static/manuals/2025/mx-5/contents/70070300.html
- https://www.scca.com/wp-content/uploads/2026/08/Autocross_Rulebook.pdf
