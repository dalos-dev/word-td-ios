import Foundation

final class FileStore: Storage {
    let path: String
    init(_ p: String) { path = p }
    func read() -> Data? { return FileManager.default.contents(atPath: path) }
    func write(_ data: Data) { FileManager.default.createFile(atPath: path, contents: data) }
}

func esc(_ s: String) -> String { return s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }

final class Shots {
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
        n += 1
        let json = "{\"images\":{\(imgs.joined(separator: ","))},\"cmds\":[\(parts.joined(separator: ","))]}"
        let file = String(format: "%@/%02d-%@.json", dir, n, name)
        try! json.write(toFile: file, atomically: true, encoding: .utf8)
    }
}

/// Plays through the real screens with taps only, the way a person would, and saves frames to look at.
func uiRun(_ outDir: String, word: String) {
    let lex = loadLex()
    let savePath = outDir + "/save.json"
    try? FileManager.default.removeItem(atPath: savePath)
    try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
    let app = App(lex: lex, storage: FileStore(savePath))
    app.safeL = 38; app.safeR = 38
    let shots = Shots(outDir)
    app.build(); shots.snap(app, "logbook-first"); check(app.tapLabel("How to play"), "open help"); shots.snap(app, "help"); app.helpPage = 2; app.build(); shots.snap(app, "help-powers"); app.helpPage = 1; app.build(); shots.snap(app, "help-kinds"); app.helpPage = 3; app.build(); shots.snap(app, "help-combos"); app.helpPage = 4; app.build(); shots.snap(app, "help-erasures"); app.helpPage = 0; app.build()
    check(app.tapLabel("Close"), "close help"); app.build()
    shots.snap(app, "logbook")
    check(app.tapLabel("Choose a word"), "chart"); app.build()
    for ch in word { check(app.tapLabel(String(ch).uppercased(), exact: true), "key \(ch)"); app.build() }
    shots.snap(app, "chart")
    check(app.tapLabel("Sail to"), "sail"); app.build()
    guard let g = app.game else { check(false, "game started"); return }
    shots.snap(app, "day1-start")
    check(app.tapLabel("Hint"), "hint"); shots.snap(app, "day1-hint")
    check(app.tapLabel("Clear"), "clear after hint"); app.build()
    func tapTile(_ c: Int, _ r: Int) { app.tap(Double(MAP_X0 + c * TILE) + 12, MAP_Y + Double(r * TILE) + 12); app.build() }
    func spell(_ w: String) {
        var free = Array(g.rack.indices)
        for ch in w { let j = free.first { g.rack[$0] == ch }!; free.removeAll { $0 == j }; let f = app.rackFrame(j, g.rack.count); app.tap(f.x + f.w / 2, f.y + f.h / 2); app.build() }
    }
    func spot(_ kind: Character) -> Cell? {
        var routeTiles = Set<Cell>()
        if g.stones.isEmpty { for p in g.island.paths { for c in p { routeTiles.insert(c) } } }
        else { for l in g.island.lanes { for c in g.predictedRoute(l) { routeTiles.insert(c) } } }
        let reach = max(1.0, kinds[kind]!.reach)
        var best: Cell? = nil; var bs = -1e9
        for r in 0..<ROWS { for c in 0..<COLS where g.isOpen(c, r) {
            var sc = 0.0
            if kind == "N" { for (a, b) in fourWays where "osg".contains(g.at(c + a, r + b)) { sc += 10 } }
            else {
                for t in routeTiles where Game.inRange(reach, c, r, t.c, t.r) { sc += 1 }
                for (a, b) in fourWays where g.stone(c + a, r + b) != nil { sc += 0.5 }
                if routeTiles.contains(Cell(c, r)) { sc -= 0.4 }
            }
            if sc > bs { bs = sc; best = Cell(c, r) }
        } }
        return best
    }
    var snapped = false
    var movedOnce = false
    var nightSnap = Set<Int>()
    var guardDays = 0
    while g.phase == .day && guardDays < 14 {
        guardDays += 1
        var n = 0
        while n < 5, let w = lex.spellable(g.rack).best {
            n += 1
            let before = g.stones.count
            spell(w)
            guard let p = spot(lex.kind(w)!) else { break }
            if !snapped { shots.snap(app, "day1-spelled") }
            if n % 2 == 1 {
                let tx = Double(MAP_X0 + p.c * TILE) + 12, ty = MAP_Y + Double(p.r * TILE) + 12 + 34
                let tf = app.trayFrame
                let sx0 = tf.x + tf.w - 30, sy0 = tf.y + tf.h / 2
                app.touchDown(sx0, sy0); app.touchMove(sx0 - 10, sy0 - 20); app.build()
                app.touchMove((sx0 + tx) / 2, (sy0 + ty) / 2); app.build()
                if !snapped { shots.snap(app, "day1-dragging-over-bar") }
                app.touchMove(tx, ty); app.build()
                if !snapped { shots.snap(app, "day1-drag-on-tile"); snapped = true }
                app.touchUp(tx, ty); app.build()
            } else { tapTile(p.c, p.r); tapTile(p.c, p.r) }
            check(g.stones.count == before + 1, "stone set by taps: \(w)")
            if !movedOnce, let st = g.stones.last, let dest = spot(st.kind), dest != st.cell {
                movedOnce = true
                let from = st.cell
                let sx = Double(MAP_X0 + from.c * TILE) + 12, sy = MAP_Y + Double(from.r * TILE) + 12
                let tx = Double(MAP_X0 + dest.c * TILE) + 12, ty = MAP_Y + Double(dest.r * TILE) + 12 + 34
                app.touchDown(sx, sy); app.touchMove(sx + 12, sy); app.touchMove(tx, ty); app.build()
                shots.snap(app, "day1-moving-stone")
                app.touchUp(tx, ty); app.build()
                check(st.cell == dest && g.stone(from.c, from.r) == nil, "stone moved by drag")
                app.update(0.1); shots.snap(app, "day1-moved")
            }
        }
        if g.night == 1 {
            // select a stone to see its info
            let s = g.stones[0]; tapTile(s.c, s.r); shots.snap(app, "day1-placed")
        } else if g.night == 3 { shots.snap(app, "day3") }
        _ = app.tapLabel("Rack +2"); app.build()
        check(app.tapLabel("Begin night"), "begin night"); app.build()
        check(g.phase == .night || g.phase == .lost, "night began")
        var frames = 0
        _ = app.tapLabel("4x")
        while g.phase == .night && frames < 20000 {
            app.update(1.0 / 30); frames += 1
            if g.gaps.count >= 1 && frames > 45 && (g.night == 2 || g.night == 5) && !nightSnap.contains(g.night) { app.update(0.02); nightSnap.insert(g.night); shots.snap(app, "night\(g.night)-mid") }
        }
        shots.snap(app, "after-night\(g.night)")
        if g.phase == .dawn { check(app.tapLabel("Start day"), "go on"); app.build() }
    }
    print("ended", g.phase, "night", g.night, "stones", g.stones.count, "kills", g.kills, "res", g.res)
    if g.phase == .won || g.phase == .lost {
        check(app.tapLabel("Back to the logbook"), "back"); app.build()
        shots.snap(app, "logbook-after"); _ = app.tapLabel("Keeper"); app.build(); shots.snap(app, "keeper"); _ = app.tapLabel("Close"); app.build()
        let t0 = Date()
        check(app.tapLabel("The Archipelago"), "open strand"); app.build()
        print(String(format: "strand built in %.2fs", Date().timeIntervalSince(t0)))
        shots.snap(app, "strand")
        app.tap(38 + 0.909 * 400, 17 + 0.909 * 120); app.build(); shots.snap(app, "strand-picked")
        // zoom in on the picked word until its name can be read, pan, pinch out, and come back
        for _ in 0..<6 { check(app.tapLabel("+", exact: true), "zoom in") ; app.build() }
        shots.snap(app, "strand-zoomed")
        app.touchDown(300, 200); app.touchMove(260, 180); app.touchMove(200, 150); app.touchUp(200, 150); app.build()
        shots.snap(app, "strand-panned")
        app.pinch(0.25, 300, 200); app.build(); shots.snap(app, "strand-pinched")
        check(app.tapLabel("Whole chart"), "whole chart"); app.build()
        check(app.tapLabel("Sail to"), "sail from strand"); app.build(); check(app.game != nil, "island started from the strand")
        _ = app.tapLabel("Menu"); app.build(); _ = app.tapLabel("Leave island"); app.build(); _ = app.tapLabel("Tap again to leave"); app.build()
        print("unlocked", app.unlocked)
    }
}

final class MemStore: Storage {
    var d: Data? = nil
    func read() -> Data? { return d }
    func write(_ data: Data) { d = data }
}

/// Random taps everywhere, for a long time: nothing a finger can do should crash the game.
func fuzz(_ rounds: Int) {
    let lex = loadLex()
    let t0 = Date()
    let store = MemStore()
    let seedSave: [String: Any] = ["unlocked": ["thimble", "lantern", "harbor", "shipwreck"], "loadout": ["thimble", "lantern"], "offerSeed": 3]
    store.d = try? JSONSerialization.data(withJSONObject: seedSave)
    var app = App(lex: lex, storage: store)
    print(String(format: "startup %.2fs", Date().timeIntervalSince(t0)))
    var rng = RNG(99)
    var games = 0, nights = 0, won = 0, maxCmds = 0, buzzes = 0
    var lintSeen: [String: Int] = [:], lintFirst: [String: String] = [:]
    var lastGame: Game? = nil
    for i in 0..<rounds {
        app.build()
        maxCmds = max(maxCmds, app.cmds.count); buzzes += app.feedback.count; app.feedback = []
        if let why = app.stuckReason() { print("STUCK at tap", i, why); exit(1) }
        for issue in LayoutLint.check(app.cmds) {
            // strip the particulars so the same collision is counted once
            let key = issue.replacingOccurrences(of: "[0-9]+", with: "#", options: .regularExpression)
            lintSeen[key, default: 0] += 1
            if lintSeen[key] == 1 { lintFirst[key] = issue }
        }
        let roll = rng.unit()
        if roll < 0.55 { app.tap(rng.unit() * 844, rng.unit() * 390) }
        else if roll < 0.75 { app.tap(rng.unit() * 520, 290 + rng.unit() * 100) }            // tray and rack
        else if roll < 0.78, let g = app.game, g.phase == .day, let w = lex.spellable(g.rack).best {
            // sometimes play properly: spell the best word and set it on a random open tile
            _ = app.tapLabel("Clear"); app.build()
            var free = Array(g.rack.indices)
            for ch in w { if let j = free.first(where: { g.rack[$0] == ch }) { free.removeAll { $0 == j }; let f = app.rackFrame(j, g.rack.count); app.tap(f.x + f.w / 2, f.y + f.h / 2); app.build() } }
            for _ in 0..<30 {
                let c = rng.int(COLS), r = rng.int(ROWS)
                if g.isOpen(c, r) { for _ in 0..<2 { app.tap(Double(MAP_X0 + c * TILE) + 12, MAP_Y + Double(r * TILE) + 12); app.build() }; break }
            }
        }
        else if roll < 0.80 { _ = app.tapLabel("Begin night") }
        else if roll < 0.84 { _ = app.tapLabel(["Hint", "Hint", "Engrave", "Begin anyway", "Continue", "Menu", "Leave island", "Tap again to leave", "Pause", "Resume", "Rally", "Try again", "Vibration", "Start day", "2x speed", "The Strand", "Back", "Sail to"][rng.int(18)]); _ = app.tapLabel("Close") || app.tapLabel("Back to the logbook") || app.tapLabel("Back to the island") || app.tapLabel("Undo") || app.tapLabel("Delete") }
        else if roll < 0.87, let g = app.game, g.phase == .day, let st = g.stones.last {
            // drag an existing stone somewhere
            let sx = Double(MAP_X0 + st.c * TILE) + 12, sy = MAP_Y + Double(st.r * TILE) + 12
            app.touchDown(sx, sy); app.touchMove(sx + 20, sy + 20); app.build()
            let tx = rng.unit() * 844, ty = 40 + rng.unit() * 300
            app.touchMove(tx, ty); app.build(); app.update(0.05); app.build(); app.touchUp(tx, ty)
            _ = app.tapLabel("Shuffle")
        }
        else if roll < 0.92 {
            // a random drag: down, a few moves, then up or cancel
            app.touchDown(rng.unit() * 844, 290 + rng.unit() * 100)
            for _ in 0..<rng.int(1, 5) { app.touchMove(rng.unit() * 844, rng.unit() * 390); app.build() }
            if rng.unit() < 0.9 { app.touchUp(rng.unit() * 844, rng.unit() * 390) } else { app.touchCancel() }
        }
        else { app.update(rng.unit() * 0.3) }
        if let g = app.game {
            if g !== lastGame { lastGame = g; games += 1 }
            if g.phase == .night { nights += 1; for _ in 0..<40 { app.update(0.1) } }
            if g.phase == .won { won += 1 }
        }
        if i % 5000 == 4999 { app = App(lex: lex, storage: store); app.safeL = (i / 5000) % 2 == 0 ? 38 : 0; app.safeR = app.safeL }       // relaunch from the save
    }
    if !lintSeen.isEmpty {
        print("LAYOUT COLLISIONS:", lintSeen.count, "kinds")
        for (k, n) in lintSeen.sorted(by: { $0.value > $1.value }).prefix(40) { print("  ", n, "x", lintFirst[k] ?? k) }
        exit(1)
    }
    print("fuzz ok: taps", rounds, "games", games, "night steps", nights, "most drawing commands in a frame", maxCmds, "kept", app.unlocked.count, "haptics", buzzes)
}
