# Working notes: lessons, confirmed approaches, corrections

Read this before starting any package. Add to it when you learn something another thread would need.

## Ground rules (owner's words)
- "Prove the limits": every optimisation has a lower bound proved by argument or by a committed, reproducible probe. A speed you observed is not a bound. An estimate is labelled an estimate. "cannot", "floor", "limit" appear only beside their proof. "Not proved yet" is a fine answer.
- "Prove behaviour did not change": `tools/golden.sh check` must print IDENTICAL before a change lands.
- "Measure instead of asserting": before and after numbers from a committed benchmark, old and new back to back in the same environment.
- Quality work = cleaner and safer with identical behaviour. No new features, no abstractions for hypothetical needs, no redesigns.

## Confirmed facts
- Build: `tools/build-linux.sh [out]` (Swift 5.8, -O, whole Core + Linux). About 60 to 90 s on this 2-core box.
- Identity check: `tools/golden.sh check` (about 45 s). 17 hashes: three scripted games through the real screens (every drawing command and picture, plus the save file), unit checks, four rules-engine traces, a 20,000-touch fuzz, landmark and erasure sheets.
- The check needs `SWIFT_DETERMINISTIC_HASHING=1` (set inside the script). Without it, two runs of the same binary differ only in dictionary key order in save.json and in one printed dictionary. Verified by diffing two runs with and without the variable (2026-12-14).
- The phone build is `./build.sh` (cross-compiles Core + iOS/main.swift, prints COMPILE FAILED on error). It must still compile after every change.
- `valgrind` is installed: `valgrind --tool=callgrind` gives instruction counts that do not depend on what else the machine is doing. Wall-clock timings on this box are noisy when other threads compile; use instruction counts for comparisons and report wall time only from quiet back-to-back runs.
- Benchmark: `tools/bench.sh` (all cases; 19 minutes with `IR_RUNS=2` on this box, not timed with 1; `CASES="a b"` for some, `BIN=path` for another binary, `IR_RUNS=2` to see the spread, `KEEP=dir` to keep callgrind files). Cases live in `Linux/bench.swift`; `probe_*` cases do only irreducible work. Baseline, profiles, bounds and fix packages: `docs/PERF_AUDIT.md`.
- Instruction counts from `tools/bench.sh` repeated exactly (spread 0 on all 40 cases, two runs each, 2026-12-14). Counts taken by hand in another shell environment differed by 0.07 %: compare only numbers the script produced.
- A case with `reps: 1` is measured cold; all others are measured after one warm-up pass (the first stone picture of a process costs three times a later one).
- The repository is local only (no remote is reachable from here). "Merge" means merge into `master` in /home/claude/ios/app.

## Corrections
- 2026-12-14: a scripted text replacement once deleted the body of the bot code because its start marker matched earlier in the file than expected. Always assert that a marker is unique before slicing by it, and build + run `tools/golden.sh check` after every edit.

## Package B (lexicon and word search), 2026-12-14
- Equivalence check: `SWIFT_DETERMINISTIC_HASHING=1 build/core_test equiv_words` (about 5 minutes; `quick` runs one rack in fifty). The old lexicon lives on as `RefLexicon` in Linux/equiv_words.swift. Keep the made-up word lists: a fault in the new parse (a word struck out by zeroing its sort key, which broke the binary search for the next one) showed in 33,916 entries of the made-up lists and in none of the shipped list.
- Order of `entries` and `lexPowers` is kept by making the same inserts in the same order. Do not give `lexPowers` a reserved capacity: a dictionary that grows re-inserts its keys in bucket order at each growth, so one that never grows can lay colliding keys out differently (reasoned from how the growth works, not measured). Its 16 growths cost 15.0 million Ir of lexicon_init.
- Trap, for hot loops in a class: fill local arrays and dictionaries and assign them to the stored properties at the end. Inserting straight into a stored property (or the global `lexPowers`) pays an access check per insert.
- Trap: an array of tuples that hold a String is moved through generic copy and destroy calls. Sorting `(key, flags, word)` cost 35 million Ir; sorting `(key, tag)` with the words in a second array cost 9.7 million.
- `[UInt64].sort()` cost 26.8 million Ir for 78,893 keys in hash order (340 Ir a key). Three counting passes of 15 bits cost 6.1 million.
- Trap: a scan loop that also handles its hits compiled to 22 instructions a step (objdump; the cause, hit-path values kept alive across the loop, is inferred). A tight inner `while` that only skips, with the hit path after it, compiled to 13.
- `probe_scan_words` (394,916 Ir a rack) is not a floor: `rackQuality` now costs 266,244 Ir a rack with the same number of tests (four words to a step). Only the count of tests is proved.
- Correction to "instruction counts repeated exactly": for the cold case lexicon_init two runs of one binary gave 1,252,106,578 and 1,252,093,252 (0.001 % apart), and build/old gave 1,232,669,053 and 1,232,723,545. Warm cases repeated exactly.
- Trap: a benchmark set-up that copied the whole word list once per word (`Array(w.utf8)` inside the loop) ran for more than ten minutes. Stop your own background task by its id, not by a process-name pattern: other threads run binaries with the same names.
