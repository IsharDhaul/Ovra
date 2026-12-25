# Food search (backend endpoint)

| Field | Value |
|---|---|
| Slug | `food-search` (backend half; the search screen comes with `food-diary`) |
| Phase | 1 (wave 3, but needs no Xcode, so it can be built during wave 2) |
| Tier | 3: the rules for which nutrient values to trust go in `backend/app/domain/rules/`, and `backend/.env.example` gains one name. Ishar approves this spec before any code. |
| Status | reviewed (plan-review, 2026-12-24); waiting for Ishar's approval |
| Branch | `feat/food-search`, cut from `main` |

## Summary
The backend can answer "find me this food". It asks USDA FoodData Central first, falls back to Open
Food Facts, and returns one tidy list with calories and macros exactly as those databases state them.
Nothing changes on screen yet.

## User story
As an intermediate lifter, I want to type a food and see trustworthy matches, plain foods first, so
that I can log what I ate without checking the numbers myself.

## Screens
None. No app code changes. Loading, empty, error and offline states belong to the search screen
(`food-diary`); the answer below gives it what it needs to tell them apart.
- Design reference: none needed (DESIGN.md does not exist yet).

## Data touched
| Data | Read / write | Where it lives | Units |
|---|---|---|---|
| Foods, generic and branded | read | USDA FoodData Central, over HTTPS | kcal and g, per 100 g or 100 ml |
| Foods, packaged | read | Open Food Facts, over HTTPS | kcal and g, per 100 g or 100 ml |
| The search text | passed on, never stored or logged | sent to those two services, without a user id | none |

New tables, columns or RLS policies? **No.** Nothing is stored; logging a food is `food-diary`'s job.
Numbers this feature computes: **none.** It picks and passes on values. The rules for which value to
pick and which foods to refuse live in one place, `backend/app/domain/rules/foods.py`.

## How it works

### Request
`POST /v1/foods/search`, signed in through the existing `current_user_id`:
```json
{"query": "greek yogurt"}
```
It is a POST so that what someone eats never lands in a URL, and so in an access log.

The query is cleaned once, before either service sees it: apostrophes (`'` and `’`) are removed, every
other character that isn't a letter, accent mark or digit becomes a space, spaces collapse, and it is
lowercased. Quotes, brackets and colons can make the services answer `400`, and capital `AND`/`OR`/`NOT`
are search operators. Apostrophes go rather than become spaces because "ben jerry s" finds nothing
while "ben jerrys" finds Ben & Jerry's. The cleaned query must be 2–100 characters.

### Answer
```json
{
  "foods": [{
    "id": "fdc:2038865", "source": "usda_fdc", "kind": "branded",
    "name": "GREEK YOGURT", "brand": "CHOBANI", "barcode": "894700010038",
    "basis": "100g", "kcal": 80.0, "protein_g": 8.67, "carbs_g": 10.7, "fat_g": 0.0,
    "serving": {"amount": 150.0, "unit": "g", "label": "1 CONTAINER"}
  }],
  "sources": {"usda_fdc": "ok", "open_food_facts": "not_needed"}
}
```
- `id` is `fdc:<fdcId>` or `off:<code>`; `source` uses the names already in `fixtures/demo_lifter.json`.
- `kind` is `generic` or `branded`; every Open Food Facts food is `branded`. `brand`, `barcode`,
  `serving` and the serving's `label` may be null; nothing else may. USDA's brand is `brandName`, else
  `brandOwner`.
- `basis` is `100g` or `100ml`: what the four numbers are per. **Liquids are per 100 ml**, so the
  serving editor must not treat them as grams.
- `serving` is null when the service gives no positive amount in the same unit as `basis`. USDA's search
  gives none for generic foods. No amount is ever guessed.

| Source status | Meaning |
|---|---|
| `ok` | asked and answered |
| `not_needed` | Open Food Facts only: USDA already had enough |
| `not_configured` | Open Food Facts only: no contact address is set |
| `rate_limited` | the service's limit, or our own cap, was reached |
| `unavailable` | too slow, connection failure, any other error status, or an unreadable answer |

| Status | When |
|---|---|
| `200` | there are foods, or every service asked answered and there are none |
| `401` | not signed in; neither service is called |
| `413` | the body is over 4 KB; reading stops there |
| `422` | the body isn't exactly `{"query": text}`, or the cleaned query is under 2 or over 100 characters. The answer never repeats what was sent. |
| `503` | `USDA_FDC_API_KEY` is missing, or no foods were found **and** a service was `rate_limited` or `unavailable`. "Nothing found" is only said when it is known. |

Errors have FastAPI's usual shape, `{"detail": "<fixed text>"}`. They are checked in this order: `401`,
`413`, `422`, `503`. So the route reads the body by hand, as `backend/app/sync/routes.py` does; a declared
body model would answer `422` to a signed-out caller and repeat the input.

### Order
1. **USDA, two requests at once:** generic (Foundation, SR Legacy, Survey (FNDDS)) and Branded, 25 each.
   One mixed request would let thousands of branded items push the plain food off the list.
2. **Open Food Facts, only if** those give fewer than 10 different usable foods, or either request
   failed. 25 asked.
3. The list is up to 15 generic, then up to 10 branded, then up to 10 from Open Food Facts. Within each
   group the service's own order is kept.
4. A branded food whose barcode is already in the list is left out. Barcodes are compared without leading
   zeros, because one product can appear as 12 digits in USDA and 13 in Open Food Facts. The first one
   wins, so USDA beats Open Food Facts. The barcode returned is the one the service gave. This happens
   before the limits in step 3, so a duplicate never uses up a place.

If one USDA request fails, foods from the other are still returned and `usda_fdc` shows the failure
(`rate_limited` if either was, else `unavailable`).

### Which foods are usable
Checked in `backend/app/domain/rules/foods.py`, so loosening a rule later is always
tier 3. A food that fails is left out, never repaired:
- **All four numbers are present.** Missing is not zero: a live search returned a Chobani yogurt with no
  nutrients at all. Numbers must be real, finite JSON numbers.
- **Calories come from the database**, never from 4/4/9 or from kilojoules. For USDA: nutrient 1008, else
  2048 (Atwater specific), else 2047 (Atwater general). 21 of 26 Foundation foods in a live sample had
  no 1008.
- **Protein 1003, fat 1004, carbohydrate 1005** for USDA; `energy-kcal_100g`, `proteins_100g`, `fat_100g`,
  `carbohydrates_100g` for Open Food Facts. Its estimated nutrients are never used.
- **The numbers are possible:** none below 0; at most 950 kcal; protein + fat + carbohydrate at most 105 g
  per 100 g, or 150 g per 100 ml (honey is denser than water). The sum is only a check, never returned.
- **The basis is known.** USDA generic foods are per 100 g. USDA branded: serving unit `g`/`GRM` or
  `ml`/`MLT`, any case; anything else is left out. Open Food Facts has three clues, `nutrition_data_per`,
  the serving unit and the package unit, read in this order:
  1. A serving or package in grams, while either of the other two clues says millilitres, contradicts
     itself: left out. Ice cream with a 30 g serving in a 500 ml tub is one; guessing would be wrong by its
     density.
  2. `100g` with a package in millilitres and no serving unit: left out, for the same reason.
  3. Otherwise, any clue says millilitres: per 100 ml. This includes `100g` with a serving in ml, which is
     common for milk because `100g` is that site's default.
  4. Any clue says grams: per 100 g.
  5. No clue: left out.
- It has a name and an id. Open Food Facts brands lose their `xx:` prefix; the first brand is used.

### Calling the services
Checked against the live services on 2026-12-24. USDA's published schema is out of date (it lists neither
`nutrientId` nor `requireAllWords`, and both work), so the recordings, not the schema, are the reference.

| | USDA FoodData Central | Open Food Facts |
|---|---|---|
| Request | `POST https://api.nal.usda.gov/fdc/v1/foods/search` with `query`, `dataType`, `pageSize`, `requireAllWords: true` | `POST https://search.openfoodfacts.org/search` with `q`, `page_size`, `langs: ["en"]`, `fields` |
| Identifies us by | `X-Api-Key` header, never the URL, because HTTP libraries log URLs | `User-Agent: Ovra/<version> (<contact>)`, the form they ask for |
| Their limit | 1,000 requests an hour per IP address, so about 500 searches; then `429` | 10 searches a minute per IP address, then a possible ban. Stated for their main site; nothing we found states one for this host, so the same is assumed. |
| Our guard | a `429` is reported as `rate_limited` | at most 10 calls in any 60 seconds, for the whole server; beyond that it isn't called |
| Time allowed | 4 seconds in total | 4 seconds in total |

- Open Food Facts' `/api/v2/search` can't be used: it has no free-text search.
- "In total" is a deadline around the whole call. `httpx`'s own timeout restarts with every chunk received.
- No retries and no redirects followed, so the key can't be forwarded elsewhere.
- A `401` or `403` from USDA means a bad key: `unavailable` to the caller, an error in the log.
- The app must search when the user submits, not on every letter. Open Food Facts blocks apps that do that.
- Logs hold counts, source statuses and durations; never the query, the key or the contact address.

### Files in scope
```
backend/app/main.py                     router; the HTTP client is passed in, as the sync store is
backend/app/config.py                   one new setting
backend/app/foods/{__init__,routes,service,usda,open_food_facts}.py   HTTP; which service to ask; adapters
backend/app/domain/rules/{__init__,foods}.py   the Food type, usable-food rules, choice of energy and basis (tier 3)
backend/app/domain/food_search.py       query cleaning, order, limits and duplicates
backend/tests/test_food_search.py, test_food_adapters.py, test_foods_domain.py, food_fakes.py
backend/tests/recordings/foods/*.json   recorded answers
backend/tests/record_food_responses.py  refreshes them; run by hand, never by pytest
backend/.env.example                    one new name, no value
backend/pyproject.toml, uv.lock         httpx moves from test-only to runtime
docs/{TESTING,DECISIONS,PROGRESS}.md, this spec
```
No change to `supabase/`, `ios/`, `backend/app/auth/`, existing fixtures or existing tests. docs/TESTING.md
gains the new guards under R3, R4 and R8.

**Size:** if the code and tests pass 800 lines without the recordings, split into two PRs, both tier 3:
- **(a)** USDA only. `open_food_facts` is always `not_configured`, so the answer's shape never changes.
- **(b)** Open Food Facts: its adapter, cap, setting and basis rule, with AC9, AC14 and the Open Food Facts
  parts of AC1, AC4, AC7, AC10, AC11, AC13, AC18 and AC19.

## Product rules that apply
- [x] 1 No model arithmetic — no model is involved, and no number returned is calculated.
- [x] 2 Nutrients from the database only — each value is passed on as USDA or Open Food Facts states it,
  with its source. Incomplete foods are left out, not filled in.
- [ ] 3 Suggest and approve — changes no plan.
- [ ] 4 SDNN and RMSSD kept apart — no HRV.
- [ ] 5 Under-18 deficit ≤ 300 kcal — no targets.
- [x] 6 No secrets in the app — the app calls only our backend. The key stays in the backend's local
  environment file; only names are committed, and recordings are checked for keys (AC20).

## Edge cases
- **R3 rounding** · values pass through unrounded; calories aren't recomputed → AC1, AC5
- **R4 barcodes** · 12 and 13 digits for one product → AC10. Check digits and UPC-E wait for `barcode-scan`.
- **R8 nothing there** · no matches is an empty list, not an error → AC12
- **R10 locales** · accents and non-English letters survive cleaning; energy is always kcal → AC3
- **Missing isn't zero** (the idea behind R6) → AC6
- **Liquids** per 100 ml → AC7 · **Impossible numbers** in crowd-sourced data → AC8
- **A service is down, slow, over its limit or answering nonsense** → AC11, AC13, AC14, AC16
- **Signed-out callers** could use up our limits → AC15
- R1, R2, R5, R6, R7, R9, R11, R12 · do not apply: no weights lifted, times, sync, HealthKit, HRV, ages,
  model text or stored rows.

## Acceptance criteria
All tests are in the fast suite. They run the real endpoint and adapters; only the HTTP transport is
replaced (`httpx.MockTransport`), and it answers from the recordings. An unexpected request fails the test.
Recordings are real answers cut down to the foods and fields the tests need. Cases nobody can record on
demand are small edits made in the test, in plain sight. The clock and the 4-second limit are passed in.

**The right foods and numbers**
- [ ] AC1 Given the recorded "greek yogurt" answers, when searched, then one USDA food and one Open Food Facts food equal the expected answers written out in the test, field for field and unrounded → `backend/tests/test_food_search.py::test_search_returns_foods_exactly_as_the_database_states_them`
- [ ] AC2 Given more matches than fit, then 15 generic come first, then 10 branded, each in the service's order → `test_food_search.py::test_generic_foods_come_before_branded`
- [ ] AC3 Given `Ben & Jerry's (half "baked`, `2% milk` and `AND: Crème`, then the cleaned queries are `ben jerrys half baked`, `2 milk` and `and crème` → `test_foods_domain.py::test_query_is_cleaned_before_it_is_sent`
- [ ] AC4 Given a search, then USDA gets the cleaned query, the two dataType lists, `requireAllWords` and the key in `X-Api-Key` only; Open Food Facts gets the cleaned query and the `User-Agent`, and no key; a redirect isn't followed → `test_food_adapters.py::test_requests_match_what_each_service_expects`
- [ ] AC5 Given foods with 1008, with only 2048 and 2047, with only 2047, and with only kilojoules, then calories are 1008, 2048 and 2047, and the last food is left out → `test_food_adapters.py::test_energy_comes_from_the_database_in_a_fixed_order`
- [ ] AC6 Given a food with any of the four numbers missing, null, text, NaN or infinite, then it is left out; a real 0 is kept → `test_foods_domain.py::test_missing_nutrients_are_never_zero`
- [ ] AC7 Given each case in the basis rule, including `MLT`, `GRM`, no clue, `100g` with a serving in ml, `100g` with only an ml package, and both contradictions (`100ml` with a gram serving; a gram serving in an ml package), then basis is `100g`, `100ml` or the food is left out; a serving in the other unit is null → `test_food_adapters.py::test_liquids_are_per_100_ml`
- [ ] AC8 Given values just inside and just outside each limit, then only the outside ones are left out → `test_foods_domain.py::test_impossible_foods_are_left_out`

**USDA first, Open Food Facts second**
- [ ] AC9 Given 10 usable USDA foods, then Open Food Facts isn't called and is `not_needed`; given 9, it is called and at most 10 of its foods come last → `test_food_search.py::test_open_food_facts_is_asked_only_when_usda_has_too_few`
- [ ] AC10 Given one product as 12 digits in USDA and 13 in Open Food Facts, or twice in USDA, then the first one appears and the other doesn't; foods without a barcode are never merged → `test_foods_domain.py::test_same_barcode_appears_once_and_usda_wins`
- [ ] AC11 Given USDA never finishes answering, or answers `429` (recorded), `403` (recorded), `500` or text that isn't JSON, then Open Food Facts is asked, its foods come back with `200`, and `usda_fdc` says why; if only one USDA request fails and the other gives 10 or more foods, those are kept and Open Food Facts is still asked → `test_food_search.py::test_usda_failure_falls_back_to_open_food_facts`

**Honest about failure**
- [ ] AC12 Given both services answer with no matches, then `200` with an empty list → `test_food_search.py::test_no_matches_is_an_empty_list`
- [ ] AC13 Given Open Food Facts never finishes answering, or answers `429`, `500` or text that isn't JSON, then it is `unavailable`, `rate_limited`, `unavailable` and `unavailable`; with some USDA foods the answer is `200`, with none it is `503`; both services failing is `503` → `test_food_search.py::test_nothing_found_is_only_said_when_known`
- [ ] AC14 Given 10 Open Food Facts calls within 60 seconds, then the 11th isn't sent and is `rate_limited`; once the first is 60 seconds old, one is sent again → `test_food_search.py::test_open_food_facts_is_never_called_more_than_10_times_a_minute`
- [ ] AC15 Given no token or a wrong one, even with invalid JSON or no USDA key, then `401` and no service is called → `test_food_search.py::test_search_needs_sign_in`
- [ ] AC16 Given malformed foods among good ones (not an object, no name, no id, nutrients not a list), then only those are missing → `test_food_adapters.py::test_one_bad_food_does_not_spoil_the_rest`
- [ ] AC17 Given a missing, non-text, 1-character, 101-character or punctuation-only query, an extra field, or invalid JSON, then `422`; given a body over 4 KB, then `413`; no service is called and the answer doesn't repeat the input → `test_food_search.py::test_bad_queries_are_refused_without_repeating_them`

**Keys and privacy**
- [ ] AC18 Given no `USDA_FDC_API_KEY`, then `503` (`422` if the query is bad too) and no service is called; given no contact, then Open Food Facts isn't called and is `not_configured`; `/health` works in both cases → `test_food_search.py::test_missing_settings_are_reported_clearly`
- [ ] AC19 Given success, each failure in AC11 and AC13, and a refused query, then the key, the contact and the query appear in no log (all loggers, DEBUG), and the key and contact in no answer → `test_food_search.py::test_key_contact_and_query_never_leak`
- [ ] AC20 Given every file in `recordings/foods/`, then it holds only an answer's status and body: no request, header, key or email address → `test_food_adapters.py::test_recordings_hold_no_secrets`
- [ ] AC21 Given a guard that covers every test in the three files, when a test opens a network connection or looks up a host, then it fails; the guard is proved by trying both → `test_food_search.py::test_the_network_is_blocked`

## Out of scope
- The search screen and recent foods → `food-diary`. That screen must credit Open Food Facts with a link
  (its licence, ODbL, requires attribution) and USDA (requested).
- Scaling to a serving and totals (`servingScalesFromPer100g`) → `serving-editor`, in OvraCore.
- Barcode lookup → `barcode-scan`. Fibre, sugar, sodium and the rest → `micronutrients`. Household measures
  for generic foods ("1 medium banana") need a second USDA request → `serving-editor`.
- Storing or caching foods, further pages, better ranking, other languages. Storing Open Food Facts data
  needs a look at the ODbL's share-alike terms first → `food-diary`.
- Limits per user, and limits shared by several server processes → before anyone else uses it (wave 4).

## How QA verifies it on the simulator
None: no screens. Verified by commands, with output pasted in the PR:
1. `make test-backend` with the new tests and no feature code: they fail (red run).
2. `make test-backend` after: exit 0, each AC test passed, existing tests unchanged. AC21 proves no network.
3. `make lint-backend`, `make pr-tier` (Tier 3), `git diff --stat origin/main` (only files in scope).
4. By hand, if a real key is set locally: start the server and search "chicken breast". If there is no key,
   the PR says this wasn't done.

## Open questions
Ishar's okay is needed before the build starts (tier 3). Each question has a default, used unless Ishar
overrules it.

**Environment variables the build will need**
| Name | New? | Without it |
|---|---|---|
| `USDA_FDC_API_KEY` | no, already in `.env.example` | search answers `503`. A free key comes from https://api.data.gov/signup/ |
| `OPEN_FOOD_FACTS_CONTACT` | **yes** | Open Food Facts is skipped; USDA still works |
| `OVRA_ENV`, `OVRA_DEV_USER_ID`, `OVRA_DEV_TOKEN` | no | every search answers `401` |

**Decisions for Ishar**
1. **Contact address.** Open Food Facts asks for a contact email in every request, so whatever is set there
   is sent to them. Default: a setting that is off until you fill it in; a project address suits it better
   than a personal one.
2. **`httpx` becomes a runtime dependency.** It is already installed for tests. Default: yes.
3. **When to ask Open Food Facts.** Default: only when USDA has fewer than 10 usable foods or fails. It
   protects their limit and keeps weaker data out, but a product USDA lacks can stay hidden behind 10 loose
   matches. The alternative is a "search more" button that asks for it.
4. **Foods missing calories or any macro are left out.** Default: yes. The alternative is showing them with
   gaps, which every later total would have to handle.

**Smaller defaults chosen**
- `POST`, not `GET`; one cleaned query for both services; every word must match.
- 15 generic, 10 branded, 10 Open Food Facts; 25 asked of each; no paging.
- Calories for Foundation foods: Atwater specific before general. We found no USDA preference.
- "Impossible" means over 950 kcal, or macros over 105 g per 100 g (150 g per 100 ml).
- An Open Food Facts food marked `100g` but served in millilitres counts as a liquid, unless its package is
  in grams. This is a judgement, not something they state. With only a package in millilitres it is left out,
  which loses some drinks.
- Request bodies stop at 4 KB. 4 seconds per service, no retries, no cache; so about 8 seconds at worst.
- Our own cap of 10 Open Food Facts calls a minute counts one server process.
- Only calories and three macros. USDA counts fibre inside carbohydrate; European labels, common in Open
  Food Facts, don't. Values are passed on as stated, so the two sources can differ slightly.
- Recordings live in `backend/tests/recordings/`, not `fixtures/`, because Swift doesn't read them.
