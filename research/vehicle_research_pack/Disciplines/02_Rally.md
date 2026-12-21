# Rally — Discipline Design

## Three reference vehicles
- Lancia Delta Integrale 8V — historic Group A turbo AWD.
- Škoda Fabia RS Rally2 — modern Rally2 AWD.
- Toyota GR Yaris Rally2 — modern three-cylinder turbo AWD benchmark. See [[Toyota_GR_Yaris_Rally2]].

## Core gameplay
- Point-to-point timed stages with start procedure, split timing, finish result and restart.
- Gravel, tarmac and mixed surfaces with independent friction, roughness, banking, camber, ruts and loose material.
- Roadbook pace notes can be a later feature; initially provide optional visual braking/turn-in references.
- Damage and component durability are future systems; do not add arbitrary failures before the base physics works.

## Physics requirements
AWD torque distribution, front/rear/centre differential behaviour, turbo response, sequential/manual transmission, handbrake, suspension travel, bump stops, tyre construction and surface interaction. Historic and modern cars must not share the same generic AWD differential tune.

## Validation
Launch traction, split-mu braking, gravel braking, loose-surface constant-radius cornering, bump/crest response, wheel travel, differential tests, wet-stage tests and repeated-stage consistency.
