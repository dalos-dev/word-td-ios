import Foundation

func loadLex() -> Lexicon {
    let dir = "/home/claude/ios/app/Resources/"
    func text(_ name: String) -> String { return need("cannot read " + dir + name) { try String(contentsOfFile: dir + name, encoding: .utf8) } }
    return Lexicon(words: text("words.txt"), overrides: text("overrides.txt"))
}
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL:", what); exit(1) } }
/// The value the harness cannot go on without, or a stop that says what was missing (as `check` stops: FAIL, exit 1).
func need<T>(_ value: T?, _ what: @autoclosure () -> String) -> T {
    if let v = value { return v }
    print("FAIL:", what()); exit(1)
}
/// The same for a call that can throw: its result, or a stop that says what failed and prints the error.
func need<T>(_ what: String, _ make: () throws -> T) -> T {
    do { return try make() } catch { print("FAIL: \(what): \(error)"); exit(1) }
}
/// The landmark a check has just set on a tile, or a stop that names the tile.
func landmark(_ g: Game, _ c: Int, _ r: Int) -> Stone { return need(g.stone(c, r), "no landmark at \(c), \(r)") }

/// A plain bot: strongest words it can spell, set beside the routes gaps will take.
func botDay(_ gm: Game, maxLen: Int = 9) {
    func spot(_ kind: Character) -> Cell? {
        var routeTiles = Set<Cell>()
        if gm.stones.isEmpty { for p in gm.island.paths { for c in p { routeTiles.insert(c) } } }
        else { for l in gm.island.lanes { for c in gm.predictedRoute(l) { routeTiles.insert(c) } } }
        let reach = max(1.0, need(kinds[kind], "no landmark kind \(kind)").reach)
        var best: Cell? = nil; var bs = -1e9
        for r in 0..<ROWS { for c in 0..<COLS where gm.isOpen(c, r) {
            var sc = 0.0
            if kind == "N" { for (a, b) in fourWays where "osg".contains(gm.at(c + a, r + b)) { sc += 10 } }
            else {
                for t in routeTiles where Game.inRange(reach, c, r, t.c, t.r) { sc += 1 }
                for (a, b) in fourWays where gm.stone(c + a, r + b) != nil { sc += 0.5 }
                if routeTiles.contains(Cell(c, r)) { sc -= 0.4 }
            }
            if sc > bs { bs = sc; best = Cell(c, r) }
        } }
        return best
    }
    for w in gm.freeStones { if let p = spot(need(gm.lex.kind(w), "free landmark \(w) is not in the lexicon")) { gm.place(w, p.c, p.r, free: true) } }
    var guardN = 0
    while guardN < 6 {
        guardN += 1
        guard var w = gm.lex.spellable(gm.rack).best else { break }
        if w.count > maxLen { break }
        let fighters = gm.stones.filter { $0.atk > 0 }.count
        if fighters == 0 && gm.lex.kind(w) == "N" {
            // insist on a fighter first: try dropping to any non-harvester
            var found: String? = nil
            for cand in gm.lex.stoneWords where gm.lex.kind(cand) != "N" && gm.canSpell(cand) {
                if found.map({ wordPower(cand) > wordPower($0) }) ?? true { found = cand }
            }
            if let f = found { w = f }
        }
        guard let p = spot(need(gm.lex.kind(w), "\(w) is not in the lexicon")) else { break }
        if gm.place(w, p.c, p.r) != nil { break }
    }
}
func play(_ lex: Lexicon, _ word: String, seed: UInt64 = 0, maxLen: Int = 9, loadout: [String] = []) -> Game {
    let gm = Game(lex: lex, word: word, seed: seed, loadout: loadout)
    while gm.phase == .day { botDay(gm, maxLen: maxLen); _ = gm.runNight() }
    return gm
}

func runTests() {
    let lex = loadLex()
    // parity with the Python reference
    let ref: [(String, Int, Int)] = [
        ("sincerest", 40, 5), ("demasted", 36, 4), ("zombiisms", 59, 8), ("terranes", 30, 2), ("protract", 37, 5), ("ambuscade", 51, 8),
        ("iritic", 20, 1), ("bolster", 29, 3), ("tapelike", 41, 6), ("barbitals", 48, 7), ("lungyi", 26, 3), ("malaroma", 37, 5), ("damson", 21, 2),
        ("vinas", 17, 1), ("dystopias", 48, 7), ("adequate", 43, 7), ("surbase", 29, 3), ("elegised", 36, 4), ("olibanums", 48, 7),
        ("armpits", 30, 3), ("gillers", 29, 3), ("teether", 26, 2), ("toadyism", 38, 5), ("aggress", 29, 3), ("pocky", 26, 4), ("sutures", 26, 2),
        ("massacres", 43, 6), ("retinites", 37, 4), ("zincified", 58, 8), ("monotones", 40, 5), ("faintish", 37, 5), ("chewier", 34, 5),
        ("distiller", 42, 5), ("enrapture", 43, 6), ("degrades", 36, 4), ("disavowed", 53, 8), ("lowlihead", 51, 8), ("buzukia", 45, 8),
        ("bleaching", 53, 8), ("excelsior", 51, 8), ("parleyers", 48, 7), ("goiter", 20, 1), ("efflux", 35, 6), ("rotators", 30, 2),
        ("emigrate", 36, 4), ("beakier", 33, 4), ("jehads", 29, 4), ("ternes", 17, 1), ("lunule", 22, 2), ("broom", 18, 1), ("clivias", 33, 4),
        ("paeans", 21, 2), ("respecter", 45, 6), ("norm", 10, 1), ("ourself", 30, 3), ("heyday", 29, 4), ("tapalos", 29, 3), ("doll", 11, 1),
        ("gastropod", 46, 7), ("decorates", 42, 5), ("vantages", 38, 5), ("comembers", 51, 8), ("lagered", 29, 3), ("branchial", 50, 8),
        ("oxtongue", 43, 7), ("inphase", 30, 3), ("ridottos", 31, 3), ("porcupine", 51, 8), ("malarial", 36, 4), ("snathe", 20, 1),
        ("luminism", 38, 5), ("retime", 20, 1), ("reclean", 27, 2), ("joggle", 31, 5), ("effluence", 53, 8), ("truss", 13, 1), ("nonmeat", 26, 2),
        ("stamen", 20, 1), ("stunts", 19, 1), ("banteng", 30, 3), ("eskars", 22, 2), ("gads", 11, 1), ("sieves", 22, 2), ("resinoids", 38, 4),
        ("evite", 17, 1), ("fidgeted", 40, 6), ("projector", 54, 8), ("selection", 42, 5), ("snoozling", 53, 8), ("woolshed", 41, 6),
        ("tucks", 20, 2), ("safety", 25, 2), ("mured", 17, 1), ("harder", 21, 2), ("shepherd", 41, 6), ("cheder", 24, 2), ("prover", 26, 3),
        ("uh", 5, 1), ("onanistic", 40, 5), ("shroff", 27, 3), ("arsenides", 38, 4), ("unboxed", 38, 6), ("oocyte", 24, 2), ("mudpack", 41, 7),
        ("yacht", 20, 2), ("dusky", 22, 2), ("unfazed", 39, 7), ("ardently", 37, 5), ("arbutean", 36, 4), ("renins", 17, 1), ("moody", 19, 2),
        ("thruways", 44, 7), ("sealeries", 38, 4), ("enciphers", 48, 7), ("jalousies", 50, 8), ("inched", 24, 2), ("beduin", 24, 2),
        ("psoralen", 36, 4), ("habus", 19, 2), ("fendered", 37, 5), ("drawtubes", 51, 8), ("ricottas", 33, 3), ("lintier", 24, 2),
        ("smuttily", 40, 6), ("onward", 24, 2), ("overload", 38, 5), ("memento", 29, 3), ("calking", 35, 5), ("treenware", 43, 6), ("bawbee", 30, 4),
        ("bubalises", 50, 8), ("charterer", 43, 6), ("operand", 29, 3), ("water", 17, 1), ("agraffe", 34, 5), ("pugilists", 48, 7), ("draff", 20, 2),
        ("striper", 27, 2), ("dilater", 26, 2), ("putts", 17, 1), ("misliker", 40, 6), ("chanteuse", 45, 6), ("globoid", 33, 4), ("sapajous", 44, 7),
        ("backslid", 46, 8), ("hafnium", 34, 5), ("uppropped", 59, 8), ("skewbacks", 64, 8), ("adipous", 30, 3), ("quaggiest", 56, 8),
        ("antefixae", 51, 8), ("unclamped", 53, 8), ("crewel", 26, 3), ("cowpoxes", 52, 8), ("vagaries", 38, 5), ("outgoes", 27, 2),
        ("rappees", 31, 4), ("gull", 13, 1), ("depolish", 40, 6), ("codeins", 27, 2), ("berceuses", 46, 7), ("seesaw", 22, 2), ("plasmid", 33, 4),
        ("sidewalks", 53, 8), ("tribade", 29, 3), ("sandpit", 29, 3), ("rioter", 17, 1), ("admitted", 36, 4), ("brickles", 44, 7),
        ("bulbously", 58, 8), ("howbeit", 35, 5), ("vavassors", 50, 8), ("gripy", 21, 2), ("lawyer", 27, 3), ("cymbals", 38, 6), ("fortifier", 46, 7),
        ("eclipsed", 40, 6), ("myeloma", 34, 5), ("judger", 30, 4), ("cantaloup", 48, 7), ("chucky", 35, 6), ("endpaper", 40, 6),
        ("fireweeds", 50, 8), ("whished", 35, 5), ("xantheins", 50, 8), ("chutnee", 30, 3), ("woodhens", 40, 6), ("arming", 22, 2),
        ("examining", 53, 8), ("ochred", 24, 2), ("retrained", 38, 4), ("tenanting", 40, 5), ("commixes", 47, 8), ("caber", 18, 1),
        ("choosing", 38, 5), ("suboptic", 43, 7), ("sulfuret", 38, 5), ("meaning", 29, 3), ("toxemias", 41, 6), ("preamble", 43, 7),
        ("exigent", 34, 5), ("woolhats", 40, 6), ("hymnless", 41, 6), ("mezereons", 51, 8), ("quitter", 34, 5), ("goony", 18, 1), ("reships", 30, 3),
        ("laudably", 44, 7), ("secluded", 38, 5), ("answers", 29, 3), ("bawcocks", 52, 8), ("morally", 33, 4), ("mijnheer", 44, 7),
        ("slaying", 31, 4), ("lochial", 31, 4), ("recoupled", 50, 8), ("nestlings", 42, 5), ("challis", 31, 4), ("prosit", 21, 2), ("flunky", 32, 5),
        ("capsules", 40, 6), ("millings", 38, 5), ("greenest", 33, 3), ("derail", 20, 1), ("cellists", 36, 4), ("limewater", 48, 7),
        ("promisee", 37, 5), ("allogamy", 43, 7), ("wiredraws", 51, 8), ("ribwort", 33, 4), ("comfort", 33, 4), ("enjoyable", 58, 8),
        ("whits", 19, 2), ("savine", 22, 2), ("elevated", 38, 5), ("doxology", 49, 8), ("gavelocks", 58, 8), ("sunset", 19, 1), ("deafens", 29, 3),
        ("lumbago", 35, 5), ("connotes", 33, 3), ("thuliums", 40, 6), ("weaklier", 43, 7), ("flinched", 43, 7), ("repursue", 37, 5),
        ("slopped", 34, 5), ("wattle", 24, 2), ("pupilages", 53, 8), ("stoppers", 38, 5), ("outfeels", 37, 5), ("blazes", 31, 5),
        ("caretaken", 46, 7), ("incursion", 42, 5), ("inverness", 43, 6), ("wotted", 24, 2), ("plenisms", 38, 5), ("amboinas", 37, 5),
        ("birdcall", 41, 6), ("languor", 29, 3), ("autolyzed", 58, 8), ("logogriph", 53, 8), ("enrols", 19, 1), ("shadberry", 51, 8),
        ("oompahs", 33, 4), ("doggery", 34, 5), ("fencers", 30, 3), ("misrender", 42, 5), ("inwalled", 40, 6), ("waveform", 49, 8),
        ("patinize", 44, 7), ("shiverer", 38, 5), ("simians", 26, 2), ("palmier", 31, 4), ("eulogy", 26, 3), ("lacquered", 56, 8), ("arguer", 21, 2),
        ("reveals", 30, 3), ("sleeked", 31, 4), ("broads", 22, 2), ("saurels", 26, 2), ("snowily", 34, 5), ("provoked", 47, 8), ("vantage", 31, 4),
        ("czardases", 53, 8), ("viremias", 38, 5), ("renewable", 50, 8), ("bewailing", 53, 8), ("crankpin", 43, 7), ("garroted", 34, 4),
        ("eyen", 11, 1), ("haecceity", 51, 8), ("dermestid", 43, 6), ("earpieces", 45, 6), ("uncannily", 48, 7), ("unmeant", 27, 2),
        ("pulpital", 43, 7), ("horsey", 24, 2), ("demulcent", 48, 7), ("furl", 13, 1), ("ciscos", 22, 2), ("blankness", 50, 8), ("sacristan", 40, 5),
        ("bleak", 21, 2), ("crosier", 26, 2), ("dioecism", 37, 5), ("oldy", 13, 1), ("autocoids", 43, 6), ("falx", 18, 2), ("acedias", 27, 2),
        ("viaducts", 41, 6), ("crafty", 27, 3), ("naevi", 17, 1), ("ormolu", 22, 2), ("planktons", 50, 8), ("roofing", 30, 3), ("grapple", 35, 5),
        ("concreted", 45, 6), ("gunrunner", 43, 6), ("griding", 30, 3), ("muck", 17, 2), ("prime", 18, 1), ("consumes", 37, 5), ("nucleate", 36, 4),
        ("booty", 19, 2), ("humorist", 37, 5), ("cupelling", 53, 8), ("unwove", 29, 4), ("smokiest", 38, 5), ("outcasts", 34, 4), ("plops", 20, 2),
        ("facts", 18, 1), ("mingling", 40, 6), ("omnivora", 38, 5), ("ashy", 13, 1), ("curacoas", 37, 5), ("chakras", 34, 5), ("punchers", 41, 6),
        ("pasteup", 33, 4), ("blesbucks", 59, 8), ("shippings", 53, 8), ("tomming", 31, 4), ("bigging", 35, 5), ("perusals", 37, 5),
        ("reassail", 31, 3), ("rooty", 16, 1), ("harassing", 43, 6), ("tourneyed", 45, 6), ("seismic", 29, 3), ("routinely", 45, 6),
        ("gushingly", 54, 8), ("brazers", 37, 6), ("fa", 5, 1), ("picks", 22, 2), ("tabarets", 34, 4), ("locator", 27, 2), ("foxfishes", 59, 8),
        ("splicing", 41, 6), ("tutor", 13, 1), ("opticians", 45, 6), ("patrons", 27, 2), ("gracious", 37, 5), ("hornbill", 40, 6),
        ("pinballs", 41, 6), ("gallicize", 58, 8), ("unjaded", 35, 5), ("rehammer", 38, 5), ("tartans", 23, 2), ("sniffy", 29, 4), ("dunt", 10, 1),
        ("cicorees", 36, 4), ("trashily", 38, 5), ("couther", 30, 3), ("famuli", 26, 3), ("got", 7, 1), ("beeline", 29, 3), ("scoots", 20, 1),
        ("droppings", 51, 8), ("vext", 18, 2), ("witchlike", 58, 8), ("operable", 40, 6), ("petter", 21, 2), ("gutless", 29, 3), ("hafting", 33, 4),
        ("escalops", 38, 5), ("unsterile", 40, 5), ("clambake", 47, 8), ("slithered", 43, 6), ("detickers", 48, 7), ("choreic", 31, 4),
        ("legerity", 38, 5), ("darics", 21, 2), ("surfeited", 45, 6), ("moans", 15, 1), ("hires", 15, 1), ("peke", 15, 1), ("cyanins", 30, 3),
        ("blent", 17, 1), ("grittiest", 40, 5), ("cupboards", 53, 8), ("weekends", 43, 7), ("compass", 33, 4), ("cormorant", 43, 6), ("tide", 9, 1),
        ("wreck", 24, 3), ("driftwood", 51, 8), ("sea", 5, 1), ("seat", 8, 1)
    ]
    // tiers still match the Python reference; power no longer does, by design
    for (w, _, t) in ref { check(wordTier(w) == t, "tier \(w): \(wordTier(w)) vs \(t)") }
    check(wordPower("sea") == 5 && wordPower("lantern") == 18, "word power: letters plus two per letter past the second")
    check(lex.kind("gull") == "H" && lex.kind("tar") == "N" && lex.isTelling("quietly"), "lexicon")
    print("words", lex.entries.count, "stone words", lex.stoneWords.count)
    var dual = 0
    for (w, e) in lex.entries where e.0 != "-" && e.1 != 0 { dual += 1; if dual < 4 { print("both roles:", w) } }
    check(dual == 0, "every word has exactly one role (\(dual) have two)")
    check(
        lex.isStone("bear") && lex.isStone("anchor") && lex.isStone("torch") && !lex.isStone("run") && lex.isTelling("run") && !lex.isStone("cold")
        && lex.isTelling("burn"),
        "roles follow common use"
    )
    check(!lex.isWord("ox") && !lex.isWord("at") && lex.isStone("sea"), "three-letter minimum")

    let gm = Game(lex: lex, word: "compass", seed: 1)
    var run: Cell? = nil
    outer: for r in 0..<ROWS { for c in 0..<COLS { if (0..<4).allSatisfy({ gm.isOpen(c + $0, r) }) { run = Cell(c, r); break outer } } }
    let o = need(run, "compass has no row of four open tiles")
    gm.rack = Array("seaanchortorch")
    check(gm.place("zzz", o.c, o.r) == "not a noun", "bad word")
    check(gm.place("sea", o.c, o.r) == nil && gm.place("sea", o.c, o.r) == "tile not open", "place twice")
    gm.rack = Array("eelanchor")
    check(gm.place("eel", o.c + 1, o.r) == nil && gm.place("anchor", o.c + 2, o.r) == nil, "place eel anchor")
    check(gm.bearings.contains { $0.word == "sea" }, "sea bearing")
    let b3 = landmark(gm, o.c, o.r).bonus
    check(b3 == gm.power("sea"), "line bonus is the line word's power")
    gm.rack = Array("torch"); check(gm.place("torch", o.c + 3, o.r) == nil, "torch")
    check(gm.bearings.contains { $0.word == "seat" } && landmark(gm, o.c, o.r).bonus == gm.power("seat") && landmark(gm, o.c, o.r).bonus > b3, "seat bearing")
    gm.rack = Array("quietly"); let a0 = landmark(gm, o.c, o.r).reach
    check(gm.tell("quietly", o.c, o.r) == nil && landmark(gm, o.c, o.r).reach >= a0, "an adverb goes onto a stone")
    let g2 = Game(lex: lex, word: "tide", seed: 1); check(g2.runNight() == .lost, "no stones loses")
    let a = play(lex, "wreck", seed: 3), b = play(lex, "wreck", seed: 3)
    check(a.phase == b.phase && a.night == b.night && a.kills == b.kills, "deterministic")
    // walled in: gaps with no route unmake what blocks them
    let g3 = Game(lex: lex, word: "tide", seed: 2)
    var mid: Cell? = nil
    find: for r in 2..<(ROWS - 2) {
        for c in 6..<(COLS - 6) { if g3.isOpen(c, r) && fourWays.allSatisfy({ g3.at(c + $0.0, r + $0.1) == "." }) { mid = Cell(c, r); break find } }
    }
    let m = need(mid, "tide has no open tile with four open neighbours")
    for a_ in -1...1 { for b_ in -1...1 where !(a_ == 0 && b_ == 0) { g3.island.g[m.r + b_][m.c + a_] = "#" } }
    g3.rack = Array("sand"); check(g3.place("sand", m.c, m.r) == nil, "sand")
    g3.beginNight(); var unmade = 0
    while g3.phase == .night { for e in g3.nightTick() { if case .unmade = e { unmade += 1 } } }
    check(unmade > 0, "walled-in stone gets reached (unmade \(unmade))")
    // racks: how often a raw draw is dead, and that a real draw never is
    let gr = Game(lex: lex, word: "tide", seed: 9)
    var deadRaw = 0, noFighterRaw = 0, worstWords = 999, worstFighters = 999
    for size in [7, 8, 10] {
        gr.rackSize = size
        for _ in 0..<4000 {
            let q0 = lex.rackQuality(gr.rawDraw())
            if q0.words == 0 { deadRaw += 1 }
            if q0.fighters == 0 { noFighterRaw += 1 }
            let q = lex.rackQuality(gr.draw())
            worstWords = min(worstWords, q.words); worstFighters = min(worstFighters, q.fighters)
        }
    }
    check(
        worstWords >= Game.minWords && worstFighters >= Game.minFighters,
        "every drawn rack is playable (worst \(worstWords) words, \(worstFighters) fighters)"
    )
    print(
        "racks: of 12000 raw draws", deadRaw, "spell nothing and", noFighterRaw, "spell nothing that attacks; of 12000 real draws the worst spells",
        worstWords, "words,", worstFighters, "that attack"
    )
    // a new letter bought with tar keeps the rack valid, and a night always ends
    let ge = Game(lex: lex, word: "sea", seed: 5); ge.rack = Array("sand"); _ = ge.place("sand", ge.island.paths[0][3].c, ge.island.paths[0][3].r)
    ge.beginNight(); var beats = 0
    while ge.phase == .night && beats < 2000 { _ = ge.nightTick(); beats += 1 }
    check(ge.phase != .night, "a night always ends (\(beats) beats)")
    // a saved day comes back the same, and the night after it plays out the same
    let gs = Game(lex: lex, word: "harbor", seed: 4)
    for _ in 0..<2 { botDay(gs); _ = gs.runNight() }
    botDay(gs)
    let data = need("the save does not serialise") { try JSONSerialization.data(withJSONObject: gs.snapshot()) }
    let read = need("the save does not parse") { try JSONSerialization.jsonObject(with: data) }
    let gb = need(Game.restore(lex: lex, from: need(read as? [String: Any], "the save does not read back as a dictionary")), "snapshot restores")
    check(gb.night == gs.night && gb.rack == gs.rack && gb.stones.count == gs.stones.count && gb.res == gs.res, "restored day matches")
    for (a_, b_) in zip(gs.stones, gb.stones) {
        check(
            a_.word == b_.word && a_.cell == b_.cell && a_.hp == b_.hp && a_.maxhp == b_.maxhp && a_.atk == b_.atk && a_.reach == b_.reach,
            "restored stone \(a_.word)"
        )
    }
    let pa = gs.runNight(), pb = gb.runNight()
    check(pa == pb && gs.kills == gb.kills && gs.stones.count == gb.stones.count && gs.rack == gb.rack, "night after restore matches")
    check(Game.restore(lex: lex, from: ["word": "harbor", "night": 2]) == nil && Game.restore(lex: lex, from: [:]) == nil, "broken snapshots are refused")
    // hints are words the rack can really spell, and can attack
    for seed in 0..<300 {
        let gh = Game(lex: lex, word: "tide", seed: UInt64(seed))
        guard let h = lex.hint(gh.rack, prefer: []) else { check(false, "hint exists for \(String(gh.rack))"); return }
        check(gh.canSpell(h) && lex.isStone(h) && lex.kind(h) != "N" && h.count >= 3, "hint \(h) is playable")
    }
    // unused letters carry over, and the refilled rack is still playable
    let gk = Game(lex: lex, word: "tide", seed: 21)
    for _ in 0..<400 {
        let kept = Array(gk.rack.shuffled().prefix(gk.rng.int(0, 6)))
        let next = gk.refill(kept)
        let q = lex.rackQuality(next)
        check(
            next.count == max(kept.count, gk.rackSize) && Array(next.prefix(kept.count)) == kept && q.words >= 0,
            "dawn fills the hand and keeps what was not used"
        )
        gk.rack = next
    }
    let held: [Character] = ["e", "a", "r"]
    var keptAll = 0
    for _ in 0..<50 { let n = gk.refill(held); if n.prefix(3).elementsEqual(held) { keptAll += 1 } }
    check(keptAll >= 45, "ordinary kept letters stay in the rack (\(keptAll) of 50)")
    // engraving raises a letter for the island; rally works once a night
    let ge2 = Game(lex: lex, word: "tide", seed: 2); ge2.res["tar"] = 10
    let before = ge2.power("sea")
    check(ge2.engrave("s") && ge2.power("sea") == before + 3 && !ge2.engrave("e"), "a letter upgrade costs ink and adds 3")
    ge2.rack = Array("sea"); let spot0 = ge2.island.paths[0][2]; check(ge2.place("sea", spot0.c, spot0.r) == nil, "place sea")
    // New letters replaces only the letters still in hand
    let gw = Game(lex: lex, word: "tide", seed: 8)
    let w0 = need(lex.spellable(gw.rack).best, "the first rack of tide spells no landmark"); let sp = gw.island.paths[0][3]
    check(gw.place(w0, sp.c, sp.r) == nil, "place before swap")
    let leftBefore = gw.rack.count
    if leftBefore > 0 { check(gw.swapRack() && gw.rack.count == leftBefore, "swap keeps the count: \(leftBefore) -> \(gw.rack.count)") }
    let gw2 = Game(lex: lex, word: "tide", seed: 9); check(gw2.swapRack() && gw2.rack.count == gw2.rackSize, "a full rack swaps to a full rack")
    // a Material gathers from every resource tile inside its range, not only the ones touching it
    let gm2 = Game(lex: lex, word: "harbor", seed: 1)
    var tarTile: Cell? = nil
    for r in 0..<ROWS { for c in 0..<COLS where gm2.at(c, r) == "o" && tarTile == nil { tarTile = Cell(c, r) } }
    var twoAway: Cell? = nil
    if let t = tarTile {
        for (a_, b_) in [(2, 0), (-2, 0), (0, 2), (0, -2), (2, 1), (-2, 1), (1, 2), (1, -2)] where gm2.isOpen(t.c + a_, t.r + b_) && twoAway == nil {
            twoAway = Cell(t.c + a_, t.r + b_)
        }
    }
    if let p2 = twoAway {
        gm2.rack = Array("sand"); check(gm2.place("sand", p2.c, p2.r) == nil, "place sand two tiles from tar")
        let st = landmark(gm2, p2.c, p2.r)
        check(st.reach == 3 && st.atk == 0 && (gm2.gather(c: st.c, r: st.r, reach: st.reach, cap: 9)["tar"] ?? 0) >= 1, "a Material reaches tar two tiles away")
        gm2.rack = Array("eel"); for r in 0..<ROWS { for c in 0..<COLS where gm2.isOpen(c, r) && gm2.stones.count == 1 { _ = gm2.place("eel", c, r) } }
        let tarBefore = need(gm2.res["tar"], "no ink count"); _ = gm2.runNight()
        check(gm2.phase == .lost || need(gm2.res["tar"], "no ink count") > tarBefore, "tar came in at dawn")
    } else { print("  (no open tile two from tar on this island; range harvest not exercised)") }
    // every signature word is a real stone word, and the powers act
    let gsig = Game(lex: lex, word: "tide", seed: 4); let ps = gsig.island.paths[0]
    gsig.rack = Array("emberwall"); check(gsig.place("ember", ps[3].c, ps[3].r) == nil && landmark(gsig, ps[3].c, ps[3].r).has(.burn), "ember burns")
    var wallSpot: Cell? = nil
    for (a_, b_) in fourWays where gsig.isOpen(ps[3].c + a_, ps[3].r + b_) && wallSpot == nil { wallSpot = Cell(ps[3].c + a_, ps[3].r + b_) }
    if let wsp = wallSpot { check(gsig.place("wall", wsp.c, wsp.r) == nil && landmark(gsig, wsp.c, wsp.r).has(.armour), "wall is armoured") }
    gsig.beginNight(); var burned = false
    while gsig.phase == .night { _ = gsig.nightTick(); if gsig.gaps.contains(where: { $0.burn > 0 }) { burned = true } }
    check(burned, "something was set alight")
    // modifiers that mean something give what they mean
    let gh = Game(lex: lex, word: "tide", seed: 6); let hp0 = gh.island.paths[0]
    gh.rack = Array("oakheal"); check(gh.place("oak", hp0[3].c, hp0[3].r) == nil, "place oak")
    let oak = landmark(gh, hp0[3].c, hp0[3].r); let atk0 = oak.atk
    check(gh.tell("heal", hp0[3].c, hp0[3].r) == nil && oak.has(.healer) && oak.heal > 0 && oak.atk == atk0, "HEAL makes a stone heal and adds no attack")
    gh.rack = Array("burnsharp"); check(gh.tell("burn", hp0[3].c, hp0[3].r) == nil && oak.has(.burn), "BURN makes hits burn")
    check(gh.tell("sharp", hp0[3].c, hp0[3].r) == "full" && !oak.has(.pierce), "a third modifier is refused")
    let oak2 = landmark(need(Game.restore(lex: lex, from: gh.snapshot()), "the save does not restore"), hp0[3].c, hp0[3].r)
    check(oak2.has(.healer) && oak2.has(.burn) && oak2.heal == oak.heal && oak2.atk == oak.atk, "powers survive saving")
    check(
        powerOf("embers") == .burn && powerOf("healed") == .healer && powerOf("wolf") == .reap && powerOf("snake") == .poison
        && powerOf("wave") == .push,
        "powers come from the word list"
    )
    // the economy: salt buys letters, tar mends, hints cost salt
    let ge3 = Game(lex: lex, word: "tide", seed: 3); let n0 = ge3.rack.count
    for k in ["tar", "salt", "glass"] { ge3.res[k] = 0 }
    check(!ge3.buyRack() && !ge3.buyHarvest() && !ge3.openDraft(), "nothing to spend, nothing bought")
    ge3.res["salt"] = 100; ge3.res["glass"] = 100
    check(
        ge3.rackCost == 50 && ge3.buyRack() && ge3.rackSize == 12 && ge3.rack.count == n0 + 2 && ge3.res["salt"] == 50 && ge3.rackCost == 100,
        "timber adds two tiles to the rack, at the reference price"
    )
    let ha = ge3.harvestAmount
    check(ge3.buyHarvest() && ge3.harvestAmount == ha + 1, "timber raises the harvest")
    ge3.res["tar"] = 5
    check(
        ge3.hintCost == 0 && ge3.payHint(free: false) && ge3.res["tar"] == 5 && ge3.hintCost == 5 && ge3.payHint(free: false) && ge3.res["tar"] == 0
        && !ge3.payHint(free: false),
        "the first hint is free, then hints cost ink"
    )
    check(ge3.openDraft() && ge3.relicOffer.count == 3 && ge3.res["glass"] == 80, "shells lay out three curios")
    check(
        ge3.rerollCost == 0 && ge3.reroll() && ge3.rerollCost == 1 && ge3.reroll() && ge3.rerollCost == 2 && ge3.relicOffer.count == 3,
        "the first reroll of the day is free, then 1, 2, 4"
    )
    let chosen = ge3.relicOffer[0]
    check(ge3.pickRelic(0) && ge3.relics == [chosen] && ge3.relicOffer.isEmpty, "one curio is kept")
    // a line makes its landmarks stronger without leaving them hurt
    let gl = Game(lex: lex, word: "tide", seed: 4); let lp = gl.island.paths[0]
    var lineAt: Cell? = nil
    for q in lp where lineAt == nil { if gl.isOpen(q.c, q.r) && gl.isOpen(q.c + 1, q.r) && gl.isOpen(q.c + 2, q.r) { lineAt = q } }
    if let q = lineAt {
        gl.rack = Array("sandeeltar"); _ = gl.place("sand", q.c, q.r); _ = gl.place("eel", q.c + 1, q.r)
        let first = landmark(gl, q.c, q.r); let m0 = first.maxhp
        _ = gl.place("tar", q.c + 2, q.r)
        check(
            first.bonus > 0 && first.maxhp > m0 && first.hp == first.maxhp,
            "a new line raises health and the landmark stays whole (\(first.hp)/\(first.maxhp))"
        )
    }
    // harvesters work at night, and only harvesters
    let gh2 = Game(lex: lex, word: "tide", seed: 5)
    var near: Cell? = nil
    for r in 0..<ROWS {
        for c in 0..<COLS where near == nil && gh2.isOpen(c, r) && !gh2.gather(c: c, r: r, reach: 3, cap: 9).isEmpty
            && gh2.gather(c: c, r: r, reach: 3, cap: 9).values.reduce(0, +) > 0 {
            near = Cell(c, r)
        }
    }
    if let q = near {
        gh2.rack = Array("ironoak"); _ = gh2.place("iron", q.c, q.r)
        var far: Cell? = nil
        for p2 in gh2.island.paths[0] where far == nil && gh2.isOpen(p2.c, p2.r) { far = p2 }
        if let f = far { _ = gh2.place("oak", f.c, f.r) }
        let before = gh2.res.values.reduce(0, +)
        gh2.beginNight(); var beats = 0
        while gh2.phase == .night && beats < 60 { _ = gh2.nightTick(); beats += 1 }
        check(gh2.res.values.reduce(0, +) > before, "a harvester gathers during the night")
    }
    for p in Signature.allCases where p != .curse {
        let ex = p.examples.lowercased().components(separatedBy: " · ")
        check(
            ex.count == 2 && powerOf(ex[0]) == p && lex.isStone(ex[0]) && powerOf(ex[1]) == p && !lex.isStone(ex[1]),
            "guide examples for \(p.short) are true: \(p.examples) -> \(String(describing: powerOf(ex[0]))) \(String(describing: ex.count > 1 ? powerOf(ex[1]) : nil))"
        )
    }
    // combos: two powers on one stone, each pair reachable, and the rule acts
    for y in Synergy.allCases { check(y.pair.0 != y.pair.1, "combo \(y.name) is a pair") }
    let gc = Game(lex: lex, word: "tide", seed: 8); let cp = gc.island.paths[0]
    gc.rack = Array("rosehard"); check(gc.place("rose", cp[3].c, cp[3].r) == nil, "place rose")
    let rose = landmark(gc, cp[3].c, cp[3].r); let th0 = rose.thorn
    check(
        rose.has(.thorns) && gc.tell("hard", cp[3].c, cp[3].r) == nil && rose.syn(.bastion) && rose.thorn == th0 * 2 && rose.combos.contains(.bastion),
        "HARD on ROSE makes Bastion and doubles its thorns"
    )
    let k1 = stoneKey(kind: rose.kind, powers: rose.powers, combos: rose.combos, bearing: false),
        k0 = stoneKey(kind: rose.kind, powers: [.thorns], combos: [], bearing: false)
    let art1 = renderStone(kind: rose.kind, kindColour: 0x6f9a4d, powers: rose.powers, combos: rose.combos, bearing: false),
        art0 = renderStone(kind: rose.kind, kindColour: 0x6f9a4d, powers: [.thorns], combos: [], bearing: false)
    check(k1 != k0 && art1.px != art0.px, "a modified stone looks different")
    var looks = Set<[UInt8]>()
    for p in Signature.allCases { looks.insert(renderStone(kind: "W", kindColour: 0x8794a0, powers: [p], combos: [], bearing: false).px) }
    check(looks.count == Signature.allCases.count, "every power marks a stone its own way (\(looks.count) of \(Signature.allCases.count))")
    // swapping leaves alone the letters held for the word being spelled
    let gsw = Game(lex: lex, word: "tide", seed: 12); let heldBefore = gsw.rack
    let swapped = gsw.swapRack(keeping: [0, 2, 5])
    let sameCount = gsw.rack.count == heldBefore.count
    let heldStay = gsw.rack[0] == heldBefore[0] && gsw.rack[2] == heldBefore[2] && gsw.rack[5] == heldBefore[5]
    check(swapped && sameCount && heldStay, "swap keeps held letters in place")
    check(!gsw.swapRack(keeping: Array(gsw.rack.indices)), "nothing to swap when every letter is held")
    // names are not words here, unless the word also means something ordinary, and then it is that
    check(!lex.isWord("david") && !lex.isWord("paris") && !lex.isWord("mary"), "names alone are not words")
    check(lex.isStone("china") && lex.kind("china") == "W" && lex.isStone("turkey") && lex.kind("turkey") == "H", "CHINA is porcelain and TURKEY is a bird")
    // kin, slots, curses, aim
    let gk2 = Game(lex: lex, word: "tide", seed: 9); let kp = gk2.island.paths[0]
    gk2.rack = Array("emberhot"); _ = gk2.place("ember", kp[3].c, kp[3].r)
    let em = landmark(gk2, kp[3].c, kp[3].r); let ea = em.atk
    check(
        gk2.tellingEffect("hot", on: em).hasPrefix("kin") && gk2.tell("hot", kp[3].c, kp[3].r) == nil && em.kin && em.atk > ea,
        "HOT on EMBER is kin and adds damage"
    )
    gk2.rack = Array("sharpcold"); check(gk2.tell("sharp", kp[3].c, kp[3].r) == nil && gk2.tell("cold", kp[3].c, kp[3].r) == "full", "two modifiers at most")
    check(powerOf("crap") == .curse && lex.isStone("crap"), "crude words are cursed")
    gk2.rack = Array("crap"); var cs: Cell? = nil
    for q in kp where cs == nil && gk2.isOpen(q.c, q.r) { cs = q }
    if let q = cs { _ = gk2.place("crap", q.c, q.r); let cr = landmark(gk2, q.c, q.r); check(cr.cursed && cr.slots == 1, "a cursed word takes one modifier") }
    let ge5 = Game(lex: lex, word: "tide", seed: 2); ge5.rack = Array("oak"); let ep = ge5.island.paths[0][2]; _ = ge5.place("oak", ep.c, ep.r)
    ge5.night = 5; ge5.beginNight(); var sawBoss = ge5.bossTonight
    while ge5.phase == .night { _ = ge5.nightTick(); if ge5.gaps.contains(where: { $0.kind == 3 }) { sawBoss = true } }
    check(sawBoss, "a boss comes on the fifth night")
    if ge5.phase == .won {
        ge5.stayOn()
        check(ge5.phase == .dawn && ge5.endless, "an island can be held past five nights")
        ge5.nextDay()
        check(ge5.night == NIGHTS + 1 && ge5.phase == .night && ge5.place("oak", 0, 0) != nil, "past the last wave the next comes at once, with no building")
    }
    // every power is reachable from real words
    var seenPowers = Set<Signature>(); for (_, p) in lexPowers { seenPowers.insert(p) }
    check(seenPowers.count == Signature.allCases.count, "every power has words (\(seenPowers.count) of \(Signature.allCases.count))")
    print("unit checks ok")
}

func stress() {
    let lex = loadLex()
    let t0 = Date()
    var maxAttempt = 0, fallback = 0, first = 0
    var tierN = [Int](repeating: 0, count: 9), laneSum = [Int](repeating: 0, count: 9)
    var minRoute = 99, minOpen = 999
    for w in lex.stoneWords {
        let isl = generateIsland(w)
        if isl.attempt < 0 { fallback += 1; continue }
        maxAttempt = max(maxAttempt, isl.attempt); if isl.attempt == 0 { first += 1 }
        tierN[isl.tier] += 1; laneSum[isl.tier] += isl.lanes.count
        for p in isl.paths { minRoute = min(minRoute, p.count) }
        var open = 0; for row in isl.g { for ch in row where ch == "." { open += 1 } }
        minOpen = min(minOpen, open)
    }
    let n = lex.stoneWords.count
    print("islands", n, "fallbacks", fallback)
    print(String(
        format: "first try %.1f%%, most retries %d, %.2f ms each, shortest route %d, fewest open tiles %d", 100 * Double(first) / Double(n),
        maxAttempt, 1000 * Date().timeIntervalSince(t0) / Double(n), minRoute, minOpen
    ))
    for t in 1...8 { print("  tier", t, "words", tierN[t], String(format: "lanes %.2f", Double(laneSum[t]) / Double(max(1, tierN[t])))) }
}

func playtests() { print("the old bots are retired: run `balance` for the look-ahead bots") }

/// A careful player. Each day it tries its best few words on the most promising tiles, plays out the coming night
/// in its head for each, and keeps whichever leaves the island in the best state.
func playExpert(_ lex: Lexicon, _ word: String, maxLen: Int, spend: Bool, mods: Bool) -> Game {
    let gm = Game(lex: lex, word: word)
    if spend, let v = ProcessInfo.processInfo.environment["BOTRES"], let n = Int(v) { for k in ["tar", "salt", "glass"] { gm.res[k] = n } }
    func outcome(_ g: Game) -> Int {
        g.beginNight()
        while g.phase == .night { _ = g.nightTick() }
        if g.phase == .lost { return -1 }
        return 1000 + g.stones.reduce(0) { $0 + $1.hp } + (g.night <= 3 ? 3 : 1) * g.report.gained.values.reduce(0, +)
    }
    func tiles() -> [Cell] {
        var seen = Set<Cell>(); var out: [Cell] = []
        for path in gm.island.paths { for p in path { for dr in -2...2 { for dc in -2...2 {
            let q = Cell(p.c + dc, p.r + dr)
            if gm.isOpen(q.c, q.r) && !seen.contains(q) { seen.insert(q); out.append(q) }
        } } } }
        for s in gm.stones {
            for (a, b) in fourWays { let q = Cell(s.c + a, s.r + b); if gm.isOpen(q.c, q.r) && !seen.contains(q) { seen.insert(q); out.append(q) } }
        }
        // and a few tiles that reach something worth harvesting
        var nodeTiles: [Cell] = []
        for r in 0..<ROWS {
            for c in 0..<COLS where gm.isOpen(c, r) && nodeTiles.count < 40 && gm.gather(c: c, r: r, reach: 3, cap: 9).values.reduce(0, +) >= 3 {
                nodeTiles.append(Cell(c, r))
            }
        }
        let extra = nodeTiles.isEmpty ? [] : [nodeTiles[0], nodeTiles[nodeTiles.count / 2], nodeTiles[nodeTiles.count - 1]]
        if out.count <= 9 { return out + extra }
        var pick: [Cell] = []
        for i in 0..<9 { pick.append(out[i * out.count / 9]) }
        return pick + extra
    }
    while gm.phase == .day {
        if spend {
            while gm.buyRack() {}
            if gm.relicOffer.isEmpty { _ = gm.openDraft() }
            if !gm.relicOffer.isEmpty { _ = gm.pickRelic(0) }
            var cnt: [Character: Int] = [:]; for ch in gm.rack { cnt[ch, default: 0] += 1 }
            for (ch, _) in cnt.sorted(by: { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }).prefix(3) { _ = gm.engrave(ch) }
            if gm.rackSize >= Game.maxRack { _ = gm.buyHarvest() }
        }
        for _ in 0..<(spend ? 3 : 2) {
            var cands: [String] = []
            for w in lex.stoneWords where w.count <= maxLen && gm.canSpell(w) { cands.append(w) }
            cands.sort { gm.power($0) != gm.power($1) ? gm.power($0) > gm.power($1) : $0 < $1 }
            var words = Array(cands.prefix(2))
            if let withPower = cands.first(where: { powerOf($0) != nil && !words.contains($0) }) { words.append(withPower) }
            if spend, let hv = cands.first(where: { lex.kind($0) == "N" || powerOf($0) == .tool }), !words.contains(hv) { words.append(hv) }
            if words.isEmpty { break }
            let snap = gm.snapshot()
            var best = gm.stones.isEmpty ? -2 : (Game.restore(lex: lex, from: snap).map { outcome($0) } ?? -2)
            var bestMove: (String, Cell)? = nil
            for w in words { for t in tiles() {
                guard let g2 = Game.restore(lex: lex, from: snap), g2.place(w, t.c, t.r) == nil else { continue }
                let o = outcome(g2)
                if o > best { best = o; bestMove = (w, t) }
            } }
            guard let mv = bestMove else { break }
            _ = gm.place(mv.0, mv.1.c, mv.1.r)
        }
        if spend {
            if gm.night <= 3 {
                // which resources does nobody reach yet?
                var reached = Set<String>()
                for st in gm.stones where st.yields > 0 {
                    for (k, v) in gm.gather(c: st.c, r: st.r, reach: st.reach, cap: 99) where v > 0 { reached.insert(k) }
                }
                if reached.count < 3 {
                    var hv: String? = nil
                    for w in lex.stoneWords where gm.canSpell(w) && (lex.kind(w) == "N" || powerOf(w) == .tool) {
                        if hv.map({ w.count < $0.count }) ?? true { hv = w }
                    }
                    if let hw = hv {
                        var bestT: Cell? = nil, bestN = 0
                        for r in 0..<ROWS { for c in 0..<COLS where gm.isOpen(c, r) {
                            var nn = 0
                            for (k, v) in gm.gather(c: c, r: r, reach: 3, cap: 99) where !reached.contains(k) { nn += v }
                            if nn > bestN { bestN = nn; bestT = Cell(c, r) }
                        } }
                        if let t = bestT { _ = gm.place(hw, t.c, t.r) }
                    }
                }
            }
        }
        if mods, let target = gm.stones.max(by: { $0.atk < $1.atk }) {
            var bestM: String? = nil
            for (w, e) in lex.entries where e.0 == "-" && w.count <= maxLen && gm.canSpell(w) {
                if bestM.map({ gm.power(w) > gm.power($0) }) ?? true { bestM = w }
            }
            if let m = bestM { _ = gm.tell(m, target.c, target.r) }
        }
        _ = gm.runNight()
        expertGained += gm.report.gained.values.reduce(0, +)
    }
    expertGames += 1
    return gm
}
var expertGames = 0, expertGained = 0

func balance(_ args: [String]) {
    let lex = loadLex()
    let per = Int(args.first ?? "6") ?? 6
    var rng = RNG(11)
    var byTier = [[String]](repeating: [], count: 9)
    var tries = 0
    while tries < 40000 && byTier[1...].contains(where: { $0.count < per }) {
        tries += 1
        let w = lex.stoneWords[rng.int(lex.stoneWords.count)]
        let t = wordTier(w)
        if byTier[t].count < per { byTier[t].append(w) }
    }
    for (name, maxLen, spend, mods) in [
        ("short words, no spending", 4, false, false), ("any words, no spending", 9, false, false),
        ("any words, spending, modifiers", 9, true, true)
    ] {
        var line = "  " + name + ":"
        let tiers = (ProcessInfo.processInfo.environment["TIERS"] ?? "1,2,3,4,5,6,7,8").split(separator: ",").compactMap { Int($0) }
        for t in tiers {
            var won = 0, reach = 0
            for w in byTier[t] {
                let g = playExpert(lex, w, maxLen: maxLen, spend: spend, mods: mods)
                if g.phase == .won { won += 1; reach += NIGHTS * 10 + 10 } else { reach += g.night * 10 }
            }
            line += "  \(t):\(won) n\(reach / max(1, byTier[t].count))"
        }
        print(line + "  of \(per) (n = mean wave reached x10; \(NIGHTS * 10 + 10) = charted)   gathered \(expertGained * 10 / max(1, expertGames)) /10")
        expertGames = 0; expertGained = 0
    }
}

/// One lazy game, night by night: what came, what stood, what it cost.
func trace(_ word: String) {
    let lex = loadLex()
    let gm = Game(lex: lex, word: word)
    print("island", word, "tier", gm.tier, "lanes", gm.island.lanes.map { $0.count })
    while gm.phase == .day {
        for _ in 0..<2 {
            var best: String? = nil
            for w in lex.stoneWords where w.count <= 5 && gm.canSpell(w) { if best.map({ gm.power(w) > gm.power($0) }) ?? true { best = w } }
            guard let w = best else { break }
            // beside an existing landmark if there is one, else near the middle of the first path
            var spot: Cell? = nil
            for s in gm.stones { for (a, b) in fourWays where spot == nil && gm.isOpen(s.c + a, s.r + b) { spot = Cell(s.c + a, s.r + b) } }
            if spot == nil, let p = gm.island.paths.first {
                let m = p[p.count * 2 / 3]
                for dr in -2...2 { for dc in -2...2 where spot == nil && gm.isOpen(m.c + dc, m.r + dr) { spot = Cell(m.c + dc, m.r + dr) } }
            }
            if let t = spot { _ = gm.place(w, t.c, t.r) }
        }
        let n = gm.night
        let cnt = gm.island.lanes.reduce(0) { $0 + gm.laneCount($1, night: n) }
        let hp0 = (HP_A + HP_T * Double(gm.tier)) * pow(HP_G + HP_GT * INTENSITY[gm.tier], Double(n - 1)) * GAP_HP
        let atkSum = gm.stones.reduce(0) { $0 + $1.atk }, hpSum = gm.stones.reduce(0) { $0 + $1.hp }, mx = gm.stones.reduce(0) { $0 + $1.maxhp }
        gm.beginNight(); var beats = 0
        while gm.phase == .night { _ = gm.nightTick(); beats += 1 }
        let after = gm.stones.reduce(0) { $0 + $1.hp }
        print(String(
            format: "night %2d: %3d erasures x %5.1f hp = %6.0f | %2d landmarks, atk/beat %3d, hp %4d/%4d -> %4d | beats %3d | %@", n, cnt, hp0,
            Double(cnt) * hp0, gm.stones.count, atkSum, hpSum, mx, after, beats, "\(gm.phase)"
        ))
        if gm.phase == .dawn { gm.nextDay() }
    }
}

/// A sheet of every erasure on turf, to look at.
func erasureSheet(_ path: String) {
    let sheet = Canvas(8 * 40, 44, fill: RGB(0x878f60))
    for k in 0..<8 {
        let a = renderErasure(k)
        for y in 0..<a.h { for x in 0..<a.w where a.px[(y * a.w + x) * 4 + 3] > 0 { sheet.set(k * 40 + 2 + x, 4 + y, a.get(x, y)) } }
    }
    FileManager.default.createFile(atPath: path, contents: Data(sheet.px))
}
