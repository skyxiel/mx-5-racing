# MX-5 modification research

Research database for the modification system (owner's specification, 2026-12-26). Order of work: **research, document, validate, implement last.**
Nothing here is wired into the game. A part reaches `config/garage/` only after the owner approves it and the ADR-019 / architecture §13.3 checks pass.

## Files
| File | What | Made by |
|---|---|---|
| `data/baselines.json` | Stock specifications per generation and engine (NA, NB, NC, ND) | hand, sourced |
| `data/entries/*.json` | Modification entries, one per real product (or per named product class) | hand, sourced |
| `data/sources/*.json` | Every source, with the quoted specification | hand |
| `data/coverage/*.json` | What was searched for each topic and generation, and what was **not** found | hand |
| `data/sim_parameters.json` | Which simulator parameters exist, and whether the model behind them is built | hand + parameter DB |
| `modification_database.json`, `.csv` | Deliverable 1: the merged database | **generated** |
| `GENERATION_COMPATIBILITY_MATRIX.md` | Deliverable 2 | generated tables + written notes |
| `TECHNICAL_SPECIFICATION_LIBRARY.md` | Deliverable 3 | **generated** |
| `PHYSICS_INTEGRATION.md` | Deliverable 4 | hand |
| `UPGRADE_DEPENDENCIES.md`, `upgrade_dependencies.json` | Deliverable 5 | rules by hand, table generated |
| `SOURCE_LIBRARY.md` | Deliverable 6 | **generated** |
| `VALIDATION_REPORT.md` | What was checked, what failed, confidence counts | generated + reviewer |

Build and check: `python tools/research/build_mod_database.py` (add `--check` to only validate).

**Readiness** (last columns of the CSV): `usable now` = the figure the part is bought for is known and simulated; `peak figures only` = power, torque or mass without the curve or inertia; `figure, but no model that uses it`; `no physical figure found`.

## Rules
1. **A number needs a quote.** Every published value carries `as_published` exactly as printed, and that text must appear in a quote of its source. The checker enforces this and also re-does the unit conversion.
2. **Not found = `null` + a `gaps` line.** Never a guess, never a value from another generation.
3. **Compatibility is only what a source states** for that generation and engine.
4. **Evidence class** of each value: `measured` (independent test, dyno, scale), `manufacturer_claim` (maker or seller of the part), `published_estimate` (magazine, workshop or reference figure without a stated test), `owner_report` (forum), `engineering_assumption` (our own derivation; needs `derived_from`).
5. **Access** of each source: `read` (page opened), `excerpt` (only seen in search results), `repo` (already in docs/RESEARCH_REGISTER.md, give the RR id).
6. **Confidence**: `high` = every physical figure comes from an opened page, and from the maker or two independent sources; `medium` = at least one physical figure (or, for an entry without figures, the product itself) comes from an opened page; `low` = anything else, including every figure seen only in search results. The checker caps it.
7. Source type, best first: 1 vehicle manufacturer, 2 parts manufacturer, 3 engineering paper, 4 dyno / controlled test, 5 motorsport build documentation, 6 specialist workshop or retailer, 7 owner / forum.
8. Mapping to the project's ADR-018 tags at implementation: `measured` + read → PUBLISHED-INCOMPLETE or VERIFIED; `manufacturer_claim` → at best PUBLISHED-INCOMPLETE; excerpt-only → ASSUMED; `engineering_assumption` → ESTIMATED or ASSUMED.

## Entry
```jsonc
{
  "id": "SUS-012",                       // prefix per category: ENG DRV SUS BRK WHT CHS AER COO
  "name": "MeisterR ClubRace coilovers (NC)",
  "category": "C", "topic": "coilovers", // topic id from data/topics.json
  "generations": ["NC"], "engines": ["all"],     // engine codes from data/baselines.json, or "all" when the page covers them all. Empty = unconfirmed, never "fits everything"
  "compatibility": {"basis": "manufacturer_stated", "notes": "", "source": "S-C-004"},   // manufacturer_stated | retailer_stated | owner_report | unknown
  "manufacturer": "MeisterR", "product": "ClubRace", "part_number": null,
  "stock_spec":    [ <value>, ... ],     // what it replaces; "baseline": "NC.spring_rate_front" may be used instead of a value
  "modified_spec": [ <value>, ... ],
  "performance_effect": {"text": "plain words", "values": [ <value>, ... ], "curves": [ <curve>, ... ]},
  "mass_change":  <value in kg, negative = lighter> | null,
  "cost_gbp": {"as_published": "£1,199.00", "value": 1199.0, "vat": "inc|ex|unknown", "converted": false, "date": "2026-12", "source": "S-C-004"} | null,
  "installation": {"complexity": "low|medium|high|specialist|unknown", "requirements": "", "source": null},
  "dependencies": {"mandatory": [ {"what": "", "why": "", "basis": "source|engineering", "source": null} ], "recommended": [], "optional": []},
  "interactions": ["..."],
  "physics": [ {"parameter": "suspension.spring_rate_front", "change": "replace value"} ],   // names from data/sim_parameters.json
  "sources": ["S-C-004"],
  "confidence": "low", "confidence_reason": "",
  "gaps": ["damper curve not published"]
}
```
`<value>` = `{"parameter": "spring_rate_front", "as_published": "10 kg/mm", "value": 98066.5, "unit": "N/m", "evidence": "manufacturer_claim", "source": "S-C-004", "note": ""}`.
SI units (`kg`, `m`, `N`, `N/m`, `N*m`, `W`, `Pa`, `m^2`, `m^3`, `K`, `kg*m^2`), plus `rpm`, `deg`, `none` (ratios), `text` (value = the words). A range: `"value": [lo, hi]`.
Derived values: `"as_published": null, "evidence": "engineering_assumption", "derived_from": "how, from which published values"`.
`<curve>` = `{"quantity": "torque|power|boost|force", "basis": "crank|wheel|unknown", "x_unit": "rpm", "y_unit": "N*m", "points": [[3000, 180.0], ...], "conditions": "", "evidence": "...", "source": "..."}`. A curve needs five points or more; a lone peak is only a figure. Only points printed or listed by the source; reading a graph image is `published_estimate` and says so.

Prices: `cost_gbp` is the price asked on the day for exactly what the entry describes (the sale price where there is one; the regular price goes in a note). Stock values refer to `data/baselines.json` wherever it has them. Gear ratios and final drives name their market and gearbox.

Imported prices: give the foreign price in `modified_spec` (`parameter: "price_usd"`, unit `USD`), and leave `cost_gbp` null unless a UK price was found.
