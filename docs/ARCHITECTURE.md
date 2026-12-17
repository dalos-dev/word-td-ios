# Architecture

## The shape of it

```
            touches                          drawing commands
 iOS/main.swift  ───────────▶  Core/UI.swift (App)  ───────────▶  iOS/main.swift draws them
 (or Linux harness)                  │    ▲                        (or the harness hashes them)
                                     ▼    │ state
                               Core/Game.swift (rules)
                                     │
            Core/Island.swift (the map)      Core/Words.swift, Powers.swift (what words are and do)
                                     │
   painters: Ground, MapArt, LandmarkArt, ErasureArt, Decor, Archipelago  ──▶  Canvas (pixels)  ──▶  images named in commands
```

Everything in `Core/` is plain Swift with Foundation only. It never calls the platform. The platform layer does three things:
feed touches and elapsed time in, draw the command list that comes out, and store one save file.

## Modules

| File | Responsibility |
|---|---|
| `Core/UI.swift` | `App`: all interface state and every screen. `build()` returns the frame's commands; `update(dt)` advances time. |
| `Core/Game.swift` | `Game`: one island in play. Rack, landmarks, erasures, resources, purchases, phases, `nightTick()`, save and restore. |
| `Core/Island.swift` | `generateIsland(word)`: deterministic map and lanes for a word. `Cell`, `Island`. |
| `Core/Words.swift` | `Lexicon`: the word list, word kinds, which words a rack can spell. |
| `Core/Powers.swift` | Powers, combinations, curios, erasure kinds and factions. |
| `Core/Canvas.swift` | Pixel buffer and primitive drawing. |
| `Core/Ground.swift`, `MapArt.swift` | The island picture. |
| `Core/LandmarkArt.swift`, `LandmarkFont.swift`, `ErasureArt.swift` | Sprites. `LandmarkFont.swift` is generated letter data. |
| `Core/Decor.swift` | Backdrops. |
| `Core/Archipelago.swift` | The Archipelago chart of all words. |

## A frame

1. The platform calls `App.update(dt)`, then `App.build()`.
2. `build()` returns `[Cmd]`: rectangles, strokes, text, lines and images, in points on an 844 x 390 landscape screen, already
   laid out inside the safe area.
3. An image command names a picture in `App.images` with a version number. The platform caches pictures by name and version
   and converts a `Canvas` to its own image type only when the version changes.
4. Touches arrive as `touchDown`, `touchMove`, `touchUp` and `touchCancel` (and a pinch on the Archipelago). `App` decides what was hit; `App.hitBoxes`
   lists the frame's tappable areas, which the test tours use to find controls.

## A night

`Game.beginNight()` queues the wave. Each call to `Game.nightTick()` is one **beat**: erasures spawn, move one step along the
shortest way to the nearest landmark, strike what they stand beside; landmarks pick targets in range and strike; harvesters
gather. The beat returns the events the interface animates. The night ends when no erasure is left, or the island falls when no
landmark is left. Time in the engine is counted in beats; `App` decides how many beats pass per second.

## Determinism

A word always gives the same island, and a game's random draws come from a generator seeded from the word, so a scripted game
replays exactly. Swift seeds its hash tables per process; nothing in the rules depends on dictionary or set order (checked by
the engine equivalence check under several seeds), but the key order of the save file's JSON does, which is why the identity
check runs with `SWIFT_DETERMINISTIC_HASHING=1`.

## The save file

One JSON object written by `App` (interface progress: charted words, loadout, settings, quests, talents) with the current
game's `Game.snapshot()` inside it. `Game.restore` validates shapes and ranges and refuses anything else. Resource keys are the
strings `"salt"`, `"tar"`, `"glass"`.

## Glossary: names in the code and what players see

Code and game now use the same words for landmarks, erasures, curios, powers and the Archipelago. What still differs:

| In code | In the game |
|---|---|
| `"salt"`, `"tar"`, `"glass"` (resource keys) | Timber, Ink, Shells |
| string keys in the save file: `"stones"`, `"relics"`, `"offer"`, ... | landmarks, curios, the curio draft |
| `Synergy` | a combination of two powers |
| `night` | a wave |
| `tell(word, c, r)` | give a modifier word to a landmark |
| kind letters `N`, `K`, `T`, `W`, `S`, `R`, `D`, `H`, `B`, `X` | what sort of noun a word is; `N` is a harvester |
| `Curio` case names such as `whetstone`, `lodestone` | each curio's own name; the case name is its save-file value |
| test commands `equiv_strand`, bench cases `strand_*`, `stone_*` | names of checks and benchmark cases, kept so recorded figures stay comparable |
| `RefGame`, `RefLandmark`, ... in `Linux/equiv/` | frozen copies of old code, renamed along with the rest |

The string keys cannot change without a save-format migration.

## Where the size is

Three functions hold most of the branching: `Game.nightTick` and its helpers, `App.drawPlay`, and island generation
(`tryIsland`). `tools/metrics.sh` reports the longest function and the highest branch count; splitting these is the largest
remaining readability task.
