# Brief for every fix package

You are one thread of several working on the Swift game "Archipelingo" at the same time. Read docs/NOTES.md first, then the
audit that owns your package (docs/PERF_AUDIT.md or docs/QUALITY_AUDIT.md).

## The owner's standard and permission, in their words

"I want this project to run as fast as it provably can, and its code to be as clean as it can be made without changing what it
does. I've been burned by confident claims that turned out to be guesses, so what I care about most is the standard of proof."

"Prove the limits. For each thing you optimise, derive a lower bound on its cost and prove it, either with a mathematical argument
from the work the task must do or with a committed, reproducible probe. That proved bound is the target, and the gap between it and
today's measurement is the work remaining. A speed you observed is not a bound, and an estimate is labelled as an estimate. Words
like 'cannot', 'floor' and 'limit' appear only beside their proof. 'Not proved yet' is a fine answer."

"Prove behaviour did not change. ... When a change rests on a shortcut or a merged duplicate, commit a check that compares it
against the plain version, exhaustively where possible, and report how many cases ran and how many differed."

"Measure instead of asserting. Performance claims are before and after numbers from a committed benchmark, old and new run back to
back in the same environment. Quality claims are before and after values of metrics you defined up front, each with the command
that produces it. Cite what each claim rests on: file and line, commit, or command and output. Say when something is inferred."

"Quality work here means making existing code cleaner and safer with identical behaviour. It does not mean new features, new
abstractions for hypothetical needs, or redesigns."

"Keep changes small and single-purpose, with the commands, numbers and proof in each description."

"You have my full permission to do whatever these goals need inside this project's repositories: branch, push, merge once the
proofs and the project's checks pass, rewrite or delete code, tests, tools and documents, install tools, change build and CI
configuration, and start as many threads as the work can use. When something is unclear, take the reading that best serves the
goals, note which you took in one line, and continue."

## Rules of this workshop

1. Work only in the worktree you were given. Never edit or commit in /home/claude/ios/app or another thread's worktree.
2. Edit only the files your package owns. If a fix needs a line in a file you do not own, stop short of it and say so in your
   report; the coordinator will sequence it.
3. Before any change: `tools/build-linux.sh build/old` and keep that binary as "old". Your baseline numbers come from running the
   benchmark or the metrics on it yourself, not from the audit document.
4. One purpose per commit. Each commit message carries: what changed, the proof of the bound (argument or probe name) where the
   commit is an optimisation, the before and after numbers with the exact commands, and the identity result.
5. Identity: `tools/golden.sh check` must print IDENTICAL on your final binary. Where your change replaces a computation with a
   faster or shared one, also commit an equivalence check that runs the old computation (kept as a reference function in
   Linux/, never in Core/) against the new one over every input you can enumerate, and prints "cases N, different D". D must be 0.
6. Performance numbers: instruction counts from `CASES="..." tools/bench.sh` with `BIN=build/old` and then `BIN=build/core_test`,
   back to back. Wall time is secondary and noisy here (2 cores, other threads compiling). Add benchmark cases or probes only by
   appending to Linux/bench.swift (shared file: append at the end of the case list, touch nothing else in it).
7. Bounds: state the lower bound you are aiming at and how it is proved. If you tighten or add a bound, prove it or commit a
   probe. After your change, report the remaining gap. If you stop short of the bound, say what is left and why.
8. The phone build must still compile: `./build.sh` must not print COMPILE FAILED.
9. Do not merge. A separate reviewer with fresh context will verify your proofs and identity checks first.
10. Add what you learned (traps, confirmed approaches, corrections) to docs/NOTES.md, appending only.
11. Keep your own context small: grep and head; never print whole files or whole profiles.
12. Your final report (under 350 words): branch and commits; for each change the bound, its proof, before and after numbers with
    commands; identity result (golden line count, equivalence cases run and differing); what remains to the bound; anything
    unverified, stated plainly.
