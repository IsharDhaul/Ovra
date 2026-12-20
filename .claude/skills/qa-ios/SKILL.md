---
name: qa-ios
description: Drive the Ovra app in the iOS simulator through a feature's QA steps with MobileBuildMCP, screenshot every screen, compare with the spec and DESIGN.md, and file bugs. Use after a feature's tests pass, before review, or when asked to QA, test on the simulator or check a screen.
---

# QA on the simulator

Needs the MobileBuildMCP server (`.mcp.json`) and Xcode with the iPhone 17 simulator. If its tools
aren't available, say so and stop; don't fake QA with unit tests.

1. Read the spec's "How QA verifies it on the simulator", its Screens section and DESIGN.md.
2. Build and launch: `build_run_sim` (defaults come from `.mobilebuildmcp/config.yaml`).
   Fresh state unless the spec says otherwise: `erase_sims` only if asked, otherwise delete and
   reinstall the app.
3. For each step: act with `tap` / `type_text` / `swipe` / `gesture`, finding controls with
   `snapshot_ui` by accessibility identifier (`<screen>.<element>`); fall back to coordinates only if
   an identifier is missing (that's a finding too). Use `wait_for_ui` rather than sleeping.
   At every ★ take a `screenshot` and save it to `.claude/tmp/qa/<slug>/<nn>-<screen>-<variant>.png`.
4. Check each screenshot against the spec and DESIGN.md: right numbers (compare with the fixture's
   expected values), right units, empty/error states, no clipped or overlapping text, tappable
   targets, nothing that looks like a placeholder.
5. Repeat the variants the spec lists: kg and lb, Dynamic Type XXL, dark mode (`set_sim_appearance`),
   new user, offline if the feature syncs.
   Accessibility pass on every screen (ios-accessibility skill): `snapshot_ui` shows a meaningful label
   on every control and number (no "button", no raw SF Symbol names, no unlabeled images); reading
   order makes sense; nothing is clipped or truncated at the largest size; tap targets are at least
   44×44 pt; meaning never depends on colour alone. Visual pass (swiftui-design-principles skill):
   one focal point, consistent spacing and type, semantic colours that hold up in dark mode.
6. Every problem becomes a docs/BUGS.md entry (status open, found by qa-ios, exact steps,
   screenshot path). Don't fix bugs inside this skill.

Report:
```
QA <slug>: <n> steps, <m> screenshots, <k> variants
New bugs: none | BUG-<n> <symptom>, …
```
"No new bugs" is only valid if every step and variant actually ran; list any you couldn't run.
