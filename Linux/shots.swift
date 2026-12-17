// `core_test shots <dir> [inset]`: stages 42 interface states and dumps their frames for tools/preview.py and tools/ui_lint.py.

import Foundation

/// Screens and states the scripted games in harness.swift do not reach, staged through the real screens and written as
/// frame dumps for tools/preview.py and tools/ui_lint.py. Usage: `core_test shots <dir> [safe-area inset]`.
/// Each dump also carries the frame's touch targets, so their sizes can be checked.
final class StateShots {
    let dir: String
    var n = 0
    var written: [String: Int] = [:]
    init(_ d: String) { dir = d; try? FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true) }
    func snap(_ app: App, _ name: String) {
        app.build()
        var imgs: [String] = []
        for c in app.cmds where c.k == .image {
            guard let im = app.images[c.s] else { print("MISSING IMAGE", c.s); continue }
            let f = "\(c.s)-\(im.version).rgba"
            if written[f] == nil { FileManager.default.createFile(atPath: dir + "/" + f, contents: Data(im.canvas.px)); written[f] = 1 }
            imgs.append("\"\(esc(c.s))\":{\"f\":\"\(f)\",\"w\":\(im.canvas.w),\"h\":\(im.canvas.h)}")
        }
        var parts: [String] = []
        for c in app.cmds {
            parts.append("{\"k\":\(c.k.rawValue),\"x\":\(c.x),\"y\":\(c.y),\"w\":\(c.w),\"h\":\(c.h),\"c\":\(c.color),\"a\":\(c.alpha),\"r\":\(c.radius),\"lw\":\(c.lw),\"s\":\"\(esc(c.s))\",\"z\":\(c.size),\"wt\":\(c.weight),\"al\":\(c.align),\"f\":\(c.font),\"d\":\(c.dash)}")
        }
        let hs = app.hitBoxes.map { "{\"x\":\($0.x),\"y\":\($0.y),\"w\":\($0.w),\"h\":\($0.h),\"l\":\"\(esc($0.label))\"}" }
        n += 1
        let json = "{\"images\":{\(imgs.joined(separator: ","))},\"cmds\":[\(parts.joined(separator: ","))],\"hits\":[\(hs.joined(separator: ","))],\"lint\":[\(LayoutLint.check(app.cmds).map { "\"\(esc($0))\"" }.joined(separator: ","))]}"
        try! json.write(toFile: String(format: "%@/s%02d-%@.json", dir, n, name), atomically: true, encoding: .utf8)
    }
}

func uiShots(_ dir: String, safe: Double) {
    let lex = loadLex()
    let shots = StateShots(dir)
    func launch(_ save: [String: Any]) -> App {
        let st = MemStore(); st.d = try? JSONSerialization.data(withJSONObject: save)
        let a = App(lex: lex, storage: st); a.safeL = safe; a.safeR = safe; a.build(); return a
    }
    func tap(_ a: App, _ label: String, exact: Bool = false) { if !a.tapLabel(label, exact: exact) { print("shots: no '\(label)' to tap") }; a.build() }
    func tile(_ a: App, _ c: Int, _ r: Int) { a.tap(Double(MAP_X0 + c * TILE) + 12, MAP_Y + Double(r * TILE) + 12); a.build() }
    func spell(_ a: App, _ w: String) {
        guard let g = a.game else { return }
        var free = Array(g.rack.indices)
        for ch in w { guard let j = free.first(where: { g.rack[$0] == ch }) else { print("shots: no \(ch) for \(w)"); return }; free.removeAll { $0 == j }; let f = a.rackFrame(j, g.rack.count); a.tap(f.x + f.w / 2, f.y + f.h / 2); a.build() }
    }
    func openTiles(_ g: Game) -> [Cell] {
        var out: [Cell] = []
        var route = Set<Cell>(); for p in g.island.paths { for c in p { route.insert(c) } }
        for r in 2..<ROWS - 2 { for c in 4..<COLS - 4 where g.isOpen(c, r) && !route.contains(Cell(c, r)) && route.contains(where: { abs($0.c - c) + abs($0.r - r) <= 2 }) { out.append(Cell(c, r)) } }
        return out
    }
    /// Spell a word from a rack made to hold it, and set it down on a tile by two taps.
    func raise(_ a: App, _ w: String, at cell: Cell) {
        guard let g = a.game else { return }
        g.rack = Array(w) + Array(g.rack.dropFirst(w.count)); a.build()
        spell(a, w); tile(a, cell.c, cell.r); tile(a, cell.c, cell.r)
    }

    // ---- a first launch ----
    var a = launch([:])
    shots.snap(a, "logbook-first")
    tap(a, "Choose a word"); shots.snap(a, "chooser-empty")
    for w in ["ox", "zzzq", "quickly", "shipwreck"] {
        while a.tapLabel("Delete") { a.build() }
        for ch in w { tap(a, String(ch).uppercased(), exact: true) }
        shots.snap(a, "chooser-" + w)
    }
    tap(a, "Back"); tap(a, "The Archipelago"); shots.snap(a, "strand-nopick")
    tap(a, "Back")

    // ---- a first island, day states ----
    tap(a, "Choose a word"); for ch in "oak" { tap(a, String(ch).uppercased(), exact: true) }; tap(a, "Sail to")
    guard let g = a.game else { print("shots: no game"); return }
    shots.snap(a, "day-start")
    tap(a, "Menu"); shots.snap(a, "menu"); tap(a, "Leave island"); shots.snap(a, "menu-confirm"); tap(a, "Back to the island")
    g.rack = Array("shipwreckburnqz").prefix(g.rack.count).map { $0 }; a.build()
    spell(a, "ship"); shots.snap(a, "word-ship")
    tap(a, "Clear"); spell(a, "shi"); shots.snap(a, "word-not-a-word")
    tap(a, "Clear"); spell(a, "shipwreck"); shots.snap(a, "word-9-letters")
    tap(a, "Clear")
    g.rack = Array("burnsharpq") ; a.build(); spell(a, "burn"); shots.snap(a, "word-modifier")
    tap(a, "Clear")
    let spots = openTiles(g)
    if spots.count > 6 {
        raise(a, "oak", at: spots[0]); shots.snap(a, "placed-toast")
        raise(a, "wolf", at: spots[spots.count / 2]); raise(a, "lamp", at: spots[spots.count - 1])
        // a landmark carrying everything it can: three modifiers and whatever combos they make
        g.perks.insert("annotated")
        if let s = g.landmarks.first {
            for w in ["burn", "rotten", "freeze", "sharp", "explode"] { g.rack = Array(w) + Array("aeiou"); _ = g.tell(w, s.c, s.r) }
            g.rack = Array("gkljnsiiae"); a.build()
            a.update(4); tile(a, s.c, s.r); shots.snap(a, "card-full")
        }
        g.rack = Array("burnsharpq"); a.build(); spell(a, "sharp")
        if let s = g.landmarks.last {
            let f = a.trayFrame
            a.touchDown(f.x + 40, f.y + 20); a.touchMove(f.x + 60, f.y - 20); a.touchMove(Double(MAP_X0 + s.c * TILE) + 12, MAP_Y + Double(s.r * TILE) + 12 + 34); shots.snap(a, "drag-modifier"); a.touchCancel(); a.build()
        }
        tap(a, "Clear")
    } else { print("shots: too few open tiles") }
    a.update(4)
    g.res = ["tar": 64, "salt": 128, "glass": 250]; a.build(); shots.snap(a, "stores-rich")
    tap(a, "Letter up"); shots.snap(a, "letter-up"); tap(a, "Pick one")
    g.rackSize = Game.maxRack; g.rack = g.refill(g.rack); a.update(4); a.build(); shots.snap(a, "rack-16")
    spell(a, String(g.rack.prefix(3))); shots.snap(a, "rack-16-spelling"); tap(a, "Clear")
    tap(a, "Curio"); shots.snap(a, "curio-draft")
    tap(a, "Keep this"); a.update(4); tap(a, "Curio"); shots.snap(a, "curio-draft-held"); tap(a, "Decide later")
    a.update(4)
    tap(a, "Begin night"); for _ in 0..<70 { a.update(1.0 / 30) }
    shots.snap(a, "night")
    if let s = g.landmarks.first { tile(a, s.c, s.r); shots.snap(a, "night-selected") }
    tap(a, "Pause"); shots.snap(a, "night-paused"); tap(a, "Menu"); shots.snap(a, "night-menu"); tap(a, "Back to the island"); tap(a, "Resume")
    var guardN = 0
    while g.phase == .night && guardN < 40000 { a.update(1.0 / 30); guardN += 1 }
    a.update(4); shots.snap(a, "dawn")
    if g.phase == .dawn {
        g.report.lost = ["lamp", "wolf", "shipwreck"]; a.dirty = true; shots.snap(a, "dawn-losses")
        g.phase = .won; shots.snap(a, "won")
        g.phase = .lost; g.report.lost = ["fairlead", "birdshot", "nae", "reengage", "cutworm", "zester", "bulgiest", "affair", "hijinks"]; shots.snap(a, "lost")
        g.endless = true; shots.snap(a, "lost-endless")
    }

    // ---- the last night: the Deletion ----
    a = launch([:])
    tap(a, "Choose a word"); for ch in "oak" { tap(a, String(ch).uppercased(), exact: true) }; tap(a, "Sail to")
    if let g2 = a.game {
        let sp = openTiles(g2)
        if sp.count > 3 { raise(a, "wall", at: sp[0]); raise(a, "wolf", at: sp[1]); raise(a, "fire", at: sp[2]) }
        for s in g2.landmarks { s.maxhp = 90000; s.hp = 90000 }
        g2.night = NIGHTS; a.build(); tap(a, "Begin night")
        var k = 0
        while g2.phase == .night && k < 4000 && !g2.erasures.contains(where: { $0.kind == 3 }) { a.update(1.0 / 30); k += 1 }
        for _ in 0..<20 { a.update(1.0 / 30) }
        shots.snap(a, "night-deletion")
    }

    // ---- a seasoned player ----
    let words = ["oak", "salt", "tide", "feather", "puffin", "cobweb", "lantern", "harbor", "shipwreck"]
    a = launch(["unlocked": words, "loadout": ["lantern", "harbor"], "charts": ["oak": 3, "salt": 2], "seenHelp": true, "coached": true,
                "quests": ["chart3", "hard", "boss", "combo3"], "talents": ["studious"], "combos": ["blight", "steam", "icicle", "bastion"],
                "tally": ["nights": 10, "score": 4, "line": 3, "kin": 2, "curios": 1]])
    shots.snap(a, "logbook-veteran")
    tap(a, "Next page"); shots.snap(a, "logbook-page2")
    tap(a, "Keeper"); shots.snap(a, "keeper-points"); tap(a, "Close")
    tap(a, "How to play"); a.helpPage = 3; shots.snap(a, "help-combos-found"); tap(a, "Close")
    tap(a, "The Archipelago"); shots.snap(a, "strand-veteran")
    for _ in 0..<6 { tap(a, "+", exact: true) }
    shots.snap(a, "strand-veteran-zoomed")
    tap(a, "Back")
    tap(a, "island "); shots.snap(a, "day-free-landmarks")
    tap(a, "LANTERN"); shots.snap(a, "day-free-armed")
    tap(a, "Menu"); tap(a, "Leave island"); tap(a, "Tap again to leave")
    // an island left half-way: the logbook offers to go on
    tap(a, "island "); if let g3 = a.game { let sp = openTiles(g3); if !sp.isEmpty { raise(a, "oak", at: sp[0]) } }
    let st = MemStore(); st.d = (a.storage as? MemStore)?.d
    let b = App(lex: lex, storage: st); b.safeL = safe; b.safeR = safe
    shots.snap(b, "logbook-continue")
    print("shots:", shots.n, "frames in", dir)
}
