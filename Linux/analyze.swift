import Foundation

/// Instrumented bot games: numbers for the critique, not a balance verdict.
func analyze() {
    let lex = loadLex()
    var rng = RNG(11)
    var byTier = [[String]](repeating: [], count: 9)
    var tries = 0
    while tries < 40000 && byTier[1...].contains(where: { $0.count < 20 }) {
        tries += 1
        let w = lex.stoneWords[rng.int(lex.stoneWords.count)], t = wordTier(w)
        if byTier[t].count < 20 { byTier[t].append(w) }
    }
    // 1. what a game consists of
    var games = 0, stonesPlaced = 0, wordLen = 0, nightsPlayed = 0, beats = 0, linesFormed = 0, gamesWithLine = 0, harvesterGames = 0
    var gathered = 0, endRes = 0
    var kindCount: [Character: Int] = [:], kindDealt: [Character: Int] = [:], kindPower: [Character: Int] = [:], kindLost: [Character: Int] = [:]
    for t in 1...5 { for w in byTier[t] {
        let gm = Game(lex: lex, word: w)
        games += 1
        var hadLine = false, hadHarv = false
        while gm.phase == .day {
            let before = gm.stones.count
            botDay(gm)
            for s in gm.stones.suffix(gm.stones.count - before) {
                stonesPlaced += 1
                wordLen += s.word.count
                kindCount[s.kind, default: 0] += 1
                kindPower[s.kind, default: 0] += s.base
                if s.kind == "N" { hadHarv = true }
            }
            if !gm.bearings.isEmpty { hadLine = true; linesFormed += gm.bearings.count }
            let snapshot = gm.stones
            gm.beginNight(); nightsPlayed += 1
            while gm.phase == .night { _ = gm.nightTick(); beats += 1 }
            for s in snapshot { kindDealt[s.kind, default: 0] += s.dealt; s.dealt = 0 }
            for s in snapshot where !gm.stones.contains(where: { $0 === s }) { kindLost[s.kind, default: 0] += 1 }
            gathered += gm.report.gained.values.reduce(0, +)
            if gm.phase == .dawn { gm.nextDay() }
        }
        endRes += gm.res.values.reduce(0, +)
        if hadLine { gamesWithLine += 1 }
        if hadHarv { harvesterGames += 1 }
    } }
    print("GAMES (tiers I-V, 20 each):", games)
    print(String(
        format: "  stones placed per game %.1f, per day %.2f, average word length %.2f", Double(stonesPlaced) / Double(games),
        Double(stonesPlaced) / Double(nightsPlayed), Double(wordLen) / Double(stonesPlaced)
    ))
    print(String(
        format: "  beats per night %.0f = %.0f s at 1x, %.0f s at 4x; a five-night island %.1f min of watching at 1x",
        Double(beats) / Double(nightsPlayed), Double(beats) / Double(nightsPlayed) * 0.34, Double(beats) / Double(nightsPlayed) * 0.34 / 4,
        Double(beats) / Double(nightsPlayed) * 0.34 * 5 / 60
    ))
    print(
        "  games in which any line formed:", gamesWithLine, "lines seen:", linesFormed, "| games with a Material stone:", harvesterGames,
        "| resources gathered per game", String(format: "%.1f", Double(gathered) / Double(games)), "left unspent",
        String(format: "%.1f", Double(endRes) / Double(games))
    )
    print("KINDS: share of stones, average power, damage per stone-night, share lost")
    for k in "BHWNSKTRDX" {
        let n = kindCount[k] ?? 0
        if n == 0 { continue }
        print(String(
            format: "  %@ %@  %4.1f%% of stones, power %4.1f, dealt per stone %5.1f, lost %2.0f%%", String(k),
            (need(kinds[k], "no landmark kind \(k)").name as NSString).padding(toLength: 9, withPad: " ", startingAt: 0),
            100 * Double(n) / Double(stonesPlaced), Double(kindPower[k] ?? 0) / Double(n), Double(kindDealt[k] ?? 0) / Double(n),
            100 * Double(kindLost[k] ?? 0) / Double(n)
        ))
    }
    // 2. one long word against two short ones, from the same seven letters
    var longBetter = 0, samples = 0, sumLong = 0.0, sumTwo = 0.0
    let g0 = Game(lex: lex, word: "tide", seed: 3)
    for _ in 0..<300 {
        let rack = g0.draw()
        guard let best = lex.spellable(rack).best, best.count >= 6 else { continue }
        // best pair of shorter words: greedy strongest word of 4 or fewer letters, then the strongest from what is left
        func bestShort(_ r: [Character]) -> String? {
            var b: String? = nil
            for w in lex.stoneWords where w.count <= 4 && lex.kind(w) != "N" {
                var pool = r
                var ok = true
                for ch in w { if let i = pool.firstIndex(of: ch) { pool.remove(at: i) } else { ok = false; break } }
                if ok && (b.map({ wordPower(w) > wordPower($0) }) ?? true) { b = w }
            }
            return b
        }
        guard let a = bestShort(rack) else { continue }
        var rest = rack; for ch in a { rest.remove(at: need(rest.firstIndex(of: ch), "\(a) is not spelled by its rack")) }
        let b = bestShort(rest)
        let pl = Double(wordPower(best)), pt = Double(wordPower(a) + (b.map { wordPower($0) } ?? 0))
        samples += 1; sumLong += pl; sumTwo += pt; if pl > pt { longBetter += 1 }
    }
    print(String(
        format: "LONG WORD vs TWO SHORT (racks with a 6+ letter word, n=%d): one long word averages power %.1f, two short words together %.1f; the long word has more total power in %d%% of racks",
        samples, sumLong / Double(samples), sumTwo / Double(samples), 100 * longBetter / max(1, samples)
    ))
    // 3. what a line is worth
    var lineP = 0, lineN = 0
    for w in lex.stoneWords where w.count == 3 { lineP += wordPower(w); lineN += 1 }
    print(String(
        format: "LINES: a three-letter line word gives each stone +%.1f power on average; the average stone placed has power %.1f",
        Double(lineP) / Double(lineN), Double(kindPower.values.reduce(0, +)) / Double(stonesPlaced)
    ))
    // 4. modifiers
    var modWords = 0, allWords = 0, modGain = 0.0, modN = 0
    for (w, e) in lex.entries {
        allWords += 1
        if e.0 == "-" { modWords += 1; if e.1 & 1 != 0 && w.count <= 6 { modGain += Double(max(2, ceilDiv(wordPower(w), 2))); modN += 1 } }
    }
    print(String(
        format: "MODIFIERS: %d of %d words (%.0f%%) are modifiers; a verb of 6 letters or fewer adds %.1f attack on average, against %.1f attack for an average stone",
        modWords, allWords, 100 * Double(modWords) / Double(allWords), modGain / Double(modN),
        1 + (Double(kindPower.values.reduce(0, +)) / Double(stonesPlaced)) * 0.5 * 0.8
    ))
    // 5. how much of an island one stone covers
    var cover = 0.0, coverN = 0
    for t in [2, 4, 6] { for w in byTier[t].prefix(10) {
        let isl = generateIsland(w)
        var walk: [Cell] = []
        for r in 0..<ROWS { for c in 0..<COLS where isl.at(c, r) == "." || isl.at(c, r) == "=" { walk.append(Cell(c, r)) } }
        var route = Set<Cell>(); for p in isl.paths { for c in p { route.insert(c) } }
        var best = 0
        for o in walk { var n = 0; for q in route where Game.inRange(3, o.c, o.r, q.c, q.r) { n += 1 }; best = max(best, n) }
        cover += Double(best) / Double(max(1, route.count)); coverN += 1
    } }
    print(String(format: "RANGE: one range-3 stone at its best spot covers %.0f%% of all route tiles on an island (30 islands)", 100 * cover / Double(coverN)))
    // 6. where to stand: at the mouth of a lane, or back from it
    func playPolicy(_ w: String, _ back: Int) -> Bool {
        let gm = Game(lex: lex, word: w)
        while gm.phase == .day {
            var n = 0
            while n < 6, let word = gm.lex.spellable(gm.rack).best {
                n += 1
                // stand `back` steps along the first lane's route, on any open tile beside it
                var placed = false
                for p in gm.island.paths { let i = min(p.count - 1, back + n - 1); let o = p[i]
                    for (a, b) in [(0, 0), (0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (-1, -1)] where gm.isOpen(o.c + a, o.r + b) {
                        if gm.place(word, o.c + a, o.r + b) == nil { placed = true; break }
                    }
                    if placed { break } }
                if !placed { break }
            }
            _ = gm.runNight()
        }
        return gm.phase == .won
    }
    for back in [0, 4, 10] {
        var wins = 0, n = 0
        for t in 2...5 { for w in byTier[t] { n += 1; if playPolicy(w, back) { wins += 1 } } }
        print("PLACEMENT: every stone", back, "steps in from the lane mouth wins", wins, "of", n, "(tiers II-V)")
    }
    // 6b. does spelling two shorter words a day, side by side, hold up against one long word?
    func playTwo(_ w: String, _ two: Bool) -> Bool {
        let gm = Game(lex: lex, word: w)
        func shortBest(_ r: [Character]) -> String? {
            var b: String? = nil
            for cand in lex.stoneWords where cand.count <= 4 && lex.kind(cand) != "N" {
                var pool = r
                var ok = true
                for ch in cand { if let i = pool.firstIndex(of: ch) { pool.remove(at: i) } else { ok = false; break } }
                if ok && (b.map({ wordPower(cand) > wordPower($0) }) ?? true) { b = cand }
            }
            return b
        }
        while gm.phase == .day {
            var n = 0
            while n < 4 {
                n += 1
                guard let word = two ? shortBest(gm.rack) : gm.lex.spellable(gm.rack).best else { break }
                // beside an existing stone if there is one (so lines and healing can happen), else on the first route
                var done = false
                for st in gm.stones.reversed() {
                    for (a, b) in fourWays where gm.isOpen(st.c + a, st.r + b) { if gm.place(word, st.c + a, st.r + b) == nil { done = true; break } }
                    if done { break }
                }
                if !done {
                    let o = gm.island.paths[0][min(4, gm.island.paths[0].count - 1)]
                    for (a, b) in [(0, 0), (0, 1), (0, -1), (1, 0), (-1, 0)] where gm.isOpen(o.c + a, o.r + b) {
                        if gm.place(word, o.c + a, o.r + b) == nil { done = true; break }
                    }
                }
                if !done { break }
            }
            _ = gm.runNight()
        }
        return gm.phase == .won
    }
    for two in [false, true] {
        var wins = 0, n = 0
        for t in 2...5 { for w in byTier[t] { n += 1; if playTwo(w, two) { wins += 1 } } }
        print(
            "WORD LENGTH:", two ? "only words of four letters or fewer, clustered" : "the strongest word each time, clustered", "wins", wins, "of", n,
            "(tiers II-V)"
        )
    }
    // 7. the cliff
    print("TEXT SIZES and other static facts are counted from the source separately")
}
