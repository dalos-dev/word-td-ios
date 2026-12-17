// Plays the real `App` without a phone: scripted games (`ui`), tap-and-drag tours (`tour`), and the fuzz (`fuzz`), dumping
// every frame's drawing commands and pictures so tools/golden.sh can hash them.

import Foundation

final class FileStore: Storage {
    let path: String
    init(_ p: String) { path = p }
    func read() -> Data? { return FileManager.default.contents(atPath: path) }
    var onWrite: ((Data) -> Void)? = nil
    func write(_ data: Data) { FileManager.default.createFile(atPath: path, contents: data); onWrite?(data) }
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
    app.build(); shots.snap(app, "logbook-first"); check(app.tapLabel("How to play"), "open help"); shots.snap(app, "help"); app.helpPage = 2; app.build(); shots.snap(app,
        "help-powers"); app.helpPage = 1; app.build(); shots.snap(app, "help-kinds"); app.helpPage = 3; app.build(); shots.snap(app,
        "help-combos"); app.helpPage = 4; app.build(); shots.snap(app, "help-erasures"); app.helpPage = 0; app.build()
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
        if g.landmarks.isEmpty { for p in g.island.paths { for c in p { routeTiles.insert(c) } } }
        else { for l in g.island.lanes { for c in g.predictedRoute(l) { routeTiles.insert(c) } } }
        let reach = max(1.0, kinds[kind]!.reach)
        var best: Cell? = nil; var bs = -1e9
        for r in 0..<ROWS { for c in 0..<COLS where g.isOpen(c, r) {
            var sc = 0.0
            if kind == "N" { for (a, b) in fourWays where "osg".contains(g.at(c + a, r + b)) { sc += 10 } }
            else {
                for t in routeTiles where Game.inRange(reach, c, r, t.c, t.r) { sc += 1 }
                for (a, b) in fourWays where g.landmark(c + a, r + b) != nil { sc += 0.5 }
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
            let before = g.landmarks.count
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
            check(g.landmarks.count == before + 1, "stone set by taps: \(w)")
            if !movedOnce, let st = g.landmarks.last, let dest = spot(st.kind), dest != st.cell {
                movedOnce = true
                let from = st.cell
                let sx = Double(MAP_X0 + from.c * TILE) + 12, sy = MAP_Y + Double(from.r * TILE) + 12
                let tx = Double(MAP_X0 + dest.c * TILE) + 12, ty = MAP_Y + Double(dest.r * TILE) + 12 + 34
                app.touchDown(sx, sy); app.touchMove(sx + 12, sy); app.touchMove(tx, ty); app.build()
                shots.snap(app, "day1-moving-stone")
                app.touchUp(tx, ty); app.build()
                check(st.cell == dest && g.landmark(from.c, from.r) == nil, "stone moved by drag")
                app.update(0.1); shots.snap(app, "day1-moved")
            }
        }
        if g.night == 1 {
            // select a stone to see its info
            let s = g.landmarks[0]; tapTile(s.c, s.r); shots.snap(app, "day1-placed")
        } else if g.night == 3 { shots.snap(app, "day3") }
        _ = app.tapLabel("Rack +2"); app.build()
        check(app.tapLabel("Begin night"), "begin night"); app.build()
        check(g.phase == .night || g.phase == .lost, "night began")
        var frames = 0
        _ = app.tapLabel("4x")
        while g.phase == .night && frames < 20000 {
            app.update(1.0 / 30); frames += 1
            if g.erasures.count >= 1 && frames > 45 && (g.night == 2 || g.night == 5) && !nightSnap.contains(g.night) { app.update(0.02); nightSnap.insert(g.night); shots.snap(app, "night\(g.night)-mid") }
        }
        shots.snap(app, "after-night\(g.night)")
        if g.phase == .dawn { check(app.tapLabel("Start day"), "go on"); app.build() }
    }
    print("ended", g.phase, "night", g.night, "stones", g.landmarks.count, "kills", g.kills, "res", g.res)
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
    /// Called with every save the game makes, in order (the frame hash folds them in).
    var onWrite: ((Data) -> Void)? = nil
    func read() -> Data? { return d }
    func write(_ data: Data) { d = data; onWrite?(data) }
}

/// A running hash of everything the game hands the platform layer: for every frame built, each drawing command with all
/// its fields, the pixels of each picture drawn, the backdrop colour and the two flags that decide redrawing; every
/// haptic cue; every save, byte for byte. 64-bit multiply-and-shift mixing: it detects change, it is not cryptographic.
/// Picture pixels are hashed when a (name, version) pair is first drawn by an App and again on every 256th frame; a
/// picture whose pixels changed under an unchanged version is counted in `stale`.
final class Frames {
    private(set) var h: UInt64 = 0xcbf29ce484222325
    private(set) var frames = 0, saves = 0, cues = 0, stale = 0, missing = 0
    private var seen: [String: UInt64] = [:]
    private func mix(_ v: UInt64) { h = (h ^ v) &* 0x100000001b3; h ^= h >> 29 }
    private func int(_ v: Int) { mix(UInt64(bitPattern: Int64(v))) }
    private func dbl(_ v: Double) { mix(v.bitPattern) }
    private func str(_ s: String) { var n: UInt64 = 0; for b in s.utf8 { mix(UInt64(b)); n += 1 }; mix(n ^ 0x5300000000000000) }
    static func bytes(_ px: [UInt8]) -> UInt64 {
        var a: UInt64 = 0x9e3779b97f4a7c15 ^ UInt64(px.count)
        px.withUnsafeBytes { p in
            var i = 0
            while i + 8 <= p.count { a = (a ^ p.loadUnaligned(fromByteOffset: i, as: UInt64.self)) &* 0x100000001b3; a ^= a >> 29; i += 8 }
            while i < p.count { a = (a ^ UInt64(p[i])) &* 0x100000001b3; a ^= a >> 29; i += 1 }
        }
        return a
    }
    /// Builds the frame exactly as `app.build()` does, then folds it in.
    func build(_ app: App) {
        let dirty = app.dirty, moving = app.interacting
        app.build()
        frames += 1
        mix(dirty ? 0x4401 : 0x4400); mix(moving ? 0x4901 : 0x4900); mix(UInt64(app.backdrop)); int(app.cmds.count)
        for c in app.cmds {
            int(c.k.rawValue); dbl(c.x); dbl(c.y); dbl(c.w); dbl(c.h); mix(UInt64(c.color)); dbl(c.alpha); dbl(c.radius); dbl(c.lw)
            str(c.s); dbl(c.size); int(c.weight); int(c.align); int(c.font); dbl(c.dash)
            if c.k == .image {
                guard let im = app.images[c.s] else { missing += 1; mix(0x4d495353); continue }
                int(im.version); int(im.canvas.w); int(im.canvas.h)
                let key = c.s + "#\(im.version)"
                if let v = seen[key], frames % 256 != 0 { mix(v); continue }
                let v = Frames.bytes(im.canvas.px)
                if let old = seen[key], old != v { stale += 1 }
                seen[key] = v; mix(v)
            }
        }
    }
    /// The haptic cues waiting for the platform layer.
    func feedback(_ f: [Int]) { cues += f.count; int(f.count); for k in f { int(k) } }
    func saved(_ d: Data) { saves += 1; mix(Frames.bytes([UInt8](d))) }
    /// A new App starts with no pictures: forget the ones seen.
    func relaunch() { seen = [:]; mix(0x52454c41554e4348) }
    var line: String { return String(format: "%016llx", h) + " frames \(frames) saves \(saves) haptic cues \(cues) pictures missing \(missing) stale \(stale)" }
}

/// Random taps everywhere, for a long time: nothing a finger can do should crash the game.
func fuzz(_ rounds: Int) {
    let lex = loadLex()
    let t0 = Date()
    let store = MemStore()
    // Erasure C: fold every frame, cue and save into one hash. Printed only when asked (`fuzz N frames`), so the plain
    // command prints what it always did.
    let fr = Frames()
    let seedSave: [String: Any] = ["unlocked": ["thimble", "lantern", "harbor", "shipwreck"], "loadout": ["thimble", "lantern"], "offerSeed": 3]
    store.d = try? JSONSerialization.data(withJSONObject: seedSave)
    store.onWrite = { fr.saved($0) }
    var app = App(lex: lex, storage: store)
    print(String(format: "startup %.2fs", Date().timeIntervalSince(t0)))
    var rng = RNG(99)
    var games = 0, nights = 0, won = 0, maxCmds = 0, buzzes = 0
    var lintSeen: [String: Int] = [:], lintFirst: [String: String] = [:]
    var lastGame: Game? = nil
    for i in 0..<rounds {
        fr.build(app)
        maxCmds = max(maxCmds, app.cmds.count); buzzes += app.feedback.count; fr.feedback(app.feedback); app.feedback = []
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
            _ = app.tapLabel("Clear"); fr.build(app)
            var free = Array(g.rack.indices)
            for ch in w { if let j = free.first(where: { g.rack[$0] == ch }) { free.removeAll { $0 == j }; let f = app.rackFrame(j, g.rack.count); app.tap(f.x + f.w / 2, f.y + f.h / 2); fr.build(app) } }
            for _ in 0..<30 {
                let c = rng.int(COLS), r = rng.int(ROWS)
                if g.isOpen(c, r) { for _ in 0..<2 { app.tap(Double(MAP_X0 + c * TILE) + 12, MAP_Y + Double(r * TILE) + 12); fr.build(app) }; break }
            }
        }
        else if roll < 0.80 { _ = app.tapLabel("Begin night") }
        else if roll < 0.84 { _ = app.tapLabel(["Hint", "Hint", "Engrave", "Begin anyway", "Continue", "Menu", "Leave island",
            "Tap again to leave", "Pause", "Resume", "Rally", "Try again", "Vibration", "Start day", "2x speed", "The Strand",
            "Back", "Sail to"][rng.int(18)]); _ = app.tapLabel("Close") || app.tapLabel("Back to the logbook") || app.tapLabel("Back to the island") || app.tapLabel("Undo") || app.tapLabel("Delete") }
        else if roll < 0.87, let g = app.game, g.phase == .day, let st = g.landmarks.last {
            // drag an existing stone somewhere
            let sx = Double(MAP_X0 + st.c * TILE) + 12, sy = MAP_Y + Double(st.r * TILE) + 12
            app.touchDown(sx, sy); app.touchMove(sx + 20, sy + 20); fr.build(app)
            let tx = rng.unit() * 844, ty = 40 + rng.unit() * 300
            app.touchMove(tx, ty); fr.build(app); app.update(0.05); fr.build(app); app.touchUp(tx, ty)
            _ = app.tapLabel("Shuffle")
        }
        else if roll < 0.92 {
            // a random drag: down, a few moves, then up or cancel
            app.touchDown(rng.unit() * 844, 290 + rng.unit() * 100)
            for _ in 0..<rng.int(1, 5) { app.touchMove(rng.unit() * 844, rng.unit() * 390); fr.build(app) }
            if rng.unit() < 0.9 { app.touchUp(rng.unit() * 844, rng.unit() * 390) } else { app.touchCancel() }
        }
        else { app.update(rng.unit() * 0.3) }
        if let g = app.game {
            if g !== lastGame { lastGame = g; games += 1 }
            if g.phase == .night { nights += 1; for _ in 0..<40 { app.update(0.1) } }
            if g.phase == .won { won += 1 }
        }
        if i % 5000 == 4999 { fr.relaunch(); app = App(lex: lex, storage: store); app.safeL = (i / 5000) % 2 == 0 ? 38 : 0; app.safeR = app.safeL }       // relaunch from the save
    }
    if !lintSeen.isEmpty {
        print("LAYOUT COLLISIONS:", lintSeen.count, "kinds")
        for (k, n) in lintSeen.sorted(by: { $0.value > $1.value }).prefix(40) { print("  ", n, "x", lintFirst[k] ?? k) }
        exit(1)
    }
    if CommandLine.arguments.contains("frames") { print("fuzz frames", fr.line) }
    print("fuzz ok: taps", rounds, "games", games, "night steps", nights, "most drawing commands in a frame", maxCmds, "kept", app.unlocked.count, "haptics", buzzes)
}

/// A fourth scripted game (gaps A and B of docs/QUALITY_AUDIT.md section 3): everything the three `ui` games never
/// reach, through the real App and with touches only. The harness reads the game's state to decide what to press (which
/// word, which tile; it tries each candidate on a restored copy of the day, as `playExpert` does), but every change to
/// the game is made by a tap or a drag on the built frame. No state is set directly.
///   tour <dir> <word> [show-others taps]     play, write key frames and the save into <dir>, print a log and the frame hash
///   tour scan <first> <count> | <words...>   play the same script on easy words without writing frames, one line each
final class Tour {
    let lex: Lexicon
    let store: Storage
    let fr = Frames()
    let shots: Shots?
    let quiet: Bool
    var app: App
    var seen = Set<String>()
    var tells = 0
    /// Nights tried on a copy that had not ended after 5000 beats (never chosen).
    var endless = 0
    lazy var modifiers: [String] = lex.entries.keys.filter { lex.kind($0) == "-" && lex.isTelling($0) && $0.count <= 9 }.sorted()
    var g: Game { return app.game! }
    init(lex: Lexicon, store: Storage, shots: Shots?, quiet: Bool) {
        self.lex = lex; self.store = store; self.shots = shots; self.quiet = quiet
        app = App(lex: lex, storage: store)
    }
    func log(_ s: String) { if !quiet { print(s) } }
    /// One frame, as the platform layer would get it: build, hash, take the haptic cues.
    func b() { fr.build(app); fr.feedback(app.feedback); app.feedback = [] }
    func snap(_ name: String) { b(); shots?.snap(app, name) }
    /// The first time something is visited it is logged and a frame is kept.
    func visit(_ what: String) { if !seen.contains(what) { seen.insert(what); log("  visited: " + what); snap(what) } }
    /// Labels pressed that no control on screen carried, with how often (printed at the end: a layout change shows here).
    var absent: [String: Int] = [:]
    @discardableResult func press(_ label: String, exact: Bool = false) -> Bool { let ok = app.tapLabel(label, exact: exact); if !ok { absent[label, default: 0] += 1 }; b(); return ok }
    func tapAt(_ x: Double, _ y: Double) { app.tap(x, y); b() }
    /// Map tiles found to lie under a control (the Menu key sits on the map's corner): never chosen again.
    var covered = Set<Cell>()
    var menuOpen: Bool { return app.cmds.contains { $0.k == .text && $0.s == "Back to the island" } }
    /// True when the control on top at the middle of this tile is the map itself (read from the App's own hit boxes),
    /// so a tap there reaches the island and not a key drawn over it.
    func reaches(_ t: Cell) -> Bool {
        let x = Double(MAP_X0 + t.c * TILE) + 12, y = MAP_Y + Double(t.r * TILE) + 12
        guard let top = app.hitBoxes.last(where: { x >= $0.x && y >= $0.y && x < $0.x + $0.w && y < $0.y + $0.h }) else { return false }
        return top.label.isEmpty && top.w >= SCREEN_W
    }
    /// Taps the middle of a map tile. If that opened the menu, the tile is under the Menu key: the menu is closed again,
    /// the tile remembered, and false returned.
    @discardableResult func tapTile(_ c: Int, _ r: Int) -> Bool {
        let was = menuOpen
        tapAt(Double(MAP_X0 + c * TILE) + 12, MAP_Y + Double(r * TILE) + 12)
        if !was && menuOpen { covered.insert(Cell(c, r)); press("Back to the island"); log("  tile \(c),\(r) is under the Menu key"); return false }
        return true
    }
    func tapRack(_ j: Int) { let f = app.rackFrame(j, g.rack.count); tapAt(f.x + f.w / 2, f.y + f.h / 2) }
    func spell(_ w: String) {
        var free = Array(g.rack.indices)
        for ch in w { guard let j = free.first(where: { g.rack[$0] == ch }) else { return }; free.removeAll { $0 == j }; tapRack(j) }
    }
    func state() -> String {
        let s = g.landmarks.map { "\($0.word)@\($0.c),\($0.r):\($0.hp)" + ($0.tells.isEmpty ? "" : "+" + $0.tells.joined(separator: "+")) }.joined(separator: " ")
        return "night \(g.night) \(g.phase) rack \(String(g.rack)) ink \(g.res["tar"]!) timber \(g.res["salt"]!) shells \(g.res["glass"]!) curios \(g.curios.map { $0.rawValue }) | \(s)"
    }
    /// The sentences on screen (for the log when something is refused): every text of more than 14 characters.
    func says() -> String { return app.cmds.filter { $0.k == .text && $0.s.count > 14 }.map { $0.s }.joined(separator: " / ") }
    func relaunch(_ why: String) {
        fr.relaunch()
        app = App(lex: lex, storage: store)
        log("  relaunched from the save: " + why)
        b()
    }

    // ---- deciding what to press (reads only) ----
    func outcome(_ snap: [String: Any], _ change: (Game) -> Bool) -> Int? {
        guard let t = Game.restore(lex: lex, from: snap), change(t) else { return nil }
        if t.landmarks.isEmpty { return -2 }
        t.beginNight()
        var beats = 0
        while t.phase == .night && beats < 5000 { _ = t.nightTick(); beats += 1 }
        if t.phase == .night { endless += 1; if endless == 1 { log("  note: a tried night was still running after 5000 beats: " + t.landmarks.map { "\($0.word)@\($0.c),\($0.r) atk \($0.atk)" }.joined(separator: " ") + ", erasures left \(t.erasures.count), to come \(t.erasuresToCome)") }; return nil }
        if t.phase == .lost { return -1 }
        return 1000 + t.landmarks.reduce(0) { $0 + $1.hp } + (t.night <= 3 ? 3 : 1) * t.report.gained.values.reduce(0, +)
    }
    func tiles() -> [Cell] {
        var seen = Set<Cell>(); var out: [Cell] = []
        for path in g.island.paths { for p in path { for dr in -2...2 { for dc in -2...2 {
            let q = Cell(p.c + dc, p.r + dr)
            if g.isOpen(q.c, q.r) && !seen.contains(q) && !covered.contains(q) { seen.insert(q); out.append(q) }
        } } } }
        for s in g.landmarks { for (a, b) in fourWays { let q = Cell(s.c + a, s.r + b); if g.isOpen(q.c, q.r) && !seen.contains(q) && !covered.contains(q) { seen.insert(q); out.append(q) } } }
        out = out.filter { reaches($0) }
        var pick = out
        if out.count > 9 { pick = []; for i in 0..<9 { pick.append(out[i * out.count / 9]) } }
        var nodes: [Cell] = []
        for r in 0..<ROWS { for c in 0..<COLS where g.isOpen(c, r) && !covered.contains(Cell(c, r)) && nodes.count < 40 && g.gather(c: c, r: r, reach: 3, cap: 9).values.reduce(0, +) >= 3 { nodes.append(Cell(c, r)) } }
        if !nodes.isEmpty { pick += [nodes[0], nodes[nodes.count / 2], nodes[nodes.count - 1]] }
        return pick
    }
    func harvester(_ w: String) -> Bool { return lex.kind(w) == "N" || powerOf(w) == .tool }
    func bestMove() -> (String, Cell, Bool)? {
        var cands: [String] = []
        for w in lex.landmarkWords where g.canSpell(w) { cands.append(w) }
        cands.sort { g.power($0) != g.power($1) ? g.power($0) > g.power($1) : $0 < $1 }
        var words = Array(cands.prefix(2))
        if let p = cands.first(where: { powerOf($0) != nil && !words.contains($0) }) { words.append(p) }
        if let h = cands.first(where: { harvester($0) }), !words.contains(h) { words.append(h) }
        var moves: [(String, Bool)] = words.map { ($0, false) }
        for f in Set(g.freeLandmarks).sorted() { moves.append((f, true)) }
        if moves.isEmpty { return nil }
        let snap = g.snapshot()
        var best = g.landmarks.isEmpty ? -2 : (outcome(snap) { _ in true } ?? -2)
        var move: (String, Cell, Bool)? = nil
        let ts = tiles()
        for (w, free) in moves { for t in ts {
            guard let o = outcome(snap, { $0.place(w, t.c, t.r, free: free) == nil }) else { continue }
            if o > best { best = o; move = (w, t, free) }
        } }
        return move
    }
    /// On the first three days: a harvester where it reaches a resource nobody gathers yet.
    func harvesterMove() -> (String, Cell)? {
        var reached = Set<String>()
        for st in g.landmarks where st.yields > 0 { for (k, v) in g.gather(c: st.c, r: st.r, reach: st.reach, cap: 99) where v > 0 { reached.insert(k) } }
        if reached.count >= 3 { return nil }
        var hv: String? = nil
        for w in lex.landmarkWords where g.canSpell(w) && harvester(w) { if hv == nil || w.count < hv!.count { hv = w } }
        guard let w = hv else { return nil }
        var bestT: Cell? = nil, bestN = 0
        for r in 0..<ROWS { for c in 0..<COLS where g.isOpen(c, r) && !covered.contains(Cell(c, r)) {
            var n = 0
            for (k, v) in g.gather(c: c, r: r, reach: 3, cap: 99) where !reached.contains(k) { n += v }
            if n > bestN { bestN = n; bestT = Cell(c, r) }
        } }
        return bestT.map { (w, $0) }
    }
    /// The next modifier to tell and the landmark to tell it to. The kinds take turns, so that all are seen: a plain one
    /// (it adds attack, health or range), one whose meaning is a power the landmark can take (a gift), and one that
    /// means what the landmark already means (kin). Once, a power that rides on hits is offered to a landmark with no attack.
    func bestModifier() -> (String, Landmark, String)? {
        let roomy = g.landmarks.filter { $0.tells.count < $0.slots }
        guard let target = roomy.max(by: { $0.atk != $1.atk ? $0.atk < $1.atk : ($0.c, $0.r) > ($1.c, $1.r) }) else { return nil }
        let can = modifiers.filter { g.canSpell($0) }
        func strongest(_ ws: [String]) -> String? { return ws.max(by: { g.power($0) != g.power($1) ? g.power($0) < g.power($1) : $0 > $1 }) }
        var kin: (String, Landmark, String)? = nil
        for s in roomy where kin == nil && !s.kin { if let sig = s.sig, sig != .healer, let w = can.first(where: { powerOf($0) == sig }) { kin = (w, s, "kin") } }
        var idle: (String, Landmark, String)? = nil
        if !seen.contains("modifier-told-no-attack"), let h = roomy.first(where: { $0.atk == 0 }), let w = can.first(where: { powerOf($0)?.needsAttack == true }) { idle = (w, h, "no-attack") }
        let gift = strongest(can.filter { g.giftFor($0, on: target) != nil }).map { ($0, target, "gift") }
        let plain = strongest(can.filter { powerOf($0) == nil }).map { ($0, target, "plain") }
        // once, from the fifth day, a gift that completes a combo with a power the landmark already has comes before everything
        if !seen.contains("modifier-told-combo") && g.night >= 5 { for s in roomy { for w in can { if let gf = g.giftFor(w, on: s), Synergy.allCases.contains(where: { ($0.pair.0 == gf && s.has($0.pair.1)) || ($0.pair.1 == gf && s.has($0.pair.0)) }) { return (w, s, "combo") } } } }
        let order = [[idle, plain, gift, kin], [idle, gift, plain, kin], [idle, kin, plain, gift]][tells % 3]
        return order.compactMap { $0 }.first
    }

    // ---- pressing ----
    func place(_ w: String, _ t: Cell, free: Bool) -> Bool {
        let before = g.landmarks.count
        if free { press(w.uppercased(), exact: true); visit("free-landmark-armed") } else { press("Clear"); spell(w) }
        tapTile(t.c, t.r); tapTile(t.c, t.r)
        let ok = g.landmarks.count == before + 1
        log("  place \(w)\(free ? " (free)" : "") at \(t.c),\(t.r): \(ok ? "set" : "refused; the screen says: " + says())")
        if !ok { covered.insert(t); press("Clear") }
        return ok
    }
    func tell() {
        guard let (w, s, kind) = bestModifier() else { return }
        let drag = tells % 2 == 1, before = s.tells.count, effect = g.tellingEffect(w, on: s)
        press("Clear"); spell(w)
        if drag {
            // carry the spelled word from the tray onto the landmark
            let tf = app.trayFrame, sx = tf.x + tf.w - 30, sy = tf.y + tf.h / 2
            let tx = Double(MAP_X0 + s.c * TILE) + 12, ty = MAP_Y + Double(s.r * TILE) + 12 + 34
            app.touchDown(sx, sy); app.touchMove(sx - 10, sy - 20); b()
            app.touchMove((sx + tx) / 2, (sy + ty) / 2); b()
            app.touchMove(tx, ty); b(); visit("modifier-dragged-over-landmark")
            app.touchUp(tx, ty); b()
        } else {
            tapTile(s.c, s.r); visit("modifier-tap-again")
            tapTile(s.c, s.r)
        }
        let ok = s.tells.count == before + 1
        log("  tell \(w) (\(kind)) to \(s.word) by \(drag ? "drag" : "taps"): \(ok ? "taken, " + effect : "refused; the screen says: " + says())")
        if ok { tells += 1; visit("modifier-told-" + kind) } else { press("Clear") }
        if ok && kind == "combo" && !seen.contains("help-combos-found") {
            log("  combos on \(s.word): \(s.combos.map { $0.rawValue })")
            press("Menu"); press("How to play"); press("Combos"); visit("help-combos-found"); press("Close")
        }
    }
    /// Things the game refuses, each tried once on the second day; none of them changes the island.
    func mistakes() {
        func far(_ ok: (Int, Int) -> Bool) -> Cell? {
            for r in 0..<ROWS { for c in 0..<COLS {
                var near = false
                if covered.contains(Cell(c, r)) || (c < 4 && r < 3) { continue }       // not under the keys on the map's corner
                for dr in -2...2 { for dc in -2...2 where c + dc >= 0 && r + dr >= 0 && c + dc < COLS && r + dr < ROWS && ok(c + dc, r + dr) { near = true } }
                if !near { return Cell(c, r) }
            } }
            return nil
        }
        func dragWord(to t: Cell, _ name: String) {
            let tf = app.trayFrame, sx = tf.x + tf.w - 30, sy = tf.y + tf.h / 2
            let tx = Double(MAP_X0 + t.c * TILE) + 12, ty = MAP_Y + Double(t.r * TILE) + 12 + 34
            app.touchDown(sx, sy); app.touchMove(sx - 10, sy - 20); b(); app.touchMove(tx, ty); b(); visit(name + "-dragging"); app.touchUp(tx, ty); visit(name)
        }
        let landmarks = g.landmarks.count, rack = String(g.rack), told = g.landmarks.map { $0.tells.count }
        if let w = lex.spellable(g.rack).best {
            press("Clear"); spell(w)
            if let t = far({ self.g.isOpen($0, $1) }) { dragWord(to: t, "refused-landmark-off-open-ground") }
            var shut: Cell? = nil
            for r in 0..<ROWS { for c in 0..<COLS where shut == nil && !g.isOpen(c, r) && g.landmark(c, r) == nil && reaches(Cell(c, r)) { press("Clear"); spell(w); if tapTile(c, r) { shut = Cell(c, r) } } }
            if shut != nil { visit("refused-landmark-tapped-off-open-ground") }
            if let s = g.landmarks.first { spell(w); tapTile(s.c, s.r); visit("landmark-tapped-with-a-word-in-hand") }
            press("Clear")
        }
        if let m = modifiers.first(where: { g.canSpell($0) }) {
            press("Clear"); spell(m)
            if let t = far({ self.g.landmark($0, $1) != nil }) { dragWord(to: t, "refused-modifier-off-a-landmark") }
            if let t = tiles().first { press("Clear"); spell(m); tapTile(t.c, t.r); visit("refused-modifier-tapped-off-a-landmark") }
            press("Clear")
        }
        if g.rack.count >= 2, !lex.isWord(String(g.rack.prefix(2))), let t = tiles().first {
            press("Clear"); tapRack(0); tapRack(1); dragWord(to: t, "refused-not-a-word"); press("Clear")
        }
        check(g.landmarks.count == landmarks && String(g.rack) == rack && g.landmarks.map { $0.tells.count } == told, "a refused move changed the island")
        log("  refusals tried: nothing changed")
    }
    func spend() {
        // shells: the curio draft
        if g.curioOffer.isEmpty ? g.res["glass"]! >= g.draftCost && g.curios.count < Game.maxCurios : true {
            let had = g.curios.count
            if press(g.curioOffer.isEmpty ? "Curio" : "Choose") && !g.curioOffer.isEmpty {
                visit("draft-open")
                log("  curio draft: " + g.curioOffer.map { $0.rawValue }.joined(separator: ", "))
                if g.rerollCost == 0 && press("Three others") { log("  three others: " + g.curioOffer.map { $0.rawValue }.joined(separator: ", ")); visit("draft-rerolled") }
                if !seen.contains("draft-decide-later") { press("Decide later"); visit("draft-decide-later"); press("Choose") }
                press("Keep this"); visit("draft-kept")
                log("  curios held \(had) -> \(g.curios.count): " + g.curios.map { $0.rawValue }.joined(separator: ", "))
            }
        }
        // timber: whichever of the two is cheaper, the rack first
        for _ in 0..<4 {
            let rackOK = g.rackSize < Game.maxRack && g.res["salt"]! >= g.rackCost, harvOK = g.res["salt"]! >= g.harvestCost
            if rackOK && (!harvOK || g.rackCost <= g.harvestCost) { let n = g.rackSize; press("Rack +2"); log("  rack +2: \(n) -> \(g.rackSize)"); visit("rack-bought") }
            else if harvOK { let n = g.harvestAmount; press("Harvest +1"); log("  harvest +1: \(n) -> \(g.harvestAmount)"); visit("harvest-bought") }
            else { break }
        }
        // ink: raise the commonest letter on the rack
        if g.res["tar"]! >= g.engraveCost {
            var cnt: [Character: Int] = [:]; for ch in g.rack { cnt[ch, default: 0] += 1 }
            if let ch = cnt.sorted(by: { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }).first(where: { g.tierCost($0.key) != nil })?.key, let j = g.rack.firstIndex(of: ch) {
                press("Letter up"); visit("letter-up-armed")
                if !seen.contains("letter-up-put-down") { press("Pick one"); visit("letter-up-put-down"); press("Letter up") }
                let v = g.letterValue(ch)
                tapRack(j); visit("letter-raised")
                log("  letter up \(ch): worth \(v) -> \(g.letterValue(ch))")
            }
        }
    }
    /// Things a player does on the first day that change nothing: looking at tiles, the menu and its switches.
    func lookAround() {
        var shown = Set<Character>()
        for r in 0..<ROWS { for c in 0..<COLS { let ch = g.at(c, r); if !shown.contains(ch) && g.landmark(c, r) == nil && reaches(Cell(c, r)) && tapTile(c, r) { shown.insert(ch); visit("inspect-tile-\(shown.count)") } } }
        log("  inspected one tile of each of \(shown.count) kinds of ground")
        press("Menu"); visit("menu")
        press("Vibration"); press("Sound"); visit("menu-switches-off"); press("Vibration"); press("Sound")
        press("How to play"); visit("help-from-menu"); press("Close")
        press("Menu"); press("Leave island"); visit("menu-leave-armed"); press("Back to the island")
    }
    func day() {
        let n = g.night
        log("day \(n): " + state())
        if n == 1 { lookAround(); let before = String(g.rack); press("Shuffle"); visit("shuffled"); log("  shuffle: \(before) -> \(String(g.rack))") }
        if n == 2 { let before = String(g.rack); tapRack(0); tapRack(1); let offered = press("Shuffle"); visit(offered ? "shuffled-holding" : "shuffle-and-hint-give-way-to-a-word"); press("Delete"); visit("letter-deleted"); press("Clear"); log("  shuffle with two letters held: \(offered ? "\(before) -> \(String(g.rack))" : "not offered while a word is being spelled")") }
        if n == 3 { relaunch("start of day 3"); snap("relaunched-logbook"); check(press("Continue"), "continue the run"); visit("resumed"); log("  resumed: " + state()) }
        spend()
        if n == 2 && !g.landmarks.isEmpty { mistakes() }
        if n % 2 == 0 {
            // on even days modifiers come first: two for the strongest landmark with room, by taps and by drag in turn
            if !seen.contains("modifier-no-room"), let full = g.landmarks.first(where: { $0.tells.count >= $0.slots }), let m = modifiers.first(where: { g.canSpell($0) }) {
                press("Clear"); spell(m); tapTile(full.c, full.r); tapTile(full.c, full.r); visit("modifier-no-room")
                log("  tell \(m) to \(full.word), which is full: \(full.tells.count) modifiers still"); press("Clear")
            }
            for _ in 0..<2 { tell() }
        }
        var placed = 0, swapped = false
        while placed < 3 {
            if n <= 3, placed == 1, let (w, t) = harvesterMove() { if place(w, t, free: false) { placed += 1; continue } }
            if let (w, t, free) = bestMove() {
                if !place(w, t, free: free) { break }
                placed += 1
                if !seen.contains("undone"), g.undoWord != nil {
                    // take the landmark back and set it again
                    let c = g.landmarks.count
                    check(press("Undo"), "undo"); visit("undone"); log("  undo: landmarks \(c) -> \(g.landmarks.count), rack \(String(g.rack))")
                    if !place(w, t, free: free) { break }
                }
                if !seen.contains("landmark-card"), n >= 2, let s = g.landmarks.first {
                    // look at a landmark and change whom it strikes first, all the way round
                    press("Clear"); tapTile(s.c, s.r); visit("landmark-card")
                    for k in 1...3 { if press("Aim") { visit("aim-\(k)") } }
                    log("  aim of \(s.word) pressed round to \(s.aim)")
                }
                if n == 5 && placed == 1 { relaunch("middle of day 5"); check(press("Continue"), "continue the run mid-day"); visit("resumed-mid-day"); log("  resumed: " + state()) }
                continue
            }
            if swapped || !(g.freeSwap || g.bonusSwapLeft) { break }
            swapped = true
            // nothing worth setting: swap the rack (the first time there are letters to spare, holding one back)
            press("Clear")
            let hold = !seen.contains("swapped-holding") && g.rack.count >= 3
            if hold { tapRack(0) }
            let before = String(g.rack)
            press("Swap"); visit(hold ? "swapped-holding" : "swapped")
            press("Clear")
            log("  swap\(hold ? " holding one letter" : ""): \(before) -> \(String(g.rack))\(g.freeSwap ? " (refused)" : "")")
        }
        tell()
        log("  before night: " + state())
    }
    /// Runs the night at 4x, building every frame. Returns false if it did not end.
    func night(look: Bool) -> Bool {
        if !press("Begin night") { if !press("Begin anyway") { return false } }
        if g.phase == .day { press("Begin anyway") }
        if g.phase != .night && g.phase != .lost && g.phase != .dawn && g.phase != .won { return false }
        press("4x")
        var frames = 0
        while g.phase == .night && frames < 6000 {
            app.update(1.0 / 30); b(); frames += 1
            if look && frames == 20 {
                press("Pause"); app.update(0.2); visit("night-paused"); press("Resume")
                if let s = g.landmarks.first { tapTile(s.c, s.r); visit("night-landmark-picked"); tapAt(Double(MAP_X0 + s.c * TILE) + 30, MAP_Y + Double(s.r * TILE) + 12); tapTile(COLS - 1, ROWS - 1) }
                press("Menu"); visit("night-menu"); press("Back to the island")
                press("1x"); app.update(0.2); b(); press("2x"); app.update(0.2); b(); press("4x")
            }
        }
        log("  after night: " + state() + " kills \(g.kills)")
        return g.phase != .night
    }
    /// The island from landing to its end. Returns a one-line result.
    func island(_ word: String, showOthers: Int) -> String {
        b()
        for _ in 0..<showOthers { check(press("Show others"), "show others") }
        check(press("Choose a word"), "chart")
        for ch in word { check(press(String(ch).uppercased(), exact: true), "key \(ch)") }
        check(press("Sail to"), "sail"); check(app.game != nil, "game started")
        log("island \(word) tier \(g.tier) lanes \(g.island.lanes.count) seed \(app.offerSeed)")
        var first = true
        while g.phase == .day && g.night <= NIGHTS {
            day()
            if !night(look: first) { return "stuck at night \(g.night)" }
            first = false
            if g.phase == .dawn { visit("dawn"); check(press("Start day"), "start day") }
        }
        if g.phase != .won { visit("lost"); return "lost on night \(g.night)" }
        visit("won")
        // charted: stay on for more nights
        check(press("Stay for more nights"), "stay on"); visit("stayed-on")
        var extra = 0
        while g.phase == .dawn && extra < 3 {
            check(press("Send night"), "send night"); extra += 1
            var frames = 0
            while g.phase == .night && frames < 6000 { app.update(1.0 / 30); b(); frames += 1 }
            log("  endless night \(g.night): " + state())
            visit("endless-after-night")
        }
        return "won, then \(extra) more nights, ended \(g.phase == .night ? "with a night still running after 6000 frames" : "\(g.phase)") score \(g.score)"
    }
    /// After a charted island: the logbook with a word in it, the Keeper, and a second island with a free landmark.
    func afterwards() {
        if g.phase == .lost { check(press("Back to the logbook"), "back to the logbook") }
        else {
            // still holding: send one more night and leave in the middle of it
            if g.phase == .dawn { check(press("Send night"), "send night"); app.update(0.5); b() }
            press("Menu"); press("Leave island"); check(press("Tap again to leave"), "leave")
        }
        check(app.game == nil, "left the island")
        snap("logbook-charted")
        log("logbook: charted \(app.unlocked) talent points \(app.talentPoints)")
        // the charted word's row in the logbook, found by its name
        if let w = app.unlocked.last, let c = app.cmds.first(where: { $0.k == .text && $0.s == w.uppercased() }) { tapAt(c.x + c.w / 2, c.y + c.h / 2) }
        check(!app.loadout.isEmpty, "the charted word became a starting landmark")
        snap("logbook-starting-landmark")
        log("  starting landmarks \(app.loadout)")
        press("Keeper"); snap("keeper-with-quests")
        if press("Learn") { snap("keeper-learned"); log("  talents \(app.talents.sorted())") }
        press("Close")
        relaunch("at the logbook, on a screen with 59 points hidden at each side")
        app.safeL = 59; app.safeR = 59; snap("relaunched-logbook-charted")
        if press("The Archipelago") {
            snap("archipelago-with-a-charted-word")
            for k in 1...5 { if press("+", exact: true) { snap("archipelago-zoom-\(k)") } }
            press("Whole chart"); press("Back")
        }
        // a second island, from an offer card, with the charted word as a free landmark
        guard let offer = lex.landmarkWords.first(where: { app.tapLabel("island " + $0, exact: true) }) else { check(false, "an offer card"); return }
        b(); check(app.game != nil, "second island started")
        log("second island \(offer): " + state() + " free \(g.freeLandmarks)")
        if let (w, t, free) = bestMove(), free { _ = place(w, t, free: true) } else if let f = g.freeLandmarks.first, let t = tiles().first { _ = place(f, t, free: true) }
        snap("second-island-free-landmark")
        // hold it with that one landmark until it is lost, then try again
        var nights = 0
        while g.phase == .day && nights < 9 { nights += 1; if !night(look: false) { break }; if g.phase == .dawn { check(press("Start day"), "start day") } }
        log("second island ended \(g.phase) on night \(g.night)")
        if g.phase == .lost {
            snap("second-island-lost"); check(press("Try again"), "try again"); snap("second-island-again")
            // this time carry the free landmark out to the island by dragging its button
            if let f = g.freeLandmarks.first, let t = tiles().first, let c = app.cmds.first(where: { $0.k == .text && $0.s == f.uppercased() }) {
                let sx = c.x + c.w / 2, sy = c.y + c.h / 2, tx = Double(MAP_X0 + t.c * TILE) + 12, ty = MAP_Y + Double(t.r * TILE) + 12 + 34
                app.touchDown(sx, sy); app.touchMove(sx, sy - 20); b(); app.touchMove((sx + tx) / 2, (sy + ty) / 2); b(); app.touchMove(tx, ty); snap("second-island-dragging-free-landmark")
                app.touchUp(tx, ty); b()
                log("  free landmark \(f) dragged to \(t.c),\(t.r): \(g.landmarks.count == 1 ? "set" : "refused")")
            }
        }
        press("Menu"); press("Leave island"); check(press("Tap again to leave"), "leave second island")
        snap("logbook-end")
    }
}

func tour(_ a: [String]) {
    let lex = loadLex()
    if a.first == "scan" {
        // which easy words does the script chart? (the committed word was chosen from this list)
        var words = Array(a.dropFirst())
        if let first = words.first.flatMap({ Int($0) }) {
            let count = words.count > 1 ? Int(words[1]) ?? 10 : 10
            words = Array(lex.landmarkWords.filter { wordTier($0) == 1 && $0.count >= 3 }.dropFirst(first).prefix(count))
        }
        for w in words {
            let t = Tour(lex: lex, store: MemStore(), shots: nil, quiet: true)
            let r = t.island(w, showOthers: 0)
            print(w, "|", r, "|", t.seen.sorted().joined(separator: " "))
        }
        return
    }
    guard a.count >= 2 else { print("usage: tour <dir> <word> [show-others taps] | tour scan <first> <count> | tour scan <words...>"); exit(2) }
    let dir = a[0], savePath = a[0] + "/save.json"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? FileManager.default.removeItem(atPath: savePath)
    let store = FileStore(savePath)
    let t = Tour(lex: lex, store: store, shots: Shots(dir), quiet: false)
    store.onWrite = { t.fr.saved($0) }
    let r = t.island(a[1], showOthers: a.count > 2 ? Int(a[2]) ?? 0 : 0)
    print("result:", r)
    if r.hasPrefix("won") { t.afterwards() }
    print("visited \(t.seen.count):", t.seen.sorted().joined(separator: " "))
    print("pressed with no such control on screen:", t.absent.sorted { $0.key < $1.key }.map { "\($0.key) x\($0.value)" }.joined(separator: ", "))
    print("tour frames", t.fr.line)
}
