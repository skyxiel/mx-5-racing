# AI model and effort allocation

Required by section 20 of the owner's directive of 2027-01-02. It says which Claude model and effort level does which package of the [roadmap](DEVELOPMENT_ROADMAP.md).

**Honesty rule.** A model or effort level counts as used only when the thread or agent was really started with it. If it was not available, the package's record says what ran instead. A prompt that says "think harder" is not a model change.

**This audit** was written by Claude Opus 5.6 in one thread, without helpers.

## 1. Models

Prices are Anthropic's list prices per million tokens (input/output), cached 2026-12-10. They are used here only to compare usage. How a claude.ai plan counts usage is not published in the same way.

| Model | Strength | Price | Against Opus | Use it for |
|---|---|---|---|---|
| Fable 5.2 | The most capable widely available model. Long, hard reasoning | 8/40 | 2 × | The few critical physics packages and the final review |
| Opus 5.6 | Strong engineering and long coding work | 4/20 | 1 × | Physics, race logic, reviews. The default here |
| Sonnet 5.6 | Capable coding at half the price | 2/10 | 0.5 × | Screens, tools, tracks, data, tests |
| Haiku 5.5 | Fast and very cheap | 0.10/0.50 | 0.025 × | Running checks, short status notes, simple edits |

**Limits.** Fable takes long turns. Haiku should not judge physics. No model can feel the wheel or judge whether the car is fun: that is the owner's part. Opus 5.6 was trained with limits in some work that speeds up AI development itself; none of that occurs in this project.

## 2. Effort

| Level | Use |
|---|---|
| Low | Running checks, renaming, text |
| Medium | Normal coding with a clear goal (the default of Opus, Sonnet and Haiku) |
| High | Physics, anything where a wrong answer looks right |
| Extra high | Only when high has failed once on the same problem |
| Max | Level 4 packages, as the directive asks |

**About max:** Anthropic's guidance for Fable 5.2 is to start at high, because gains above it are uneven. Max costs more. The directive asks for maximum effort on critical work, so the three core packages are planned that way. Changing them to high would save usage at a small risk, and is the owner's choice.

## 3. Package by package

Category follows the directive. "Research" means web research is needed. Reviewer "–" means the normal tests are enough.

| Package | Level | Complexity / risk | Expertise | Model | Effort | Research | Independent review | Deliverables |
|---|---|---|---|---|---|---|---|---|
| 2.1 Bench, physics version | 2 | Medium / low | Testing, C# | Sonnet 5.6 | medium | No | – | Bench, tables, record version |
| 2.2 Divide the vehicle model | 3 | Medium / high | C# architecture | Opus 5.6 | high | No | Bit-identical test | New files, same results |
| 2.3 Wheel mass, tyre spring | 4 | High / high | Vehicle dynamics, numerics | Fable 5.2 | max | Little | Opus 5.6, high | Model, tests, ADR |
| 2.4 Suspension movement, camber | 4 | High / high | Suspension, tyres | Fable 5.2 | max | Little | Opus 5.6, high | Model, tables, refit, ADR |
| 2.5 Kerbs and asphalt | 3 | Medium / medium | Road contact, Godot | Opus 5.6 | high | Some | Sonnet 5.6, high | Layer, data, drawing |
| 2.6 Steering feel | 3 | Medium / high | Steering, force feedback | Opus 5.6 | high | Little | Owner on the wheel | Model, tests |
| 2.7 Brakes | 3 | Medium / medium | Brakes, heat | Opus 5.6 | high | Some | Sonnet 5.6, high | Module, tests |
| 2.8 Missing numbers | 3 | Medium / medium | Research | Opus 5.6 | medium | **Yes** | Director reads sources | Notes, proposals |
| 2.9 Engine, clutch, manual | 3 | Medium / medium | Powertrain, input | Opus 5.6 | high | Little | Sonnet 5.6, high | Module, input, tests |
| 2.10 Close stage 2 | 2 | Low / medium | Release, testing | Sonnet 5.6 | medium | No | Owner drives | Release |
| 3.1 Air | 3 | Medium / medium | Aerodynamics | Opus 5.6 | high | Little | Sonnet 5.6, high | Module, tests |
| 3.2 Tyre heat across the tread | 3 | High / medium | Tyres | Opus 5.6 | high | Some | Sonnet 5.6, high | Model, tests |
| 3.3 Engine heat | 3 | Medium / low | Powertrain | Opus 5.6 | medium | Some | Sonnet 5.6, medium | Module, tests |
| 3.4 Living track | 3 | Medium / medium | Numerics, speed | Opus 5.6 | high | Little | Sonnet 5.6, high | Grid, tests |
| 3.5 Damage to real parts | 3 | Medium / medium | Crash, suspension | Opus 5.6 | high | No | Sonnet 5.6, high | Model, tests |
| 3.6 Gauges | 2 | Low / low | Godot | Sonnet 5.6 | medium | No | – | Cockpit, HUD |
| 3.7 Close stage 3 | 2 | Low / medium | Release, testing | Sonnet 5.6 | medium | No | Owner drives | Release |
| 4.1 Measure Daytona | 2 | Medium / low | Mapping | Sonnet 5.6 | high | **Yes** | – | Research document |
| 4.2 Rebuild Daytona | 2 | Medium / low | Track tools, Godot | Sonnet 5.6 | medium | No | Owner drives | Track files |
| 4.3 British circuits' banking | 2 | Medium / medium | Track tools | Sonnet 5.6 | medium | No | – | Track files |
| 5.1 Kart data | 2 | Low / low | Research | Sonnet 5.6 | medium | **Yes** | – | Data, sources |
| 5.2 Kart frame | 4 | High / high | Vehicle dynamics | Fable 5.2 | max | Some | Opus 5.6, high | Model, tests, ADR |
| 5.3 Kart grip | 3 | Medium / medium | Tyres | Opus 5.6 | medium | Little | Owner drives | Data, KART_PHYSICS |
| 6.1 New settings | 2 | Medium / low | Data, screens | Sonnet 5.6 | medium | No | – | Settings |
| 6.2 Researched parts | 2 | Medium / low | Data | Sonnet 5.6 | medium | No | – | Parts |
| 6.3 Turbo | 3 | Medium / low | Powertrain | Opus 5.6 | medium | Little | – | Model, tests |
| 7.1 Telemetry | 2 | Medium / low | C#, screens | Sonnet 5.6 | medium | No | – | Recorder, screens |
| 7.2 Seat and view | 2 | Low / low | Godot | Sonnet 5.6 | medium | No | Owner tries | Cameras |
| 7.3 Sound | 2 | Medium / low | Audio | Sonnet 5.6 | medium | No | Owner listens | Sounds |
| 7.4 Force feedback details | 3 | Medium / medium | Force feedback | Opus 5.6 | high | No | Owner on the wheel | Effects from forces |
| 8.1 Race weekend | 2 | Medium / medium | Game logic | Sonnet 5.6 | high | No | – | Sessions |
| 8.2 Rules | 2 | Medium / medium | Game logic | Sonnet 5.6 | high | Little | – | Rules, tests |
| 8.3 Better drivers | 3 | High / medium | AI driving | Opus 5.6 | high | No | `race_bench` | Drivers |
| 9.1 iRacing comparison | 3 | Medium / low | Validation | Opus 5.6 | medium | No | – | Comparison |
| 9.2 Speed on the PC | 2 | Medium / low | Rendering | Sonnet 5.6 | medium | No | Measured on the PC | Settings |
| 9.3 Final review | 4 | High / medium | All | Fable 5.2 | max | No | It is the review | Report |
| Running tests and checks | 1 | Low / low | – | Haiku 5.5 | low | No | – | Pass or fail |

Four packages of 36 use Fable. Sixteen use Sonnet.

## 4. Independent review (directive section 20.6)

For levels 3 and 4 the reviewer is a fresh session that did not write the code. It gets the package text, the change and the bench results, and answers four questions:
1. Do the equations match the written specification and its source?
2. Do units, signs and limits hold at zero speed, zero load and the extremes?
3. Could the tests pass with a wrong model?
4. Is every new number tagged, and is its range tested?

Faults go back to the author. Nobody approves their own physics.

## 5. When a model is not available

| Planned | Instead | Extra care |
|---|---|---|
| Fable 5.2, max | Opus 5.6, max | Two separate reviews instead of one |
| Opus 5.6, high | Wait for it if the package is core lane. Otherwise Sonnet 5.6, high | Review by Opus when it is back |
| Sonnet 5.6 | Opus 5.6, low or medium | None |
| Haiku 5.5 | Sonnet 5.6, low | None |

## 6. Keeping usage low

- One thread per package, started with the package text and file paths. It does not need the whole history.
- At most two threads at once. Helpers only when a package says so.
- While working, run only the tests of the changed part. Run the whole suite once at the end.
- GitHub's own checks use no Claude usage. Let them repeat the full suite.
- If a package needs more than twice its planned size, stop and report.

## 7. Record per package

Add a row when a package starts and complete it when it ends.

| Package | Started with (confirmed) | Reviewed by | Result |
|---|---|---|---|
| Stage 1, audit and plan | Opus 5.6; effort set by the thread | not yet | this document set |
| 2.2 Divide the vehicle model | Opus 5.6; effort set by the thread | the bit-identical test, as planned | done, results identical, 10 to 17 % faster |
| 2.3 Wheel mass, tyre spring | Opus 5.6, max (Fable 5.2 was planned but needs usage credits that the owner does not have) | two separate Opus 5.6 sessions at high effort, as section 5 asks: no error in equations or car data, 14 findings, all dealt with or written down | done |
| 2.4 Suspension movement, camber | Opus 5.6, max (Fable 5.2 was planned but needs usage credits) | two separate sessions, asked for with the pull request | done, reviews open |
