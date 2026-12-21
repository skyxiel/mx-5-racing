# Autocross — Discipline Design

## Three reference vehicles
- Subaru BRZ (2025 road-car baseline; choose trim).
- Toyota GR86 road car — see [[Toyota_GR86_Road_Autocross]].
- Mazda MX-5 ND road car — see [[Mazda_MX5_Road_Autocross]].
The GR86 and MX-5 are additional road-car candidates, not purpose-built autocross cars. Check legality against the selected SCCA Solo rulebook/class before implementation.

## Core gameplay
- Small closed course made from cones, with start/finish timing, slaloms, offsets, gates and tight turns.
- Cone contact detection and configurable penalties.
- Fast reset to start, with no long loading sequence.
- Short run timer, split sectors, personal best and ghost.
- Course editor/authoring tool later; initially ship a few hand-authored courses.

## Physics focus
Cold tyre behaviour, rapid steering transients, yaw response, short braking zones, low-to-medium speed grip and gearing. Do not assume tyres reach a steady-state operating temperature during one short run.

## Validation
Slalom, 180-degree turn, cone collision/penalty, cold-tyre run, timing precision, reset repeatability and surface friction tests.
