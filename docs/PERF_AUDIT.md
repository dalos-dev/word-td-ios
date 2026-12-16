# Performance audit (baseline, 2026-12-14)

Audit only: no game code was changed. `tools/golden.sh check` prints `IDENTICAL: 17 of 17 hashes match` on the
audited binary. Everything below is a measurement, a proof, or labelled as an estimate or an inference.

## 1. Environment

- Linux 6.18.44 x86_64, Intel Xeon (model string "Intel(R) Xeon(R) Processor"), 2 cores, another thread compiling at the same time.
- Swift 5.8 release, `swiftc -O Core/*.swift Linux/*.swift` (`tools/build-linux.sh`). valgrind 3.22.0.
- Source: commit 4e70514 plus the benchmark files of this audit (`Linux/bench.swift`, `tools/bench.sh`, one dispatch line in `Linux/main.swift`).
- Word list: 867,042 bytes of `words.txt` and 449 bytes of `overrides.txt` (867,491 together), 104,144 entries, 78,893 stone words.
- **Not measured: the phone.** `iOS/main.swift` and the arm64 build do not run here. Every number is x86-64 Linux. That the same
  hot spots dominate on the phone is an inference from the shared `Core/` sources, not a measurement.

## 2. Commands

```
tools/build-linux.sh build/core_test          # build
tools/bench.sh                                # every case: Ir (callgrind) and min wall time
BIN=build/other tools/bench.sh                # the same against any other built binary (old and new back to back)
CASES="frame_day night_tick" IR_RUNS=2 RUNS=5 KEEP=build/cg tools/bench.sh
callgrind_annotate [--inclusive=yes] build/cg/callgrind.out.<case>     # the profile of one case
build/core_test bench list                    # case names
tools/golden.sh check                         # identity check
```

How a case is measured (`Linux/bench.swift`): setup runs outside `benchRegion()`, the work inside it. `tools/bench.sh` runs
`valgrind --tool=callgrind --toggle-collect='*benchRegion*'` with `BENCH_REPS=1` and `SWIFT_DETERMINISTIC_HASHING=1`, and reads the
`totals:` line, so Ir counts the work only (`probe_empty` = 1 Ir). Wall time is the minimum over `RUNS` native processes and over the
in-process repeats of a repeatable case. Cases with one repeat (`reps: 1`) are cold: measured on their first pass. All others get one
unmeasured warm-up pass first, also under callgrind.

Repeatability, observed: the final run (`IR_RUNS=2 KEEP=build/cg tools/bench.sh`, 19 min 18 s) gave a spread of **0 Ir on all 40
cases**; an earlier run of 36 cases gave 0 on all 36. Across rebuilds of the same case code (cases added elsewhere in the file) counts
moved by at most 759 Ir (cold_start 6,554,928,434 then 6,554,929,193). Running the binary by hand from a different shell environment
gave 949,105 for frame_day against 948,457 in the script (0.07 %); the cause is not established (inferred: environment size changes
stack alignment). Compare only numbers produced by `tools/bench.sh`.

Readings taken where the brief was open: "small and large island" = tier 1 "oak" and tier 7 "zephyr" (all islands paint the same
844 x 288 buffer); the play-screen frames are night 3 of "puffin" after two nights played by taps (`frame_night` after 150 updates of
1/30 s: 9 erasures and 4 landmarks on the island, observed once with a debug print that is no longer in the file).

## 3. Baseline

Final run, binary built from this commit. "Bound" is a lower bound on the work the case must do. Three kinds appear:

- **count**: a counting argument, proved in section 5; stated in elementary operations.
- **probe**: a committed case (`probe_*`) that does only that irreducible work; its Ir is an empirical figure for this toolchain.
  It shows what the irreducible work costs when nothing else is done. It is not a proof that no other program does that work in fewer instructions.
- **est.**: the count converted to Ir with a probe's per-unit rate (4.004 Ir per pixel from `probe_fill_map`, 195.9 Ir per command
  from `probe_frame_copy`). An estimate, labelled as one.

Gap = Ir / bound Ir. Where the bound is far below the cost the gap says how loose the bound is as much as how slow the code is; section 5 says which.

| case | Ir | wall ms | bound (count) | bound Ir | how | gap |
|---|---:|---:|---|---:|---|---:|
| cold_start | 6,554,929,193 | 501.535 | 867,491 bytes read + at least 478,248 px written + 235 commands | 3,975,559 | probe (bytes) + est. (px) | 1,649x |
| lexicon_init | 1,232,668,490 | 99.307 | 867,491 bytes read | 2,060,810 | probe_lexicon_bytes | 598x |
| app_init | 5,103,390,399 | 388.952 | 63,000 px (six 175 x 60 thumbnails) | 252,231 | est. | 20,233x |
| first_frame | 213,630,652 | 15.765 | 415,248 px (chart + desk) + 235 commands | 1,662,518 | est. (px only) | 128x |
| frame_logbook | 130,973 | 0.010 | 235 commands | 46,027 | est. | 2.8x |
| decor_desk | 29,532,387 | 1.509 | 86,088 px | 344,668 | est. | 86x |
| decor_chart | 182,494,031 | 13.762 | 329,160 px | 1,317,849 | est. | 138x |
| island_gen_small | 4,260,846 | 0.307 | 420 tiles | not proved yet | | |
| island_gen_large | 3,746,703 | 0.268 | 420 tiles | not proved yet | | |
| island_render_small | 832,690,619 | 62.780 | 243,072 px | 973,181 | probe_fill_map | 856x |
| island_render_large | 871,244,678 | 64.723 | 243,072 px | 973,181 | probe_fill_map | 895x |
| island_thumb | 836,340,790 | 62.773 | 10,500 px | 42,039 | est. | 19,894x |
| island_start | 896,534,914 | 69.383 | 243,072 px + 281 commands | 973,181 | probe (px only) | 921x |
| frame_day | 948,457 | 0.078 | 250 commands | 48,965 | probe_frame_copy | 19.4x |
| frame_drag | 737,403 | 0.067 | 259 commands | 50,728 | est. | 14.5x |
| frame_night | 390,103 | 0.032 | 160 commands | 31,338 | est. | 12.4x |
| night_update_frame (521 frames) | 203,647,456 | 18.526 | not proved yet | | | |
| game_new | 6,883,675 | 0.867 | not proved yet | | | |
| game_trace (582 beats) | 1,305,499,379 | 81.484 | not proved yet | | | |
| game_engine (8 nights) | 96,395,234 | 12.758 | not proved yet | | | |
| night_tick (582 beats, 89,848 Ir each) | 52,291,730 | 4.490 | not proved yet | | | |
| words_spellable (3 racks) | 12,473,742 | 1.529 | one test per word, 236,679 tests (one-pass designs only) | 1,184,748 | probe_scan_words | 10.5x |
| words_rack_quality (3 racks) | 10,480,605 | 1.501 | as above | 1,184,748 | probe_scan_words | 8.8x |
| words_hint (3 racks) | 12,768,555 | 1.858 | as above | 1,184,748 | probe_scan_words | 10.8x |
| words_swap_rack | 5,877,240 | 0.836 | not proved yet | | | |
| words_next_day | 3,210,710 | 0.560 | not proved yet | | | |
| strand_open | 1,893,187,826 | 157.134 | 447,279 table entries + 210,600 px | not proved yet (no probe) | count only | |
| strand_init | 1,873,497,494 | 157.405 | 447,279 table entries | not proved yet (no probe) | count only | |
| strand_render | 21,688,803 | 1.059 | 210,600 px | 843,174 | est. | 25.7x |
| strand_view | 30,335,969 | 1.798 | 210,600 px | 843,174 | est. | 36.0x |
| strand_pan_frame | 32,485,856 | 2.412 | 210,600 px | 843,174 | est. | 38.5x |
| stone_first | 733,967 | 0.101 | 1,080 px | 4,324 | est. | 170x |
| stone_plain | 244,592 | 0.014 | 1,080 px | 4,324 | est. | 57x |
| stone_full | 416,248 | 0.024 | 1,080 px | 4,324 | est. | 96x |
| erasures_all (8 sprites) | 2,745,486 | 0.259 | 6,784 px | 27,161 | est. | 101x |
| probe_fill_map | 973,181 | 0.015 | | | | |
| probe_lexicon_bytes | 2,060,810 | 0.222 | | | | |
| probe_scan_words | 1,184,748 | 0.065 | | | | |
| probe_frame_copy | 48,965 | 0.003 | | | | |
| probe_empty | 1 | 0.000 | | | | |

Raw output of the run is reproduced by the command in section 2; the Ir column repeats exactly, the wall column does not.

## 4. Where the instructions go

From `callgrind_annotate` on the kept files of the final run. "incl." is inclusive of callees, "self" is not.

- **cold_start** (incl.): `App.makeOffers` 77.85 % (of which `renderThumb` 77.41 %, `renderIsland` 77.08 %), `loadLex` 18.26 %. Self:
  `smoothNoise` 22.65 %, `distanceField` 13.45 %, `paintGround` 8.29 %, `lightIsland` 6.27 %, string comparison 4.15 %. By case:
  app_init is 77.86 % of cold_start, lexicon_init 18.81 %, first_frame 3.26 %.
- **lexicon_init** (incl.): `Lexicon.init` 96.70 %; `split` 30.65 %, `String._uncheckedFromUTF8` 13.62 %, `String.subscript` 12.84 %,
  `Substring.index(after:)` 12.62 %, `sort(by:)` 6.84 %. It walks the text as Characters (`_opaqueCharacterStride` 10.00 % incl.).
- **island_render_large** (incl.): `paintGround` 55.53 %, `paintMasses` 20.50 %, `lightIsland` 15.31 %. Self: `smoothNoise` 29.84 %,
  `distanceField` 16.87 %, `paintGround` 10.80 %, `lightIsland` 7.63 %, `Canvas.mult` 4.82 %, string comparison 3.90 %
  (tiles are `Character`s: `Island.at` 5.04 % incl.), `swift_beginAccess` 6.42 % incl.
- **first_frame** (incl.): `renderChart` 85.43 % (`__cos_fma` 15.54 %, `__sin_fma` 14.57 %, `RGB.shade` 11.83 %), `renderDesk` 13.82 %.
- **frame_day** (incl.): `drawPlay` 98.57 %; `cardSpec` 49.57 %, `wrap` 43.35 %, `toastRect` 20.54 %, `Game.at` 15.76 %,
  `swift_beginAccess` 9.77 %. `cardSpec` is called from four places in one frame (UI.swift:1167, 1883 via `toastRect` at 1371 and 1890, 1924).
- **frame_drag** (incl.): `cardSpec` 25.28 %, `wrap` 19.61 %, `Game.at` 19.57 %, `drawDayBar` 13.46 %, `swift_beginAccess` 12.68 %.
- **frame_night** (incl.): `Game.at` 35.31 %, `swift_beginAccess` 17.03 %, `drawStone` 12.02 %, retain/release of `[Lane]` 16.15 % together.
- **night_tick** (incl.): `swift_beginAccess` 37.06 %, `Game.field` 29.82 %, dictionary `find` 27.35 %, hashing `Cell` 19.37 %.
  Self: `swift_beginAccess` 15.06 %, `AccessSet::insert` 12.41 %, `Hasher._finalize` 7.79 %, `Hasher._combine` 6.84 %, `__tls_get_addr` 6.80 %.
- **game_engine** (incl.): `nightTick` 54.07 %, `Game.field` 28.11 %, `Lexicon.rackQuality` 26.95 %, `Game.refill` 24.46 %.
- **game_trace**: 1,209,104,145 Ir (92.6 %) is the bot's own word choice in `Linux/tests.swift:467` (`canSpell` over every stone word,
  `String.count`); the game engine is the remaining 96,395,234. No player pays the bot's share; the identity check does.
- **words_spellable**: `Lexicon.spellable` 99.21 % self. **words_swap_rack**: `rackQuality` 99.65 %. **game_new**: `rackQuality` 45.07 %.
- **strand_init** (self): `letterSum` 60.78 %, the sort comparator closure 7.55 %, `swift_once` 4.33 %, merge 3.75 %. `letterSum` is
  called from the comparator at Strand.swift:48-51, so once or twice per comparison (inferred from the source: `swift_once` is the
  lazy-global check on `letterValues` inside it).
- **strand_pan_frame** (incl.): `Strand.view` 93.39 %; a whole 540 x 390 view is rebuilt for every finger move.
- **stone_plain** (self): `Canvas.set` 16.31 %, `renderStone` 15.83 %, `Hasher._hash` 7.66 %, `swift_beginAccess` 7.11 %.
  **stone_first** costs 733,967 against 244,592 warm; 26.79 % of the first call is `swift_conformsToProtocol...` (one-time runtime setup).
- **erasures_all** (self): `renderErasure` 28.69 %, `atan2` 12.83 %, `cos` 10.22 %, `sin` 9.63 %.
- **decor_chart** (self): `renderChart` 18.46 %, `cos` 16.39 %, `sin` 15.26 %, `Canvas.set` 12.66 %, `RGB.shade` 11.02 %.

Exclusivity checking (`swift_beginAccess`, inclusive share): night_tick 37.06 %, strand_render 27.80 %, game_engine 21.75 %,
decor_desk 21.28 %, stone_plain 17.31 %, frame_night 17.03 %, first_frame 14.94 %, frame_drag 12.68 %; not listed by `callgrind_annotate` (below its 99 % cut) for the word-search and Strand init cases.

## 5. The bounds and their proofs

**Pixel pictures** (renderIsland, thumbnails, chart, desk, Strand pictures, stones, erasures). The result is a W x H RGBA buffer whose
every pixel is defined (opaque pictures) or initialised (transparent ones). Each pixel's four bytes must be stored at least once, so the
work is at least W x H pixel stores: 243,072 for an island (844 x 288), 10,500 for a thumbnail (175 x 60), 329,160 for the chart,
86,088 for the desk, 210,600 for a Strand picture, 1,080 for a stone, 6,784 for the eight erasures. Proved by counting.
`probe_fill_map` stores every byte of an island-sized buffer and nothing else: 973,181 Ir on this toolchain (empirical).
This bound is loose and says so: it does not count working out the colours. A tighter bound for renderIsland is **not proved yet**.
What would prove one: an argument that each pixel's colour needs at least k independent noise samples or distance values (then
243,072 x k evaluations), or a committed probe that computes only inputs every pixel demonstrably needs.

**Thumbnails at launch.** Six 175 x 60 pictures need 63,000 pixel stores (count). Today each is made by painting the whole
844 x 288 island and sampling it (MapArt.swift:140-149), 23 times more pixels than are kept. Whether the same 10,500 pixel values
can be had without the whole-picture passes (distance fields and lighting are whole-picture) is **not proved yet**.

**Sailing to an offered island.** `island_start` asserts, on every run, that the map it draws equals
`renderIsland(generateIsland(word))` byte for byte (Linux/bench.swift, case island_start). That is the picture `renderThumb` painted at
launch and dropped for the same word. So for an offered island the picture work at sailing time is work already done once; with the picture
kept, what remains is `Game.init` and 281 commands. The six kept pictures would hold 5,833,728 bytes (6 x 243,072 x 4, arithmetic).

**Loading the lexicon.** Changing any one byte of a word changes the set of entries, so a loader that has not read a byte gives the
same result for two different files, one of them wrongly. Every one of the 867,491 bytes must be read (adversary argument).
`probe_lexicon_bytes` reads each byte once: 2,060,810 Ir (empirical). The bound does not count building 104,144 entries; a bound that
does is **not proved yet** (a probe that inserts 104,144 keys into the cheapest table that still answers `kind(_:)` would give one).
The bound applies to loading at launch at all; whether the first frame needs the whole lexicon is a design question outside it.

**Frames.** A frame's result is its command list; n commands need n appends (count). `probe_frame_copy` appends the 250 commands of
the frame_day frame to an empty list: 48,965 Ir (empirical, 195.9 per command). The other frame bounds scale that rate (estimates).
A frame after which nothing changed need not be built at all: the phone layer already redraws only when `app.dirty` (iOS/main.swift:131, read, not run).

**Word search.** For designs that visit every stone word once per rack, each visit needs at least one test: 78,893 tests per rack
(count). `probe_scan_words` does one 32-bit letter-set test per word: 1,184,748 Ir for three racks, 394,916 per rack (empirical).
Today's scans cost 3,493,535 (rackQuality), 4,157,914 (spellable) and 4,256,185 (hint) per rack. For any design at all, only "the rack
must be read" is proved. A tighter general bound is **not proved yet**. An index keyed on sorted letters would answer with at most
2^n lookups for n rack letters (an estimate of an upper cost, not measured, not a bound).

**Strand tables.** `Strand.init` must fill `wordAt` (210,600 entries), `pixelOf`, `tiers` and `indexOf` (78,893 each): 447,279 stores
(count). No probe exists, so the Ir figure is **not proved yet**; a probe that fills those four tables from precomputed values would give
it. Today's cost is 4,189 Ir per stored entry.

**Rules engine** (night_tick, game_engine, game_new, island generation). **Not proved yet.** What would prove a bound for a beat:
a committed counter of erasure steps, shots and deaths per beat (each must be applied once), times the cheapest probe that applies one.

## 6. Findings, ranked by provable gap times how often it is paid

1. **Every launch paints six whole islands to show six thumbnails.** app_init 5,103,390,399 Ir, 77.86 % of cold_start, 389 ms of 502 ms
   here. UI.swift:346-350 calls `renderThumb`, which calls `renderIsland` (MapArt.swift:142). Bound 63,000 px (count), gap 20,233x (est.).
   Paid on every launch, and again for each new offer after leaving an island (UI.swift:303).
2. **Every launch parses the word list through Swift Characters and Substrings.** lexicon_init 1,232,668,490 Ir, 99 ms. Bound 867,491
   byte reads, 2,060,810 Ir by probe, gap 598x. Words.swift:93-122.
3. **Sailing to an offered island repaints a picture already painted at launch.** island_start 896,534,914 Ir, 69 ms, of which
   renderIsland is 97.2 % (871,244,678 / 896,534,914). Equality asserted by the benchmark. UI.swift:751. Paid once per island.
4. **Opening the Archipelago sorts 78,893 words with `letterSum` recomputed inside the comparator.** strand_init 1,873,497,494 Ir,
   157 ms, 60.78 % in `letterSum`. Strand.swift:48-51. Bound 447,279 stores (count). Paid on the first opening after each launch.
5. **renderIsland itself.** 832,690,619 to 871,244,678 Ir, 63 to 65 ms, against 243,072 px / 973,181 Ir (probe); gap 856x to 895x, bound
   loose. `smoothNoise` 29.84 %, `distanceField` 16.87 % (three whole-picture fields per island, Ground.swift:53). It multiplies findings 1 and 3.
6. **Run-time exclusivity checks.** Measured as an experiment, not committed: the same sources built with
   `-enforce-exclusivity=unchecked` (`build/unchecked`), `tools/golden.sh check` IDENTICAL on that binary, bench back to back:
   night_tick 52,291,730 -> 30,247,617 (-42.2 %), strand_render 21,688,803 -> 13,936,439 (-35.7 %), frame_night 390,103 -> 318,031
   (-18.5 %), frame_day 948,457 -> 846,227 (-10.8 %), island_render_large 871,244,678 -> 794,650,080 (-8.8 %). No bound is claimed.
   The flag removes a safety trap, so it is the quality programme's call; the same saving is available per hot loop by code change.
7. **The play screen builds its card text up to four times a frame.** frame_day 948,457 Ir against 48,965 (probe), 19.4x; `cardSpec`
   49.57 %. A night costs 390,878 Ir per update and frame on average (11.7 million Ir per second at 30 a second, arithmetic). Absolute cost
   on this machine is 0.03 to 0.08 ms a frame; the phone is not measured.
8. **Word scans.** 8.8x to 10.8x over the one-pass probe; about 0.5 ms per rack here. Paid when a rack changes (UI.swift:754), on
   Hint (UI.swift:1760), and once per candidate rack in `draw`, `refill`, `swapRack` (Game.swift:400, 419, 600). The retry loops ran
   about one or two scans in the cases measured (inferred from Ir: game_new 3.1 M in rackQuality, swap 5.9 M).
9. **`Game.field`** is 29.82 % of night_tick: a breadth-first search into a `[Cell: Int]` dictionary (Game.swift:696). No bound proved.
10. **First frame backdrops.** decor_chart 182,494,031 Ir (13.8 ms), 138x over its pixel count (est.); `sin`/`cos` per pixel.
11. **Test time only:** 92.6 % of game_trace is the bot in Linux/tests.swift:467.

## 7. Proposed fix packages (disjoint file ownership)

Each package keeps every public signature its files export, so the others do not need to change. The benchmark files
(`Linux/bench.swift`, `tools/bench.sh`, `docs/PERF_AUDIT.md`) stay with the performance programme; a package adds cases, never edits another's.

| package | owns (and only these) | findings | target bound | identity risk |
|---|---|---|---|---|
| A. Pictures | Core/Ground.swift, Core/MapArt.swift, Core/Canvas.swift, Core/Decor.swift, Core/StoneArt.swift, Core/ErasureArt.swift, Core/StoneFont.swift | 5, 10, stones, erasures | 243,072 px / 973,181 Ir per island (probe); px counts of section 3 | High. Every picture is hashed (ui-*-files, landmark-sheet, erasure-sheet). Floating-point order and rounding must not change. |
| B. Lexicon and word search | Core/Words.swift, Core/Signature.swift | 2, 8 | 867,491 bytes / 2,060,810 Ir (probe); 394,916 Ir per rack for one-pass scans (probe) | Medium. `stoneWords` order and every `rackQuality` result steer the RNG loops in Game; both must be exactly equal. `lexPowers` (Signature.swift) is filled by `Lexicon.init`. |
| C. Archipelago | Core/Strand.swift | 4, strand_view | 447,279 stores (count; Ir not proved yet), 210,600 px per picture | Medium. The comparators are total orders, so any correct sort gives the same result; the pictures are hashed. |
| D. Rules engine | Core/Game.swift, Core/Island.swift | 9, night_tick, `Game.at` / `Island.at` in frames and pictures | not proved yet (section 5 says what would prove it) | High. Four traces, 20,000-touch fuzz, three scripted games; dictionary iteration order must not leak into results. |
| E. Screens | Core/UI.swift | 1 and 3 (keep the painted picture for an offered island), 7, strand_pan_frame | island_start: 281 commands + Game.init once the picture is kept; frames: n appends (48,965 Ir for 250, probe) | Medium. Every command is hashed, and picture versions are part of the hashed file names (Linux/harness.swift:22). |
| F. Build flags | tools/build-linux.sh, build.sh | 6 | none claimed; measured -8.8 % to -42.2 % | Output identical here (17 of 17). Removes a run-time safety check; the phone build cannot be checked here. Needs the quality programme's agreement. |
| G. Test harness | Linux/tests.swift, Linux/harness.swift, Linux/analyze.swift, Linux/lint.swift, Linux/main.swift | 11 | not proved yet | The bot's choices define the golden traces; any change must pick the same words. |

`iOS/main.swift` is in no package: nothing in it could be measured here.

Finding 1 can be attacked from E (paint once, keep) or from A (paint faster); the two are independent and both leave `renderThumb`'s
and `renderIsland`'s signatures alone. Package order by gap times frequency: E (launch and sailing), B, C, A, D, F, G.

## 8. Not verified

- Nothing was run on a phone or on arm64. Shares and gaps may differ there.
- The probes are empirical figures for this toolchain, not proofs that fewer instructions are impossible.
- Every "est." bound is a count scaled by another case's probe rate.
- The cause of the 0.07 % difference between hand-run and script-run counts is inferred, not established.
- `frame_night`'s scene (9 erasures, 4 landmarks) was observed once with a debug print since removed; the case does not assert it.
- Retry counts of `draw` / `refill` / `swapRack` are inferred from Ir, not counted.
- The benchmark reads the word list from /home/claude/ios/app/Resources (`loadLex`, Linux/tests.swift:4), not from the worktree; the two files were byte-identical when checked (`cmp`).
- Wall times were taken while another thread was compiling; use the Ir column for comparisons.

## 9. State at commit e58dfda (2026-12-16), measured by the coordinator

Command: `CASES="cold_start lexicon_init app_init island_render_small island_render_large island_start strand_open night_tick game_engine words_spellable frame_day frame_night probe_fill_map" IR_RUNS=1 RUNS=1 tools/bench.sh`. Baseline column is section 3 (commit 0c20785, same script, same machine, different session; reviewers saw up to 0.5 % between sessions).

| case | baseline Ir | now Ir | ratio |
|---|---:|---:|---:|
| cold_start | 6,554,929,193 | 832,548,957 | 7.9x fewer |
| lexicon_init | 1,232,668,490 | 183,533,066 | 6.7x |
| app_init | 5,103,390,399 | 567,144,859 | 9.0x |
| island_render_small | 832,690,619 | 83,862,744 | 9.9x |
| island_render_large | 871,244,678 | 103,183,515 | 8.4x |
| island_start | 896,534,914 | 9,564,481 | 94x |
| strand_open | 1,893,187,826 | 44,868,456 | 42x |
| night_tick (582 beats) | 52,291,730 | 10,125,273 | 5.2x |
| game_engine | 96,395,234 | 15,520,809 | 6.2x |
| words_spellable (3 racks) | 12,473,742 | 861,710 | 14.5x |
| frame_day | 948,457 | 1,135,429 | 1.2x MORE |
| frame_night | 390,103 | 513,495 | 1.3x MORE |

The two frame cases cost more than at baseline: package E cut frame_day to about 565,000, and the later interface rebuild (a deliberate change: more commands per frame, 250 -> 274 by day, and text laid out with embedded font metrics) raised it again. Not yet profiled.

Remaining gaps to what is proved: an island is 243,072 pixel writes (proved); it costs 86x to 106x the pixel-fill probe (a measurement, not a bound). No bound is proved for computing an island's colours, for the word scans, for the beat beyond one store per event, for island generation, Game.init or frames beyond the command count.

Not landed: Q3 (map, words, canvas cleanup; complete on branch q3-map, its review was cut off), Q1 (engine dead code and the endless-night fix; incomplete on branch q1-game), the long-line reflow of the harness, renames (Q7), restructuring of the giant functions (Q8), the build-flag option (F).
