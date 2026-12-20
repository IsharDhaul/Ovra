# Vendored third-party skills

Copied into the repo (not installed globally) so every session, the Mac and cloud runs get the same
pinned version, and nothing updates without a reviewed PR. Each folder keeps its original LICENSE.
Only SKILL.md and references/ were copied; icons and other-tool config files were left out.
The files are unchanged; Ovra's overrides live below and in CLAUDE.md, not in the skills.

| Skill | Source | Commit | License | Used for |
|---|---|---|---|---|
| `swiftui-pro` | github.com/twostraws/SwiftUI-Agent-Skill (Paul Hudson) | f2920b6 | MIT | Writing and reviewing SwiftUI: modern APIs, data flow, navigation, HIG, accessibility, performance |
| `swiftui-design-principles` | github.com/arjitj2/swiftui-design-principles | 791d22d | MIT | Visual polish: spacing grid, type hierarchy, semantic colour, restraint |
| `ios-accessibility` | github.com/dadederk/iOS-Accessibility-Agent-Skill (Daniel Devesa Derksen-Staats) | dcc3a36 | MIT | VoiceOver, Dynamic Type, Voice Control, contrast, accessibility testing |

## Ovra overrides (these win over the skills)
1. **DESIGN.md decides Ovra's look** (colours, type, components). The skills decide how to build it well.
2. **Text uses Dynamic Type text styles**, never fixed `.system(size:)`. swiftui-design-principles shows
   fixed sizes; apply its hierarchy and weight ideas through text styles instead.
3. **Deployment target stays iOS 18.** swiftui-pro assumes the newest iOS; anything newer than 18
   (e.g. Liquid Glass) goes behind `if #available` with an iOS 18 fallback.
4. docs/SWIFT.md wins on project conventions where it is more specific.

## Updating one
A tier 3 PR: copy the new version over the folder, update the commit above, and read the whole diff
for anything that isn't Swift/iOS guidance (network calls, scripts, instructions about other tools)
before merging.

## Considered and not vendored (2026-12-20)
- AvdLee/SwiftUI-Agent-Skill: good, but ~1 MB with Instruments scripts and overlaps swiftui-pro.
- Dimillian/Skills swiftui-ui-patterns: overlaps swiftui-pro; revisit if navigation patterns get messy.
- nextlevelbuilder/ui-ux-pro-max: mostly web; 4 MB with Python search scripts. Useful for exploring a
  design system while writing DESIGN.md, not for SwiftUI code.
- pbakaus/impeccable: web-focused (checks pages in a browser); fits the DESIGN.md mock-ups, not the app.
- dpearson2699/swift-ios-skills: 80+ skills targeting iOS 26+, PolyForm licence.
