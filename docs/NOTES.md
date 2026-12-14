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

## Package C (the Archipelago, Core/Strand.swift), 2026-12-14
- Equivalence check: `build/core_test equiv_strand` (Linux/equiv_strand.swift). `RefStrand` there is the chart code of 8436011. It compares every stored field for the real lexicon (530,206 comparisons), 11 whole-chart pictures, 824 views, 200 glass pictures and 17 made-up word lists (5,804,024 comparisons), and ends with a control that must differ. All 0 different at 77c7d39.
- "The comparators are total orders" is true, and why: the word order is (score, word) and the list has no two equal words (dictionary keys, sorted, Words.swift:114; the check prints "strictly ascending: yes"); the three pixel orders end on the pixel index. Since the list is ascending, (score, word) order equals (score, list position) order, which is what lets a stable counting sort replace the comparison sort.
- New precondition: `Strand.init(words:)` needs an ascending list (ties and `index(of:)`, now a binary search, rely on it). The check's first run caught my own made-up list that was not ascending: the check fails loudly on that now.
- Bounds for building the chart. Count (proved): 368,386 table stores (wordAt 210,600, pixelOf 78,893, tiers 78,893), 78,893 scores, 573,778 letters read. Comparison sorts (proved, for comparison sorts only): 828,641 comparisons for the words by letter, 3,393,447 for the candidate pixels, 1,169,592 for the ring, 828,641 for the slices; the old word comparator ran 1,360,468 times. Counting sorts are admissible (scores 9...55, distance keys whole numbers below 55,772) and make no comparisons. Probes (empirical): `probe_strand_tables` 2,603,330 Ir, `probe_strand_bearings` 14,017,820 Ir. strand_init is 36,834,142 Ir: 14.1x the first probe, 2.22x both together.
- Not done, and why: the 78,893 atan2 calls (11.65 M Ir) could be replaced by exact whole-number direction tests only if the phone's atan2 orders pixels as the true angles do. That is an assumption about a libm this box cannot run, so the bearings still come from the same atan2 expression.
- Trap: a binary whose file name contains the word "bench" (build/old_bench) measured 0 Ir. Swift's name mangling replaces a repeated word, so `benchRegion` no longer appears in the symbol and `--toggle-collect='*benchRegion*'` never fires. Name comparison binaries without "bench" or "Region".
- Trap: to bench a new case against old code, build this commit's Linux/ with the old Core file in a scratch copy (`build/oldc`); `build/old` from before the case was added cannot run it.
- The audit's 843,174 Ir for a 210,600-pixel picture is not an instruction bound: callgrind counts one instruction per byte of the `rep stos` in probe_fill_map. Strand.view now writes all 210,600 pixels in 504,039 Ir of its own. Only the pixel count is proved.
- `Canvas(w, h, fill:)` costs 6.1 M Ir for a chart-sized picture (a memset, then `rect` byte by byte); `Canvas(clear:)` then `alpha = false` costs 0.84 M and leaves the same object state. A Canvas initialiser that adopts a filled buffer would save that 0.84 M per render and per view (Canvas.swift is not in package C).
- For package E: after this package strand_pan_frame is 3,500,929 Ir, of which App.build itself is 1,530,856 and `Strand.tier` 552,251 (UI.swift:957 asks the tier of all 78,893 words every frame).
- Seen, not changed (inferred from the source, not measured): the kept grains' spill in `Strand.render` blends in the order the `Set<String>` iterates, and whole-number division makes the blend order-dependent where two kept grains of different tiers share a neighbour. With per-process hash seeds the chart picture can differ by a shade between launches. The new code keeps the set's order, so it is identical for a given seed.
- Instruction-level profile without debug info: `valgrind --tool=callgrind --dump-instr=yes ...`, then group the per-address counts of one function by their execution count (each loop shows up as "count N x k instructions") and read those addresses with `objdump -d`.
