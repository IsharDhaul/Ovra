# <Feature name>

<!-- Copy to docs/features/<slug>.md (slug from docs/FEATURES.md). Fill every section; write
"none" rather than deleting one. Run the plan-review skill before any code. -->

| Field | Value |
|---|---|
| Slug | `<slug>` |
| Phase | 1 |
| Tier | 1 / 2 / 3 (`make pr-tier` confirms; tier 3 needs Ishar's okay on this spec first) |
| Status | draft / reviewed / approved / building / shipped |
| Branch | `feat/<slug>` |

## Summary
Two or three sentences: what the user can do after this ships that they can't do now.

## User story
As an intermediate lifter, I want … so that …

## Screens
For each screen: name, how the user gets there, what it shows, every state.
- **<Screen>** — entry point: … — states: loading / empty (new user) / filled / error / offline
- Design reference: `DESIGN.md` section … (if DESIGN.md has none, say so)

## Data touched
| Data | Read / write | Where it lives (OvraCore type, Supabase table) | Units stored |
|---|---|---|---|
| | | | kg / g / kcal / UTC instant + time zone |

New tables, columns or RLS policies? yes / no (yes = tier 3)
Numbers this feature computes, and the one place each is computed (OvraCore or backend/app/domain):

## Product rules that apply
Tick each rule from CLAUDE.md this feature touches and say how it is honoured.
- [ ] 1 No model arithmetic — 
- [ ] 2 Nutrients from the database only — 
- [ ] 3 Suggest and approve — 
- [ ] 4 SDNN and RMSSD kept apart — 
- [ ] 5 Under-18 deficit ≤ 300 kcal — 
- [ ] 6 No secrets in the app — 

## Edge cases
Go through docs/TESTING.md risks R1–R11 and list each one that applies, plus any others.
- R? … → covered by AC?

## Acceptance criteria
Each line is checkable and names the test that proves it. Tests are written first and must fail
before any feature code exists. Swift: `Target/Suite/testName`; Python: `path::test_name`.
- [ ] AC1 Given …, when …, then … → `OvraCoreTests/<Suite>/<test>()`
- [ ] AC2 … → `OvraTests/<Suite>/<test>()`
- [ ] AC3 (UI flow, only if a unit test can't cover it) … → `OvraUITests/<Suite>/<test>()`
- [ ] AC4 … → `backend/tests/test_<x>.py::test_<y>`

## Out of scope
What this feature deliberately does not do (and which later feature does).

## How QA verifies it on the simulator
Steps the qa-ios skill follows, screenshot at every ★. Start state: fresh install unless stated.
1. Launch, sign in with the demo lifter fixture … ★
2. …
Variants to repeat: units kg and lb · Dynamic Type XXL · dark mode · new user (empty) · offline (if sync)
Pass when: every ★ screen matches the spec and DESIGN.md, no clipped text, no wrong numbers.

## Open questions
Anything Ishar must decide. A feature with open questions isn't ready to build.
