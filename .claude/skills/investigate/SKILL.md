---
name: investigate
description: Ovra's bug process - reproduce, find the root cause, fix with a regression test, record it in docs/BUGS.md. Use for any bug, failing test, crash, wrong number or unexpected behaviour, before proposing a fix.
---

# Investigate

1. **Record.** Add or find the entry in docs/BUGS.md (next BUG-<n>, status open). Branch `fix/<slug>`.
2. **Reproduce.** Write the smallest test that shows the bug, at the lowest layer that can
   (OvraCore → app → UI test → recorded qa-ios steps only if nothing else works). Use fixtures/.
   Run it and show it failing **for the reason in the symptom**. Commit it (`test: reproduce BUG-<n>`).
   Can't reproduce? Gather evidence (logs, the exact input, time zone, units, locale); don't guess.
3. **Root cause.** Read the error and the code path fully. Check recent changes (`git log -p`).
   Trace the bad value back to where it is created, not where it shows. Write one hypothesis:
   "X happens because Y". Test it with the smallest check (a print, an assertion, a narrower test).
4. **Fix.** Change only what the confirmed cause needs. Run the reproduction test (green), then the
   whole suite for that area. Show both outputs.
5. **Count attempts.** Each fix that doesn't turn the test green is an attempt: note the hypothesis
   and result under Attempts in BUGS.md. Back to step 3 with what you learned.
   **After 3 failed attempts, stop.** Set status `stuck`, write all attempts and what you now
   suspect about the design, and ask Ishar. Don't try a fourth.
6. **Close.** Fill Root cause, Fix, Regression test and the date. If it matches a risk in
   docs/TESTING.md, add the test under that risk; if it's a new kind of bug, add a risk.

Never: change an existing test's assertion to match the current output, skip or delete a test,
widen a tolerance, catch-and-ignore the error, or fix the symptom where the value is displayed.
If you believe an existing test is wrong, stop and ask Ishar with your evidence.
