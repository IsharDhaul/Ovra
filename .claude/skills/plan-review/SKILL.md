---
name: plan-review
description: Stress-test an Ovra feature spec (docs/features/<slug>.md) before any code is written. Use when a spec is drafted, when asked to review or approve a plan, or at the start of a feature goal if the spec's status is still draft.
---

# Plan review

Goal: find what the spec gets wrong or leaves out while it is still cheap to fix. Edit the spec;
write no code.

1. Read CLAUDE.md, the spec, docs/TESTING.md, docs/FEATURES.md and DESIGN.md (if it exists).
   Read the code the feature will touch.
2. Check every section of docs/features/_TEMPLATE.md is filled. "none" is allowed; blank isn't.
3. Engineering pass:
   - Data touched: units stored (kg, g, kcal, UTC instant + time zone), where each number is
     computed (exactly one place: OvraCore or backend/app/domain), new tables or RLS (→ tier 3).
   - Walk risks R1–R11 in docs/TESTING.md. Each one that applies must appear under Edge cases
     and map to an acceptance criterion.
   - States: loading, empty (new user), error, offline, permission denied.
   - Product rules: each ticked rule says how it is honoured; check unticked ones really don't apply.
4. Test pass: every acceptance criterion is a checkable Given/When/Then and names a test at the
   lowest layer that can prove it (OvraCore before app before UI test). Tests need fixtures from
   fixtures/ or a new fixture the spec names.
5. Design pass (if the feature has screens): each screen matches DESIGN.md, has every state, works at
   Dynamic Type XXL and in dark mode, and the QA steps screenshot each screen. Check the screen plan
   against the swiftui-design-principles skill (one clear focal point per screen, few type sizes,
   spacing on the 4/8 grid, semantic colour, short copy) and the ios-accessibility skill (every control
   has a label, nothing relies on colour alone, numbers read sensibly in VoiceOver, e.g. "1,850 of
   2,400 calories"). Add any gap as an acceptance criterion or a QA step.
6. Scope pass: is anything here really a later feature? Move it to Out of scope. Is the feature
   bigger than one PR (~800 changed lines)? Propose a split.
7. Tier: work it out from the paths the plan touches (see CLAUDE.md tiers). Write it in the spec.

Output: edit the spec in place, set Status to `reviewed`, then reply with a short list of what you
changed and any Open questions. If tier 3 or there are open questions, stop and ask Ishar; the
feature can't start until he approves (Status `approved`).
