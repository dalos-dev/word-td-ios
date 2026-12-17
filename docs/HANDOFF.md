# Archipelingo: handoff

Written 2026-12-17 for whoever picks this up next, person or agent. It describes the state at commit `22fd033` + 1 (this file),
build 0.27.

## 1. What this is

**Archipelingo** is an iPhone game: a word tower defence. The player spells nouns from a rack of letter tiles to raise
landmarks on an island, spells verbs and adjectives to give them powers, and holds the island through ten waves of erasures.
Every noun in the word list is its own island. It is inspired by the Steam game Towers of Babble, with its own setting, art
and interface, and is played in landscape.

**The name is Archipelingo. That is settled by the owner.** Earlier working names were Unsaid Shore, Keep Your Word and Sound
Barrier; they survive only in old build file names, in one early source snapshot, and in the bundle identifier of builds up to 0.27 (section 6).

Owner: Mason (GitHub `dalos-dev`, DalosTech). Intended home: `https://github.com/dalos-dev/word-td-ios`. The full history was pushed there on
2026-12-17 (branch `main`).

## 2. What is in the package

| Path | What it is |
|---|---|
| `HANDOFF.md` | This file (also in the repository as `docs/HANDOFF.md`). |
| `archipelingo.bundle` | Git bundle of every ref: `master` and `refs/recovered/*`. |
| `archipelingo.git/` | The same repository as a bare mirror, for `git push --mirror`. |
| `all-builds/` | Every installable build ever made, 0.1 to 0.27 (27 IPA files, ad-hoc signed), all named `Archipelingo-0.N.ipa`. `BUILDS.md` there lists what each was called when it was made. |
| `word-pipeline/` | Scripts and source lists that generate `Resources/words.txt`. Never in git. Needs WordNet 3.x data files (not included). |
| `workspace-extras/` | Everything else that belongs to the project and was never in git: an early source snapshot, concept art and mockups, font experiments, raw word data, a toolchain test app, early screenshots. |

### Branches

`master` is the only branch and holds everything that landed. All work branches were merged and deleted. The 22
`refs/recovered/*` refs name commits that were on no branch: superseded drafts, reviewers' scratch merges, and two pieces of
parked work that were later redone on `master`. None is needed to build or run the game.

### What does not exist

- **Git history before build 0.20.** The repository was created at 0.20. Builds 0.1 to 0.19 exist as IPA files and one source
  snapshot (`workspace-extras/archipelingo-source-early.zip`, from the first week, when the game was called Unsaid Shore). Other intermediate source was overwritten in place.
- **A Metal build or branch.** All 27 builds link UIKit and Core Graphics and draw on the CPU; none links Metal, MetalKit,
  SpriteKit or SceneKit (checked by inspecting each binary).
- **A device test record.** Nothing was run on a phone from the build workspace. The owner sideloads and reports.

## 3. Put it in a remote

New, empty remote (Gitea or GitHub), everything at once:

```sh
cd archipelingo.git
git push --mirror https://HOST/OWNER/archipelingo.git
```

Only `master`, without the recovered commits:

```sh
git clone archipelingo.bundle archipelingo && cd archipelingo
git remote set-url origin https://HOST/OWNER/archipelingo.git
git push origin master
```

Into the existing `dalos-dev/word-td-ios` (its history, if any, is unrelated):

```sh
git clone archipelingo.bundle archipelingo && cd archipelingo
git remote add github https://github.com/dalos-dev/word-td-ios.git
git push github master:archipelingo            # a new branch; or --force master:main to replace
```

Check the package first: `git bundle verify archipelingo.bundle`.

For an agent session: attach the zip and say "Unzip the Archipelingo handoff, read HANDOFF.md, and push archipelingo.git as a
mirror to <URL>". The session needs network access and credentials for that remote.

The owner's standing wishes for hosting (stated 2026-12-16): agents may create and edit GitHub or Gitea repositories for this
project without asking; Gitea is preferred for distributing build artefacts such as IPA files; CI should run as Gitea Actions on
the owner's runners rather than paid GitHub Actions, with GitHub remaining the repository people work in.

## 4. Build it

The repository's `README.md` has the commands. What a new machine needs:

| Need | What was used | Notes |
|---|---|---|
| Host Swift compiler (tests, benchmark) | Swift 5.8 release for x86-64 Linux | `SWIFT_HOST` points at its root; `tools/build-linux.sh`. |
| iOS cross toolchain | The Swift 5.8 toolchain that Theos installs for Linux (swiftc, clang, lld, ldid) | `TC` in `build.sh`. Theos is `https://github.com/theos/theos`. |
| iOS SDK | iPhoneOS 16.5 | `SDK` in `build.sh`. Deployment target is iOS 15.0, arm64. |
| Benchmark | valgrind 3.22 (callgrind) | `tools/bench.sh`. |
| Frame previews | Python 3 with Playwright and Pillow | `tools/preview.py`; reads fonts from `Resources/Fonts` by an absolute path that must be edited on a new machine. |

Paths in `build.sh`, `tools/build-linux.sh`, `tools/preview.py` and `Linux/tests.swift` (`loadLex` reads the word list from an
absolute path) point at `/home/claude/ios/...`. Override by environment variable where one exists; the two hard-coded ones
need a small edit. On a Mac with Xcode the `Core/` and `iOS/` sources should compile as an ordinary app target; that has not
been tried, and there is no Xcode project in the repository.

Exactly where the toolchain and SDK archives were downloaded from was not recorded. Theos's installer and its SDK collection
are the usual sources; treat that as a pointer, not a record.

## 5. How to change it without breaking it

1. `build/core_test test` prints "unit checks ok".
2. `tools/golden.sh check` prints `IDENTICAL: 26 of 26`. It hashes every drawing command, picture and save file of five scripted
   games, a fuzz run, rule traces and sprite sheets. A change meant to leave behaviour alone must leave all 26 identical; a
   change meant to alter drawing or rules will differ on some lines: say which and why, then `tools/golden.sh record`.
3. `build/core_test fuzz 30000`: no crash, no stuck state, no layout collisions.
4. `./build.sh` must not print COMPILE FAILED.

Read `docs/ARCHITECTURE.md` for how the code fits together and `docs/NOTES.md` for traps already hit. The owner's standard, in
their words: they have "been burned by confident claims that turned out to be guesses"; performance claims need before and
after numbers from the committed benchmark, bounds need a proof or are called estimates, and behaviour-preserving changes
need the identity check.

## 6. Decisions waiting for the owner

Decided 2026-12-17: the bundle identifier is `us.dalostech.archipelingo` from build 0.28 (it was `us.dalostech.unsaidshore`
through 0.27). iOS treats 0.28 as a different app from earlier builds: both can be installed, and the saved game does not carry
over. The history is on GitHub at `dalos-dev/word-td-ios`, branch `main`, pushed the same day.

- **Build flag `-enforce-exclusivity=unchecked`.** Measured to cut 9 to 42 % of instructions in places; it removes a run-time
  safety check. Not applied.
- **Art source.** Everything is drawn by code, by the owner's direction. Do not add image assets without asking.

## 7. Where the game stands

Rules: the owner's direction since build 0.19 is to converge on Towers of Babble's exact mechanics and loop first and add
beyond it only afterwards. Done so far: ten waves, rack of ten, the reference's prices, free first hint and first daily redraw,
no building in endless, erasures target the nearest landmark, no repair between waves, loadout slots by rank, a limit of 20
landmarks (inferred, not sourced). Not yet built from the reference: per-word stats and its specials model, real-time waves
with a wave preview, a word inventory, same-round undo of a modifier. Still our own inventions in the build: ten noun kinds,
27 powers, named combinations, quests, talents, a daily swap, mastery. Unknown about the reference, never found in any source:
tile values, the base building limit, the general waves-per-level rule, whether a rack swap exists.

Difficulty: retuned at 0.20 (each wave 1.38 times tougher and 1.15 times harder-hitting than the last). Measured only with
bots, which play worse than the owner: mean wave reached of ten was 9.3 on difficulty I, about 7 on III, about 5 on V and VII.
The owner has not reported a playtest since. Their target: "very challenging but fair", rewarding skilled play.

Art and interface: rebuilt between 0.21 and 0.25 under written rules (one light from the north-west, one shadow colour, no pure
black, three interface materials, one seal per power, one layout system with 44-point targets). The owner's last verdicts were
"still a ways to go" on art (0.22 to 0.24) and no verdict yet on the 0.25 interface. Known weak points are listed at the end of
`docs/UI_REVIEW.md` and in the critique document.

Performance and code quality: see `docs/PERF_AUDIT.md` section 9 and `docs/QUALITY_AUDIT.md` section 7 for measured state.

## 8. Open work, in the order I would take it

1. Set up CI that runs section 5's four checks (the owner wants Gitea Actions).
2. A build on a real phone: launch (the executable was renamed in 0.26), fonts, scaling, motion, touch targets.
3. The owner's playtest of difficulty, then tune.
4. Continue converging the rules on the reference (section 7).
5. Split the three largest functions (`Game.nightTick` and helpers, `App.drawPlay`, `tryIsland`).
6. Profile frames: a daytime frame costs more instructions than before the interface rebuild.
7. A crash on a drag with a non-finite position (found in review; not known to be reachable by touch).
8. Comments that still use old words; 17 long lines in the test files; the fullest landmark card is cut off mid-map.

## 9. Documents outside the repository

Two living documents were kept in the owner's Claude account during the work, each appended per build: the design document
(`https://claude.ai/artifact/BPb8kcG6LXC2514EecHw2T`) and the critique (`https://claude.ai/artifact/LfU7xFMZq2x6uVx969ZjiX`).
The design document is current through 0.27; the critique through 0.24. They are private to the owner's account.
