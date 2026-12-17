// `core_test bench <case>`: one named benchmark case per user-visible cost, run under callgrind by tools/bench.sh.
// Also the `probe_*` cases: minimal programs that do only counted work, whose figures are measurements, not bounds.

import Foundation

// Performance benchmark: one named case per user-visible cost, each through the real code path.
//   core_test bench list            names of all cases
//   core_test bench <case>          run one case; prints "BENCH case=<name> units=<n> wall_ns=<min>"
// Each case does its setup outside the measured region and its work inside benchRegion(), so
//   valgrind --tool=callgrind --collect-atstart=no --toggle-collect='*benchRegion*' core_test bench <case>
// counts only the instructions of the work. tools/bench.sh drives both measurements.
// BENCH_REPS=n overrides how many times a repeatable case runs in one process (wall time is the minimum).
// Cases named probe_* do only the irreducible work of another case; their counts stand as empirical bounds
// for this toolchain (see docs/PERF_AUDIT.md), not as proofs about any other implementation.

/// The measured region. Never inlined, so callgrind can switch collection on and off at its boundary.
@inline(never) func benchRegion(_ body: () -> Void) { body() }

/// Keeps a result alive so the optimiser cannot delete the work that made it.
@inline(never) func benchKeep<T>(_ x: T) { withExtendedLifetime(x) {} }
var benchSink = 0

final class BenchTimer {
    var ns: UInt64 = 0
    /// A dry timer runs the work outside the measured region: the warm-up pass of a repeatable case.
    let dry: Bool
    init(dry: Bool = false) { self.dry = dry }
    func region(_ body: () -> Void) {
        if dry { body(); return }
        let t0 = DispatchTime.now().uptimeNanoseconds
        benchRegion(body)
        ns += DispatchTime.now().uptimeNanoseconds - t0
    }
}

struct BenchCase {
    let name: String
    /// How many times to run in one process for the wall-time minimum. 1 marks a cold case: measured on its first
    /// and only pass. Every other case gets one unmeasured warm-up pass first, under callgrind too.
    let reps: Int
    /// Does the setup, then returns the work. The work calls `region` around what is measured and returns its unit count.
    let make: () -> ((BenchTimer) -> Int)
}

private func benchText() -> (String, String) {
    let dir = "/home/claude/ios/app/Resources/"
    return (try! String(contentsOfFile: dir + "words.txt", encoding: .utf8), try! String(contentsOfFile: dir + "overrides.txt", encoding: .utf8))
}

/// An App on the play screen of `word`, reached by taps as a player would: `nights` whole nights are played first,
/// and on every day up to three short words are set as landmarks where the scripted games of harness.swift set them.
private func benchPlayApp(_ lex: Lexicon, _ word: String, nights: Int, placeToday: Bool = true) -> (App, Game) {
    let app = App(lex: lex, storage: MemStore())
    app.safeL = 38; app.safeR = 38
    app.build()
    check(app.tapLabel("Choose a word"), "bench: chart"); app.build()
    for ch in word { check(app.tapLabel(String(ch).uppercased(), exact: true), "bench: key \(ch)"); app.build() }
    check(app.tapLabel("Sail to"), "bench: sail"); app.build()
    let g = app.game!
    func day() {
        var n = 0
        while n < 3, let w = benchShortWord(lex, g) {
            n += 1
            benchSpell(app, g, w)
            guard let p = benchSpot(g, lex.kind(w)!) else { break }
            for _ in 0..<2 { app.tap(Double(MAP_X0 + p.c * TILE) + 12, MAP_Y + Double(p.r * TILE) + 12); app.build() }
        }
    }
    for _ in 0..<nights {
        day()
        check(app.tapLabel("Begin night"), "bench: begin night"); app.build()
        var frames = 0
        while g.phase == .night && frames < 20000 { app.update(1.0 / 30); frames += 1 }
        check(g.phase == .dawn, "bench: night held, phase \(g.phase)")
        app.build(); check(app.tapLabel("Start day"), "bench: start day"); app.build()
    }
    if placeToday { day() }
    return (app, g)
}
/// The strongest stone word of at most four letters the rack can spell (the bot of `trace` uses five).
private func benchShortWord(_ lex: Lexicon, _ g: Game) -> String? {
    var best: String? = nil
    for w in lex.landmarkWords where w.utf8.count <= 4 && g.canSpell(w) { if best == nil || g.power(w) > g.power(best!) { best = w } }
    return best
}
private func benchSpell(_ app: App, _ g: Game, _ w: String) {
    var free = Array(g.rack.indices)
    for ch in w { let j = free.first { g.rack[$0] == ch }!; free.removeAll { $0 == j }; let f = app.rackFrame(j, g.rack.count); app.tap(f.x + f.w / 2, f.y + f.h / 2); app.build() }
}
/// Where the scripted games of harness.swift would set a stone of this kind.
private func benchSpot(_ g: Game, _ kind: Character) -> Cell? {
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

/// The game `trace` plays (Linux/tests.swift), without the printing. `bot` wraps the harness's own word choice,
/// `engine` wraps calls into Game, `tick` wraps each Game.nightTick. Returns (beats, nights).
private func benchTraceGame(_ lex: Lexicon, _ word: String, bot: @escaping (() -> Void) -> Void, engine: @escaping (() -> Void) -> Void, tick: @escaping (() -> Void) -> Void) -> (Int, Int) {
    var gmo: Game? = nil
    engine { gmo = Game(lex: lex, word: word) }
    let gm = gmo!
    var beats = 0, nights = 0
    while gm.phase == .day {
        for _ in 0..<2 {
            var best: String? = nil
            bot { for w in lex.landmarkWords where w.count <= 5 && gm.canSpell(w) { if best == nil || gm.power(w) > gm.power(best!) { best = w } } }
            guard let w = best else { break }
            var spot: Cell? = nil
            for s in gm.landmarks { for (a, b) in fourWays where spot == nil && gm.isOpen(s.c + a, s.r + b) { spot = Cell(s.c + a, s.r + b) } }
            if spot == nil, let p = gm.island.paths.first { let m = p[p.count * 2 / 3]; for dr in -2...2 { for dc in -2...2 where spot == nil && gm.isOpen(m.c + dc, m.r + dr) { spot = Cell(m.c + dc, m.r + dr) } } }
            if let t = spot { engine { _ = gm.place(w, t.c, t.r) } }
        }
        engine { gm.beginNight() }
        nights += 1
        while gm.phase == .night { tick { engine { benchKeep(gm.nightTick()) } }; beats += 1 }
        if gm.phase == .dawn { engine { gm.nextDay() } }
    }
    return (beats, nights)
}
private func through(_ f: () -> Void) { f() }

/// The racks the word-search cases scan: the first hand of three islands, fixed by their seeds.
private func benchRacks(_ lex: Lexicon) -> [[Character]] { return ["oak", "zephyr", "puffin"].map { Game(lex: lex, word: $0).rack } }

let benchCases: [BenchCase] = [
    // ---- starting the app ----
    BenchCase(name: "cold_start", reps: 1) {
        return { t in
            t.region {
                let lex = loadLex()
                let app = App(lex: lex, storage: MemStore())
                app.safeL = 38; app.safeR = 38
                app.build()
                benchKeep(app)
            }
            return 1
        }
    },
    BenchCase(name: "lexicon_init", reps: 1) {
        let (w, o) = benchText()
        return { t in var n = 0; t.region { let lex = Lexicon(words: w, overrides: o); n = lex.entries.count; benchKeep(lex) }; return n }
    },
    BenchCase(name: "app_init", reps: 1) {
        let lex = loadLex()
        return { t in t.region { benchKeep(App(lex: lex, storage: MemStore())) }; return 6 }
    },
    BenchCase(name: "first_frame", reps: 1) {
        let lex = loadLex()
        let app = App(lex: lex, storage: MemStore())
        app.safeL = 38; app.safeR = 38
        return { t in t.region { app.build() }; return app.cmds.count }
    },
    BenchCase(name: "frame_logbook", reps: 200) {
        let lex = loadLex()
        let app = App(lex: lex, storage: MemStore())
        app.safeL = 38; app.safeR = 38
        app.build()
        return { t in t.region { app.build() }; return app.cmds.count }
    },
    BenchCase(name: "decor_desk", reps: 5) {
        return { t in var n = 0; t.region { let c = renderDesk(Int(SCREEN_W), Int(SCREEN_H - BAR_Y)); n = c.w * c.h; benchKeep(c) }; return n }
    },
    BenchCase(name: "decor_chart", reps: 5) {
        return { t in var n = 0; t.region { let c = renderChart(Int(SCREEN_W), Int(SCREEN_H)); n = c.w * c.h; benchKeep(c) }; return n }
    },
    // ---- islands ----
    BenchCase(name: "island_gen_small", reps: 20) {
        _ = generateIsland("salt")
        return { t in t.region { benchKeep(generateIsland("oak")) }; return COLS * ROWS }
    },
    BenchCase(name: "island_gen_large", reps: 20) {
        _ = generateIsland("salt")
        return { t in t.region { benchKeep(generateIsland("zephyr")) }; return COLS * ROWS }
    },
    BenchCase(name: "island_render_small", reps: 5) {
        let isl = generateIsland("oak")
        return { t in var n = 0; t.region { let c = renderIsland(isl); n = c.w * c.h; benchKeep(c) }; return n }
    },
    BenchCase(name: "island_render_large", reps: 5) {
        let isl = generateIsland("zephyr")
        return { t in var n = 0; t.region { let c = renderIsland(isl); n = c.w * c.h; benchKeep(c) }; return n }
    },
    BenchCase(name: "island_thumb", reps: 5) {
        let isl = generateIsland("oak")
        return { t in var n = 0; t.region { let c = renderThumb(isl, 5); n = c.w * c.h; benchKeep(c) }; return n }
    },
    // ---- the play screen ----
    BenchCase(name: "island_start", reps: 1) {
        // from the word picker to the first drawn frame of the island: Game.init, the map picture, the first build
        let lex = loadLex()
        let app = App(lex: lex, storage: MemStore())
        app.safeL = 38; app.safeR = 38
        app.build()
        check(app.tapLabel("Choose a word"), "bench: chart"); app.build()
        for ch in "zephyr" { check(app.tapLabel(String(ch).uppercased(), exact: true), "bench: key"); app.build() }
        return { t in
            t.region { check(app.tapLabel("Sail to"), "bench: sail"); app.build() }
            // evidence for the audit: the map drawn here is byte for byte the picture renderThumb already made and threw away
            check(app.images["map"]!.canvas.px == renderIsland(generateIsland("zephyr")).px, "bench: map picture equals renderIsland(generateIsland(word))")
            return app.cmds.count
        }
    },
    BenchCase(name: "frame_day", reps: 200) {
        let (app, _) = benchPlayApp(loadLex(), "puffin", nights: 2)
        app.build()
        return { t in t.region { app.build() }; return app.cmds.count }
    },
    BenchCase(name: "frame_drag", reps: 200) {
        // a spelled word held over the map: every touch move redraws, at the full frame rate
        let lex = loadLex()
        let (app, g) = benchPlayApp(lex, "puffin", nights: 2, placeToday: false)
        let w = benchShortWord(lex, g)!
        benchSpell(app, g, w)
        let p = benchSpot(g, lex.kind(w)!)!
        let tx = Double(MAP_X0 + p.c * TILE) + 12, ty = MAP_Y + Double(p.r * TILE) + 12 + 34
        let tf = app.trayFrame
        let sx0 = tf.x + tf.w - 30, sy0 = tf.y + tf.h / 2
        app.touchDown(sx0, sy0); app.touchMove(sx0 - 10, sy0 - 20); app.build()
        app.touchMove(tx, ty); app.update(1.0 / 60); app.build()
        check(app.dragging, "bench: dragging")
        var k = 0
        return { t in t.region { k += 1; app.touchMove(tx + Double(k % 2), ty); app.update(1.0 / 60); app.build() }; return app.cmds.count }
    },
    BenchCase(name: "frame_night", reps: 200) {
        let (app, g) = benchPlayApp(loadLex(), "puffin", nights: 2)
        check(app.tapLabel("Begin night"), "bench: begin night"); app.build()
        var frames = 0
                while g.phase == .night && frames < 2000 { app.update(1.0 / 30); app.build(); frames += 1; if frames >= 150 { break } }
        check(g.phase == .night && !g.erasures.isEmpty, "bench: mid-wave")
        return { t in t.region { app.build() }; return app.cmds.count }
    },
    BenchCase(name: "night_update_frame", reps: 1) {
        // one whole night at 30 updates a second, each followed by a frame, as the phone runs it. Units: frames.
        let (app, g) = benchPlayApp(loadLex(), "puffin", nights: 2)
        check(app.tapLabel("Begin night"), "bench: begin night"); app.build()
        return { t in
            var frames = 0
            t.region { while g.phase == .night && frames < 20000 { app.update(1.0 / 30); app.build(); frames += 1 } }
            return frames
        }
    },
    // ---- the rules engine ----
    BenchCase(name: "game_new", reps: 5) {
        let lex = loadLex()
        benchKeep(Game(lex: lex, word: "salt"))
        return { t in t.region { benchKeep(Game(lex: lex, word: "zephyr")) }; return 1 }
    },
    BenchCase(name: "game_trace", reps: 1) {
        // everything `trace oak` does except printing, the bot's own scan of the lexicon included. Units: beats.
        let lex = loadLex()
        return { t in var r = (0, 0); t.region { r = benchTraceGame(lex, "oak", bot: through, engine: through, tick: through) }; return r.0 }
    },
    BenchCase(name: "game_engine", reps: 1) {
        // the same game, counting only calls into Game (new, place, beginNight, nightTick, nextDay). Units: nights.
        let lex = loadLex()
        return { t in benchTraceGame(lex, "oak", bot: through, engine: t.region, tick: through).1 }
    },
    BenchCase(name: "night_tick", reps: 1) {
        // the same game, counting only Game.nightTick. Units: beats.
        let lex = loadLex()
        return { t in benchTraceGame(lex, "oak", bot: through, engine: through, tick: t.region).0 }
    },
    // ---- word search ----
    BenchCase(name: "words_spellable", reps: 50) {
        // App.refreshDay runs this whenever the rack changes ("N words possible"). Units: words scanned.
        let lex = loadLex(); let racks = benchRacks(lex)
        return { t in t.region { for r in racks { benchSink &+= lex.spellable(r).count } }; return racks.count * lex.landmarkWords.count }
    },
    BenchCase(name: "words_rack_quality", reps: 50) {
        // Game.draw, refill and swapRack call this for every candidate rack (up to 400, 120 and 200 times).
        let lex = loadLex(); let racks = benchRacks(lex)
        return { t in t.region { for r in racks { benchSink &+= lex.rackQuality(r).words } }; return racks.count * lex.landmarkWords.count }
    },
    BenchCase(name: "words_hint", reps: 50) {
        let lex = loadLex(); let racks = benchRacks(lex); let prefer = Set(shoreWords)
        return { t in t.region { for r in racks { benchSink &+= lex.hint(r, prefer: prefer)?.count ?? 0 } }; return racks.count * lex.landmarkWords.count }
    },
    BenchCase(name: "words_swap_rack", reps: 1) {
        // the Swap button: Game.swapRack draws up to 200 racks and scans the lexicon for each
        let lex = loadLex(); let g = Game(lex: lex, word: "zephyr")
        return { t in t.region { check(g.swapRack(), "bench: swap") }; return 1 }
    },
    BenchCase(name: "words_next_day", reps: 1) {
        // dawn to day: Game.nextDay refills the hand (up to 120 scans)
        let lex = loadLex(); let g = Game(lex: lex, word: "oak")
        let w = lex.spellable(g.rack).best!
        let m = g.island.paths[0][g.island.paths[0].count * 2 / 3]
        var set = false
        for dr in -2...2 { for dc in -2...2 where !set && g.isOpen(m.c + dc, m.r + dr) { set = g.place(w, m.c + dc, m.r + dr) == nil } }
        check(set, "bench: stone set")
        g.beginNight(); while g.phase == .night { _ = g.nightTick() }
        check(g.phase == .dawn, "bench: dawn")
        return { t in t.region { g.nextDay() }; return 1 }
    },
    // ---- the Archipelago ----
    BenchCase(name: "strand_open", reps: 1) {
        // the tap on "The Archipelago" and the first frame after it
        let lex = loadLex()
        let app = App(lex: lex, storage: MemStore())
        app.safeL = 38; app.safeR = 38
        app.build()
        return { t in t.region { check(app.tapLabel("The Archipelago"), "bench: open strand"); app.build() }; return lex.landmarkWords.count }
    },
    BenchCase(name: "strand_init", reps: 1) {
        let lex = loadLex()
        return { t in t.region { benchKeep(Archipelago(lex: lex)) }; return lex.landmarkWords.count }
    },
    BenchCase(name: "strand_render", reps: 5) {
        let lex = loadLex(); let st = Archipelago(lex: lex)
        return { t in t.region { benchKeep(st.render(kept: ["oak", "zephyr"])) }; return Archipelago.W * Archipelago.H }
    },
    BenchCase(name: "strand_view", reps: 5) {
        // one zoomed or panned view of the chart: every pan step and zoom step makes one
        let lex = loadLex(); let st = Archipelago(lex: lex); let cv = st.render(kept: ["oak", "zephyr"])
        return { t in t.region { benchKeep(st.view(from: cv, cx: 300, cy: 150, zoom: 8, w: Archipelago.W, h: Archipelago.H)) }; return Archipelago.W * Archipelago.H }
    },
    BenchCase(name: "strand_pan_frame", reps: 50) {
        // one finger-move while zoomed in on the chart, and the frame after it
        let lex = loadLex()
        let app = App(lex: lex, storage: MemStore())
        app.safeL = 38; app.safeR = 38
        app.build()
        check(app.tapLabel("The Archipelago"), "bench: open strand"); app.build()
        for _ in 0..<3 { check(app.tapLabel("+", exact: true), "bench: zoom"); app.build() }
        app.touchDown(300, 200); app.touchMove(280, 190); app.build()
        var k = 0
        return { t in t.region { k += 1; app.touchMove(280 - Double(k % 2) * 6, 190); app.build() }; return Archipelago.W * Archipelago.H }
    },
    // ---- sprites ----
    BenchCase(name: "stone_first", reps: 1) {
        // the first stone picture of a process: stone_plain plus whatever is set up once
        return { t in t.region { benchKeep(renderLandmark(kind: "W", powers: [], combos: [], bearing: false)) }; return LANDMARK_W * LANDMARK_H }
    },
    BenchCase(name: "stone_plain", reps: 200) {
        return { t in t.region { benchKeep(renderLandmark(kind: "W", powers: [], combos: [], bearing: false)) }; return LANDMARK_W * LANDMARK_H }
    },
    BenchCase(name: "stone_full", reps: 200) {
        let st: [Power] = [.burn, .poison, .slow, .pierce, .far]
        let sy = Synergy.allCases.filter { st.contains($0.pair.0) && st.contains($0.pair.1) }
        return { t in t.region { benchKeep(renderLandmark(kind: "W", powers: st, combos: sy, bearing: true, kin: true, letter: "q")) }; return LANDMARK_W * LANDMARK_H }
    },
    BenchCase(name: "erasures_all", reps: 50) {
        var px = 0
        for k in 0..<8 { px += erasureSize(k) * erasureSize(k) }
        return { t in t.region { for k in 0..<8 { benchKeep(renderErasure(k)) } }; return px }
    },
    // ---- probes: the irreducible work only (empirical bounds for this toolchain) ----
    BenchCase(name: "probe_fill_map", reps: 5) {
        // writes every byte of a MAP_W x MAP_H RGBA picture once and does nothing else
        return { t in
            var n = 0
            t.region {
                let bytes = MAP_W * MAP_H * 4
                let px = [UInt8](unsafeUninitializedCapacity: bytes) { buf, count in memset(buf.baseAddress!, 0x5a, bytes); count = bytes }
                n = px.count / 4; benchKeep(px)
            }
            return n
        }
    },
    BenchCase(name: "probe_lexicon_bytes", reps: 5) {
        // reads every byte of the word list once (a sum), the least any loader of this file format does
        var (w, o) = benchText()
        w.makeContiguousUTF8(); o.makeContiguousUTF8()
        return { t in
            var n = 0
            t.region {
                var s: UInt64 = 0
                for text in [w, o] { n += text.utf8.withContiguousStorageIfAvailable { buf -> Int in for b in buf { s &+= UInt64(b) }; return buf.count }! }
                benchSink &+= Int(truncatingIfNeeded: s)
            }
            return n
        }
    },
    BenchCase(name: "probe_scan_words", reps: 50) {
        // the least a one-pass scan of the stone words does: one 32-bit letter-set test per word, for the racks of
        // words_spellable. It counts the words whose letters all occur in the rack (a superset of the spellable ones),
        // so it bounds only designs that visit every word; an index over the lexicon is outside it.
        let lex = loadLex(); let racks = benchRacks(lex)
        func mask<S: Sequence>(_ s: S) -> UInt32 where S.Element == UInt8 { var m: UInt32 = 0; for u in s where u >= 97 && u <= 122 { m |= 1 << UInt32(u - 97) }; return m }
        let masks = lex.landmarkWords.map { mask($0.utf8) }
        let rackMasks = racks.map { mask(String($0).utf8) }
        return { t in
            t.region { masks.withUnsafeBufferPointer { ms in for rm in rackMasks { var n = 0; let no = ~rm; for m in ms where m & no == 0 { n += 1 }; benchSink &+= n } } }
            return racks.count * masks.count
        }
    },
    BenchCase(name: "probe_frame_copy", reps: 200) {
        // the least a frame that emits the frame_day command list does: append each of its commands to an empty list
        let (app, _) = benchPlayApp(loadLex(), "puffin", nights: 2)
        app.build()
        let src = app.cmds
        return { t in
            t.region { var out: [Cmd] = []; for c in src { out.append(c) }; benchKeep(out) }
            return src.count
        }
    },
    BenchCase(name: "probe_empty", reps: 5) {
        // nothing: what the measuring itself costs
        return { t in t.region { }; return 1 }
    },
    // ---- package E (screens) ----
    BenchCase(name: "island_start_offered", reps: 1) {
        // from the logbook to the first drawn frame of an island the logbook offers (the last of the six cards):
        // Game.init and the first build; the picture of that island was already painted for its thumbnail at launch
        let lex = loadLex()
        let app = App(lex: lex, storage: MemStore())
        app.safeL = 38; app.safeR = 38
        app.build()
        return { t in
            t.region { check(app.tapLabel("island "), "bench: island card"); app.build() }
            let w = app.game!.word
            let isl = generateIsland(w)
            check(app.images["map"]!.canvas.px == renderIsland(isl).px, "bench: offered map picture equals renderIsland(generateIsland(word))")
            check(app.images["thumb-" + w]!.canvas.px == renderThumb(isl, 5).px, "bench: offered thumbnail equals renderThumb")
            return app.cmds.count
        }
    },
    BenchCase(name: "app_init_offers", reps: 1) {
        // app_init, then a check that each of the six thumbnails on the first logbook frame is what renderThumb gives
        let lex = loadLex()
        var app: App? = nil
        return { t in
            t.region { app = App(lex: lex, storage: MemStore()) }
            let a = app!
            a.build()
            var n = 0
            for c in a.cmds where c.k == .image && c.s.hasPrefix("thumb-") {
                let w = String(c.s.dropFirst(6))
                check(a.images[c.s]!.canvas.px == renderThumb(generateIsland(w), 5).px && a.images[c.s]!.version == 1, "bench: thumbnail \(w) equals renderThumb, version 1")
                n += 1
            }
            check(n == 6, "bench: six thumbnails on the first logbook frame")
            // the six are pairwise different, so no one painting can stand for two of them
            let thumbs = a.cmds.filter { $0.k == .image && $0.s.hasPrefix("thumb-") }.map { a.images[$0.s]!.canvas.px }
            for i in 0..<thumbs.count { for j in 0..<i { check(thumbs[i] != thumbs[j], "bench: thumbnails \(i) and \(j) differ") } }
            return n
        }
    },
    BenchCase(name: "check_screens", reps: 1) {
        // Equivalence check for changes to the screens, old binary against new: a scripted, seeded session through the
        // real App (launches, every offered island sailed to, words spelled and set, drags, nights, leaving, relaunches),
        // with one line per frame: a hash of every drawing command and of every picture the frame shows (its bytes,
        // size and version number). Run it on both binaries and compare line by line:
        //   SCREENS_LAUNCHES=12 SCREENS_OUT=/tmp/old.txt build/old bench check_screens
        //   SCREENS_LAUNCHES=12 SCREENS_OUT=/tmp/new.txt build/core_test bench check_screens
        //   paste -d' ' /tmp/old.txt /tmp/new.txt | awk '$1 != $2 { d++ } END { print "cases", NR ", different", d + 0 }'
        // Units: frames. Without SCREENS_LAUNCHES it runs one launch, so the whole-benchmark run stays short.
        let lex = loadLex()
        let env = ProcessInfo.processInfo.environment
        let launches = max(1, Int(env["SCREENS_LAUNCHES"] ?? "") ?? 1)
        let outPath = env["SCREENS_OUT"]
        return { t in
            var lines: [String] = []
            var cardFrames = 0, mapVersions = 0, sails = 0, nightFrames = 0
            t.region {
                var seen: [String: (Canvas, Int, UInt64)] = [:]
                func mix(_ h: inout UInt64, _ v: UInt64) { h = (h ^ v) &* 0x100000001b3; h ^= h >> 29 }
                func bytes(_ h: inout UInt64, _ b: [UInt8]) { b.withUnsafeBufferPointer { p in var x = h; for u in p { x = (x ^ UInt64(u)) &* 0x100000001b3 }; h = x } }
                func frame(_ app: App) {
                    app.build()
                    var h: UInt64 = 0xcbf29ce484222325
                    var card = false
                    for c in app.cmds {
                        mix(&h, UInt64(c.k.rawValue))
                        for d in [c.x, c.y, c.w, c.h, c.alpha, c.radius, c.lw, c.size, c.dash] { mix(&h, d.bitPattern) }
                        mix(&h, UInt64(c.color)); mix(&h, UInt64(bitPattern: Int64(c.weight))); mix(&h, UInt64(bitPattern: Int64(c.align))); mix(&h, UInt64(bitPattern: Int64(c.font)))
                        bytes(&h, Array(c.s.utf8)); mix(&h, 0xff)
                        if c.k == .text && (c.s.hasPrefix("power ") || c.s == "modifier") { card = true }
                        if c.k == .image {
                            guard let im = app.images[c.s] else { mix(&h, 0xdead); continue }
                            var ph: UInt64
                            if let s = seen[c.s], s.0 === im.canvas, s.1 == im.version { ph = s.2 }
                            else {
                                ph = 0xcbf29ce484222325; bytes(&ph, im.canvas.px)
                                if c.s == "map" { mapVersions += 1 }
                                seen[c.s] = (im.canvas, im.version, ph)
                            }
                            mix(&h, ph); mix(&h, UInt64(im.canvas.w)); mix(&h, UInt64(im.canvas.h)); mix(&h, UInt64(bitPattern: Int64(im.version))); mix(&h, im.canvas.alpha ? 1 : 0)
                        }
                    }
                    if card { cardFrames += 1 }
                    if let g = app.game, g.phase == .night { nightFrames += 1 }
                    lines.append(String(h, radix: 16))
                }
                var rng = RNG(4242)
                for launch in 0..<launches {
                    let store = MemStore()
                    let save: [String: Any] = launch % 3 == 0 ? ["offerSeed": launch + 1] : ["unlocked": ["thimble", "lantern", "harbor", "shipwreck"], "loadout": launch % 3 == 1 ? ["thimble", "lantern"] : [], "offerSeed": launch + 1]
                    store.d = try? JSONSerialization.data(withJSONObject: save)
                    var app = App(lex: lex, storage: store)
                    let safe = launch % 2 == 0 ? 38.0 : 0.0
                    app.safeL = safe; app.safeR = safe
                    seen = [:]
                    frame(app)
                    for offer in 0..<7 {
                        // back to the logbook by the menu if we can, by a relaunch from the save if we cannot
                        if app.screen == .play {
                            _ = app.tapLabel("Back to the logbook"); frame(app)
                            if app.screen == .play { _ = app.tapLabel("Menu"); frame(app); _ = app.tapLabel("Leave island"); frame(app); _ = app.tapLabel("Tap again to leave"); frame(app) }
                        }
                        if app.screen != .logbook || app.showHelp { app = App(lex: lex, storage: store); app.safeL = safe; app.safeR = safe; seen = [:]; frame(app) }
                        if offer == 3 { _ = app.tapLabel("Show others"); frame(app) }
                        // the cards are laid out three to a row (UI.swift, drawLogbook); the seventh pass takes the first again
                        let i = offer % 6
                        let tk = min(1, (844 - 2 * safe) / 844), tx = (844 - 844 * tk) / 2, ty = (390 - 390 * tk) / 2
                        app.tap((272.0 + Double(i % 3) * 189 + 90) * tk + tx, (66.0 + Double(i / 3) * 140 + 100) * tk + ty)
                        if app.screen == .play { sails += 1 }
                        frame(app)
                        for _ in 0..<(60 + rng.int(60)) {
                            let roll = rng.unit()
                            if roll < 0.20 { app.tap(rng.unit() * 844, rng.unit() * 390) }
                            else if roll < 0.32 { app.tap(rng.unit() * 520, 290 + rng.unit() * 100) }
                            else if roll < 0.52, let g = app.game, g.phase == .day, let w = lex.spellable(g.rack).best {
                                // spell the best word a letter at a time (the card comes up as soon as it is a word), then set it or leave it carried
                                _ = app.tapLabel("Clear"); frame(app)
                                var free = Array(g.rack.indices)
                                for ch in w { if let j = free.first(where: { g.rack[$0] == ch }) { free.removeAll { $0 == j }; let f = app.rackFrame(j, g.rack.count); app.tap(f.x + f.w / 2, f.y + f.h / 2); frame(app) } }
                                if rng.unit() < 0.7 {
                                    for _ in 0..<30 {
                                        let c = rng.int(COLS), r = rng.int(ROWS)
                                        if g.isOpen(c, r) { for _ in 0..<2 { app.tap(Double(MAP_X0 + c * TILE) + 12, MAP_Y + Double(r * TILE) + 12); frame(app) }; break }
                                    }
                                }
                            }
                            else if roll < 0.60, let g = app.game, !g.landmarks.isEmpty {
                                // tap a landmark (its card), sometimes twice (aim), by day or by night
                                let st = g.landmarks[rng.int(g.landmarks.count)]
                                for _ in 0..<(1 + rng.int(2)) { app.tap(Double(MAP_X0 + st.c * TILE) + 12, MAP_Y + Double(st.r * TILE) + 12); frame(app) }
                            }
                            else if roll < 0.68, let g = app.game, g.phase == .day, !g.landmarks.isEmpty {
                                // drag a landmark, a frame at every move
                                let st = g.landmarks[rng.int(g.landmarks.count)]
                                let sx = Double(MAP_X0 + st.c * TILE) + 12, sy = MAP_Y + Double(st.r * TILE) + 12
                                app.touchDown(sx, sy); app.touchMove(sx + 20, sy + 20); frame(app)
                                let dx = rng.unit() * 844, dy = 40 + rng.unit() * 300
                                app.touchMove(dx, dy); frame(app); app.update(0.05); frame(app); app.touchUp(dx, dy)
                            }
                            else if roll < 0.78, let g = app.game, g.phase == .day {
                                // drag the word in the tray over the map, over a landmark if there is one, a frame at every move
                                let tf = app.trayFrame
                                let sx = tf.x + tf.w - 30, sy = tf.y + tf.h / 2
                                app.touchDown(sx, sy); app.touchMove(sx - 10, sy - 20); frame(app)
                                var dx = rng.unit() * 844, dy = 40 + rng.unit() * 250
                                if let st = g.landmarks.last, rng.unit() < 0.6 { dx = Double(MAP_X0 + st.c * TILE) + 12; dy = MAP_Y + Double(st.r * TILE) + 12 + 34 }
                                app.touchMove(dx, dy); app.update(1.0 / 60); frame(app)
                                app.touchMove(844 - dx, dy); app.update(1.0 / 60); frame(app)
                                if rng.unit() < 0.85 { app.touchUp(844 - dx, dy) } else { app.touchCancel() }
                            }
                            else if roll < 0.84 {
                                app.touchDown(rng.unit() * 844, 290 + rng.unit() * 100)
                                for _ in 0..<rng.int(1, 5) { app.touchMove(rng.unit() * 844, rng.unit() * 390); frame(app) }
                                if rng.unit() < 0.9 { app.touchUp(rng.unit() * 844, rng.unit() * 390) } else { app.touchCancel() }
                            }
                            else if roll < 0.88 { _ = app.tapLabel("Begin night") }
                            else if roll < 0.95 {
                                let labels = ["Hint", "Hint", "Engrave", "Begin anyway", "Continue", "Menu", "Leave island",
                                    "Tap again to leave", "Pause", "Resume", "Rally", "Try again", "Vibration", "Start day",
                                    "2x speed", "Back", "Sail to", "Shuffle", "Swap", "Close", "Send night", "How to play",
                                    "Choose a word", "island "]
                                _ = app.tapLabel(labels[rng.int(labels.count)])
                            }
                            else { app.update(rng.unit() * 0.3) }
                            frame(app)
                            if let g = app.game, g.phase == .night { for _ in 0..<12 { app.update(0.1); if rng.unit() < 0.3 { frame(app) } } }
                            if app.showHelp { _ = app.tapLabel("Close"); app.showHelp = false; frame(app) }
                        }
                    }
                }
            }
            if let p = outPath { try! (lines.joined(separator: "\n") + "\n").write(toFile: p, atomically: true, encoding: .utf8) }
            var all: UInt64 = 0xcbf29ce484222325
            for l in lines { for u in l.utf8 { all = (all ^ UInt64(u)) &* 0x100000001b3 } }
            print("check_screens: launches \(launches), frames \(lines.count), sails \(sails), frames with a card \(cardFrames), night frames \(nightFrames), map pictures hashed \(mapVersions), hash of all frames \(String(all, radix: 16))")
            return lines.count
        }
    },
    BenchCase(name: "check_thumbs", reps: 1) {
        // Equivalence check for the shared painting (UI.swift): the thumbnail sampled from a kept picture against
        // renderThumb, which paints its own; and sameIsland against every single-property change of an island.
        //   THUMBS_N=200 build/core_test bench check_thumbs      (without THUMBS_N: 6 islands)
        // Prints "cases N, different D" for each. Units: islands.
        let lex = loadLex()
        let n = max(1, Int(ProcessInfo.processInfo.environment["THUMBS_N"] ?? "") ?? 6)
        let step = max(1, lex.landmarkWords.count / n)
        var words: [String] = []
        var i = 0
        while words.count < n && i < lex.landmarkWords.count { words.append(lex.landmarkWords[i]); i += step }
        return { t in
            var cases = 0, different = 0, eqCases = 0, eqWrong = 0
            var tiers = Set<Int>()
            t.region {
                for w in words {
                    let isl = generateIsland(w)
                    tiers.insert(isl.tier)
                    let full = renderIsland(isl)
                    for s in [5, 3] {
                        let a = thumbOfPicture(full, isl, s), b = renderThumb(isl, s)
                        cases += 1
                        if a.px != b.px || a.w != b.w || a.h != b.h || a.alpha != b.alpha { different += 1 }
                    }
                    // sameIsland: equal to a copy of itself, and unequal after a change to any one tile or any other stored property
                    eqCases += 1; if !sameIsland(isl, generateIsland(w)) { eqWrong += 1 }
                    for r in 0..<ROWS { for c in 0..<COLS {
                        var m = isl; m.g[r][c] = m.g[r][c] == "." ? "#" : "."
                        eqCases += 1; if sameIsland(isl, m) { eqWrong += 1 }
                    } }
                    var ms: [Island] = []
                    var m = isl; m.attempt += 1; ms.append(m)
                    m = isl; m.tier += 1; ms.append(m)
                    m = isl; m.paths.append([Cell(0, 0)]); ms.append(m)
                    m = isl; m.lanes.append(Lane(c: 0, r: 0, side: "E", count: 1)); ms.append(m)
                    if !isl.paths.isEmpty && !isl.paths[0].isEmpty { m = isl; m.paths[0][0].c += 1; ms.append(m) }
                    if !isl.lanes.isEmpty {
                        m = isl; m.lanes[0].c += 1; ms.append(m)
                        m = isl; m.lanes[0].r += 1; ms.append(m)
                        m = isl; m.lanes[0].side = m.lanes[0].side == "E" ? "W" : "E"; ms.append(m)
                        m = isl; m.lanes[0].count += 1; ms.append(m)
                        m = isl; m.lanes.removeLast(); ms.append(m)
                    }
                    for x in ms { eqCases += 1; if sameIsland(isl, x) { eqWrong += 1 } }
                }
            }
            print("check_thumbs: thumbOfPicture against renderThumb: cases \(cases), different \(different) (\(words.count) islands, tiers \(tiers.sorted()), sizes 5 and 3)")
            print("check_thumbs: sameIsland: cases \(eqCases), different \(eqWrong)")
            check(different == 0 && eqWrong == 0, "bench: check_thumbs")
            return words.count
        }
    },
    // ---- package C (the Archipelago) ----
    BenchCase(name: "strand_index_of", reps: 20) {
        // finding a word's place on the chart by name: 1,000 words that are there and 1,000 that are not
        let lex = loadLex(); let st = Archipelago(lex: lex)
        var asks: [String] = []
        for k in 0..<1000 { let w = lex.landmarkWords[(k * 7919) % lex.landmarkWords.count]; asks.append(w); asks.append(w + "q") }
        return { t in t.region { var n = 0; for w in asks { if let i = st.index(of: w) { n &+= i } }; benchSink &+= n }; return asks.count }
    },
    BenchCase(name: "probe_strand_tables", reps: 5) {
        // what this toolchain was observed to spend on the counted work of the three-table chart and nothing else: it
        // stores each entry of wordAt (210,600), pixelOf and tiers (78,893 each) once, copied from ready-made tables,
        // and reads each letter of each word once (a sum over the 573,778 bytes laid end to end). No scoring, no
        // ordering, no geometry. Its Ir is a measurement, not a bound, and the count is of this design's tables: a
        // chart kept in other tables could store fewer entries.
        let lex = loadLex(); let st = Archipelago(lex: lex)
        let pixelOf = st.pixelOf, wordAt = st.wordAt
        let tiers = (0..<st.words.count).map { UInt8(st.tier($0)) }
        var bytes: [UInt8] = []; for w in st.words { bytes.append(contentsOf: w.utf8) }
        func copy<T>(_ a: [T]) -> [T] { return [T](unsafeUninitializedCapacity: a.count) { buf, n in a.withUnsafeBufferPointer { _ = buf.initialize(from: $0) }; n = a.count } }
        return { t in
            t.region {
                benchKeep(copy(wordAt)); benchKeep(copy(pixelOf)); benchKeep(copy(tiers))
                var s = 0; bytes.withUnsafeBufferPointer { for u in $0 { s &+= Int(u) } }
                benchSink &+= s
            }
            return wordAt.count + pixelOf.count + tiers.count
        }
    },
    BenchCase(name: "probe_strand_bearings", reps: 5) {
        // one bearing per charted pixel, by the expression the chart is defined with (Archipelago.swift: atan2 in degrees
        // from north) and nothing else. It bounds only builders that take each pixel's bearing from atan2.
        let lex = loadLex(); let st = Archipelago(lex: lex)
        var at: [(Double, Double)] = []
        for p in st.pixelOf where p >= 0 { at.append((Double(Int(p) % Archipelago.W - Archipelago.CX) + 0.5, Double(Int(p) / Archipelago.W - Archipelago.CY) + 0.5)) }
        return { t in
            t.region {
                var s = 0.0
                for (dx, dy) in at { var ang = atan2(dy, dx) * 180 / Double.pi + 90; if ang < 0 { ang += 360 }; if ang >= 360 { ang -= 360 }; s += ang }
                benchSink &+= Int(s)
            }
            return at.count
        }
    },
    BenchCase(name: "probe_lexicon_tables", reps: 1) {
        // MEASUREMENT, NOT A BOUND: what this toolchain was observed to spend by a loader that ends with the lexicon's own tables, when the splitting, the kinds and the sorting
        // are handed to it for nothing: every byte read once (as probe_lexicon_bytes), each word made a String from its
        // bytes and stored under its kind in a dictionary reserved as Lexicon reserves it, each word with a power stored
        // in a second dictionary that starts empty as lexPowers does, and one String and three numbers stored for every
        // stone word. The numbers stored are stand-ins (their values cost nothing to know here). Units: words stored.
        var (w, o) = benchText()
        w.makeContiguousUTF8(); o.makeContiguousUTF8()
        let lex = Lexicon(words: w, overrides: o)
        // set-up, not measured: where each word starts and ends, and what its line says of it
        var spans: [(Int, Int, Character, Int, Power?)] = []
        var placeOf: [String: Int] = [:]
        let allBytes = Array(w.utf8)
        var at = 0
        for line in w.split(separator: "\n", omittingEmptySubsequences: false) {
            let parts = line.split(separator: " ")
            var p = at
            at += line.utf8.count + 1
            guard parts.count > 1, let code = parts.first, let k = code.first else { continue }
            let bits = code.dropFirst().split(separator: ".")
            let flags = Int(bits.first ?? "0") ?? 0, pw = bits.count > 1 ? Power(rawValue: String(bits[1])) : nil
            p += code.utf8.count
            for word in parts.dropFirst() {
                p += 1
                if word.utf8.count >= MIN_WORD {
                    check(String(decoding: allBytes[p..<(p + word.utf8.count)], as: UTF8.self) == word, "probe_lexicon_tables: a word is not where the set-up says")
                    placeOf[String(word)] = spans.count; spans.append((p, p + word.utf8.count, k, flags, pw))
                }
                p += word.utf8.count
            }
        }
        let landmarkPlaces = lex.landmarkWords.map { placeOf[$0]! }
        let sigs = lex.landmarkWords.map { UInt64($0.utf8.count) }, powers = lex.landmarkWords.map { UInt8($0.utf8.count) }, scores = lex.landmarkWords.map { Int16($0.utf8.count) }
        let curses = curseWords.filter { lex.isLandmark($0) }
        var keptPowers: [String: Power] = [:]
        return { t in
            var n = 0
            t.region {
                var s: UInt64 = 0
                for text in [w, o] { text.utf8.withContiguousStorageIfAvailable { buf in for b in buf { s &+= UInt64(b) } }! }
                benchSink &+= Int(truncatingIfNeeded: s)
                var table: [String: (Character, Int)] = [:]
                table.reserveCapacity(110_000)
                var powerOf: [String: Power] = [:]
                var made: [String] = []
                made.reserveCapacity(spans.count)
                w.utf8.withContiguousStorageIfAvailable { buf in
                    for (a, b, k, flags, pw) in spans {
                        let word = String(decoding: UnsafeBufferPointer(rebasing: buf[a..<b]), as: UTF8.self)
                        table[word] = (k, flags)
                        if let pw = pw { powerOf[word] = pw }
                        made.append(word)
                    }
                }!
                for c in curses { powerOf[c] = .curse }
                var landmarkWords: [String] = [], a: [UInt64] = [], b: [UInt8] = [], c: [Int16] = []
                landmarkWords.reserveCapacity(landmarkPlaces.count); a.reserveCapacity(landmarkPlaces.count); b.reserveCapacity(landmarkPlaces.count); c.reserveCapacity(landmarkPlaces.count)
                for i in 0..<landmarkPlaces.count { landmarkWords.append(made[landmarkPlaces[i]]); a.append(sigs[i]); b.append(powers[i]); c.append(scores[i]) }
                n = table.count
                check(n == lex.entries.count && powerOf.count == lexPowers.count && landmarkWords.count == lex.landmarkWords.count, "probe_lexicon_tables: not the lexicon's tables")
                keptPowers = powerOf
                benchKeep((table, landmarkWords, a, b, c))
            }
            benchKeep(keptPowers)
            return n
        }
    },
    // ---- package D: the rules engine ----
    BenchCase(name: "game_at_grid", reps: 200) {
        // every tile of the map asked once through Game.at, as a frame asks. Units: tiles.
        let g = Game(lex: loadLex(), word: "oak")
        return { t in t.region { var n = 0; for r in 0..<ROWS { for c in 0..<COLS where g.at(c, r) == "." { n += 1 } }; benchSink &+= n }; return COLS * ROWS }
    },
    BenchCase(name: "game_routes", reps: 50) {
        // the route preview while a landmark is dragged over the map: Game.routes with a ghost on one tile. Units: lanes.
        let lex = loadLex(); let g = Game(lex: lex, word: "zephyr")
        let w = lex.spellable(g.rack).best!
        let m = g.island.paths[0][g.island.paths[0].count * 2 / 3]
        var set = false
        for dr in -2...2 { for dc in -2...2 where !set && g.isOpen(m.c + dc, m.r + dr) { set = g.place(w, m.c + dc, m.r + dr) == nil } }
        check(set && g.island.lanes.count == 4, "bench: routes scene")
        return { t in t.region { benchKeep(g.routes(ifLandmarkAt: Cell(m.c + 1, m.r))) }; return g.island.lanes.count }
    },
    BenchCase(name: "probe_night_count", reps: 5) {
        // The counted work of night_tick's own scene and nothing else (docs/NOTES.md, package D): on every beat one read of
        // each erasure in play, one read of each landmark that can attack, one append for each event the beat returned,
        // and one store for each walkable tile on the beats where a landmark or a tile changed and the distance field
        // was built again. An empirical figure for this toolchain, not a proof about any other program.
        let lex = loadLex()
        // the game benchTraceGame plays, once more, with its scene written down beat by beat
        let gm = Game(lex: lex, word: "oak")
        var scene: [(erasures: Int, attackers: Int, events: Int, cells: Int)] = []
        var rebuilds = 0
        while gm.phase == .day {
            for _ in 0..<2 {
                var best: String? = nil
                for w in lex.landmarkWords where w.count <= 5 && gm.canSpell(w) { if best == nil || gm.power(w) > gm.power(best!) { best = w } }
                guard let w = best else { break }
                var spot: Cell? = nil
                for s in gm.landmarks { for (a, b) in fourWays where spot == nil && gm.isOpen(s.c + a, s.r + b) { spot = Cell(s.c + a, s.r + b) } }
                if spot == nil, let p = gm.island.paths.first { let m = p[p.count * 2 / 3]; for dr in -2...2 { for dc in -2...2 where spot == nil && gm.isOpen(m.c + dc, m.r + dr) { spot = Cell(m.c + dc, m.r + dr) } } }
                if let t = spot { _ = gm.place(w, t.c, t.r) }
            }
            gm.beginNight()
            while gm.phase == .night {
                let live = gm.erasures.filter { !$0.dead }.count, coming = gm.erasuresToCome
                let attackers = gm.landmarks.filter { $0.atk > 0 }.count
                let ev = gm.nightTick()
                var lost = 0, unmade = 0, emptied = 0
                for e in ev {
                    switch e {
                    case .landmarkLost: lost += 1
                    case .unmade: unmade += 1
                    case .harvest(_, _, _, let tile): if tile != nil { emptied += 1 }
                    default: break
                    }
                }
                var walkable = 0
                for r in 0..<ROWS { for c in 0..<COLS where gm.walk(c, r) { walkable += 1 } }
                var cells = 0
                if emptied > 0 { cells += walkable - lost - unmade; rebuilds += 1 }      // built again before the erasures moved
                if lost + unmade > 0 { cells += walkable; rebuilds += 1 }                // and again after them
                scene.append((live + coming - gm.erasuresToCome, attackers, ev.count, cells))
            }
            if gm.phase == .dawn { gm.nextDay() }
        }
        check(scene.count == benchTraceGame(lex, "oak", bot: through, engine: through, tick: through).0, "bench: the probe's scene is night_tick's")
        var te = 0, ta = 0, tv = 0, tc = 0, most = 1
        for s in scene { te += s.erasures; ta += s.attackers; tv += s.events; tc += s.cells; most = max(most, s.erasures, s.attackers) }
        print("probe_night_count scene: beats \(scene.count), erasures in play \(te), landmarks able to attack \(ta), events \(tv), field rebuilds \(rebuilds) with \(tc) walkable tiles")
        let erasures = (0..<most).map { Erasure(id: $0, p: Cell(0, 0), hp: 1, atk: 1, every: 1, kind: 0) }
        let landmarks = (0..<most).map { Landmark(word: "oak", c: $0, r: 0, kind: "W") }
        let event = NightEvent.erasureGone(cell: Cell(0, 0))
        var field = [Int](repeating: 0, count: COLS * ROWS)
        return { t in
            t.region {
                var sum = 0
                for s in scene {
                    for i in 0..<s.erasures { sum &+= erasures[i].hp }
                    for i in 0..<s.attackers { sum &+= landmarks[i].atk }
                    if s.events > 0 {
                        var ev: [NightEvent] = []
                        for _ in 0..<s.events { ev.append(event) }
                        benchKeep(ev)
                    }
                    for i in 0..<s.cells { field[i % (COLS * ROWS)] = i }
                }
                benchSink &+= sum &+ field[0]
            }
            return scene.count
        }
    },
]

func bench(_ name: String) {
    if name == "list" { for c in benchCases { print(c.name) }; return }
    guard let c = benchCases.first(where: { $0.name == name }) else { print("bench: no case named", name); exit(2) }
    let reps = max(1, Int(ProcessInfo.processInfo.environment["BENCH_REPS"] ?? "") ?? c.reps)
    let work = c.make()
    // a repeatable case is measured warm: its first pass (one-time tables, lazy globals, symbol binding) is not counted
    if c.reps > 1 { _ = work(BenchTimer(dry: true)) }
    var best = UInt64.max, units = 0
    for _ in 0..<(c.reps == 1 ? 1 : reps) {
        let t = BenchTimer()
        units = work(t)
        best = min(best, t.ns)
    }
    print("BENCH case=\(c.name) units=\(units) wall_ns=\(best)")
}
