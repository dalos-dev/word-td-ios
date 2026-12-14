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
    for w in lex.stoneWords where w.utf8.count <= 4 && g.canSpell(w) { if best == nil || g.power(w) > g.power(best!) { best = w } }
    return best
}
private func benchSpell(_ app: App, _ g: Game, _ w: String) {
    var free = Array(g.rack.indices)
    for ch in w { let j = free.first { g.rack[$0] == ch }!; free.removeAll { $0 == j }; let f = app.rackFrame(j, g.rack.count); app.tap(f.x + f.w / 2, f.y + f.h / 2); app.build() }
}
/// Where the scripted games of harness.swift would set a stone of this kind.
private func benchSpot(_ g: Game, _ kind: Character) -> Cell? {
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
            bot { for w in lex.stoneWords where w.count <= 5 && gm.canSpell(w) { if best == nil || gm.power(w) > gm.power(best!) { best = w } } }
            guard let w = best else { break }
            var spot: Cell? = nil
            for s in gm.stones { for (a, b) in fourWays where spot == nil && gm.isOpen(s.c + a, s.r + b) { spot = Cell(s.c + a, s.r + b) } }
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
        check(g.phase == .night && !g.gaps.isEmpty, "bench: mid-wave")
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
        return { t in t.region { for r in racks { benchSink &+= lex.spellable(r).count } }; return racks.count * lex.stoneWords.count }
    },
    BenchCase(name: "words_rack_quality", reps: 50) {
        // Game.draw, refill and swapRack call this for every candidate rack (up to 400, 120 and 200 times).
        let lex = loadLex(); let racks = benchRacks(lex)
        return { t in t.region { for r in racks { benchSink &+= lex.rackQuality(r).words } }; return racks.count * lex.stoneWords.count }
    },
    BenchCase(name: "words_hint", reps: 50) {
        let lex = loadLex(); let racks = benchRacks(lex); let prefer = Set(shoreWords)
        return { t in t.region { for r in racks { benchSink &+= lex.hint(r, prefer: prefer)?.count ?? 0 } }; return racks.count * lex.stoneWords.count }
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
        return { t in t.region { check(app.tapLabel("The Archipelago"), "bench: open strand"); app.build() }; return lex.stoneWords.count }
    },
    BenchCase(name: "strand_init", reps: 1) {
        let lex = loadLex()
        return { t in t.region { benchKeep(Strand(lex: lex)) }; return lex.stoneWords.count }
    },
    BenchCase(name: "strand_render", reps: 5) {
        let lex = loadLex(); let st = Strand(lex: lex)
        return { t in t.region { benchKeep(st.render(kept: ["oak", "zephyr"])) }; return Strand.W * Strand.H }
    },
    BenchCase(name: "strand_view", reps: 5) {
        // one zoomed or panned view of the chart: every pan step and zoom step makes one
        let lex = loadLex(); let st = Strand(lex: lex); let cv = st.render(kept: ["oak", "zephyr"])
        return { t in t.region { benchKeep(st.view(from: cv, cx: 300, cy: 150, zoom: 8, w: Strand.W, h: Strand.H)) }; return Strand.W * Strand.H }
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
        return { t in t.region { k += 1; app.touchMove(280 - Double(k % 2) * 6, 190); app.build() }; return Strand.W * Strand.H }
    },
    // ---- sprites ----
    BenchCase(name: "stone_first", reps: 1) {
        // the first stone picture of a process: stone_plain plus whatever is set up once
        return { t in t.region { benchKeep(renderStone(kind: "W", kindColour: 0x8794a0, powers: [], combos: [], bearing: false)) }; return STONE_W * STONE_H }
    },
    BenchCase(name: "stone_plain", reps: 200) {
        return { t in t.region { benchKeep(renderStone(kind: "W", kindColour: 0x8794a0, powers: [], combos: [], bearing: false)) }; return STONE_W * STONE_H }
    },
    BenchCase(name: "stone_full", reps: 200) {
        let st: [Signature] = [.burn, .poison, .slow, .pierce, .far]
        let sy = Synergy.allCases.filter { st.contains($0.pair.0) && st.contains($0.pair.1) }
        return { t in t.region { benchKeep(renderStone(kind: "W", kindColour: 0x8794a0, powers: st, combos: sy, bearing: true, kin: true, letter: "q")) }; return STONE_W * STONE_H }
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
        let masks = lex.stoneWords.map { mask($0.utf8) }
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
    BenchCase(name: "probe_lexicon_tables", reps: 1) {
        // the least a loader does that ends with the lexicon's own tables, when the splitting, the kinds and the sorting
        // are handed to it for nothing: every byte read once (as probe_lexicon_bytes), each word made a String from its
        // bytes and stored under its kind in a dictionary reserved as Lexicon reserves it, each word with a power stored
        // in a second dictionary that starts empty as lexPowers does, and one String and three numbers stored for every
        // stone word. The numbers stored are stand-ins (their values cost nothing to know here). Units: words stored.
        var (w, o) = benchText()
        w.makeContiguousUTF8(); o.makeContiguousUTF8()
        let lex = Lexicon(words: w, overrides: o)
        // set-up, not measured: where each word starts and ends, and what its line says of it
        var spans: [(Int, Int, Character, Int, Signature?)] = []
        var placeOf: [String: Int] = [:]
        let allBytes = Array(w.utf8)
        var at = 0
        for line in w.split(separator: "\n", omittingEmptySubsequences: false) {
            let parts = line.split(separator: " ")
            var p = at
            at += line.utf8.count + 1
            guard parts.count > 1, let code = parts.first, let k = code.first else { continue }
            let bits = code.dropFirst().split(separator: ".")
            let flags = Int(bits.first ?? "0") ?? 0, pw = bits.count > 1 ? Signature(rawValue: String(bits[1])) : nil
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
        let stonePlaces = lex.stoneWords.map { placeOf[$0]! }
        let sigs = lex.stoneWords.map { UInt64($0.utf8.count) }, powers = lex.stoneWords.map { UInt8($0.utf8.count) }, scores = lex.stoneWords.map { Int16($0.utf8.count) }
        let curses = curseWords.filter { lex.isStone($0) }
        var keptPowers: [String: Signature] = [:]
        return { t in
            var n = 0
            t.region {
                var s: UInt64 = 0
                for text in [w, o] { text.utf8.withContiguousStorageIfAvailable { buf in for b in buf { s &+= UInt64(b) } }! }
                benchSink &+= Int(truncatingIfNeeded: s)
                var table: [String: (Character, Int)] = [:]
                table.reserveCapacity(110_000)
                var powerOf: [String: Signature] = [:]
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
                var stoneWords: [String] = [], a: [UInt64] = [], b: [UInt8] = [], c: [Int16] = []
                stoneWords.reserveCapacity(stonePlaces.count); a.reserveCapacity(stonePlaces.count); b.reserveCapacity(stonePlaces.count); c.reserveCapacity(stonePlaces.count)
                for i in 0..<stonePlaces.count { stoneWords.append(made[stonePlaces[i]]); a.append(sigs[i]); b.append(powers[i]); c.append(scores[i]) }
                n = table.count
                check(n == lex.entries.count && powerOf.count == lexPowers.count && stoneWords.count == lex.stoneWords.count, "probe_lexicon_tables: not the lexicon's tables")
                keptPowers = powerOf
                benchKeep((table, stoneWords, a, b, c))
            }
            benchKeep(keptPowers)
            return n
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
