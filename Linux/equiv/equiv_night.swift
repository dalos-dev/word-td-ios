// Check for the endless-night fix: the engine as it was (the frozen reference in equiv_engine.swift, which has the defect)
// against the current one over whole games, plus random nights on the current engine to bound how long a night can run.

import Foundation

// The check for the endless-night fix (Core/Game.swift, `beat`): `build/core_test equiv_night`.
// The old engine is the reference copy in Linux/equiv/equiv_engine.swift (RefGame), which has the defect; the fixed engine is Game.
// Part 1 plays the 2,000 bot games of `equiv_engine` on both, comparing the whole state after every action and beat, and
//   does not stop where the old engine freezes. Every game must either be the same in every beat, or differ only from a
//   beat at which the old engine held an erasure that could never act again (`nightFrozen` says which and why). For
//   each game that differs, both engines are then run on alone to the end of that night (the old one to beat 50,000).
// Part 2 runs random nights on the fixed engine alone and reports the longest. No night may pass NIGHT_BOUND beats.
// Part 3 replays the 100 bot games of `analyze` (the one line of the identity check the fix changes) on the fixed engine
//   and names the games in which the state the old engine froze in comes up; the fix's two branches run in no other.
// Environment: NIGHT_GAMES (2000), NIGHT_FROM (0), NIGHT_RANDOM (200000), NIGHT_BOUND (1200), NIGHT_SHOW=1 to describe the longest nights.

/// The beat an old night is given up at: sixteen times the longest night the fixed engine has been seen to play.
private let nightGiveUp = 50_000

/// Why an erasure of this engine, as the old rules stand, can do nothing when its turn comes, or nil if every one can.
/// It mirrors the old `beat`: an erasure with a landmark beside it strikes; one with a way walks; one with no way steps
/// straight toward the nearest landmark and walks, crosses a wreck or unmakes one of the seven tiles "#Tw~osg".
/// Two cases were left without any action, and the erasure stood for ever unless something else rubbed it out:
/// standing on a landmark's own tile on the top row (the step leads off the map), and a step onto a tile that is none
/// of the ten tile letters (only a damaged save holds one).
func nightFrozen<E: EqGame>(_ g: E) -> String? {
    if g.landmarks.isEmpty { return nil }
    var field: [Cell: Int]? = nil
    for e in g.erasures where !e.dead {
        let c = e.p.c, r = e.p.r
        var beside = false
        for (a, w) in fourWays where g.landmark(c + a, r + w) != nil { beside = true }
        if beside { continue }
        if g.landmark(c, r) != nil {
            if r == 0 { return "erasure \(e.id) stands on the landmark at \(c),0 with none beside it: its step leads off the map" }
            continue
        }
        var near = g.landmarks[0].cell, nd = Int.max
        for s in g.landmarks {
            let d = abs(s.c - c) + abs(s.r - r)
            if d < nd { nd = d; near = s.cell }
        }
        let step = abs(near.c - c) >= abs(near.r - r) && near.c != c ? Cell(c + (near.c > c ? 1 : -1), r) : Cell(c, r + (near.r > r ? 1 : -1))
        if step.c < 0 || step.r < 0 || step.c >= COLS || step.r >= ROWS || g.walk(step.c, step.r) { continue }
        let ch = g.at(step.c, step.r)
        if "#Tw~osgX.=".contains(ch) { continue }
        // only an erasure with no way takes that step
        if field == nil { field = g.field() }
        if field?[e.p] == nil { return "erasure \(e.id) at \(c),\(r) has no way and its step is onto \(step.c),\(step.r), a tile \"\(ch)\" that is none of the ten" }
    }
    return nil
}

private struct NightTally {
    var nights = 0, longest = 0, longestWhat = "", overBound = 0, dawn = 0, lost = 0
    var buckets = [Int](repeating: 0, count: 6)
    static let edges = [150, 300, 600, 1200, 3000]
    mutating func add(_ beats: Int, _ phase: Phase, _ what: String, bound: Int) {
        nights += 1
        if phase == .lost { lost += 1 } else { dawn += 1 }
        var k = 0
        while k < NightTally.edges.count && beats > NightTally.edges[k] { k += 1 }
        buckets[k] += 1
        if beats > longest { longest = beats; longestWhat = what }
        if beats > bound || phase == .night { overBound += 1 }
    }
    var spread: String {
        var out: [String] = []
        for (k, n) in buckets.enumerated() { out.append((k < NightTally.edges.count ? "to \(NightTally.edges[k])" : "more") + ": \(n)") }
        return out.joined(separator: ", ")
    }
}

private func nightSay(_ g: Game) -> String {
    let st = g.landmarks.map { "\($0.word)@\($0.c),\($0.r) \($0.kind) hp \($0.hp)/\($0.maxhp) atk \($0.atk) heal \($0.heal) \($0.powers.map { $0.rawValue })" }
    let er = g.erasures.prefix(6).map { "#\($0.id) kind \($0.kind) @\($0.p.c),\($0.p.r) hp \($0.hp)/\($0.maxhp) atk \($0.atk) stun \($0.stun)" }
    return "\(g.word) night \(g.night) beat \(g.tick) \(g.phase) curios \(g.curios.map { $0.rawValue }) landmarks \(st) erasures \(g.erasures.count) \(er)"
}

/// A night made up from a number: an island, a wave number, curios, landmarks set where a bot would not think to
/// (lane entries and their neighbours among them), modifiers, strengthened landmarks, damaged and edited tiles.
private func nightMadeUp(_ i: Int, _ L: EqLists) -> Game? {
    var rng = RNG(UInt64(i) &* 0x9E3779B97F4A7C15 &+ 77)
    let tier = i % 8 + 1
    let g = Game(lex: L.lex, word: L.byTier[tier][rng.int(L.byTier[tier].count)], seed: UInt64(rng.int(1 << 16)))
    g.night = 1 + rng.int(rng.int(3) == 0 ? 30 : 12)
    for _ in 0..<rng.int(6) where rng.int(2) == 0 { g.addCurio(Curio.allCases[rng.int(Curio.allCases.count)]) }
    // 0: a few landmarks that cannot attack; 1: healers and stunners; 2: a few stunners alone against a late wave
    // (erasures that mend, held by stuns and hardly hurt); otherwise a mix
    let style = rng.int(8)
    if style == 2 { g.night = 4 + rng.int(20) }
    let lanes = g.island.lanes, paths = g.island.paths
    for _ in 0..<(1 + rng.int(style == 0 || style == 2 ? 3 : 14)) {
        let w: String
        switch style {
        case 0: w = L.byKind[3].isEmpty ? "oak" : L.byKind[3][rng.int(L.byKind[3].count)]                 // Material: no attack
        case 2: w = L.byKind[8].isEmpty ? "oak" : L.byKind[8][rng.int(L.byKind[8].count)]                 // Idea: stuns what it hits
        case 1: let kk = L.byKind[[5, 8, 3][rng.int(3)]]; w = kk.isEmpty ? "oak" : kk[rng.int(kk.count)]     // Person, Idea, Material
        default: w = rng.int(3) == 0 ? L.powerLandmarks[rng.int(L.powerLandmarks.count)] : L.landmarks[rng.int(L.landmarks.count)].word
        }
        var p = Cell(rng.int(COLS), rng.int(ROWS))
        let k = rng.int(10)
        if k < 3, !lanes.isEmpty {
            let l = lanes[rng.int(lanes.count)]
            p = rng.int(2) == 0 ? Cell(l.c, l.r) : Cell(l.c + rng.int(-1, 2), l.r + rng.int(-1, 2))
        } else if k < 7, !paths.isEmpty {
            let path = paths[rng.int(paths.count)]
            let m = path[rng.int(path.count)]
            p = Cell(m.c + rng.int(-2, 3), m.r + rng.int(-2, 3))
        } else if k < 9, let s = g.landmarks.last {
            let way = fourWays[rng.int(4)]
            p = Cell(s.c + way.0, s.r + way.1)
        }
        g.rack = Array(w)
        g.place(w, p.c, p.r)
    }
    for s in g.landmarks where rng.int(3) == 0 {
        let w = rng.int(4) > 0 ? L.gifts[rng.int(L.gifts.count)] : L.plainTellings[rng.int(L.plainTellings.count)]
        g.rack = Array(w)
        g.tell(w, s.c, s.r)
    }
    for s in g.landmarks where rng.int(4) == 0 { s.atkAdd += rng.int(8) * g.night; s.hpAdd += rng.int(60) * g.night; s.stats(); s.hp = s.maxhp }
    if rng.int(8) == 0 { for _ in 0..<(1 + rng.int(8)) { g.island.g[rng.int(ROWS)][rng.int(COLS)] = Array(" ZK?")[rng.int(4)] } }
    if rng.int(8) == 0 { for _ in 0..<(1 + rng.int(8)) { g.island.g[rng.int(ROWS)][rng.int(COLS)] = Array("#T.w~=osg.")[rng.int(10)] } }
    g.beginNight()
    return g.phase == .night ? g : nil
}

func equivNight() {
    let env = ProcessInfo.processInfo.environment
    let games = Int(env["NIGHT_GAMES"] ?? "") ?? 2000, from = Int(env["NIGHT_FROM"] ?? "") ?? 0
    let random = Int(env["NIGHT_RANDOM"] ?? "") ?? 200000, bound = Int(env["NIGHT_BOUND"] ?? "") ?? 1200
    let show = env["NIGHT_SHOW"] == "1"
    let lex = loadLex()
    let L = EqLists(lex)

    // ---- part 1: the bot games, old engine beside the fixed one ----
    var st = EqStats()
    var same = 0, different = 0, explained = 0, frozenNeverDifferent = 0
    var oldEndless = 0, oldEnded = 0, newLongest = 0, newLongestWhat = "", newOver = 0
    var lines: [String] = []
    let t0 = Date()
    for gi in from..<(from + games) {
        eqPlay(gi, L, &st, nightCap: nightGiveUp, apart: false, after: { a, b, difference, frozen in
            guard let difference = difference else {
                same += 1
                if frozen != nil { frozenNeverDifferent += 1 }
                return
            }
            different += 1
            // the old engine alone, to the end of that night or to the beat it is given up at
            let before = a.erasures.count
            while a.phase == .night && a.tick < nightGiveUp { _ = a.nightTick() }
            let old: String
            if a.phase == .night { oldEndless += 1; old = "still running at beat \(a.tick), \(a.erasures.count) erasures (\(before) at the difference), \(a.erasuresToCome) to come" }
            else { oldEnded += 1; old = "ended at beat \(a.tick): \(a.phase)" }
            // the fixed engine alone, to the end of that night
            while b.phase == .night && b.tick < nightGiveUp { _ = b.nightTick() }
            if b.tick > newLongest { newLongest = b.tick; newLongestWhat = "game \(gi)" }
            if b.phase == .night || b.tick > bound { newOver += 1 }
            if frozen != nil { explained += 1 }
            lines.append("game \(gi) (\(b.word)): first difference \(difference); old engine frozen: \(frozen ?? "NO, NOT EXPLAINED"); old night \(old); fixed night ended at beat \(b.tick): \(b.phase)")
        })
        if (gi - from + 1) % 250 == 0 { print("  ... \(gi - from + 1) games, \(st.beats) beats compared, different \(different), \(Int(Date().timeIntervalSince(t0))) s") }
    }
    for l in lines { print(l) }
    // while the engines agree the fixed engine's beat is the old one's, which the driver keeps the highest of
    if st.maxTick > newLongest { newLongest = st.maxTick; newLongestWhat = "a game the engines agree on" }
    print("bot games \(games): the same in every beat \(same) (actions \(st.actions), beats \(st.beats) compared); different \(different), of which the old engine was frozen at or before the first difference \(explained), not explained \(different - explained)")
    print("  old engine frozen at some beat but the game the same throughout (the erasure was rubbed out before its turn, or the game ended): \(frozenNeverDifferent)")
    print("  old engine in the \(different) games that differ: night still running at beat \(nightGiveUp) in \(oldEndless), ended in \(oldEnded)")
    print("  fixed engine in these games: longest night \(newLongest) beats (\(newLongestWhat)); cut short at \(nightGiveUp) beats \(st.capped); nights past the bound of \(bound) beats \(newOver + (st.maxTick > bound ? 1 : 0))")

    // ---- part 2: random nights on the fixed engine ----
    var tally = NightTally()
    var longNights: [(Int, String)] = []
    var i = 0
    while tally.nights < random {
        i += 1
        guard let g = nightMadeUp(i, L) else { continue }
        let start = show ? nightSay(g) : ""
        while g.phase == .night && g.tick < nightGiveUp { _ = g.nightTick() }
        tally.add(g.tick, g.phase, "made-up night \(i)", bound: bound)
        if show && g.tick > bound / 3 { longNights.append((g.tick, "night \(i): \(g.tick) beats, \(g.phase)\n    began: \(start)\n    ended: \(nightSay(g))")) }
        if g.phase == .night { print("NEVER ENDED: made-up night \(i): \(nightSay(g))") }
    }
    for l in longNights.sorted(by: { $0.0 > $1.0 }).prefix(12) { print(l.1) }
    print("random nights on the fixed engine \(tally.nights) (numbers 1...\(i); those with no landmark placed are passed over): dawn \(tally.dawn), lost \(tally.lost)")
    print("  beats: \(tally.spread); longest \(tally.longest) (\(tally.longestWhat)); past the bound of \(bound) beats or never ended: \(tally.overBound)")

    // ---- part 3: the games behind the `analyze` line of the identity check (the same words, picked as analyze picks them) ----
    var pick = RNG(11)
    var byTier = [[String]](repeating: [], count: 9)
    var tries = 0
    while tries < 40000 && byTier[1...].contains(where: { $0.count < 20 }) {
        tries += 1
        let w = lex.landmarkWords[pick.int(lex.landmarkWords.count)], t = wordTier(w)
        if byTier[t].count < 20 { byTier[t].append(w) }
    }
    var analyzed = 0, analyzedFrozen = 0
    for t in 1...5 { for w in byTier[t] {
        analyzed += 1
        let gm = Game(lex: lex, word: w)
        var frozen: String? = nil
        while gm.phase == .day {
            botDay(gm)
            gm.beginNight()
            while gm.phase == .night && gm.tick < nightGiveUp {
                if frozen == nil, let why = nightFrozen(gm) { frozen = "night \(gm.night) beat \(gm.tick): \(why)" }
                _ = gm.nightTick()
            }
            if gm.tick > bound || gm.phase == .night { tally.overBound += 1 }
            if gm.phase == .dawn { gm.nextDay() }
        }
        if let f = frozen { analyzedFrozen += 1; print("analyze game \(analyzed) (\(w), tier \(t)): \(f); the game ends \(gm.phase) in night \(gm.night)") }
    } }
    print("analyze games \(analyzed): the state the old engine froze in comes up in \(analyzedFrozen) (named above); in the other \(analyzed - analyzedFrozen) the fix changes nothing")
    let bad = different - explained + newOver + (st.maxTick > bound ? 1 : 0) + tally.overBound + st.capped + st.unknown
    print("equiv_night: games \(games), same \(same), different \(different), not explained \(different - explained); random nights \(tally.nights); longest night \(max(newLongest, tally.longest)) beats, bound \(bound), past it \(newOver + (st.maxTick > bound ? 1 : 0) + tally.overBound)")
    // control: over the whole set of games the defect must be seen in the old engine, or the check compares nothing
    let blind = from == 0 && games >= 2000 && oldEndless == 0
    print("control: nights of the old engine seen never to end: \(oldEndless)" + (blind ? " (NONE: the check does not see the defect)" : ""))
    if bad != 0 || blind { print("EQUIV FAILED"); exit(1) }
}
