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
