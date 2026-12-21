# Ovra — Feature map

42 features in 8 areas. Phase 1 = MVP (log food, log workouts, see today). Phase 2 = wearables and depth. Phase 3 = AI coach. Phase 4 = launch and subscription. Each feature gets its own spec in `docs/features/<name>.md` (from `_TEMPLATE.md`) with acceptance criteria before it is built. The `<name>` is the slug in the first column.

| Slug | Area | Feature | What it does | Phase |
| --- | --- | --- | --- | --- |
| sign-in-with-apple | Account | Sign in with Apple | One-tap account; required by the App Store if any other login is offered | 1 |
| onboarding-profile | Account | Onboarding profile | Age, sex, height, weight, goal (cut, maintain, bulk), experience | 1 |
| starting-targets | Account | Starting targets | First calorie and macro targets from the profile | 1 |
| settings-and-units | Account | Settings and units | kg or lb, notifications, connected apps | 1 |
| units | Account | Units and step rounding | kg/lb conversion, rounding to the lifter's plate or step, Step type (OvraCore only) | 1 |
| delete-and-export | Account | Delete account and export data | Required by the App Store; user owns their data | 1 |
| daily-dashboard | Today | Daily dashboard | Calories and macros left, today's workout, readiness at a glance | 1 |
| coach-card | Today | Coach card | The day's main insight and any suggestion waiting for approval | 3 |
| food-search | Food | Food search | Find foods, verified generic first | 1 |
| barcode-scan | Food | Barcode scan | Scan a package, get the food in one step | 1 |
| food-diary | Food | Food diary | Breakfast, lunch, dinner, snacks for any day | 1 |
| serving-editor | Food | Serving editor | Change amount and unit before logging | 1 |
| quick-add | Food | Quick add | Log calories and macros without a food | 1 |
| custom-foods | Food | Custom foods and label scan | Create a food, or photograph a nutrition label to fill it in | 2 |
| saved-meals | Food | Saved meals and recipes | Log a usual meal in one tap | 2 |
| copy-day-or-meal | Food | Copy a day or meal | Repeat yesterday's breakfast | 1 |
| micronutrients | Food | Micronutrient view | Vitamins and minerals against daily needs | 2 |
| photo-logging | Food | Photo logging | Photo becomes a draft of foods and grams to confirm | 3 |
| voice-logging | Food | Voice logging | Say what you ate; same draft flow as photo | 3 |
| exercise-library | Training | Exercise library | About 80 common lifts with muscles and equipment, plus custom exercises users add themselves | 1 |
| templates | Training | Templates | Reusable routines such as Push, Pull, Legs | 1 |
| live-workout-logger | Training | Live workout logger | Log sets, reps, weight, RIR, with last time's numbers beside each set | 1 |
| rest-timer | Training | Rest timer | Starts when a set is ticked done, per-exercise times, Lock Screen countdown, one-tap RIR card | 1 |
| set-tags-supersets | Training | Set tags and supersets | Warm-up, failure, drop sets; grouped exercises | 2 |
| progression-rules | Training | Progression rules | ProgressionRule type, default rule (5–8, failure or 1 RIR, add at 9+), default steps per equipment, per-exercise overrides (OvraCore only) | 1 |
| next-session-targets | Training | Next-session suggestions | Suggests next weight and reps from each exercise's own progression rule; the user can change them | 1 |
| progression-settings | Training | Progression settings | Setup questionnaire for a default rule, plus per-exercise rules (rep range, effort, when to add weight, step size) | 1 |
| prs-and-e1rm | Training | PRs and estimated 1RM | Epley by default (Brzycki optional), working sets of 1–10 reps only | 1 |
| history-and-charts | Training | History and charts | Every session and lift over time | 1 |
| weekly-volume | Training | Weekly volume per muscle | Hard sets per muscle this week | 2 |
| program-adjustments | Training | Program adjustments | Approved deloads and lighter days change the plan | 3 |
| trend-weight | Body | Weigh-ins and trend weight | Daily weight smoothed into a trend line | 1 |
| measurements-photos | Body | Measurements and progress photos | Waist, arms, photos over time | 2 |
| apple-health-sync | Recovery | Apple Health sync | Sleep, HRV, resting HR, steps, weight from the phone | 2 |
| readiness-score | Recovery | Readiness score | Today against your own 28-day baseline | 2 |
| whoop-and-oura | Recovery | Whoop and Oura | Recovery-grade HRV from their own APIs | 2 |
| coach-chat | Coach | Coach chat | Ask why anything happened; answers from your data | 3 |
| suggestions-to-approve | Coach | Suggestions to approve | Calorie, deload and session changes wait for a yes | 3 |
| adaptive-targets | Coach | Adaptive targets | Real expenditure from intake and trend weight | 3 |
| weekly-check-in | Coach | Weekly check-in | One summary of the week across food, training, recovery | 3 |
| backend-and-sync | Platform | Backend and sync | Stores everything per user; works when signal is poor | 1 |
| notifications | Platform | Notifications | Rest timer, reminders, new suggestions | 2 |
| subscription | Platform | Subscription | Free tier plus paid coach features | 4 |
