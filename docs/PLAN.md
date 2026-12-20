# Ovra — Workspace Plan

## 1. Storage principle: GitHub is the source of truth

The full codebase lives on GitHub. The Mac keeps only what *can't* live in a public repo or what is needed to build and run the app.

| Lives on GitHub (public) | Lives locally only | Lives nowhere permanent |
|---|---|---|
| All source code | `.env` with real API keys | `node_modules/`, `Pods/`, `DerivedData/` |
| Docs, plans, design notes | Apple signing certs (in Keychain) | Build output |
| `CLAUDE.md`, design docs | Any personal test data | Simulator caches |
| `.env.example` (names only) | | |

**Keeping the local footprint small**
- Clone with `git clone --filter=blob:none` (pulls file history lazily).
- Delete and re-clone whenever space is tight — nothing important is lost, because everything except `.env` is on GitHub.
- Back up the `.env` in a password manager (e.g. 1Password / iCloud Keychain secure note), not in a folder.
- Periodically clear Xcode `DerivedData` and old simulators (`xcrun simctl delete unavailable`) — these are the biggest space hogs in iOS work.
- Later, consider GitHub Codespaces for non-iOS work (backend, AI agents) so those dependencies never touch the Mac.

## 2. Privacy & security baseline (public repo)

- [x] Strict `.gitignore` for secrets, signing files and health data
- [x] `.env.example` with names only (`backend/.env.example`)
- [ ] `SECURITY.md` with private vulnerability reporting
- [x] Commits authored with GitHub no-reply email
- [x] Secret scanning + push protection, Dependabot alerts
- [ ] GitHub account: Settings → Emails → "Keep my email addresses private" and "Block command line pushes that expose my email"
- [ ] Branch protection on `main`: require PRs and the `backend` check, no force-push (needed before Claude merges tier 1 PRs)
- [x] Architecture rule: no privileged keys in the app binary — AI and wearable calls go through a backend (CLAUDE.md product rule 6)

## 3. Roadmap

### Phase 0 — Foundations (now)
- [x] Repo created
- [x] Choose stack (see decisions below)
- [x] Write `CLAUDE.md`, working rules, skills and hooks
- [ ] Write `DESIGN.md`
- [ ] Create the Xcode project and the `OvraCore` package

### Phase 1 — Core loggers (MVP)
- [ ] Food logging (search + barcode) with macros/micros
- [ ] Workout logging with sets/reps/weight and progressive overload history
- [ ] Auth + per-user data storage

### Phase 2 — Wearables
- [ ] Apple HealthKit (sleep, HRV, resting HR, activity)
- [ ] Whoop API (recovery, strain)

### Phase 3 — AI layer
- [ ] Progression agent that adjusts training from performance + recovery + nutrition
- [ ] Weekly check-in / insights

### Phase 4 — Launch prep
- [ ] Privacy policy (health data), App Store review requirements for HealthKit
- [ ] Subscription model

## 4. Decisions

Full log with reasons: `docs/DECISIONS.md`.

- **App framework** — native Swift/SwiftUI, iOS only, minimum iOS 18.
- **Primary market** — United States. Users aged 16–32, intermediate lifters; under-18s allowed (coach never proposes a deficit deeper than 300 kcal for them; age rating and consent handled before launch).
- **Nutrition data** — free sources for now: USDA FoodData Central first, Open Food Facts for extra barcode coverage. Review paid options (e.g. FatSecret) before launch.
- **AI calls** — routed through the backend so the Anthropic key never ships in the app.
- **Agent design** — one coach the user talks to; training, nutrition, recovery and cross-domain specialists behind it; suggest-and-approve.
- **Backend** — Python (FastAPI + SQLAlchemy) on Supabase Postgres with row-level security, at least while prototyping.
- **Xcode layout** — plain Xcode project with synchronized folders, plus the `OvraCore` Swift package for all calculations.
- **Feature list** — see `docs/FEATURES.md`.
