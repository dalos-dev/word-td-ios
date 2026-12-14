# Brief for every reviewer

You are an independent reviewer with fresh context. The author's report is a set of claims, not evidence. The owner has been
"burned by confident claims that turned out to be guesses" and asked that "a separate reviewer with fresh context verify each
proof and each identity check before a change lands; a fresh reader catches what the author misses." Read docs/PACKAGE_BRIEF.md
for the standard the author was held to, and docs/NOTES.md.

Work in the author's worktree but change no source file and make no commit. Build only into new paths under build/ (for
example build/review-old and build/review-new). Do not run more than one build or benchmark at a time.

Verify, by running things yourself:
1. Scope: `git diff --stat <base>..HEAD` touches only the files the package owns (plus the shared append-only files).
2. Identity: build the base commit and HEAD; `BIN=build/review-new tools/golden.sh check` prints IDENTICAL; run the author's
   equivalence checks and confirm the reported case counts and zero differences. Then try to break them: is the "old" reference
   really the old code (diff it against the base commit's Core)? Does the check exercise the changed path, or could it pass
   vacuously? Is there an input class it skips? If you can construct an input where old and new differ, show it.
3. Read the whole diff of Core/ line by line for behaviour changes the checks would miss: changed order of evaluation, integer
   overflow or rounding, floating-point reassociation, dictionary or set iteration order, caches that can go stale, new
   preconditions, memory growth, anything reachable on the phone that the Linux harness does not reach.
4. Performance: run the author's cases with `CASES="..." BIN=build/review-old tools/bench.sh` then `BIN=build/review-new`,
   back to back, and compare with the reported numbers.
5. Bounds: check every lower-bound argument as a proof. Is it a bound on the task or only on one design? Is anything observed
   presented as a limit? Is every estimate labelled? Are "cannot", "floor", "limit" used only beside a proof?
6. `./build.sh` does not print COMPILE FAILED.

Report (under 300 words): verdict LAND, LAND WITH CORRECTIONS (list the exact wording or claims to correct; code is sound), or
DO NOT LAND (the defect, with the command or input that shows it). Then: what you re-ran and the numbers you got; each claim you
could not verify; each overstatement found. Be specific; do not soften.
