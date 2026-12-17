# Quality audit: baseline, findings, identity-coverage gaps, fix packages

Audit only. No game source was changed. Baseline commit: `4e70514` (branch `audit-quality` starts there).
Everything below is either the output of a committed command (shown with the command) or marked **inferred**.

Scope words: **Core** = `Core/*.swift` (the game), **Linux** = `Linux/*.swift` (the test harness),
**iOS** = `iOS/main.swift` (the phone layer). "Identity check" = `tools/golden.sh check`.

## 1. Metrics: definitions and commands

All metrics are printed by one command, one line each, `name value # direction; meaning`:

    tools/metrics.sh                  # about 20 s; deterministic (ran twice, outputs compared with cmp: identical)
    tools/metrics.py --list NAME      # the file:line items behind a metric
    tools/coverage.sh                 # identity-check coverage, about 40 minutes since Q0; `report` / `detail` reprint the last run
    tools/verify_unused.py            # proof for the dead-code candidates, about 9 minutes
    tools/metrics.py --token-hash     # per-file hash of the code tokens: proves an edit touched only comments or indentation

`tools/metrics.py` holds its own small Swift tokeniser (comments dropped, the code inside string interpolations kept),
so the numbers depend only on the source text. Thresholds are constants at the top of that file.

| Metric (line name) | Why it matters here | Better |
|---|---|---|
| `compiler-warnings-linux-target`, `-phone-target` | Warnings are the compiler pointing at leftovers; at zero, a new one is visible. `swiftc -typecheck` gives the same 5 as the `-O` build, without linker noise. | lower |
| `force-unwrap-*`, `force-try-*`, `force-cast-*` | Each `!`, `try!`, `as!` is a crash if its assumption breaks. Counted per scope because a crash in the harness is cheap and one in Core is not. | lower |
| `try-optional-*` | `try?` hides the error. Information only. | n/a |
| `unused-functions-*`, `unused-declarations-*` | Code left from removed features. Name based, so **inferred** until proved by `tools/verify_unused.py`. | lower |
| `unused-parameters` | Parameters nobody reads make every call site lie about what matters. | lower |
| `write-only-variables-*` | Counters that are updated and never read. | lower |
| `warning-silencers` | `_ = name` statements whose only job is to hide an unused-variable warning. | lower |
| `fixed-parameters` | A parameter that never varies (default never overridden, or one literal at every call) keeps dead branches alive. **Inferred** by label matching. | lower |
| `harness-only-declarations-Core` | Core code used only by the harness: dead in the shipped game unless it is a test hook. Information. | n/a |
| `functions-over-60-lines-*`, `longest-function-lines-*` | The script-edited code grew a few very large functions; those are where an edit is most likely to break something unseen. | lower |
| `functions-over-20-branches-*`, `max-branches-*`, `max-brace-depth-*` | Decision points + 1 (`if guard for while case catch where && || ?? ?:`). Many statements share a line here, so branches measure size better than lines. A nested function is also counted inside its parent. | lower |
| `lines-over-160-chars-*`, `longest-line-chars-*` | Long lines hide changes in diffs and reviews. The generated `Core/StoneFont.swift` is excluded. | lower |
| `duplicate-tokens`, `duplicate-blocks` | Exact 40-token windows that occur more than once anywhere in Core, Linux or iOS (`StoneFont.swift` excluded). Tokens, not lines, for the same reason as above. | lower |
| `legacy-identifiers`, `legacy-identifier-occurrences`, `legacy-comment-lines` | Identifiers and comments still using the retired words stone, gap, salt, tar, glass for what the game calls landmark, erasure, timber, ink, shells. | lower |
| `magic-numbers-Core`, `repeated-hex-literals-Core`, `hex-literals-Core` | Unnamed numbers. Crude: drawing code is mostly coordinates, so do not chase the first number; the repeated colours are the useful part. | lower |
| `comment-lines`, `lines <file>`, `lines-total` | Size, for context. | n/a |
| `coverage-*` (from `tools/coverage.sh`) | How much of the code the identity check executes, and how much of that runs under a command whose whole output is hashed. Regions (llvm-cov's unit: one branch arm, one closure body) instead of lines, because one line here holds many statements. | higher |

## 2. Baseline values

Command: `tools/metrics.sh` at `4e70514`.

```
compiler-warnings-linux-target     5        # lower is better; swiftc -typecheck Core/*.swift Linux/*.swift
compiler-warnings-phone-target     5        # lower is better; swiftc -typecheck Core/*.swift iOS/main.swift for arm64-apple-ios15.0
force-unwrap-Core                  45       # lower is better; postfix ! (crashes on nil), includes implicitly unwrapped types
force-try-Core                     0        # lower is better; try! (crashes on a thrown error)
force-cast-Core                    0        # lower is better; as! (crashes on a wrong type)
try-optional-Core                  2        # information; try? (silently discards the error)
force-unwrap-Linux                 36       # lower is better; postfix ! (crashes on nil), includes implicitly unwrapped types
force-try-Linux                    5        # lower is better; try! (crashes on a thrown error)
force-cast-Linux                   1        # lower is better; as! (crashes on a wrong type)
try-optional-Linux                 4        # information; try? (silently discards the error)
force-unwrap-iOS                   0        # lower is better; postfix ! (crashes on nil), includes implicitly unwrapped types
force-try-iOS                      0        # lower is better; try! (crashes on a thrown error)
force-cast-iOS                     0        # lower is better; as! (crashes on a wrong type)
try-optional-iOS                   4        # information; try? (silently discards the error)
unused-functions-Core              4        # lower is better; name never referenced in Core, Linux or iOS (inferred by name)
unused-functions-Linux             1        # lower is better; same, for harness functions
unused-declarations-Core           24       # lower is better; let, var, enum case or type never referenced anywhere (inferred by name)
unused-declarations-Linux          0        # lower is better; same, for the harness
unused-parameters                  3        # lower is better; parameter never read in its function body, Core and Linux (inferred by name)
write-only-variables-Core          3        # lower is better; var that is assigned but never read (inferred by name)
write-only-variables-Linux         5        # lower is better; same, for the harness
warning-silencers                  6        # lower is better; `_ = name` statements that only hide an unused-variable warning
fixed-parameters                   5        # lower is better; parameter that never varies: default never overridden, or one literal at every call (inferred by label)
harness-only-declarations-Core     4        # information; declared in Core, used only from Linux/: dead in the shipped game unless it is a test hook
functions-Core                     261      # information; func and init declarations with a body (nested ones included)
functions-over-60-lines-Core       11       # lower is better; a function nobody can hold in their head
longest-function-lines-Core        265      # lower is better; drawPlay
functions-over-20-branches-Core    27       # lower is better; decision points + 1 (if guard for while case catch where && || ?? ?:), nested functions counted in their parent too
max-branches-Core                  194      # lower is better; nightTick
max-brace-depth-Core               8        # lower is better; deepest { } nesting inside one function
functions-Linux                    36       # information; func and init declarations with a body (nested ones included)
functions-over-60-lines-Linux      5        # lower is better; a function nobody can hold in their head
longest-function-lines-Linux       224      # lower is better; runTests
functions-over-20-branches-Linux   9        # lower is better; decision points + 1 (if guard for while case catch where && || ?? ?:), nested functions counted in their parent too
max-branches-Linux                 198      # lower is better; runTests
max-brace-depth-Linux              8        # lower is better; deepest { } nesting inside one function
functions-iOS                      30       # information; func and init declarations with a body (nested ones included)
functions-over-60-lines-iOS        0        # lower is better; a function nobody can hold in their head
longest-function-lines-iOS         56       # lower is better; draw
functions-over-20-branches-iOS     1        # lower is better; decision points + 1 (if guard for while case catch where && || ?? ?:), nested functions counted in their parent too
max-branches-iOS                   23       # lower is better; draw
max-brace-depth-iOS                4        # lower is better; deepest { } nesting inside one function
lines-over-160-chars-Core          124      # lower is better; cannot be read or diffed without scrolling
longest-line-chars-Core            1889     # lower is better
lines-over-160-chars-Linux         62       # lower is better; cannot be read or diffed without scrolling
longest-line-chars-Linux           8301     # lower is better
lines-over-160-chars-iOS           1        # lower is better; cannot be read or diffed without scrolling
longest-line-chars-iOS             178      # lower is better
duplicate-tokens                   1867     # lower is better; tokens inside a 40-token window that occurs more than once (Core+Linux+iOS, generated file excluded)
duplicate-blocks                   35       # lower is better; maximal duplicated stretches behind the line above
legacy-identifiers                 39       # lower is better; distinct identifiers with a retired word (gap gaps glass salt stone stones tar)
legacy-identifier-occurrences      398      # lower is better; how often those identifiers are written
legacy-comment-lines               102      # lower is better; comment lines that still use a retired word
magic-numbers-Core                 2839     # lower is better (crude); numeric literals other than 0 1 2 0.5 inside Core function bodies, hex excluded
hex-literals-Core                  237      # information; hex literals (colours) inside Core function bodies
repeated-hex-literals-Core         12       # lower is better; distinct hex values written 3 or more times: one colour, many copies
comment-lines                      419      # information; whole-line comments
lines Core/Canvas.swift            103      # information
lines Core/Decor.swift             74       # information
lines Core/ErasureArt.swift        65       # information
lines Core/Game.swift              1042     # information
lines Core/Ground.swift            261      # information
lines Core/Island.swift            345      # information
lines Core/MapArt.swift            149      # information
lines Core/Signature.swift         206      # information
lines Core/StoneArt.swift          127      # information
lines Core/StoneFont.swift         29       # information
lines Core/Strand.swift            186      # information
lines Core/UI.swift                2176     # information
lines Core/Words.swift             181      # information
lines Linux/analyze.swift          135      # information
lines Linux/harness.swift          227      # information
lines Linux/lint.swift             47       # information
lines Linux/main.swift             40       # information
lines Linux/tests.swift            495      # information
lines iOS/main.swift               290      # information
lines-total                        6178     # information; Core + Linux + iOS
```

Command: `tools/coverage.sh` (instrumented `-Onone` build; it printed `IDENTICAL: 17 of 17 hashes match`, so the hashed
output does not depend on the optimisation level).

```
coverage-regions-Core 4848 of 5510 executed (87.99%), 662 missed
coverage-functions-Core 1172 of 1327 executed (88.32%), 155 missed (closures count as functions)
coverage-regions-Linux 646 of 1181 executed (54.70%), 535 missed
coverage-functions-Linux 194 of 288 executed (67.36%), 94 missed (closures count as functions)
coverage-file Core/Canvas.swift      regions   89 missed   9   functions  25 missed   1
coverage-file Core/Decor.swift       regions   54 missed   0   functions   7 missed   0
coverage-file Core/ErasureArt.swift  regions  125 missed   0   functions  35 missed   0
coverage-file Core/Game.swift        regions 1278 missed 215   functions 393 missed  71
coverage-file Core/Ground.swift      regions  369 missed   0   functions  57 missed   0
coverage-file Core/Island.swift      regions  352 missed  14   functions  68 missed   3
coverage-file Core/MapArt.swift      regions  119 missed   5   functions  17 missed   1
coverage-file Core/Signature.swift   regions  238 missed  68   functions  14 missed   4
coverage-file Core/StoneArt.swift    regions  195 missed  10   functions  45 missed   3
coverage-file Core/Strand.swift      regions  129 missed   8   functions  28 missed   1
coverage-file Core/UI.swift          regions 2445 missed 329   functions 608 missed  69
coverage-file Core/Words.swift       regions  117 missed   4   functions  30 missed   2
coverage-file Linux/analyze.swift    regions  202 missed 202   functions  31 missed  31
coverage-file Linux/harness.swift    regions  203 missed  16   functions  36 missed   4
coverage-file Linux/lint.swift       regions   46 missed   3   functions   9 missed   1
coverage-file Linux/main.swift       regions   72 missed  22   functions   5 missed   2
coverage-file Linux/tests.swift      regions  658 missed 292   functions 207 missed  56
coverage-unreached-named-functions-Core 16
coverage-unreached-named-functions-Linux 12
coverage-regions-Core-fully-hashed 4181 of 5510 (75.88%) run under a command whose whole output is hashed (ui, trace, art, erasures)
coverage-regions-Core-weakly-observed 667 run only under the unit checks or the fuzz
```

Checks run on the baseline: `tools/golden.sh check` printed `IDENTICAL: 17 of 17 hashes match`; `./build.sh` (phone
target) produced `build/UnsaidShore.ipa` with no `COMPILE FAILED`.

## 3. Identity-check coverage: what `tools/golden.sh` does not prove

### After package Q0 (measured 2026-12-14; the sections below it are the "before" record)

Command: `tools/coverage.sh` (38 min 26 s; the instrumented `-Onone` binary printed `IDENTICAL: 26 of 26 hashes match`).

| Core, 5510 regions | before Q0 | after Q0 |
|---|---|---|
| run under a command whose whole output is hashed | 4181 (75.88%) | 5085 (92.29%) |
| run only where the output is barely observed | 667 (unit checks or fuzz) | 39 (unit checks only) |
| never run | 662 | 386 |
| named functions never run | 16 | 8 |
| manifest lines | 17 | 26 (the first 17 byte-identical: `tools/golden.sh check17`) |

"Hashed" changed meaning in one respect: before Q0 the fuzz printed one summary line, so it counted as barely observed;
since Q0 `fuzz 20000 frames` folds every frame it builds (every field of every drawing command, the pixels of every
picture drawn, the backdrop colour, the `dirty` and `interacting` flags), every haptic cue and every save into a hash
(26,703 frames, 10,122 saves, 4,650 cues; pictures missing 0, pictures changed under an unchanged version 0), so it
counts as hashed. The hash is 64-bit multiply-and-shift mixing: it detects change, it is not cryptographic.

What was added (`Linux/harness.swift`, `tools/golden.sh`; one dispatch line in `Linux/main.swift`; nothing in Core or iOS):

- `fuzz-frames`: the hash above. Same process as `fuzz-20000`, whose own line is unchanged.
- `tour-aces-*`, `tour-lantern-*` (files, count, stdout): two more scripted games through the real App, by taps and
  drags only, no state set directly. Each charts its island (tier 1 and tier 2) and visits 58 and 53 named stops: the
  curio draft (open, three others, decide later, keep), plain, gift, kin and no-attack modifiers by tap and by drag,
  a full landmark refusing one, five refused moves, undo, shuffle (plain and with letters held), swap (plain and
  holding a letter), Rack +2, Harvest +1 (aces only, like the draft: lantern never gathers enough), Letter up, Aim,
  tile descriptions, the menu and its switches, pause, relaunch from the save at the start of day 3 and in the middle
  of day 5 with Continue, winning, staying on until lost, the logbook with a charted word, a starting landmark, the
  Keeper with Learn, the Archipelago, relaunch at the logbook, a second island from an offer card with the free
  landmark set by taps, lost, Try again, the free landmark set by drag, leaving. Every frame is in the frame hash
  printed at the end of the log; 118 and 115 files (key frames, pictures, the save) are hashed as well.
- `stress`, `analyze`: deterministic (two runs each, identical after `strip_times`; then recorded and checked twice).
- Determinism of the whole: `tools/golden.sh record`, then `check` twice: `IDENTICAL: 26 of 26 hashes match` both
  times (1 min 49 s and 3 min 1 s; the difference is other threads compiling), and a third time under `-Onone`.

Does a change reach a hash? Eleven one-line mutants of Core, each in a scratch copy, built `-O` and run through
`BIN=<mutant> tools/golden.sh` (measured; "old" = how many of the original 17 lines differed):

| Mutant | old 17 | lines that differ now |
|---|---|---|
| `Game.tell` plain attack bonus `ceilDiv(P, 2)` to `ceilDiv(P, 3)` | 0 | both tours |
| `Game.tell` plain attack floor `max(2, ...)` to `max(3, ...)` | 0 | **none** (no telling with word power under 5 occurs) |
| draft title text | 0 | tour-aces (lantern never opens the draft) |
| undo toast text | 0 | fuzz-frames, both tours |
| `shuffleRack` index `rng.int(i + 1)` to `rng.int(i)` | 1 (fuzz-20000) | fuzz-20000, fuzz-frames, both tours |
| `stayOn` no longer sets `endless` | 0 | the run aborts in a tour, so `check` cannot print IDENTICAL |
| `restore` drops `kills` | 1 (unit-tests) | unit-tests, both tours |
| resume toast text | 0 | both tours |
| swap haptic cue 2 to 1 | 0 | fuzz-frames, both tour logs |
| `buyHarvest` bonus +1 to +2 | 1 (unit-tests) | unit-tests, tour-aces |
| `giftFor` `needsAttack` test inverted | 0 | both tours |

Eight of the eleven were invisible to the 17-line check. One still is: a reminder that IDENTICAL proves "no change on
the inputs the check plays", nothing more.

Core functions still never executed, and why:

```
Core/Canvas.swift:97  Canvas.ring          no callers: both targets compile without it (scratch copy). Dead code.
Core/Island.swift:10  Cell.key             no callers: both targets compile without it (same scratch copy). Dead code.
Core/Game.swift:304  Game.firstLoadAt      dead code (section 4)
Core/MapArt.swift:26  land in renderIsland dead code (section 4)
Core/StoneArt.swift:16  box in renderStone dead code (section 4)
Core/UI.swift:302  App.endRun              dead code (section 4)
Core/Island.swift:86  fallbackIsland       not reachable by input: `stress` builds the island of each of the 78,893 words
                                           the chart screen accepts and prints `fallbacks 0` (now a manifest line)
Core/Signature.swift:118  Synergy.text     live, not reached: it is drawn for a landmark that holds a combo, or a combo
                                           already found, and neither tour forms one. The one live function left.
```

Largest remaining partial gaps (from the same run): `App.stuckReason` 16 of 33 regions (states the fuzz never gets
stuck in), `Game.nightTick` 12 of 225, `App.commit` 11 of 40, `Relic.name` / `Relic.text` 9 of 20 each (9 of the 18
curios are never offered), `Stone.stats` 8 of 52, `Game.undoPlace` 7 of 14 (the `firstLoad` branch, which nothing
fills). `Synergy.name` runs only in the unit checks (24 regions of the 39).

Found on the way, not fixed (Core is outside Q0): on island `salt` a night with one landmark that cannot attack was
still running after 400,000 beats on a restored copy, and endless night 13 of `build/core_test tour /tmp/x salt` was
still running after 6000 frames at 4x through the real App. Inferred: such a night never ends. Details in docs/NOTES.md.

### After the interface polish (branch `ui-land`, measured 2026-12-14)

Command: `tools/coverage.sh` (20 min 49 s; `IDENTICAL: 26 of 26 hashes match` under `-Onone`). Core grew from 5510 to
6111 regions with the polish and the performance work.

| Core | after Q0 (5510 regions) | ui-land, tours re-fitted (6111) | ui-land, tours extended (6111) |
|---|---|---|---|
| run under a hashed command | 5085 (92.29%) | 5598 (91.61%) | 5619 (91.95%) |
| run only under the unit checks | 39 | 40 | 35 |
| never run | 386 | 473 | 457 |
| named functions never run | 8 | 14 | 12 |

The count of hashed regions rose by 534; the share is 0.34 points lower. The five functions newly never run are not
reachable by any input: `Stone.trait`, `Stone.fullTrait` and `wrap` have no callers left, `renderThumb` is called only
by `Linux/bench.swift`, and `Lexicon.readLinesByCharacter` is the path for a word file that is not one byte per
character, which the shipped file is (41 regions together, counted from `build/cov/export.json`; without them the share
is 5619 of 6070, 92.57%). `Synergy.text` is now reached (4 of 24 regions: each tour forms one combo); `App.hitBoxes` is
reached because the tours read it to tell whether a map tile lies under a key.

Before recording, the lines that do not depend on layout matched the committed manifest: unit-tests, trace-oak,
trace-salt, trace-feather, trace-cobweb, landmark-sheet, erasure-sheet, stress, analyze, ui-oak-stdout,
ui-zephyr-stdout, ui-puffin-stdout (and the three ui counts). Eleven lines differ: ui-oak-files, ui-zephyr-files,
ui-puffin-files (the same games draw different frames), fuzz-20000 and fuzz-frames (the same random touches land on
different controls, so the run takes another course), and the six tour lines (new frames, and the script changed).

### Before Q0: method and result

Method: `tools/coverage.sh` builds Core + Linux with `-profile-generate -profile-coverage-mapping`, runs the real
`tools/golden.sh check` through that binary, and reads the result with `llvm-profdata` / `llvm-cov export`.
Coverage shows that code **ran**, not that its effect reached a hash. So the run is split in two: the commands whose
whole output is hashed (`ui` x3, `trace` x4, `art`, `erasures`) and the two that print almost nothing
(`test` prints 3 lines, `fuzz 20000` prints 2: `startup` and one `fuzz ok: taps ... games ... haptics ...` line).

Result for Core, 5510 regions: 4181 (75.88%) run under a fully hashed command; 667 run only under the unit checks or
the fuzz (weakly observed); 662 never run.

### Gap A. Core functions the identity check never executes (measured)

```
Core/Canvas.swift:97  Canvas.ring(_:_:_:_:_:)
Core/Game.swift:188  Game.stayOn()
Core/Game.swift:304  Game.firstLoadAt(_:)
Core/Island.swift:10  Cell.key.getter
Core/Island.swift:86  fallbackIsland(_:)
Core/MapArt.swift:26  land #1 (_:_:) in renderIsland(_:night:)
Core/Signature.swift:78  Signature.needsAttack.getter
Core/Signature.swift:118  Synergy.text.getter
Core/Signature.swift:156  Relic.name.getter
Core/Signature.swift:165  Relic.text.getter
Core/StoneArt.swift:16  box #1 (_:_:_:_:_:) in renderStone(kind:kindColour:powers:combos:bearing:kin:letter:)
Core/UI.swift:85  App.interacting.getter
Core/UI.swift:302  App.endRun()
Core/UI.swift:304  App.resumeRun()
Core/UI.swift:759  App.backdrop.getter
Core/UI.swift:1557  App.drawDraft(_:)
```

Of these, `firstLoadAt`, `endRun`, `land`, `box` are dead code (section 4, proved). The others are live features with no
check at all: the relic draft screen (`App.drawDraft`, `Relic.name`, `Relic.text`, `Synergy.text`), staying on after a
win (`Game.stayOn`), resuming a run (`App.resumeRun`), the fallback island (`fallbackIsland`), `Canvas.ring`,
`App.backdrop`, `App.interacting`.

### Gap B. Functions that run with untested branches (measured, top 25)

```
Core/UI.swift:1160  App.drawPlay()  missed 30 of 289 regions
Core/Game.swift:777  Game.nightTick()  missed 23 of 225 regions
Core/UI.swift:652  App.commit(_:free:at:modifier:)  missed 21 of 40 regions
Core/UI.swift:315  App.stuckReason()  missed 16 of 33 regions
Core/UI.swift:1783  App.cardSpec(_:)  missed 15 of 88 regions
Core/UI.swift:2013  App.drawDawn(_:)  missed 15 of 37 regions
Core/Game.swift:812  hurt #1 (_:_:_:) in Game.nightTick()  missed 11 of 33 regions
Core/UI.swift:1521  App.drawSpendRow(_:)  missed 11 of 29 regions
Core/UI.swift:1583  App.wordInfo(_:)  missed 11 of 57 regions
Core/Game.swift:506  Game.tellingEffect(_:on:)  missed 10 of 16 regions
Core/UI.swift:1449  App.tapMap(_:_:)  missed 10 of 66 regions
Core/Game.swift:467  Game.tell(_:_:_:)  missed 9 of 35 regions
Core/UI.swift:721  App.finishNight()  missed 9 of 24 regions
Core/Game.swift:82  Stone.stats()  missed 8 of 52 regions
Core/UI.swift:1700  closure #5 in App.drawDayBar(_:)  missed 8 of 16 regions
Core/Game.swift:372  Game.undoPlace()  missed 7 of 14 regions
Core/UI.swift:1037  App.drawStoneAt(_:_:_:ghost:bearing:)  missed 7 of 46 regions
Core/Game.swift:293  Game.addRelic(_:)  missed 6 of 12 regions
Core/StoneArt.swift:12  renderStone(kind:kindColour:powers:combos:bearing:kin:letter:)  missed 6 of 143 regions
Core/UI.swift:332  App.makeOffers()  missed 6 of 13 regions
Core/UI.swift:2053  App.drawHelp()  missed 6 of 68 regions
Core/Game.swift:441  Game.place(_:_:_:free:)  missed 5 of 27 regions
Core/Game.swift:1011  Game.dawn()  missed 5 of 25 regions
Core/UI.swift:786  App.drawLogbook()  missed 5 of 66 regions
Core/UI.swift:886  App.drawStrand()  missed 5 of 88 regions
```

### Gap C. Code that runs only where the output is not hashed (measured, top 25)

```
Core/Game.swift:777  Game.nightTick()  39 of 202 executed regions
Core/UI.swift:1160  App.drawPlay()  34 of 259 executed regions
Core/UI.swift:1449  App.tapMap(_:_:)  34 of 56 executed regions
Core/Game.swift:467  Game.tell(_:_:_:)  26 of 26 executed regions
Core/Signature.swift:108  Synergy.name.getter  24 of 24 executed regions
Core/Game.swift:590  Game.swapRack(keeping:)  23 of 23 executed regions
Core/Game.swift:621  static Game.restore(lex:from:)  22 of 22 executed regions
Core/UI.swift:786  App.drawLogbook()  20 of 61 executed regions
Core/UI.swift:1426  App.describe(_:_:_:)  20 of 20 executed regions
Core/UI.swift:555  App.dropTile(_:_:_:_:)  18 of 18 executed regions
Core/UI.swift:315  App.stuckReason()  17 of 17 executed regions
Core/UI.swift:1625  App.drawDayBar(_:)  17 of 76 executed regions
Core/Game.swift:362  Game.shuffleRack(keeping:)  10 of 10 executed regions
Core/Game.swift:497  Game.giftFor(_:on:)  10 of 13 executed regions
Core/UI.swift:886  App.drawStrand()  10 of 83 executed regions
Core/Game.swift:770  Game.laneMix(_:night:)  9 of 9 executed regions
Core/UI.swift:474  App.touchMove(_:_:)  9 of 39 executed regions
Core/Game.swift:256  Game.buyRack()  7 of 7 executed regions
Core/Game.swift:372  Game.undoPlace()  7 of 7 executed regions
Core/Game.swift:1036  Game.runNight()  7 of 7 executed regions
Core/UI.swift:507  App.touchUp(_:_:)  7 of 26 executed regions
Core/UI.swift:683  App.update(_:)  7 of 39 executed regions
Core/Game.swift:293  Game.addRelic(_:)  6 of 6 executed regions
Core/Strand.swift:99  Strand.render(kept:)  6 of 15 executed regions
Core/UI.swift:573  App.tileSlot(_:_:)  6 of 6 executed regions
```

Telling (`Game.tell`), rack swap and shuffle, undo, buying a rack slot, restoring a saved game (`Game.restore`),
dropping a tile and the long-press descriptions are reached only by the fuzz or the unit checks. A refactor that
changed what they draw would leave all 17 hashes unchanged unless it also changed one of the counters in the fuzz's summary line or
tripped a unit assertion. **This is the main coverage hole.**

### Gap D. Things outside the instrumented build (reasoned from the scripts, not measured)

- `iOS/main.swift` is compiled only by `./build.sh`. Nothing compares its behaviour before and after. Its only check
  is that it still compiles.
- Harness commands `stress`, `analyze`, `balance`, `bots` are not in the manifest (`Linux/analyze.swift`: 0 of 202
  regions). Measured: `stress` (34 s) and `analyze` (18 s) each gave identical output on two runs after the
  manifest's `strip_times`; adding both raises executed Core regions from 4848 to 4876 (26 of the 28 in `Game.swift`).
  `balance` did not finish in 110 s and was not examined further. `bots` only prints that it is retired.
- The check is a hash: a difference says which of 17 lines changed, not where.

### Checks that would close the gaps (the first three rows were written by Q0; the rest are still proposals)

| Gap | Check | Cost |
|---|---|---|
| C | Make the fuzz fold every frame's drawing commands (`app.cmds`), the feedback list and the saved bytes into a running hash and print it, as a **new** manifest line (`fuzz-frames`), leaving the existing 17 lines byte-identical. Turns the 667 weakly observed regions into hashed ones. Harness only: `Linux/harness.swift`, `tools/golden.sh`, `golden/manifest.sha256`. | small |
| A, B | A fourth scripted game in `uiRun` that visits what the three never do: relic draft (open, reroll, pick), telling a word to a landmark, undo, rack swap and shuffle, buy rack and harvest, engrave, win then stay on, leave and resume a run, relaunch from the save mid-run. Re-run `tools/coverage.sh` afterwards and record the new numbers. | medium |
| D | Add `stress` and `analyze` outputs as two manifest lines (about 52 s more per check). | small |
| D | For the phone layer: keep changes to `iOS/main.swift` to renames forced by Core, and require `./build.sh`. No behavioural check is possible on this machine; say so in any package that touches it. | none |
| any | For comment-only or indentation-only edits: `tools/metrics.py --token-hash` before and after must print the same hash for the file. | none |
| renames | A rename is provable exhaustively without the game: the token stream after the rename must equal the token stream before with the rename map applied; report tokens compared and tokens differing. (Small script on top of the tokeniser in `tools/metrics.py`; not written yet.) | small |

Before Q0, any change to `Game.tell`, `swapRack`, `shuffleRack`, `undoPlace`, `restore`, `tapMap`, `dropTile`,
`describe` or the relic draft was **not** proved by `IDENTICAL`. Since Q0 they run under hashed commands; what is
still not seen is listed at the top of this section.

## 4. Findings, ranked

Ranked by risk removed and clarity gained per unit of identity risk. "Proved" means `tools/verify_unused.py`:
each candidate deleted alone type-checks on both targets, and all deleted together still print
`IDENTICAL: 17 of 17 hashes match`. Its output on the baseline (the last block is the measured effect of all 21
deletions on the metrics; the per-package figures in section 5 are these numbers split by file):

```
HP_N                       compiles without it, both targets  (global tuning variable never read)
ATK_DIV                    compiles without it, both targets  (global never read)
firstLoadAt                compiles without it, both targets  (method never called)
swapCost                   compiles without it, both targets  (constant never read)
bossKills                  compiles without it, both targets  (counter written, never read)
report.grew                compiles without it, both targets  (counter written, never read)
fighters                   compiles without it, both targets  (local kept alive by `_ = fighters`, never read)
_ = k                      compiles without it, both targets  (silencer for a name the where clause already uses)
place/got                  compiles without it, both targets  (result of a pure call discarded through `_ = got`)
drawPlay/got               compiles without it, both targets  (unused result of a pure call (the one compiler warning in UI.swift))
endRun                     compiles without it, both targets  (private method never called)
lastIsland                 compiles without it, both targets  (property written, never read)
storesRect(g)              compiles without it, both targets  (parameter never read)
renderStone(kindColour:)   compiles without it, both targets  (parameter never read; its lookup table in the harness goes with it)
renderStone/box            compiles without it, both targets  (nested function never called)
_ = lite                   compiles without it, both targets  (local kept alive by `_ = lite`, never read)
renderIsland/land          compiles without it, both targets  (nested function never called)
renderIsland(night:)       compiles without it, both targets  (parameter that is always false: the night palette is unreachable)
Pal colours                compiles without it, both targets  (20 palette entries never read)
romans                     compiles without it, both targets  (global never read)
expertKills                compiles without it, both targets  (harness counter written, never read)
candidates 21, compile without it 21, fail 0
all 21 together: compiles, both targets; compiler warnings from our sources 5 -> 3
all 21 together, identity check against the committed manifest: IDENTICAL: 17 of 17 hashes match
source lines 6178 -> 6155
metrics that move (tools/metrics.py, before -> after):
  unused-functions-Core              4 -> 0
  unused-declarations-Core           24 -> 0
  unused-parameters                  3 -> 1
  write-only-variables-Core          3 -> 0
  write-only-variables-Linux         5 -> 4
  warning-silencers                  6 -> 2
  fixed-parameters                   5 -> 4
  functions-Core                     261 -> 257
  longest-function-lines-Core        265 -> 264
  lines-over-160-chars-Core          124 -> 121
  lines-over-160-chars-Linux         62 -> 60
  duplicate-tokens                   1867 -> 1849
  legacy-identifiers                 39 -> 34
  legacy-identifier-occurrences      398 -> 389
  magic-numbers-Core                 2839 -> 2836
  hex-literals-Core                  237 -> 234
  comment-lines                      419 -> 418
  lines Core/Game.swift              1042 -> 1032
  lines Core/MapArt.swift            149 -> 144
  lines Core/StoneArt.swift          127 -> 125
  lines Core/UI.swift                2176 -> 2172
  lines Core/Words.swift             181 -> 180
  lines Linux/main.swift             40 -> 39
  lines-total                        6178 -> 6155
```

| # | Finding | Evidence | Kind | Status |
|---|---|---|---|---|
| 1 | The identity check does not observe a quarter of Core | section 3: 667 regions weakly observed, 662 never run | new check | measured |
| 2 | Dead code in `Game.swift`: `HP_N` (:6), `ATK_DIV` (:16), `firstLoadAt` (:304), `swapCost` (:587), counter `bossKills` (:171, :785), counter `report.grew` (:140, :1014, :1015), local `fighters` kept alive by `_ = fighters` (:934, :961, :992), `_ = k` (:375), discarded pure call `gather` (:460-463) | `tools/verify_unused.py` | deletion | proved |
| 3 | Night-mode leftover: `renderIsland(_:night:)` (`MapArt.swift:22`) is never called with `night`, so :105-107 are unreachable; nested `land` (:26) never called; 20 unused `Pal` colours (:11-17) | `tools/metrics.py --list fixed-param`, `--list unused-decl`, `tools/verify_unused.py` | deletion | proved |
| 4 | Dead code in `UI.swift`: unused `got` (:1286, the compiler warning) feeding an always-empty `parts` (:1287, `compactMap { k in nil }`), `endRun` (:302), write-only `lastIsland` (:68, :310, :744), unused parameter `storesRect(g)` (:1507) | compiler warning, `tools/verify_unused.py` | deletion | proved, except removing :1287 itself (**inferred**: the closure returns nil for every element) |
| 5 | `renderStone(kindColour:)` (`StoneArt.swift:12`) is never read; 7 call sites still compute it (`UI.swift:810, 1042, 1835`, `Linux/tests.swift:275, 278`, `Linux/main.swift:34` and its table `kc` at :32). Also `box` (:16), `_ = lite` (:19, :76), and 4 `var` that should be `let` (:19-20, compiler warnings). `App.kindColour` (`UI.swift:1112`) stays: it is still used at `UI.swift:1800` | `tools/metrics.py --list unused-param`, `tools/verify_unused.py` | deletion across 4 files | proved (the `var` to `let` change is the compiler's own suggestion, not run) |
| 6 | Three functions hold most of the branching: `nightTick` (`Game.swift:777`, 230 lines, 194 branches), `drawPlay` (`UI.swift:1160`, 265 lines, 160 branches), `tryIsland` (`Island.swift:95`, 251 lines, 149 branches). Next: `renderStone` (101), `renderErasure` (81), `paintGround` (80) | `tools/metrics.py --list complex`, `--list long-func` | restructuring | measured |
| 7 | 187 lines over 160 characters outside the generated file (Core 124, Linux 62, iOS 1); longest `UI.swift:36` (1889), `Linux/tests.swift:89` (8301) | `tools/metrics.sh` | reflow | measured |
| 8 | Retired vocabulary: 39 identifiers, 398 occurrences (`stones` 82, `stone` 54, `stoneWords` 27, `Stone` 26, `gaps` 22, `Gap` 9), 102 comment lines. **The strings `"tar"`, `"salt"`, `"glass"` are data, not names**: they are dictionary keys written to the save (`Game.swift:616, 636`) and printed by `trace` (`res ["glass": 0, ...]`), so changing them changes hashed output and breaks old saves | `tools/metrics.py --list legacy`; `build/core_test trace oak` | rename (identifiers only) | measured |
| 9 | 17 of the 30 force unwraps in `Game.swift` are `res["..."]!` on that string-keyed dictionary (for example :257, :275, :583; also `UI.swift:1524` x3). **Inferred** safe today: `restore` always writes all three keys (`Game.swift:636`). Removing them means a typed store, which touches the save code | `tools/metrics.py --list force` | restructuring | measured; safety inferred |
| 10 | Harness leftovers: `playtests` (`Linux/tests.swift:332`) builds a word list, throws it away (`_ = byTier`, :342) and prints that it is retired; `playPlanner` (:53) is never called (with its `rally` parameter and counters `plannerGames`, `plannerGathered`, :84); write-only `expertKills`, `expertNights`, `expertStones` (:432); `_ = alive` (`analyze.swift:33`); 36 force unwraps, 5 `try!`, 1 `as!` in Linux | `tools/metrics.py --list unused-func`, `--list write-only`, `--list silencer` | deletion | `expertKills` proved; the rest **inferred** by name |
| 11 | Duplicated blocks: 35 stretches, 1867 tokens. Largest: `UI.swift:1459-1462` = `:1485-1488` (76 tokens, nearest-landmark search), `Canvas.swift:38-41` = `:47-50` (60, clipping loop), `Linux/harness.swift:60-79` = `Linux/tests.swift:14-28` (bot placement), `UI.swift:355` = `:358`, `Words.swift:131-138` = `:164-174` | `tools/metrics.py --list dup` | merge duplicate (needs a comparison check) | measured |
| 12 | Parameters that never vary (besides `night`): `Canvas.polygon(outline:)` (`Canvas.swift:70`), `blob(ox:)` (`ErasureArt.swift:18`), `rangeDisc(bad:)` (`UI.swift:1121`), `playExpert(perDay:)` (`Linux/tests.swift:348`) | `tools/metrics.py --list fixed-param` | deletion | **inferred** |
| 13 | Comments that no longer match: `Game.swift:5` ("as in the Python reference"), `MapArt.swift:105` (night), `MapArt.swift:21` and `Island.swift:22` ("gaps", "stones"); 102 comment lines use retired words | `tools/metrics.sh`, grep | comment edit | measured; which are wrong is a reading, not a measurement |
| 14 | 12 colour values are written 3 or more times (`0x000000` 14, `0xffffff` 13, `0xd6d0c0` 7, `0x0b111b` 5, `0xfff6dc` 5) | `tools/metrics.py --list colours` | name a constant | measured |
| 15 | Tuning values are mutable globals (`Game.swift:6`, `HP_A`, `HP_T`, ...) written by `Linux/main.swift` for `balance` and `trace` | `Linux/main.swift:8, 13-17` | restructuring | measured; left alone unless a package needs it |
| 16 | Core code used only by the harness: `bossTonight` (`Game.swift:187`), `runNight` (:1036), `stuckReason` (`UI.swift:315`), `tapLabel` (:455) | `tools/metrics.py --list harness-only` | none proposed: they are test hooks | measured |

## 5. Proposed fix packages

Rules for every package: build with `tools/build-linux.sh`; `tools/golden.sh check` prints `IDENTICAL`; `./build.sh`
does not print `COMPILE FAILED`; `tools/metrics.sh` before and after, with the diff in the commit message; no metric
may get worse. Each package owns the files listed and edits no others.

"Safe alongside perf" means the change is a deletion or a rename of lines the performance work has no reason to edit;
a textual merge conflict is still possible and is resolved by re-running the checks.

| Package | Owns exactly | Does | Metrics it should move | Identity checks | Alongside perf |
|---|---|---|---|---|---|
| **Q0 close the gaps** (first; everything below is stronger after it) | `Linux/harness.swift`, `tools/golden.sh`, `golden/manifest.sha256`, `tools/coverage.sh`, `tools/cov_summary.py` | Gap C frame hash for the fuzz; fourth scripted game; `stress` and `analyze` lines | `coverage-regions-Core-fully-hashed` up, `-weakly-observed` down, `coverage-unreached-named-functions-Core` down | the existing 17 manifest lines stay byte-identical; only new lines are added; `tools/coverage.sh` re-run | safe: harness and scripts only. Both programmes must agree on one manifest: land Q0 before either records anything |
| **Q1 Game deletions** | `Core/Game.swift` | finding 2 | `unused-declarations-Core` 24 to 21, `unused-functions-Core` 4 to 3, `write-only-variables-Core` 3 to 1, `warning-silencers` 6 to 3 | golden; `tools/verify_unused.py` already shows the result | pure deletions: safe |
| **Q2 UI deletions** | `Core/UI.swift` | finding 4 | `compiler-warnings-*` 5 to 4, `unused-functions-Core` down 1, `write-only-variables-Core` down 1, `unused-parameters` down 1 | golden | pure deletions: safe |
| **Q3 map and word-list deletions** | `Core/MapArt.swift`, `Core/Words.swift` | finding 3, `romans` (`Words.swift:57`) | `unused-declarations-Core` down 21, `unused-functions-Core` down 1, `fixed-parameters` down 1 | golden (map pictures are in the three scripted games) | pure deletions: safe |
| **Q4 renderStone signature** (after Q2; serial) | `Core/StoneArt.swift`, plus one-line call-site edits in `Core/UI.swift`, `Linux/tests.swift`, `Linux/main.swift` | finding 5 | `unused-parameters` down 1, `compiler-warnings-*` down 4, `unused-functions-Core` down 1, `warning-silencers` down 1 | golden (`landmark-sheet` hash covers every kind and power) | deletion, but crosses four files: run it when Q2 and Q5 are merged and tell the perf thread |
| **Q5 harness cleanup** | `Linux/tests.swift`, `Linux/analyze.swift`, `Linux/lint.swift` | finding 10, and finding 12's `perDay` | `unused-functions-Linux` 1 to 0, `write-only-variables-Linux` 5 to 0, `warning-silencers` down 2, `unused-parameters` down 1 | golden (`unit-tests` line); `stress` and `analyze` output compared before and after by hand until Q0 adds them | safe: perf work benchmarks through the harness, so agree on `Linux/tests.swift` ownership first |
| **Q6 comments** | comment lines only, in all `Core/*.swift` | finding 13 | `legacy-comment-lines` down | `tools/metrics.py --token-hash` identical for every file, before and after (exhaustive: every code token) | safe |
| **Q7 identifier renames** (last, alone, nothing else open) | every `.swift` file | finding 8: `Stone` to `Landmark`, `Gap` to `Erasure`, and the derived names; not the string keys | `legacy-identifiers` 39 down, `legacy-identifier-occurrences` 398 down | golden; `./build.sh`; the token-stream comparison under the rename map (tokens compared, tokens differing: must be 0) | pure rename, but touches every file: only when the perf programme has no open branch |
| **Q8 restructuring** (after Q0 and after perf has finished with the same function) | one file per sub-package: `Core/Game.swift` (`nightTick`), `Core/UI.swift` (`drawPlay`, `drawDayBar`, duplicate at :1459/:1485), `Core/Island.swift` (`tryIsland`), `Core/Canvas.swift` (clipping duplicate) | findings 6, 7, 9, 11, 14 | `functions-over-20-branches-Core` 27 down, `max-branches-Core` 194 down, `lines-over-160-chars-Core` 124 down, `duplicate-tokens` 1867 down, `repeated-hex-literals-Core` 12 down | golden after Q0; each merged duplicate gets a committed check comparing it with the plain version over all inputs it can take, reporting cases run and cases differing | **not** safe alongside perf: these are the functions a profiler will point at. Sequence per file |

Order: Q0, then Q1, Q2, Q3, Q5, Q6 in parallel, then Q4, then Q7, then Q8.

## 6. What is not verified

- The unused-code detectors work on names. Items marked inferred above have not been deleted and compiled.
- `fixed-parameters` matches arguments by label; `polygon(outline:)`, `blob(ox:)`, `rangeDisc(bad:)`, `playExpert(perDay:)` were not checked by hand.
- "IDENTICAL after deleting all 21 candidates" is as strong as the identity check, which section 3 shows is incomplete. For these deletions that is enough only because each one also compiles alone: nothing refers to the deleted thing. The one exception in kind is `renderIsland(night:)`, where code was removed from a branch; its condition is a parameter that no caller sets (two call sites, `MapArt.swift:142`, `UI.swift:751`).
- (Before Q0) the split of coverage into hashed and weakly observed relied on process order. Since Q0 `tools/golden.sh` names each command's profile.
- Q0: the eleven mutants were run from an uncommitted script (`/tmp/q0mut/run.sh`: copy Core and Linux, one literal replacement, build, `BIN=... tools/golden.sh`, diff against the manifest); the replacements are the ones named in section 3.
- Q0: that a night on `salt` never ends is inferred from 400,000 beats, not proved; its cause was not looked for.
- Q0: the frame hash samples picture pixels when a (name, version) pair is first drawn and on every 256th frame; a picture changed under an unchanged version between samples would be missed (none was seen: `stale 0` in all three runs).
- Coverage was measured on the `-Onone` build. It prints the same 17 hashes as the `-O` build, so the same paths ran as far as the check can tell; inlining differences are not otherwise examined.
- (Before Q0) the stress and analyze coverage figure (4848 to 4876) came from one hand-run merge of two extra profiles. Since Q0 both are manifest lines and inside `tools/coverage.sh`.
- `balance` was not characterised (did not finish in 110 s).
- Nothing about `iOS/main.swift` behaviour is measured; only that it compiles.
- Whether a given comment is stale is a judgement; only the count of comment lines with retired words is measured.

## 7. State after the cleanup of 2026-12-17 (coordinator)

Command for every figure: `tools/metrics.sh`. "Audit" is section 2's baseline (commit d69e74a).

| Metric | Audit | Now |
|---|---:|---:|
| compiler warnings, Linux / phone target | 5 / 5 | 0 / 0 |
| force-unwrap-Core | 45 | 12 |
| unused-functions-Core | 4 | 0 |
| unused-declarations-Core | 24 | 1 |
| write-only-variables-Core | 3 | 0 |
| unused-parameters | 3 | 0 |
| longest-line-chars-Core | 1,889 | 326 |
| longest-line-chars-Linux | 8,301 | 392 |
| lines-over-160-chars-Core | 124 | 155 |
| longest-function-lines-Core | 265 | 265 |
| max-branches-Core | 194 | 169 |
| functions-over-60-lines-Core | 11 | 14 |
| legacy-identifiers (occurrences) | 39 (398) | 52 (749) |

Read with care: the last five rows did not improve. Lines over 160 characters and functions over 60 lines rose because the
engine, painters and interface were rewritten for speed and layout after the audit and the rewrites were not held to those two
measures. The legacy-identifier count rose although `Stone` and `Gap` were renamed, because `Linux/equiv/` now holds frozen
copies of old code (which keep old names on purpose) and the metric counts them; the count for `Core/` alone was not separated.
The longest function and the highest branch count are the three functions named in finding 6; they have not been split.

What changed in this pass: Q3 and Q1 part A landed (dead code in the map, word-list, canvas, island, strand and engine files;
21 of 22 force unwraps in Core/Game.swift); types `Stone` -> `Landmark`, `Gap` -> `Erasure`; equivalence checks moved to
`Linux/equiv/`; a purpose comment on every source file; nine literal lines of 300 to 8,301 characters wrapped; build product
renamed to Archipelingo; README, docs index and ARCHITECTURE.md written; finished branches and working copies removed.

Proof for each step is in its commit message: identity check 26 of 26 throughout, the engine comparison over 2,000 games for the
engine cleanup, and `tools/same_code.py` (24 files, 0 different) for the comment and wrapping pass. Q3 and Q1 part A were checked
by the coordinator, not by a fresh-context reviewer.

Still to do, largest first: split `Game.nightTick`, `App.drawPlay` and `tryIsland`; rename the remaining old identifiers
(`stones`, `gaps`, `relic`, `Strand`, `Signature`; see the glossary in ARCHITECTURE.md); bring lines over 160 characters down;
the 12 remaining force unwraps in Core each carry a comment stating the invariant; `Linux/tests.swift` still has one
function of about 250 lines.

Later the same day: the remaining old identifiers were renamed (legacy-identifiers 52 -> 9, occurrences 749 -> 31), the two
test files were reflowed, and the endless night was fixed (a behaviour change; see docs/NOTES.md). The list of work still to do
above therefore loses its rename item; splitting the three large functions remains the largest one.
