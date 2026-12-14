# Working notes: lessons, confirmed approaches, corrections

Read this before starting any package. Add to it when you learn something another thread would need.

## Ground rules (owner's words)
- "Prove the limits": every optimisation has a lower bound proved by argument or by a committed, reproducible probe. A speed you observed is not a bound. An estimate is labelled an estimate. "cannot", "floor", "limit" appear only beside their proof. "Not proved yet" is a fine answer.
- "Prove behaviour did not change": `tools/golden.sh check` must print IDENTICAL before a change lands.
- "Measure instead of asserting": before and after numbers from a committed benchmark, old and new back to back in the same environment.
- Quality work = cleaner and safer with identical behaviour. No new features, no abstractions for hypothetical needs, no redesigns.

## Confirmed facts
- Build: `tools/build-linux.sh [out]` (Swift 5.8, -O, whole Core + Linux). About 60 to 90 s on this 2-core box.
- Identity check: `tools/golden.sh check` (26 hashes since Q0; 1 min 49 s on a quiet box, 3 to 3.5 min while others compile). The first 17 lines are the original ones, byte-identical: three scripted games through the real screens (every drawing command and picture, plus the save file), unit checks, four rules-engine traces, a 20,000-touch fuzz, landmark and erasure sheets. `tools/golden.sh check17` compares only those 17.
- The 9 lines Q0 added: `fuzz-frames` (every frame, haptic cue and save of the fuzz, folded into one hash by `fuzz N frames`), `tour-aces-*` and `tour-lantern-*` (two more scripted games, below), `stress`, `analyze`.
- `build/core_test tour <dir> <word>` plays a whole island through the real App by taps and drags only and charts it: curio draft (open, three others, decide later, keep), all three kinds of modifier by tap and by drag, refused moves, undo, shuffle, swap, Rack +2, Harvest +1, Letter up, Aim, menu switches, pause, relaunch from the save at the start of a day and in the middle of one, Continue, winning, staying on until lost, the Keeper (Learn), the Archipelago with a charted word, a second island with a free landmark, Try again. It sets no game state directly: it reads the game to decide what to press and tries candidates on `Game.restore(snapshot)` copies. Its stdout is a readable log, so a changed hash can be located by diffing two logs. `tour scan <first> <count>` or `tour scan <words...>` shows which words the script charts.
- `tools/coverage.sh` now takes about 40 minutes (the `-Onone` build runs stress, analyze and two tours as well). `tools/golden.sh` names each command's profile (`COV_DIR`), so the hashed / weakly observed split no longer depends on process order.
- The check needs `SWIFT_DETERMINISTIC_HASHING=1` (set inside the script). Without it, two runs of the same binary differ only in dictionary key order in save.json and in one printed dictionary. Verified by diffing two runs with and without the variable (2026-12-14).
- The phone build is `./build.sh` (cross-compiles Core + iOS/main.swift, prints COMPILE FAILED on error). It must still compile after every change.
- `valgrind` is installed: `valgrind --tool=callgrind` gives instruction counts that do not depend on what else the machine is doing. Wall-clock timings on this box are noisy when other threads compile; use instruction counts for comparisons and report wall time only from quiet back-to-back runs.
- The repository is local only (no remote is reachable from here). "Merge" means merge into `master` in /home/claude/ios/app.

## Corrections
- 2026-12-14: a scripted text replacement once deleted the body of the bot code because its start marker matched earlier in the file than expected. Always assert that a marker is unique before slicing by it, and build + run `tools/golden.sh check` after every edit.
- 2026-12-14 (Q0): `cmd | tail -4` after `time` hid the IDENTICAL line behind the three timing lines. Grep for the line you need instead of tailing.
- 2026-12-14 (Q0): `Linux/main.swift` dispatches with `args.contains("test")`, `"stress"`, `"analyze"`, `"bots"`: never pass those words as an argument to another command.
- 2026-12-14 (Q0): a program killed by `timeout` loses its buffered stdout when writing to a file or pipe. Use `stdbuf -oL` to see where it stopped.
- 2026-12-14 (Q0): a freshly created `App` has no buttons until `build()` has run once; `tapLabel` returns false before that.
- 2026-12-14 (Q0): "the code ran under a hashed command" is weaker than "a change to it changes a hash". The first tour preferred modifiers that lend a power, so plain modifiers (`Game.tell` lines 484 to 487) ran only in the unit checks, and a one-line mutant of that code left all 26 hashes identical. Read the per-line weakly-observed list of `tools/coverage.sh detail`, and when in doubt mutate a scratch copy and run `BIN=<mutant> tools/golden.sh check`.

## Found while building Q0 (not fixed: Core is outside that package)
- A night that does not end. Island `salt`, night 1, one landmark with no attack (`maniocs` at 3,0): on a restored copy the night was still running after 400,000 beats with 5 erasures left and none to come (one-off probe, harness cap raised from 5000). The same island through the real App: endless night 13 of `build/core_test tour /tmp/x salt` was still running after 6000 frames at 4x. Inferred, not proved: it never ends. The player can still leave through the menu.
- `Canvas.ring` (Core/Canvas.swift:97) and `Cell.key` (Core/Island.swift:10) have no callers: both targets compile with the two removed (scratch copy, Linux `-O` and the phone object). Every `ring(` call in `UI.swift` is `App`'s own private `ring`.
- `fallbackIsland` cannot be reached by input: the chart screen sails only to `lex.isStone` words of at most 9 letters, and `stress` builds the island of every one of the 78,893 and prints `fallbacks 0`. That output is now a manifest line, so it stays true or the check says so.
