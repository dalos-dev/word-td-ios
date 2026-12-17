# Archipelingo

A word tower-defence game for iPhone. Spell nouns from a rack of letter tiles to raise **landmarks** on an island; spell verbs
and adjectives to give them powers; hold the island through ten waves of **erasures**. Every noun in the word list is its own
island. The game is drawn entirely by code: there are no image assets apart from the app icon and two font families.

## Layout

| Path | What it is |
|---|---|
| `Core/` | The whole game, platform independent: rules, island generation, painters, every screen. Start with `docs/ARCHITECTURE.md`. |
| `iOS/` | The phone layer: one UIKit view that draws the game's command list and forwards touches. `Info.plist`. |
| `Linux/` | A host-side test binary, `core_test`, that runs the same `Core/` without a phone: unit checks, scripted games, fuzz, benchmark. |
| `Linux/equiv/` | Frozen copies of code from before it was optimised, compared against the current code. |
| `Resources/` | Word list (`words.txt`, `overrides.txt`), fonts with their licences, app icons. |
| `tools/` | Build, identity check, benchmark, metrics, coverage and preview scripts. |
| `golden/` | The recorded hashes the identity check compares against. |
| `docs/` | Architecture, audits, review notes. See `docs/README.md`. |
| `build.sh` | Cross-compiles the phone app on Linux and packages `build/Archipelingo.ipa`. |

## Build

The toolchain paths are fixed to this workspace and can be overridden by environment variables.

```sh
tools/build-linux.sh          # host test binary -> build/core_test   (SWIFT_HOST, default /home/claude/ios/tc/linux/host)
./build.sh                    # phone app -> build/Archipelingo.ipa   (TC, SDK); prints COMPILE FAILED on error
```

The IPA is ad-hoc signed for sideloading. The bundle identifier is `us.dalostech.archipelingo` from build 0.28;
builds up to 0.27 used `us.dalostech.unsaidshore`, so they install as a separate app with their own saved game.

## Check a change

```sh
build/core_test test          # unit checks of the rules; prints "unit checks ok"
tools/golden.sh check         # identity check: must print IDENTICAL: 26 of 26
build/core_test fuzz 30000    # random touches through the real screens; no crash, no stuck state, no layout collisions
./build.sh                    # the phone target must still compile
```

`tools/golden.sh check` hashes everything the program can be observed to produce: every drawing command, picture and save file
of five scripted games, a fuzz run, rule traces, and the sprite sheets. A change that is meant to leave behaviour alone must
leave all 26 lines identical. A change that is meant to alter what is drawn or how the rules work will differ on some lines:
say which and why, then `tools/golden.sh record`.

For an edit that should touch only comments and white space, `tools/same_code.py` compares the code of every changed Swift
file with comments and white space removed.

## Other commands

| Command | Purpose |
|---|---|
| `build/core_test ui <dir> <word>` | Play a scripted game on that word's island and dump every frame to `<dir>`. |
| `python3 tools/preview.py <dir> <name>...` | Render dumped frames to PNG (needs Playwright). |
| `build/core_test shots <dir> [inset]` | Dump 42 staged interface states; `tools/ui_lint.py` checks them. |
| `build/core_test trace <word>` | Night-by-night trace of a simple game. |
| `build/core_test balance [n]` | How far three bots get on each difficulty (slow). |
| `CASES="..." tools/bench.sh` | Instruction counts per benchmark case under callgrind (`BIN=` selects the binary). |
| `tools/metrics.sh` | Code-quality metrics, one per line. |
| `tools/coverage.sh` | Which code the identity check exercises (about 40 minutes). |
| `build/core_test equiv_engine`, `equiv_pictures`, `equiv_words`, `equiv_strand` | Old-against-new comparisons; each must report 0 different. |
| `build/core_test equiv_night` | The endless-night fix: old engine against current, and a bound on night length. |
| `tools/rename_identifiers.py`, `tools/wrap_long_literals.py`, `tools/same_code.py` | Mechanical renames and reflows, and the proof that a reflow changed no code. |

## Known defects

- Dragging a tile with a non-finite x position crashes; not known to be reachable by touch.
- Nothing in this repository has been run on a phone from this workspace: the phone layer is only compiled here.
