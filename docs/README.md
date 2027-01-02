# Documents

## For players

| Guide | What it covers |
|---|---|
| [Installing](installation.md) | What you need and how to get the game running |
| [Controls](controls.md) | Keyboard, controller and wheel buttons, rebinding, wheel setup |
| [Graphics settings](graphics-settings.md) | Every option on the Graphics tab |
| [Mods and setup](vehicle-setup.md) | Parts, paint, setup, saved builds and comparing |
| [Troubleshooting](troubleshooting.md) | Common problems, where saves live, backups |

## For developers

| Document | What it covers |
|---|---|
| [CURRENT_STATUS](CURRENT_STATUS.md) | Live state of the project and owner decisions |
| [PROJECT_AUDIT](PROJECT_AUDIT.md) | How realistic each system is and what is missing (2027-01-02) |
| [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md) | The plan for the serious simulator, in stages and packages |
| [AI_MODEL_ALLOCATION](AI_MODEL_ALLOCATION.md) | Which Claude model and effort does which package |
| [NEXT_TASKS](NEXT_TASKS.md) | Older task list and what still needs checking |
| [PHYSICS_MODEL](PHYSICS_MODEL.md) | How the physics works |
| [DECISIONS](DECISIONS.md) | Why things were done this way |
| [RESEARCH_REGISTER](RESEARCH_REGISTER.md) | Where each number came from |
| [VALIDATION_RESULTS](VALIDATION_RESULTS.md) | The game's cars against real figures |
| [MK_DAYTONA_RESEARCH](MK_DAYTONA_RESEARCH.md) | What is known about the kart circuit |
| [TEST_RESULTS](TEST_RESULTS.md) | What has been tested and the results |
| [KNOWN_LIMITATIONS](KNOWN_LIMITATIONS.md) | What the simulator does not do, or does only roughly |
| [GARAGE](GARAGE.md) | Parts and builds |
| [MODIFICATION_ARCHITECTURE](MODIFICATION_ARCHITECTURE.md) | Design of the modification system |
| [VEHICLE_SPECIFICATION](VEHICLE_SPECIFICATION.md) | Data for the car |

## Where the directive's documents are

The owner's directive of 2027-01-02 (section 18) names thirteen documents, and section 20 one more. Most of their content already had a home, so each name has **one** place and nothing is kept twice.

| Name in the directive | Where it is |
|---|---|
| PROJECT_AUDIT | [PROJECT_AUDIT](PROJECT_AUDIT.md) |
| DEVELOPMENT_ROADMAP | [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md) |
| VEHICLE_PHYSICS | [PHYSICS_MODEL](PHYSICS_MODEL.md) |
| MX5_SPECIFICATIONS | [VEHICLE_SPECIFICATION](VEHICLE_SPECIFICATION.md), with the values in `config/vehicle/` |
| KART_PHYSICS | PHYSICS_MODEL §7.19 for now. Its own file comes with package 5.3 |
| MK_DAYTONA_RESEARCH | [MK_DAYTONA_RESEARCH](MK_DAYTONA_RESEARCH.md) |
| TRACK_SYSTEM | PHYSICS_MODEL §4.4 and §4.6 for now. Its own file comes with package 2.5 |
| TYRE_MODEL | [research/tyres](research/tyres.md) and PHYSICS_MODEL §4.6, §7.3, §7.14, §7.17 |
| ENVIRONMENT_SYSTEM | PHYSICS_MODEL §10 and §11 for now. Its own file comes with package 3.1 |
| MODIFICATION_SYSTEM | [MODIFICATION_ARCHITECTURE](MODIFICATION_ARCHITECTURE.md) and [GARAGE](GARAGE.md) |
| VALIDATION_RESULTS | [VALIDATION_RESULTS](VALIDATION_RESULTS.md). Test history stays in TEST_RESULTS |
| CHANGELOG | [CHANGELOG](../CHANGELOG.md) in the main folder |
| KNOWN_ISSUES | [KNOWN_LIMITATIONS](KNOWN_LIMITATIONS.md) |
| AI_MODEL_ALLOCATION | [AI_MODEL_ALLOCATION](AI_MODEL_ALLOCATION.md) |
