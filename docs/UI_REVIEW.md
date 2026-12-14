# Interface review

A screen-by-screen review of everything `Core/UI.swift` draws, the system it is now built on, and what each pass
changed. Every "seen after" below was read off a fresh render, not assumed.

## How to look

```
tools/build-linux.sh
build/core_test ui    /tmp/u oak          # a scripted game through the real screens (also zephyr, puffin, cobweb)
build/core_test shots /tmp/s 38           # 42 staged states the scripted games never reach; last number = safe-area inset
python3 Linux/preview.py /tmp/s day-start # render named frames to PNG at 2x
python3 tools/ui_lint.py /tmp/s           # text wider than its box, targets under 44 pt, pure black, sizes and radii in use
build/core_test fuzz 30000                # must end "fuzz ok" with no LAYOUT COLLISIONS
```

`Linux/shots.swift` stages: the word chooser's four answers, a 9-letter word, a non-word, a modifier, a landmark
carrying three modifiers and a combo, rich stores, letter-up mode, a 16-letter rack, the curio draft (with and
without curios held), the menu and its leave confirmation, night (running, a landmark chosen, paused, menu), dawn
(with losses), won, lost, lost after staying on, the Deletion, a seasoned logbook and its second page, the Keeper
with points to spend, Combos with some found, the Archipelago (nothing picked, a charted word, zoomed), free
starting landmarks (and one armed), and a logbook offering to continue.

## The system

Set before any screen was fixed; `enum UI`, `enum Metrics` and the helpers under "the system" in `Core/UI.swift`
enforce it.

| | |
|---|---|
| Light | From the north-west. Raised things have a lit top edge and one shadow, 1 right and 2 down. Sunk things (the word slot, rack wells, stat cells) have the shadow under their upper lip. |
| Shadow | One colour, cool slate `0x0a141c` (`Ink.shadow`). Nothing is pure black. |
| Materials | Chart-table chrome (`panel`, `button`, `well`): menus, cards, keys. Chart paper (`paper`, `tag`): the logbook, offer cards, and everything written on the map. Brass (`button` style 1): the one way forward on a screen. |
| Brass | Never a state. A selected tab, an armed key, a setting that is on, a confirmation: all use the "chosen" key (slate held down, brass line). A count waiting on a key is an amber badge. |
| Spacing | 4 inside a group, 8 between controls, 12 screen margin and panel padding, 16 and 24 between groups. |
| Margins | `L`/`R`: 12 points, or 6 inside the device's safe area where that is further in. Panels are centred in the safe area and never wider than it (`modal`). |
| Type, sans | 9 names pinned to the map; 10 capitals, key sublabels, dense reference text; 11 secondary text; 12 body; 13 key labels. |
| Type, serif | 16 a card's title and the largest keys; 20 a panel's or screen's title; 26 display. Tile lettering scales with its tile and is outside the scale. |
| Text fitting | The layout measures text (`Metrics`, the four faces' real advance widths), wraps it (`lines`, `para`) and cuts it with an ellipsis (`fit`). Nothing is left for the platform to shrink. |
| Radius | 4 for panels, paper, keys, tiles. 3 for tags and row tints, 2 and 1.5 for swatches. Counts and passing messages are pills. |
| Keys | One family: secondary, primary, disabled, chosen. A key's touch target is never under 44 points whatever its drawn size. |
| Tags | One paper tag in two heights: 14 for names pinned to things on the island, 20 for notes at the map's edge. Dark chips only for what is said under a moving finger. |
| Desk | Two rows, 4 + 44 + 4 + 46 + 4. Right: a block as wide as the five spending keys, Clear and Begin night under them. Left: the word slot over the rack. |

## Where it started

42 staged states and the oak game, before any change (`tools/ui_lint.py`):

- 32 type sizes (7.5 to 25, including 9.1, 9.6, 10.9, 12.7 from drawing three screens at 91%); 18 corner radii
- 57 lines of text wider than their box, so shrunk by the platform to assorted sizes
- 934 pure-black drawing commands (every shadow)
- 298 labelled touch targets under 44 points

## Screens

### Logbook

Critique of the first render:
- The whole screen was drawn at 91% to clear the safe area, so 10-point text was 9.1 points and nothing sat on a whole pixel.
- "Your words" rows were 32 points tall (29 after scaling): too small to tap reliably. The empty state set one line of text on every second ruled line, so a paragraph read as a list.
- Offer cards: the last line ("The Damp · bring starting landmarks") ran the full card width and was shrunk; difficulty pips were green/amber/red by a different split from the four difficulty names (a "Hard" card could be amber or red).
- Four equal keys along the bottom, then Keeper turned brass when points were waiting: brass as a state, and a second brass thing beside "Continue".
- Paging was one "Next page (1 of 2)" key that only went forward.

Pass 1: laid out inside the safe area at full size; page 208 to 240 wide by room; five rows of 44 with the word (serif 16) over its state; paper paging keys either side of "Page 1 of 2"; empty state as two wrapped paragraphs around the ISLE picture; cards size themselves to the row, with "CHARTED" and "BRING LANDMARKS" as paper tags on the map thumbnail; Keeper is always a slate key with an amber count.
Seen after: text is crisp at 11 to 16 points; rows and keys line up on one bottom edge; cards read name, difficulty, then place.

Pass 2: pips coloured by the same four bands as the names (two more colours). Seen after: JOURNEY (Hard) and COBWEB (Hard) now match.

Checked at insets 0, 38 and 59: three cards a row at each, nothing cut.

### Word chooser

Critique: scaled to 91%; Delete floated away from the keyboard at the right; the reply line was the same for "too short" and "empty"; keys were 44 x 40 after scaling.

Pass 1: full size and centred in the safe area; Delete sits after M as on a phone keyboard; each key's target is 52 x 48; the slip says "Keep going: 3 letters or more", "X is not in the word list", "X is not a noun, so it has no island", or the island's difficulty and trouble; the first tile is a stone only once the word is a noun.
Seen after: all four answers render on one line; Sail is the only brass.

### Archipelago

Critique: scaled to 91%; the count's caption was placed by multiplying a character count; the zoom keys were 40 x 36; the word under the glass shared a line with its state, so long words were shrunk.

Pass 1: the chart runs to the screen's left edge at full size and the two panels stand in the right margin; on a narrow safe area the chart slides left rather than under the panels. Zoom keys are 44 x 44.
Seen after: at inset 38 the ring's letter O met the + key. Pass 2: zoom keys moved to the chart's bottom-right corner, which the ring leaves clear; "Whole chart" beside them.
Pass 3 (inset 59): SHIPWRECK was cut to "SHIPWRE…" beside its state. The word now has its own line; the state and as many whole neighbours as fit share the next.
Also: a tap on open sea takes the nearest islet towards the lighthouse (a speck is one pixel at full view).

### Play: map furniture

Critique:
- Two paper tags (name; stores) of different widths and heights stacked in the corner, the stores' three cells unevenly spaced.
- Menu was a 42 x 40 key in the desk during day and night, and absent at dawn.
- Messages appeared at a fixed place and overlapped the stores tag when long; with a card open they were pushed but not wrapped.
- Lane counts ("12 erasures") were drawn over landmark names and beside landmarks (day 3 of the oak game).
- The selected landmark's name was a dark chip while other names were paper.

Pass 1: one paper slip with the island's name and night over its stores (name quiet, count bold, the resource's swatch), and beside it a 40-point menu key with a 44-point target, present in every phase. Messages take the room between the slip and the card and wrap; under the Deletion's health bar on its night. Names are all paper; the chosen one has an amber line. Names keep clear of lane counts, the slip and the card. Lane counts are pills with the one shadow.
Seen after: day 3 of the oak game has no overlap; a long message beside an open card sets on two lines.

Pass 2 (fuzz): a word rising from a landmark passed under the slip. Rising words are now set at the map's small size and are not drawn where they would pass under it.

### Play: the desk by day

Critique:
- Rows of 40 and 50 points: the spending keys and Menu were under 44 tall.
- Rack letters were 30 points wide at ten letters and 17 at sixteen.
- "Harvest +1" was shrunk to fit its key, so five key labels were three different sizes.
- The spending keys named their cost in words ("50 timber") in a third grey.
- Shuffle and Delete sat between the rack and Clear: three ways to remove letters in one row.
- The slot repeated the card ("Idea · power 29 · stuns what it hits").
- An armed free landmark and letter-up mode turned their keys brass: two or three brass things at once.

Pass 1: rows of 44 and 46. Spending keys 56 wide with the price beside the resource's own swatch. Delete is a key at the end of the word in the slot. Menu moved to the map corner, so the block is exactly the five keys with Clear and Begin night beneath.
Seen after: rack letters 40 wide; "Harvest +1" set at the same 10 points as the rest but touching its key's edges.
Pass 2: Shuffle moved up beside Hint (both are for finding a word; both give way once a word is being spelled), so the rack has the whole row: 44 points a letter at ten (inset 38). Armed and waiting keys use the chosen style. The slot says only what the card does not: kind and power, then what to do; under a chosen landmark, whether it can still be moved. With a 9-letter word the slot keeps just the instruction, on two lines.
Pass 3: spending keys 58 wide so "Harvest +1" has air.
Seen after: one brass thing by day (Begin night), none before a landmark stands.

Still under 44 points: at inset 59 the row is 400 points, so ten letters get 40 each (44 or more at insets up to 38); a 16-letter rack is 25 to 32 points a letter (sixteen cannot have 44 each in any row this screen has); the letters of the word in the slot are 30 wide (a second way to do what Delete and Clear do). Every rack target is 52 points tall and the targets touch, with no dead strip between letters.

### Play: the card

Critique: text wrapped by character count, so lines broke early or late; "Aim … tap to change" was a 20-point row; with three modifiers and a combo the card ran over the first-island prompt and onto the desk.

Pass 1: measured wrapping; three stat cells with capital labels; Aim is a key with a 44-point target.
Seen after: a loaded landmark's rows were each cut to one line with an ellipsis whenever the card hung on the left.
Pass 2: the card goes right (where it has the map's full height) unless the landmark itself would be under it; a card that is too tall first grows from 272 to 336 points wide, and only then gives up lines; it sits at the top while dragging, when the slip is hidden; the first-island prompt waits while a card would cover it.
Seen after: the loaded landmark showed every row in full, but at insets 0 and 38 the wider card lay over the landmark it described.
Pass 3: the card takes the first place where it fits whole without covering its landmark (right, right and wider, left, left and wider); failing all four it takes the right at 272 and long rows give up lines.
Seen after: at all three insets the landmark and its name stay in view beside the card.

Below the bar: a landmark carrying three powers and a combo (the fullest card there is) fits whole nowhere when it stands in the middle or far-east columns. Seen: at insets 0 and 38 the combo's three-line description is cut at two lines; at inset 59 the card hangs on the left and the combo is cut at one. Every other row is whole, and the full text is in Help. A card with fewer rows (every card in the four scripted games) is never cut.

### Night and dawn bars

Critique: "1x speed" set with a letter x; the selected landmark's line repeated its card; the dawn bar's "8 nights to go" floated mid-row; Pause shared its row with Menu.

Pass 1: title left, tally right on one baseline; a groove that fills as the night goes; Pause the full block width, Resume brass while paused; "1× speed" keys with the chosen style on the current one. Dawn: title, nights to go at the block's edge, a rule, three facts; Start day brass.
Pass 2: with a landmark chosen the bar shows only "WORD · N damage dealt tonight" and any loss under it.

### Menu, end of island, curio draft

Critique: three different title treatments (sans 20, sans 20 cream, serif 19); the lost panel's list of nine landmarks was shrunk to about 5 points; won had no primary key; "Keep this" was a flat amber slab, not a key, on all three curio cards; "Leave island" turned brass to confirm.

Pass 1: one title treatment (serif 20, amber; cream for a loss); the end panel is as tall as what it says, wraps the list to two lines, and puts the way on in brass on the right (Try again; Back to the logbook after a win); curio cards carry slate keys and wrap by measure; the confirmation is the chosen key with "this attempt will be lost"; Vibration and Sound are chosen keys reading on/off.
Seen after: nine lost landmarks at 11 points on two lines.

### Keeper

Critique: Close was brass though nothing here is the way forward; quest names in bold made fifteen equal shouts; talents' names in a serif used nowhere else at that size; panel was fixed at 780 wide regardless of the safe area.

Pass 1: centred in the safe area; Close is a slate key; quests in regular weight with a filled box and "done" in green; "3 points to spend" in amber over the talents; Learn keys 86 x 34 with 44-point targets; a learned talent is a green row reading "Learned".

### Help

Critique: the selected tab was brass, and so was Close; Powers set 27 rows in two columns with the effect text shrunk to four different sizes, the last row running off the panel; Close sat on the list's last row; the Kinds page had ten identical brass swatches.

Pass 1: tabs use the chosen style; Close is a slate key in the header; Powers is two leaves (Striking, Standing) of full-width rows at one size; Combos rows are two lines tall; Erasures wraps by measure.
Pass 2: Combos shows an unfound combo as its two powers with a quiet "not yet found"; Kinds loses the swatches and wraps its one long trait; Basics has more air.
Seen after: no line on any page is shrunk or cut.

## Checks at the end

- `build/core_test test`: unit checks ok.
- `build/core_test fuzz 30000`: fuzz ok, no layout collision.
- `tools/ui_lint.py` over 42 states at insets 0, 38 and 59 and the oak, zephyr and puffin games: no text wider than its box, no pure black, no collision. Sizes in use: 9, 10, 11, 12, 13, 16, 20, 26, tile lettering (14 to 25), and 7.5 for the modifier count painted on a landmark.
- `tools/golden.sh check`: the three `ui-*-files` lines and `fuzz-20000` differ, as they must; `ui-*-count`, `ui-*-stdout`, `unit-tests`, the four traces and both sheets match.
- `./build.sh`: compiles.

## Not verified

- Nothing here was seen on a phone. The renders come from a browser canvas with the same fonts; the phone draws with Core Text, whose line metrics can sit a fraction of a point differently.
- Motion (the fading message, the shaking slot, rising words, the glide of a carried landmark) cannot be judged from stills.
- `Metrics` measures ASCII and six punctuation marks; any other character is assumed 0.62 of the type size wide.
- The `cobweb` scripted game stops at "stone moved by drag" with and without these changes.
