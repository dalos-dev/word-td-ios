// Equivalence check for the rules engine: a frozen copy of the engine as it was before optimisation (RefGame and friends),
// played side by side with the current one through whole games, comparing all state after every action and beat.

import Foundation

// Equivalence check for package D (the rules engine: Core/Game.swift, Core/Island.swift).
// The first part of this file is the engine as it stood at commit 185c34a, before the package changed it: Core/Game.swift
// lines 25-121 and 143-1042 and Core/Island.swift lines 22-345, copied whole with five names changed and nothing else
// (Landmark -> RefStone, Erasure -> RefGap, Game -> RefGame, Island -> RefIsland, generateIsland -> refGenerateIsland; the two types were called Stone and Gap at that commit).
// Reproduce it with:
//   { git show 185c34a:Core/Game.swift | sed -n '25,121p;143,1042p'; git show 185c34a:Core/Island.swift | sed -n '22,345p'; } |
//     sed -E 's/\bStone\b/RefStone/g; s/\bGap\b/RefGap/g; s/\bGame\b/RefGame/g; s/\bIsland\b/RefIsland/g; s/\bgenerateIsland\b/refGenerateIsland/g'
// Package Q1 then deleted from that copy what it deleted from Core as dead, because only this check still named it:
// RefStone.trait and fullTrait, RefGame.firstLoadAt, swapCost and bossKills (with its one increment), and the two
// `report.grew += 1` (DawnReport.grew is gone). None of them was read by the engine, so the copy plays as it did.
// The second part, from "The check" on, plays both engines side by side.

// ---- reference engine: begin ----
final class RefLandmark {
    let word: String
    var c: Int
    var r: Int
    let kind: Character
    let base: Int
    var bonus = 0
    var tells: [String] = []
    var atkAdd = 0, hpAdd = 0, grow = 0, healAdd = 0
    /// Powers lent by modifiers whose meaning is a power: HEAL, BURN, SHARP.
    var gifts: [Power] = []
    func has(_ g: Power) -> Bool { return sig == g || gifts.contains(g) }
    /// The combos this stone's powers make.
    var combos: [Synergy] { return Synergy.allCases.filter { has($0.pair.0) && has($0.pair.1) } }
    func syn(_ y: Synergy) -> Bool { return has(y.pair.0) && has(y.pair.1) }
    /// Every power this stone has, its own first.
    var powers: [Power] { return (sig.map { [$0] } ?? []) + gifts.filter { $0 != sig } }
    var reachAdd = 0.0
    var hp = 0, maxhp = 0, atk = 0, yields = 0, heal = 0, thorn = 0
    /// Range in tiles, in a straight line: a gap is in range when its tile centre is this close.
    var reach = 0.0
    var dealt = 0
    var cell: Cell { return Cell(c, r) }
    var initial: Character { return word.first ?? "?" }

    /// What this particular word does beyond its kind, if it is one of the words with a power of its own.
    let sig: Power?
    /// Extra range lent by a light standing near.
    var litReach = 0.0
    /// Standing beside a stone that inspires.
    var inspired = false
    /// A modifier that means what the word itself means: half as much damage again.
    var kin = false
    /// Whom it strikes first: 0 the nearest, 1 the strongest, 2 the weakest.
    var aim = 0
    /// Lines standing anywhere on the island, and cursed words standing, for what they lend everyone.
    var lineBoost = 0, vulgar = 0
    var cursed: Bool { return has(.curse) }
    var slots: Int { return (cursed ? 1 : 2) + (talentExtraSlot ? 1 : 0) }
    /// The island's curios, which every landmark feels.
    var curios = Set<Curio>()
    /// The resource tiles a harvester reaches, and how many times it has drawn from them tonight.
    var nodes: [Cell] = []
    var harvests = 0
    var warcried = false

    init(word: String, c: Int, r: Int, kind: Character, base: Int? = nil) {
        self.word = word; self.c = c; self.r = r; self.kind = kind
        self.sig = powerOf(word)
        self.base = base ?? wordPower(word)
        stats()
        hp = maxhp
    }
    var power: Int { return base + (curios.contains(.signalFlags) ? (bonus * 3 + 1) / 2 : bonus) + grow }
    func stats() {
        let P = power
        let k = kinds[kind] ?? kinds["X"]!
        let oldMax = maxhp
        maxhp = pyRound(Double(12 + 4 * P) * k.health * (curios.contains(.ballast) ? 1.5 : 1) * (cursed ? 0.75 : 1)) + hpAdd
        atk = k.attack > 0 ? max(1, pyRound((1 + Double(P) * 0.5) * k.attack)) + atkAdd : 0
        if kin && atk > 0 { atk = curios.contains(.poetic) ? atk * 2 : (atk * 3 + 1) / 2 }
        if atk > 0 && lineBoost + vulgar > 0 { atk = (atk * (20 + 2 * lineBoost + 3 * vulgar) + 19) / 20 }
        if curios.contains(.whetstone) && atk > 0 { atk = (atk * 5 + 3) / 4 }
        if inspired && atk > 0 { atk = warcried ? (atk * 3 + 1) / 2 : (atk * 5 + 3) / 4 }
        reach = k.reach > 0 ? k.reach + reachAdd + litReach + (has(.far) ? 2 : 0) + (curios.contains(.spyglass) ? 1 : 0) : 0
        yields = (kind == "N" || has(.tool)) ? (syn(.bounty) || syn(.harvestMoon) ? 2 : 1) : 0
        heal = ((kind == "K" ? max(1, ceilDiv(P, 3)) : 0) + healAdd) * (syn(.wellspring) || syn(.hearth) ? 2 : 1)
        if curios.contains(.bell) { heal = (heal * 3 + 1) / 2 }
        thorn = ((kind == "T" ? max(1, ceilDiv(P, 3)) : 0) + (has(.thorns) ? max(1, ceilDiv(P, 3)) : 0)) * (syn(.bastion) || syn(.briar) ? 2 : 1)
        // a landmark made stronger gains the health it was given: whole stays whole, hurt stays hurt by the same amount
        if hp > 0 && oldMax > 0 && maxhp > oldMax { hp += maxhp - oldMax }
        if hp > 0 { hp = min(hp, maxhp) }
    }
}

final class RefErasure {
    let id: Int
    var p: Cell
    var from: Cell          // where it stood last beat, for drawing the move
    var hp: Int
    let maxhp: Int
    let atk: Int
    let every: Int
    var stun = 0
    var burn = 0, burnDmg = 0, slow = 0
    var poison = 0, poisonDmg = 0, pushCD = 0, cursed = 0, stuns = 0
    /// Stun it, unless it is a boss that has learned better.
    func stunFor(_ n: Int) { if kind == 7 { return }; if kind == 3 { stuns += 1; if stuns > 2 { return } }; stun = n }
    let kind: Int           // 0 gap, 1 big, 2 quick
    var dead = false
    init(id: Int, p: Cell, hp: Int, atk: Int, every: Int, kind: Int) {
        self.id = id; self.p = p; self.from = p; self.hp = hp; self.maxhp = hp; self.atk = atk; self.every = every; self.kind = kind
    }
}
final class RefGame {
    let lex: Lexicon
    let word: String
    let tier: Int
    var island: RefIsland
    var rng: RNG
    private(set) var landmarks: [RefLandmark] = []
    private var landmarkAt: [Cell: RefLandmark] = [:]
    var night = 1
    var phase: Phase = .day
    /// A rack starts at ten tiles, as in the reference.
    var rackSize = 10
    /// How many landmarks an island holds at once.
    var buildLimit = 20
    var rack: [Character] = []
    /// The keeper lands with enough for one or two first choices; the rest has to be harvested.
    var res: [String: Int] = ["tar": 0, "salt": 0, "glass": 0]
    var blockHP: [Cell: Int] = [:]
    var freeLandmarks: [String]
    var kills = 0
    var bearings: [(word: String, cells: [Cell])] = []
    var freeSwap = true
    /// Extra value engraved into each letter for this island (index 0 is A).
    var letterBonus = [Int](repeating: 0, count: 26)
    /// Rallies left tonight.
    var report = DawnReport()
    var terrainVersion = 0
    var wealthKills = 0
    /// Line words standing now, longest first, for quests and for showing.
    var longestLine = 0
    /// Talents brought to this island.
    var perks = Set<String>()
    /// Words charted three times: as free starting landmarks they stand two fifths stronger.
    var mastered = Set<String>()
    var endless = false
    /// Resource tiles worked out, and what each has left.
    var depleted = 0
    var nodeStock: [Cell: Int] = [:]
    private var pendingField = false
    static let nodeSize = 40
    /// Worked-out resource tiles times nights held.
    var score: Int { return depleted * max(0, phase == .won || phase == .dawn ? night : night - 1) }
    /// Whether something larger is still to come tonight.
    var bossTonight: Bool { return queues.contains { $0.1.contains(3) } }
    func stayOn() { if phase == .won { endless = true; phase = .dawn } }
    var nightGained: [String: Int] = [:]
    // night state
    private var queues: [(Cell, [Int])] = []
    private(set) var erasures: [RefErasure] = []
    private var dist: [Cell: Int] = [:]
    private(set) var tick = 0
    private var nextErasure = 0
    private var nightKills = 0
    private var nightLost: [String] = []
    var erasuresToCome: Int { var n = 0; for q in queues { n += q.1.count }; return n }

    init(lex: Lexicon, word: String, seed: UInt64 = 0, loadout: [String] = []) {
        self.lex = lex
        self.word = word.lowercased()
        self.tier = wordTier(self.word)
        self.island = refGenerateIsland(self.word)
        self.rng = RNG(UInt64(fnv(self.word)) &* 31 &+ seed)
        self.freeLandmarks = loadout
        self.rack = draw()
    }

    // ---- day ----
    /// A word's power on this island: its base power plus anything engraved into its letters.
    func power(_ w: String) -> Int {
        var p = wordPower(w)
        for u in w.utf8 where u >= 97 && u <= 122 { p += letterBonus[Int(u) - 97] }
        return p
    }
    func letterValue(_ ch: Character) -> Int {
        guard let a = ch.asciiValue, a >= 97, a <= 122 else { return 1 }
        return letterValues[Int(a) - 97] + letterBonus[Int(a) - 97]
    }
    // ---- what the three resources buy. Timber builds, ink improves letters, shells buy curios.
    /// The cheapest letter upgrade, for showing whether any can be afforded.
    /// What the next letter upgrade costs. Every upgrade bought, of any letter, raises the price of the next.
    var engraveCost: Int { return RefGame.price(RefGame.letterPrices, letterBuys) }
    static let tierName = ["Silver", "Gold", "Diamond"]
    func letterTier(_ ch: Character) -> Int { guard let a = ch.asciiValue, a >= 97, a <= 122 else { return 0 }; return letterBonus[Int(a) - 97] / 3 }
    func tierCost(_ ch: Character) -> Int? { return letterTier(ch) < 3 ? engraveCost : nil }
    /// Ink raises a letter a tier: Silver, Gold, then Diamond, each worth 3 more. It counts for words spelled from then on.
    func engrave(_ ch: Character) -> Bool {
        guard phase == .day, let a = ch.asciiValue, a >= 97, a <= 122, let cost = tierCost(ch), res["tar"]! >= cost else { return false }
        res["tar"]! -= cost; letterBuys += 1
        letterBonus[Int(a) - 97] += 3
        return true
    }
    private(set) var curios: [Curio] = []
    var curioOffer: [Curio] = []
    var rerolls = 0, harvestBonus = 0, rackBuys = 0, harvestBuys = 0
    static let maxRack = 16, maxCurios = 15
    /// Prices as the reference has them: each purchase of a kind costs more than the last.
    static let rackPrices = [50, 100, 200, 400, 540, 729], harvestPrices = [50, 150, 300, 600, 1200, 2400], letterPrices = [8, 16, 32, 64, 86, 117]
    static func price(_ list: [Int], _ n: Int) -> Int { return n < list.count ? list[n] : Int(Double(list[list.count - 1]) * pow(1.36, Double(n - list.count + 1))) }
    var letterBuys = 0, hintsUsed = 0, rerollsToday = 0
    var rackCost: Int { return RefGame.price(RefGame.rackPrices, rackBuys) }
    var harvestCost: Int { return RefGame.price(RefGame.harvestPrices, harvestBuys) }
    var draftCost: Int { return max(5, 20 + 10 * curios.count - (perks.contains("salvor") ? 5 : 0)) }
    /// Rerolling the three on offer doubles in price each time and halves again each dawn.
    /// The first look at three others each day is free; after that 1, 2, 4, 8, 16.
    var rerollCost: Int { return rerollsToday == 0 ? 0 : 1 << min(rerollsToday - 1, 10) }
    /// What one harvest brings in.
    var harvestAmount: Int {
        var a = 2 + harvestBonus + (curios.contains(.lodestone) ? 1 : 0)
        if curios.contains(.luckyCoin) { a = (a * 3 + 1) / 2 }
        return a
    }
    /// Timber: two more tiles on the rack.
    func buyRack() -> Bool {
        guard phase == .day, rackSize < RefGame.maxRack, res["salt"]! >= rackCost else { return false }
        res["salt"]! -= rackCost; rackBuys += 1; rackSize = min(RefGame.maxRack + (curios.contains(.almanac) ? 1 : 0), rackSize + 2)
        while rack.count < rackSize { rack.append(BAG[rng.int(BAG.count)]) }
        return true
    }
    /// Timber: every harvester brings in one more each time.
    func buyHarvest() -> Bool {
        guard phase == .day, res["salt"]! >= harvestCost else { return false }
        res["salt"]! -= harvestCost; harvestBuys += 1; harvestBonus += 1
        return true
    }
    private func drawOffer() {
        var pool = Curio.allCases.filter { !curios.contains($0) }
        curioOffer = []
        while curioOffer.count < 3 && !pool.isEmpty { curioOffer.append(pool.remove(at: rng.int(pool.count))) }
    }
    /// Shells: three curios are laid out, one to keep.
    func openDraft() -> Bool {
        guard phase == .day, curioOffer.isEmpty, curios.count < RefGame.maxCurios, curios.count < Curio.allCases.count, res["glass"]! >= draftCost else { return false }
        res["glass"]! -= draftCost
        drawOffer()
        return !curioOffer.isEmpty
    }
    func reroll() -> Bool {
        guard phase == .day, !curioOffer.isEmpty, res["glass"]! >= rerollCost, Curio.allCases.count - curios.count > 3 else { return false }
        res["glass"]! -= rerollCost; rerolls += 1; rerollsToday += 1
        drawOffer()
        return true
    }
    func pickCurio(_ i: Int) -> Bool {
        guard phase == .day, i >= 0, i < curioOffer.count else { return false }
        let r = curioOffer[i]
        curioOffer = []
        addCurio(r)
        return true
    }
    func addCurio(_ r: Curio) {
        if curios.contains(r) { return }
        curios.append(r)
        if r == .almanac { rackSize += 1; if phase == .day { rack.append(BAG[rng.int(BAG.count)]) } }
        for s in landmarks { s.curios = Set(curios) }
        rebearing()
    }
    /// What was set down today, in order, so it can be moved or taken back.
    private var placedToday: [(RefLandmark, Bool)] = []
    private var firstLoad: [Cell: [String: Int]] = [:]
    /// The last stone placed today can be taken back, as long as nothing has been told to it.
    var undoWord: String? {
        guard phase == .day, let last = placedToday.last, last.0.tells.isEmpty, landmarkAt[last.0.cell] === last.0 else { return nil }
        return last.0.word
    }
    /// A stone placed today, with nothing told to it, can still be picked up and moved.
    func canMove(_ cell: Cell) -> Bool {
        if curios.contains(.nomadic), phase == .day, let hs = landmarkAt[cell], hs.yields > 0 { return true }
        guard phase == .day else { return false }
        return placedToday.contains { $0.0.cell == cell && $0.0.tells.isEmpty && landmarkAt[cell] === $0.0 }
    }
    @discardableResult
    func move(from: Cell, to: Cell) -> String? {
        guard canMove(from), let s = landmarkAt[from] else { return "that landmark is set" }
        if s.yields > 0 { return "a harvester stays where it first gathered" }
        if from == to { return nil }
        if !isOpen(to.c, to.r) { return "tile not open" }
        landmarkAt[from] = nil
        s.c = to.c; s.r = to.r
        landmarkAt[to] = s
        rebearing()
        return nil
    }
    /// The strongest bearing a stone starting with this letter would join if placed here.
    func bearingPreview(_ ch: Character, at cell: Cell, ignoring: Cell? = nil) -> (word: String, bonus: Int)? {
        func letter(_ p: Cell) -> Character? {
            if p == cell { return ch }
            if let ig = ignoring, ig == p { return nil }
            return landmarkAt[p]?.initial
        }
        var best: (word: String, bonus: Int)? = nil
        for (dc, dr) in [(1, 0), (0, 1)] {
            var start = cell
            while letter(Cell(start.c - dc, start.r - dr)) != nil { start = Cell(start.c - dc, start.r - dr) }
            var run: [Character] = []
            var pos = 0
            var p = start
            while let l = letter(p) {
                if p == cell { pos = run.count }
                run.append(l); p = Cell(p.c + dc, p.r + dr)
            }
            if run.count < 3 { continue }
            for i in 0...pos {
                var j = max(i + 3, pos + 1)
                while j <= run.count {
                    let w = String(run[i..<j])
                    if lex.isWord(w) {
                        let b = power(w)
                        if best == nil || b > best!.bonus { best = (w, b) }
                    }
                    j += 1
                }
            }
        }
        return best
    }
    /// Shuffle the letters not in use. Takes the rack positions the word uses, in order, and returns their new positions.
    func shuffleRack(keeping usedIdx: [Int]) -> [Int] {
        guard phase == .day else { return usedIdx }
        let kept = usedIdx.map { rack[$0] }
        var rest: [Character] = []
        for (i, ch) in rack.enumerated() where !usedIdx.contains(i) { rest.append(ch) }
        if rest.count > 1 { for i in stride(from: rest.count - 1, to: 0, by: -1) { rest.swapAt(i, rng.int(i + 1)) } }
        rack = rest + kept
        return Array(rest.count..<(rest.count + kept.count))
    }
    @discardableResult
    func undoPlace() -> String? {
        guard let w = undoWord, let last = placedToday.last else { return nil }
        if let got = firstLoad[last.0.cell] {
            for (k, v) in got where res[k]! < v { _ = k; return nil }        // already spent: the stone stays
            for (k, v) in got { res[k]! -= v }
            firstLoad[last.0.cell] = nil
        }
        placedToday.removeLast()
        removeLandmark(last.0)
        if last.1 { freeLandmarks.append(w) } else { rack.append(contentsOf: Array(w)) }
        rebearing()
        return w
    }
    /// Fewest stone words, and fewest attacking ones, a fresh rack must be able to spell.
    static let minWords = 10, minFighters = 4
    /// One unchecked draw from the bag (kept separate so tests can measure how often a raw draw is unplayable).
    func rawDraw() -> [Character] {
        var rack: [Character] = []
        for _ in 0..<rackSize { rack.append(BAG[rng.int(BAG.count)]) }
        return rack
    }
    /// A fresh rack. Never a dead one: it is redrawn until it can spell enough stone words, some of them able to attack,
    /// so a day can always open with a stone that fights.
    func draw() -> [Character] {
        for _ in 0..<400 {
            let rack = rawDraw()
            let v = rack.filter { "aeiou".contains($0) }.count
            if v < 2 || v > rackSize - 3 { continue }
            let q = lex.rackQuality(rack)
            // the first hand of an island can always spell a harvester, so the stores are never a matter of luck
            if q.words >= RefGame.minWords && q.fighters >= RefGame.minFighters && (night > 1 || !landmarks.isEmpty || q.harvesters >= 1) { return rack }
        }
        // a known good rack, should the bag ever fail 400 times running
        var rack = Array("lantern")
        while rack.count < rackSize { rack.append("s") }
        return Array(rack.prefix(max(8, rackSize)))
    }
    /// Tomorrow's hand: every letter you did not use stays, and the hand is filled back up around them.
    /// Salt can take it past a full hand, up to the cap.
    func refill(_ kept: [Character]) -> [Character] {
        let keep = Array(kept.prefix(RefGame.handCap))
        let need = rackSize - keep.count
        if need <= 0 { return keep }
        var best = keep, bestQ = -1
        for _ in 0..<120 {
            var rack = keep
            for _ in 0..<need { rack.append(BAG[rng.int(BAG.count)]) }
            let q = lex.rackQuality(rack)
            let score = min(q.words, RefGame.minWords) + min(q.fighters, RefGame.minFighters) * 2
            if score > bestQ { bestQ = score; best = rack }
            if q.words >= RefGame.minWords && q.fighters >= RefGame.minFighters { break }
        }
        return best
    }
    func at(_ c: Int, _ r: Int) -> Character { return island.at(c, r) }
    func landmark(_ c: Int, _ r: Int) -> RefLandmark? { return landmarkAt[Cell(c, r)] }
    func isOpen(_ c: Int, _ r: Int) -> Bool { return at(c, r) == "." && landmarkAt[Cell(c, r)] == nil }
    func canSpell(_ w: String) -> Bool {
        var pool = rack
        for ch in w {
            guard let i = pool.firstIndex(of: ch) else { return false }
            pool.remove(at: i)
        }
        return true
    }
    private func spend(_ w: String) { for ch in w { if let i = rack.firstIndex(of: ch) { rack.remove(at: i) } } }

    /// Returns nil when the stone is set, or the reason it cannot be.
    @discardableResult
    func place(_ raw: String, _ c: Int, _ r: Int, free: Bool = false) -> String? {
        let w = raw.lowercased()
        if phase != .day { return "not day" }
        guard let k = lex.kind(w), k != "-" else { return "not a noun" }
        if !isOpen(c, r) { return "tile not open" }
        if landmarks.count >= buildLimit { return "This island holds \(buildLimit) landmarks. Strengthen the ones you have." }
        if free {
            guard let i = freeLandmarks.firstIndex(of: w) else { return "not in loadout" }
            freeLandmarks.remove(at: i)
        } else {
            if !canSpell(w) { return "letters missing" }
            spend(w)
        }
        let s = RefLandmark(word: w, c: c, r: r, kind: k, base: free && mastered.contains(w) ? (power(w) * 7 + 4) / 5 : power(w))
        s.curios = Set(curios); s.stats(); s.hp = s.maxhp
        landmarks.append(s); landmarkAt[s.cell] = s
        placedToday.append((s, free))
        rebearing()
        // a harvester brings in its first load the moment it is placed, so it starts paying back today
        if s.yields > 0 && !free {
            let got = gather(c: s.c, r: s.r, reach: s.reach, cap: s.yields)
            _ = got
        }
        return nil
    }
    @discardableResult
    func tell(_ raw: String, _ c: Int, _ r: Int) -> String? {
        let w = raw.lowercased()
        if phase != .day { return "not day" }
        let f = lex.flags(w)
        if !lex.isWord(w) || f == 0 { return "not a telling" }
        guard let s = landmarkAt[Cell(c, r)] else { return "no landmark there" }
        if !canSpell(w) { return "letters missing" }
        if s.tells.count >= s.slots { return "full" }
        spend(w)
        let P = power(w)
        if let pw = powerOf(w), giftFor(w, on: s) == nil, s.has(pw), !s.kin {
            // it means what the word already means: kin
            s.kin = true
        } else if let gift = giftFor(w, on: s) {
            // the word means something: it gives what it says, not a number
            s.gifts.append(gift)
            if gift == .healer { s.healAdd += max(1, ceilDiv(P, 3)) }
        } else {
            if f & 1 != 0 { s.atkAdd += max(2, ceilDiv(P, 2)) }
            if f & 2 != 0 { s.hpAdd += 4 * P }
            if f & 4 != 0 { s.reachAdd += s.reach < 7 ? 1 : 0 }
        }
        s.tells.append(w)
        placedToday = []
        s.stats()
        return nil
    }
    /// What a telling would do, in words.
    /// The power a modifier would lend this stone, if its meaning is one and the stone can use it.
    /// A stone that already has the power, or a stone with no attack offered a power that rides on hits, gets the plain bonus instead.
    func giftFor(_ w: String, on s: RefLandmark?) -> Power? {
        guard let gift = powerOf(w), lex.flags(w) != 0 else { return nil }
        guard let s = s else { return gift }
        if s.has(gift) && gift != .healer { return nil }
        if s.atk == 0 && gift.needsAttack { return nil }
        if s.reach == 0 && [.toll, .weaken, .healer, .feed].contains(gift) { return nil }
        if gift == .tool && s.kind == "N" { return nil }
        return gift
    }
    func tellingEffect(_ w: String, on s: RefLandmark? = nil) -> String {
        let f = lex.flags(w), P = power(w)
        if let s = s, let pw = powerOf(w), giftFor(w, on: s) == nil, s.has(pw), !s.kin { return "kin to \(s.word.uppercased()): half as much damage again" }
        if let gift = giftFor(w, on: s) {
            return gift == .healer ? "heals every stone in its range, +\(max(1, ceilDiv(P, 3))) a beat" : gift.text
        }
        var parts: [String] = []
        if f & 1 != 0 { parts.append("+\(max(2, ceilDiv(P, 2))) attack") }
        if f & 2 != 0 { parts.append("+\(4 * P) health") }
        if f & 4 != 0 { parts.append("+1 range") }
        return parts.joined(separator: ", ")
    }
    private func removeLandmark(_ s: RefLandmark) {
        landmarkAt[s.cell] = nil
        landmarks.removeAll { $0 === s }
    }
    /// Touching stones whose first letters read as a word (3+ letters), across or down, each gain that word's power.
    func rebearing() {
        var best: [Cell: Int] = [:]
        var found: [(word: String, cells: [Cell])] = []
        let sorted = landmarks.map { $0.cell }.sorted { ($0.c, $0.r) < ($1.c, $1.r) }
        for horiz in [true, false] {
            let dc = horiz ? 1 : 0, dr = horiz ? 0 : 1
            var seen = Set<Cell>()
            for start in sorted where !seen.contains(start) {
                var cc = start.c, rr = start.r
                while landmarkAt[Cell(cc - dc, rr - dr)] != nil { cc -= dc; rr -= dr }
                var run: [Cell] = []
                while landmarkAt[Cell(cc, rr)] != nil { run.append(Cell(cc, rr)); seen.insert(Cell(cc, rr)); cc += dc; rr += dr }
                if run.count < 3 { continue }
                let letters = run.map { landmarkAt[$0]!.initial }
                for i in 0..<run.count {
                    var j = i + 3
                    while j <= run.count {
                        let w = String(letters[i..<j])
                        if lex.isWord(w) {
                            let b = power(w)
                            found.append((w, Array(run[i..<j])))
                            for p in run[i..<j] { best[p] = max(best[p] ?? 0, b) }
                        }
                        j += 1
                    }
                }
            }
        }
        bearings = found
        let lights = landmarks.filter { $0.has(.light) }
        let leaders = landmarks.filter { $0.has(.inspire) }
        let lineN = Set(found.map { $0.word }).count
        longestLine = found.map { $0.word.count }.max() ?? 0
        let cursedN = curios.contains(.vulgar) ? landmarks.filter { $0.cursed }.count : 0
        for s in landmarks {
            s.bonus = best[s.cell] ?? 0
            s.lineBoost = lineN; s.vulgar = cursedN
            s.inspired = leaders.contains { $0 !== s && abs($0.c - s.c) <= 1 && abs($0.r - s.r) <= 1 }
            s.warcried = leaders.contains { $0 !== s && $0.syn(.warcry) && abs($0.c - s.c) <= 1 && abs($0.r - s.r) <= 1 }
            s.litReach = 0
            for l in lights where l !== s && RefGame.inRange(2, l.c, l.r, s.c, s.r) { s.litReach = max(s.litReach, l.syn(.lighthouse) ? 2 : 1) }
            s.stats()
        }
    }
    /// Whether a stone with this range at (c, r) can hit a gap standing on (gc, gr).
    static func inRange(_ reach: Double, _ c: Int, _ r: Int, _ gc: Int, _ gr: Int) -> Bool {
        if reach <= 0 { return false }
        return Double((gc - c) * (gc - c) + (gr - r) * (gr - r)) <= (reach + 0.5) * (reach + 0.5)
    }
    func inBearing(_ cell: Cell) -> Bool {
        for b in bearings where b.cells.contains(cell) { return true }
        return false
    }
    /// The most letters a hand can ever hold.
    static let handCap = 17
    /// The first hint on an island is free; after that hints cost ink.
    var hintCost: Int { return hintsUsed == 0 ? 0 : (perks.contains("studious") ? 4 : 5) }
    var bonusSwapLeft = false
    func payHint(free: Bool) -> Bool {
        if free { return true }
        if res["tar"]! < hintCost { return false }
        res["tar"]! -= hintCost; hintsUsed += 1
        return true
    }
    /// New letters for the ones still in hand. Letters already spent on stones today are not given back:
    /// the swap replaces what is left, no more.
    func swapRack(keeping held: [Int] = []) -> Bool {
        let keep = Set(held.filter { $0 >= 0 && $0 < rack.count })
        let open = rack.indices.filter { !keep.contains($0) }
        if phase != .day || open.isEmpty { return false }
        if freeSwap { freeSwap = false } else if bonusSwapLeft { bonusSwapLeft = false } else { return false }          // one swap a day, and it is free
        // the letters held for the word being spelled stay where they are; the rest are drawn again, to go with them
        var best = rack, bestScore = -1
        for _ in 0..<200 {
            var r = rack
            for i in open { r[i] = BAG[rng.int(BAG.count)] }
            let q = lex.rackQuality(r)
            let v = r.filter { "aeiou".contains($0) }.count
            let score = (q.fighters > 0 ? q.words : 0) + (v >= 2 && v <= r.count - 2 ? 3 : 0)
            if score > bestScore { bestScore = score; best = r }
            if q.words >= RefGame.minWords && q.fighters >= RefGame.minFighters && v >= 2 { break }
        }
        rack = best
        placedToday = []
        return true
    }
    // ---- saving a run, so an interrupted island can be picked up again ----
    func snapshot() -> [String: Any] {
        var st: [[String: Any]] = []
        for s in landmarks {
            st.append(["w": s.word, "c": s.c, "r": s.r, "base": s.base, "hp": s.hp, "grow": s.grow, "atk": s.atkAdd, "hpAdd": s.hpAdd, "reach": s.reachAdd, "tells": s.tells, "kin": s.kin, "aim": s.aim, "heal": s.healAdd, "gifts": s.gifts.map { $0.rawValue }])
        }
        return ["word": word, "night": night, "rackSize": rackSize, "rack": String(rack), "res": res, "free": freeLandmarks,
                "freeSwap": freeSwap, "kills": kills, "bonus": letterBonus, "rng": String(rng.s), "grid": island.g.map { String($0) }, "stones": st,
                "relics": curios.map { $0.rawValue }, "offer": curioOffer.map { $0.rawValue }, "rerolls": rerolls, "lbuys": letterBuys, "hints": hintsUsed, "rrt": rerollsToday, "perks": Array(perks).sorted(), "bswap": bonusSwapLeft, "endless": endless, "depleted": depleted, "hb": harvestBonus, "rb": rackBuys, "hbuys": harvestBuys]
    }
    /// Rebuilds a day from a snapshot. Returns nil if the snapshot does not hold together.
    static func restore(lex: Lexicon, from o: [String: Any]) -> RefGame? {
        guard let word = o["word"] as? String, lex.isLandmark(word), let night = o["night"] as? Int, night >= 1, night <= 999,
              let rackS = o["rack"] as? String, let grid = o["grid"] as? [String], grid.count == ROWS,
              let st = o["stones"] as? [[String: Any]] else { return nil }
        let g = RefGame(lex: lex, word: word)
        for (r, row) in grid.enumerated() { let chars = Array(row); if chars.count != COLS { return nil }; g.island.g[r] = chars }
        g.night = night
        g.rackSize = min(RefGame.handCap, max(7, o["rackSize"] as? Int ?? 8))
        g.curios = (o["relics"] as? [String] ?? []).compactMap { Curio(rawValue: $0) }
        g.letterBuys = max(0, o["lbuys"] as? Int ?? 0); g.hintsUsed = max(0, o["hints"] as? Int ?? 0); g.rerollsToday = max(0, o["rrt"] as? Int ?? 0)
        g.perks = Set(o["perks"] as? [String] ?? []); g.bonusSwapLeft = o["bswap"] as? Bool ?? false
        g.endless = o["endless"] as? Bool ?? false; g.depleted = max(0, o["depleted"] as? Int ?? 0)
        g.curioOffer = (o["offer"] as? [String] ?? []).compactMap { Curio(rawValue: $0) }
        g.rerolls = max(0, o["rerolls"] as? Int ?? 0); g.harvestBonus = max(0, o["hb"] as? Int ?? 0); g.rackBuys = max(0, o["rb"] as? Int ?? 0); g.harvestBuys = max(0, o["hbuys"] as? Int ?? 0)
        g.rack = Array(rackS).filter { $0.isASCII && $0.isLowercase }
        if let res = o["res"] as? [String: Int] { for k in ["tar", "salt", "glass"] { g.res[k] = max(0, res[k] ?? 0) } }
        g.freeLandmarks = (o["free"] as? [String] ?? []).filter { lex.isLandmark($0) }
        g.freeSwap = o["freeSwap"] as? Bool ?? true
        g.kills = o["kills"] as? Int ?? 0
        if let b = o["bonus"] as? [Int], b.count == 26 { g.letterBonus = b.map { min(9, max(0, $0)) } }
        if let rs = o["rng"] as? String, let v = UInt64(rs) { g.rng.s = v }
        for d in st {
            guard let w = d["w"] as? String, let k = lex.kind(w), k != "-", let c = d["c"] as? Int, let r = d["r"] as? Int,
                  c >= 0, r >= 0, c < COLS, r < ROWS, g.landmarkAt[Cell(c, r)] == nil else { return nil }
            let s = RefLandmark(word: w, c: c, r: r, kind: k, base: (d["base"] as? Int) ?? g.power(w))
            s.grow = d["grow"] as? Int ?? 0; s.atkAdd = d["atk"] as? Int ?? 0; s.hpAdd = d["hpAdd"] as? Int ?? 0
            s.reachAdd = (d["reach"] as? NSNumber)?.doubleValue ?? 0; s.tells = d["tells"] as? [String] ?? []
            s.curios = Set(g.curios); s.kin = d["kin"] as? Bool ?? false; s.aim = d["aim"] as? Int ?? 0; s.healAdd = d["heal"] as? Int ?? 0; s.gifts = (d["gifts"] as? [String] ?? []).compactMap { Power(rawValue: $0) }
            g.landmarks.append(s); g.landmarkAt[s.cell] = s
            s.stats(); s.hp = max(1, min(s.maxhp, d["hp"] as? Int ?? s.maxhp))
        }
        g.rebearing()
        for s in g.landmarks { s.hp = max(1, min(s.maxhp, s.hp)) }
        if g.rack.isEmpty && g.landmarks.isEmpty && g.freeLandmarks.isEmpty { g.rack = g.draw() }
        return g
    }
    /// What a Material stone standing here would bring in at dawn: one of each resource per tile of it inside the
    /// stone's range, up to `cap` of each. So a harvester wants to sit where its circle covers the most.
    func gather(c: Int, r: Int, reach: Double, cap: Int) -> [String: Int] {
        var n: [String: Int] = [:]
        let span = Int(reach + 1)
        if reach <= 0 || span < 1 { return n }
        for dr in -span...span {
            for dc in -span...span where RefGame.inRange(reach, c, r, c + dc, r + dr) {
                let ch = at(c + dc, r + dr)
                let k: String? = ch == "o" ? "tar" : ch == "s" ? "salt" : ch == "g" ? "glass" : nil
                if let k = k { n[k, default: 0] += 1 }
            }
        }
        for (k, v) in n { n[k] = min(v, cap) }
        return n
    }
    /// True when at least one stone can attack: a board without one cannot survive a night.
    var canFight: Bool { return landmarks.contains { $0.atk > 0 } }

    // ---- night ----
    /// A stone being considered but not yet placed, so routes can be previewed with it standing.
    private var ghostLandmark: Cell? = nil
    func walk(_ c: Int, _ r: Int) -> Bool {
        let ch = at(c, r)
        if let g = ghostLandmark, g.c == c, g.r == r { return false }
        return (ch == "." || ch == "=") && landmarkAt[Cell(c, r)] == nil
    }
    /// The routes silences would take if a stone stood on `cell` as well (or instead of `without`).
    func routes(ifLandmarkAt cell: Cell?, without: Cell? = nil) -> [[Cell]] {
        var lifted: RefLandmark? = nil
        var liftedAt = 0
        if let w = without, let s = landmarkAt[w], let i = landmarks.firstIndex(where: { $0 === s }) { lifted = s; liftedAt = i; landmarkAt[w] = nil; landmarks.remove(at: i) }
        ghostLandmark = cell
        let out = island.lanes.map { predictedRoute($0) }
        ghostLandmark = nil
        if let s = lifted { landmarkAt[s.cell] = s; landmarks.insert(s, at: liftedAt) }      // back in its old place: order decides who acts first
        return out
    }
    /// Steps from every walkable tile to the nearest tile beside a stone.
    func field() -> [Cell: Int] {
        var d: [Cell: Int] = [:]
        var q: [Cell] = []
        // erasures take the shortest way to the nearest landmark of any kind, harvesters included
        var seeds = landmarks.map { $0.cell }
        if let g = ghostLandmark { seeds.append(g) }
        for s in seeds {
            for (a, b) in fourWays {
                let p = Cell(s.c + a, s.r + b)
                if walk(p.c, p.r) && d[p] == nil { d[p] = 0; q.append(p) }
            }
        }
        var head = 0
        while head < q.count {
            let cur = q[head]; head += 1
            let dc = d[cur]!
            for (a, b) in fourWays {
                let p = Cell(cur.c + a, cur.r + b)
                if walk(p.c, p.r) && d[p] == nil { d[p] = dc + 1; q.append(p) }
            }
        }
        return d
    }
    /// The way a gap entering at a lane would walk right now, for the day-time route preview.
    func predictedRoute(_ lane: Lane) -> [Cell] {
        let d = field()
        var cur = Cell(lane.c, lane.r)
        var out = [cur]
        guard d[cur] != nil else { return out }
        for _ in 0..<200 {
            guard let here = d[cur], here > 0 else { break }
            var bestD = Int.max
            var bestP: Cell? = nil
            for (a, b) in fourWays {
                let p = Cell(cur.c + a, cur.r + b)
                if let v = d[p] {
                    if v < bestD || (v == bestD && (p.c, p.r) < (bestP!.c, bestP!.r)) { bestD = v; bestP = p }
                }
            }
            guard let nx = bestP, bestD < here else { break }
            cur = nx; out.append(cur)
        }
        return out
    }
    func laneCount(_ lane: Lane, night n: Int) -> Int {
        return max(2, pyRound(Double(lane.count) * (CNT_A + CNT_N * Double(n))))
    }
    func beginNight() {
        guard phase == .day else { return }
        if landmarks.isEmpty { phase = .lost; return }
        phase = .night
        placedToday = []
        queues = []
        for lane in island.lanes {
            let k = laneCount(lane, night: night)
            var ks: [Int] = []
            let fk = factionKinds[factionOf(word)]
            for i in 0..<k { ks.append((i % 7 == 6 && night >= 2) ? fk.0 : (i % 5 == 3 && night >= 3) ? fk.1 : (i % 6 == 1 && night >= 3 && fk.2 != 0) ? fk.2 : 0) }
            queues.append((Cell(lane.c, lane.r), ks))
        }
        // every fifth night something larger comes with them
        if night % 5 == 0 && !queues.isEmpty { queues[0].1.append(3) }
        erasures = []; dist = field(); tick = 0; nightKills = 0; nightLost = []
        for s in landmarks {
            s.nodes = []; s.harvests = 0
            if s.yields == 0 || s.reach <= 0 { continue }
            let n = Int(s.reach) + 1
            for dr in -n...n { for dc in -n...n where RefGame.inRange(s.reach, s.c, s.r, s.c + dc, s.r + dr) {
                let ch = at(s.c + dc, s.r + dr)
                if ch == "o" || ch == "s" || ch == "g" { s.nodes.append(Cell(s.c + dc, s.r + dr)) }
            } }
        }
    }
    /// What a lane will send tonight: ordinary, heavy and quick silences.
    func laneMix(_ lane: Lane, night n: Int) -> (plain: Int, heavy: Int, quick: Int) {
        let k = laneCount(lane, night: n)
        var h = 0, q = 0
        for i in 0..<k { if i % 7 == 6 && n >= 2 { h += 1 } else if i % 5 == 3 && n >= 3 { q += 1 } }
        return (k - h - q, h, q)
    }
    /// One beat of the night. Returns what happened, for drawing.
    func nightTick() -> [NightEvent] {
        guard phase == .night else { return [] }
        var ev: [NightEvent] = []
        tick += 1
        /// An erasure is rubbed out. A tear leaves two scratches behind; a boss is counted.
        func broke(_ g: RefErasure) {
            if g.dead { return }
            g.dead = true; kills += 1; nightKills += 1; ev.append(.erasureGone(cell: g.p))
            if g.kind == 3 { ev.append(.bossGone(cell: g.p)) }
            if g.kind == 5 {
                for _ in 0..<2 { nextErasure += 1; erasures.append(RefErasure(id: nextErasure, p: g.p, hp: max(1, g.maxhp * 2 / 5), atk: max(1, g.atk * 2 / 3), every: 1, kind: 2)) }
            }
        }
        let n = night, t = tier
        // harder islands start tougher; every night after the first is tougher by a share of that, so the first nights can be held bare and the last cannot
        let hp0 = (HP_A + HP_T * Double(t)) * pow(HP_G + HP_GT * INTENSITY[min(8, max(1, t))], Double(n - 1)) * ERASURE_HP
        let atk0 = (ATK_A + ATK_T * Double(t)) * pow(ATK_G, Double(n - 1))
        for g in erasures { g.from = g.p }
        if (tick - 1) % spawnGap(n) == 0 {
            for i in queues.indices where !queues[i].1.isEmpty {
                let kd = queues[i].1.removeFirst()
                let m = erasureStats[min(kd, erasureStats.count - 1)]
                nextErasure += 1
                erasures.append(RefErasure(id: nextErasure, p: queues[i].0, hp: pyRound(hp0 * m.0 * (curios.contains(.blotter) ? 0.85 : 1)), atk: max(1, pyRound(atk0 * m.1)), every: m.2, kind: kd))
            }
        }
        // what is alight keeps burning, what is poisoned keeps failing
        for g in erasures where !g.dead {
            if g.burn > 0 { g.burn -= 1; g.hp -= g.burnDmg }
            if g.poison > 0 { g.poison -= 1; g.hp -= g.poisonDmg }
            if g.pushCD > 0 { g.pushCD -= 1 }
            if g.cursed > 0 { g.cursed -= 1 }
            if g.kind == 4 && g.burn == 0 && g.poison == 0 && g.hp < g.maxhp { g.hp = min(g.maxhp, g.hp + max(1, g.maxhp / 30)) }
            if g.hp <= 0 { broke(g) }
        }
        func hurt(_ g: RefErasure, _ d0: Int, _ src: RefLandmark) {
            if g.dead { return }
            var d = g.cursed > 0 ? (curios.contains(.obscene) ? d0 * 3 / 2 : d0 * 5 / 4) : d0
            if g.kind == 6 { d = max(1, d * 2 / 3) }
            g.hp -= d; src.dealt += d
            if curios.contains(.wreckersLuck) && rng.int(100) < 7 { let k = ["tar", "salt", "glass"][rng.int(3)]; res[k]! += 1; nightGained[k, default: 0] += 1 }
            if src.has(.leech) && src.hp < src.maxhp { src.hp = min(src.maxhp, src.hp + max(1, src.syn(.frenzy) ? d * 2 / 3 : d / 3)) }
            if g.hp <= 0 {
                broke(g)
                if src.syn(.blight) && (g.burn > 0 || g.poison > 0) {
                    for o in erasures where o !== g && !o.dead && abs(o.p.c - g.p.c) + abs(o.p.r - g.p.r) <= 1 {
                        o.burn = max(o.burn, 3); o.burnDmg = max(o.burnDmg, g.burnDmg, 1)
                        o.poison = max(o.poison, 8); o.poisonDmg = max(o.poisonDmg, g.poisonDmg, 1)
                    }
                }
                if src.has(.wealth) {
                    wealthKills += 1
                    if wealthKills % 3 == 0 { let k = ["tar", "salt", "glass"][(wealthKills / 3) % 3]; res[k]! += 1; nightGained[k, default: 0] += 1 }
                }
            }
        }
        /// One blow from a stone, with everything its powers add to it.
        func strike(_ s: RefLandmark, _ target: RefErasure, _ dmg: Int) {
            var d = dmg
            if s.has(.reap) && (s.syn(.executioner) ? target.hp * 4 < target.maxhp * 3 : target.hp * 2 < target.maxhp) { d *= 2 }
            if (s.syn(.icicle) && target.slow > 0) || (s.syn(.knell) && target.stun > 0) { d = d * 3 / 2 }
            /// What a hit leaves on an erasure besides the damage.
            func afflict(_ o: RefErasure) {
                if o.dead { return }
                if s.kind == "D" && o.stun == 0 { o.stunFor(4) }
                if s.syn(.steam) && o.stun == 0 { o.stunFor(2) }
                if s.has(.curse) { o.cursed = 8 }
                if s.has(.burn) { o.burn = 3; o.burnDmg = max(o.burnDmg, max(1, d / 3)) }
                if s.has(.poison) { o.poison = s.syn(.plague) ? 16 : 8; o.poisonDmg = max(o.poisonDmg, max(1, d / 5)) }
                if s.has(.slow) && o.kind != 7 { o.slow = 4 }
                if s.has(.push) && o.pushCD == 0 && o.kind != 3, let here = dist[o.p] {
                    // back the way it came: the neighbouring tile furthest from the stones
                    var bestD = here, bestP: Cell? = nil
                    for (a, b) in fourWays {
                        let q = Cell(o.p.c + a, o.p.r + b)
                        if let dd = dist[q], dd > bestD, landmarkAt[q] == nil { bestD = dd; bestP = q }
                    }
                    if let q = bestP { o.p = q; o.pushCD = 5 }
                }
            }
            let burst = s.kind == "S" || s.has(.blast)
            let carries = s.syn(.inferno) || s.syn(.miasma) || s.syn(.shockwave)
            if burst {
                for o in erasures where o !== target && !o.dead && o.kind != 3 && abs(o.p.c - target.p.c) + abs(o.p.r - target.p.r) <= 1 {
                    hurt(o, max(1, d / 2), s)
                    if carries { afflict(o) }
                }
            }
            ev.append(.shot(from: s.cell, to: target.p, splash: burst))
            hurt(target, d, s)
            if s.has(.chain) {
                var n = 0
                let most = s.syn(.conductor) || s.syn(.storm) ? 4 : 2
                for o in erasures where o !== target && !o.dead && n < most && abs(o.p.c - target.p.c) + abs(o.p.r - target.p.r) <= 2 {
                    ev.append(.shot(from: target.p, to: o.p, splash: false)); hurt(o, max(1, d / 2), s); n += 1
                    if curios.contains(.skewering) && rng.int(4) == 0 { hurt(o, max(1, d / 2), s) }
                }
            }
            afflict(target)
        }
        // stones act
        for s in landmarks {
            if s.yields > 0 && tick % 3 == 0 {
                // a harvester works through the night, one draw at a time; a tile gives out when it is emptied
                s.nodes.removeAll { let ch = at($0.c, $0.r); return !(ch == "o" || ch == "s" || ch == "g") }
                if !s.nodes.isEmpty {
                    let cell = s.nodes[s.harvests % s.nodes.count]; s.harvests += 1
                    let ch = at(cell.c, cell.r)
                    let k = ch == "o" ? "tar" : ch == "s" ? "salt" : "glass"
                    let left = nodeStock[cell] ?? RefGame.nodeSize
                    let amt = min(left, harvestAmount * s.yields)
                    res[k]! += amt; nightGained[k, default: 0] += amt
                    nodeStock[cell] = left - amt
                    let gone = left - amt <= 0
                    if gone { island.g[cell.r][cell.c] = "."; depleted += 1; terrainVersion += 1; pendingField = true }
                    ev.append(.harvest(cell: s.cell, kind: k, amount: amt, emptied: gone ? cell : nil))
                    if curios.contains(.replenishing) { s.hp = s.maxhp }
                }
            }
            if s.has(.regen) && tick % 2 == 0 && s.hp < s.maxhp { s.hp = min(s.maxhp, s.hp + max(1, s.maxhp / 40)) }
            if s.heal > 0 {
                if s.has(.healer) {
                    for o in landmarks where o !== s && o.hp < o.maxhp && RefGame.inRange(s.reach, s.c, s.r, o.c, o.r) { o.hp = min(o.maxhp, o.hp + s.heal) }
                } else {
                    for (a, b) in fourWays {
                        if let o = landmarkAt[Cell(s.c + a, s.r + b)], o.hp < o.maxhp { o.hp = min(o.maxhp, o.hp + s.heal) }
                    }
                }
            }
            if s.has(.toll) && tick % 6 == 0 {
                for g in erasures where !g.dead && g.stun == 0 && RefGame.inRange(s.reach, s.c, s.r, g.p.c, g.p.r) { g.stunFor(s.syn(.deepFreeze) ? 4 : 2) }
            }
            if s.atk == 0 || (s.kind == "R" && tick % 2 == 1) { continue }
            let strikes = (s.kind == "H" ? 2 : 1) * (s.has(.haste) ? 2 : 1)
            var dmg = s.atk
            if s.has(.rage) { dmg += s.atk * (s.maxhp - s.hp) / max(1, s.maxhp) }
            let r2 = (s.reach + 0.5) * (s.reach + 0.5)
            for _ in 0..<strikes {
                var inR: [(Int, RefErasure)] = []
                for g in erasures where !g.dead {
                    let d = (g.p.c - s.c) * (g.p.c - s.c) + (g.p.r - s.r) * (g.p.r - s.r)      // straight-line distance, squared
                    if Double(d) <= r2 { inR.append((d, g)) }
                }
                if inR.isEmpty { break }
                if s.aim == 1 { inR.sort { $0.1.hp != $1.1.hp ? $0.1.hp > $1.1.hp : $0.1.id < $1.1.id } }
                else if s.aim == 2 { inR.sort { $0.1.hp != $1.1.hp ? $0.1.hp < $1.1.hp : $0.1.id < $1.1.id } }
                else { inR.sort { $0.0 != $1.0 ? $0.0 < $1.0 : ($0.1.hp != $1.1.hp ? $0.1.hp < $1.1.hp : $0.1.id < $1.1.id) } }
                let n = s.has(.volley) ? min(3, inR.count) : 1
                let each = n > 1 ? max(1, dmg * 6 / 10) : dmg
                for k in 0..<n { strike(s, inR[k].1, each) }
                if s.has(.pierce) && inR.count > n { strike(s, inR[n].1, each) }
            }
        }
        if pendingField { pendingField = false; dist = field() }
        erasures.removeAll { $0.dead }
        // gaps act
        var changed = false
        var fighters = false; _ = fighters
        for g in erasures {
            if g.dead { continue }
            if g.stun > 1 { g.stun -= 1; continue }
            if g.stun == 1 { g.stun = 0 }
            if tick % g.every != 0 { continue }
            if g.slow > 0 { g.slow -= 1; if tick % (2 * g.every) != 0 { continue } }        // slowed: every other turn
            let c = g.p.c, r = g.p.r
            var tg: RefLandmark? = nil
            for (a, b) in fourWays {
                // an Object beside a silence draws the attack; otherwise the weakest stone is struck
                guard let s = landmarkAt[Cell(c + a, r + b)] else { continue }
                if tg == nil { tg = s; continue }
                let sObj = s.kind == "W" || s.has(.lure), tObj = tg!.kind == "W" || tg!.has(.lure)
                if (sObj && !tObj) || (sObj == tObj && s.hp < tg!.hp) { tg = s }
            }
            if let s = tg {
                var blow = g.atk
                // a wave that drags on turns ugly: no stalemates
                if tick > 600 { blow *= 1 << min(6, (tick - 500) / 100) }
                if landmarks.contains(where: { $0.has(.weaken) && RefGame.inRange($0.reach, $0.c, $0.r, c, r) }) { blow = max(1, blow * 2 / 3) }
                if curios.contains(.sheathing) { blow = max(1, blow * 4 / 5) }
                if g.kind == 3 { blow = min(blow, max(1, s.maxhp / 4)) }
                s.hp -= s.has(.armour) ? max(1, blow * 2 / 3) : blow
                ev.append(.struck(landmark: s.cell))
                if s.thorn > 0 { g.hp -= s.thorn; s.dealt += s.thorn }
                if g.hp <= 0 { broke(g) }
                if s.hp <= 0 { removeLandmark(s); changed = true; nightLost.append(s.word); ev.append(.landmarkLost(cell: s.cell, word: s.word)); fighters = landmarks.contains { $0.kind != "N" } }
                continue
            }
            if let here = dist[g.p] {
                var bestD = Int.max
                var bestP: Cell? = nil
                for (a, b) in fourWays {
                    let p = Cell(c + a, r + b)
                    if let d = dist[p] {
                        if d < bestD || (d == bestD && (p.c, p.r) < (bestP!.c, bestP!.r)) { bestD = d; bestP = p }
                    }
                }
                if let p = bestP, bestD < here { g.p = p }
                continue
            }
            // no route: head straight for the nearest stone and unmake whatever is in the way
            if landmarks.isEmpty { break }
            var near = landmarks[0].cell
            var nd = Int.max
            for s in landmarks {
                let d = abs(s.c - c) + abs(s.r - r)
                if d < nd { nd = d; near = s.cell }
            }
            let step: Cell
            if abs(near.c - c) >= abs(near.r - r) && near.c != c { step = Cell(c + (near.c > c ? 1 : -1), r) }
            else { step = Cell(c, r + (near.r > r ? 1 : -1)) }
            let ch = at(step.c, step.r)
            if let blocker = landmarkAt[step] {
                // a stone in the way of a silence with no other route is struck, whatever it is
                blocker.hp -= g.atk
                ev.append(.struck(landmark: blocker.cell))
                if blocker.hp <= 0 { removeLandmark(blocker); changed = true; nightLost.append(blocker.word); ev.append(.landmarkLost(cell: blocker.cell, word: blocker.word)); fighters = landmarks.contains { $0.kind != "N" } }
            }
            else if walk(step.c, step.r) { g.p = step }
            else if "#Tw~osg".contains(ch) && step.c >= 0 && step.r >= 0 && step.c < COLS && step.r < ROWS {
                let left = (blockHP[step] ?? 24) - g.atk
                blockHP[step] = left
                if left <= 0 { island.g[step.r][step.c] = "."; changed = true; terrainVersion += 1; ev.append(.unmade(cell: step)) }
            } else if ch == "X" { g.p = step }
        }
        erasures.removeAll { $0.dead }
        if changed { rebearing(); dist = field() }
        if landmarks.isEmpty { phase = .lost; finishReport(); return ev }
        if erasures.isEmpty && erasuresToCome == 0 { dawn() }
        return ev
    }
    private func finishReport() {
        report = DawnReport()
        report.night = night; report.kills = nightKills; report.lost = nightLost
    }
    private func dawn() {
        finishReport()
        for s in landmarks {
            if s.kind == "B" { let g = max(1, s.base / 8); s.grow += g }
            if s.has(.grow) { s.grow += s.syn(.evergreen) ? 4 : 2 }
            s.stats()
            // a night's wear mostly stays: stones mend a tenth by themselves, far more beside something that feeds them
            if s.cursed { continue }
            let fed = landmarks.contains { $0 !== s && $0.has(.feed) && RefGame.inRange($0.reach, $0.c, $0.r, s.c, s.r) }
            s.hp = min(s.maxhp, s.hp + ceilDiv(s.maxhp * ((fed ? 3 : 0) + (curios.contains(.oilskin) ? 2 : 0) + (perks.contains("seasoned") ? 1 : 0)), 10))
        }
        for (k, v) in nightGained { report.gained[k, default: 0] += v }
        nightGained = [:]
        erasures = []
        if night >= NIGHTS && !endless { phase = .won; return }
        phase = .dawn
    }
    /// From the dawn summary into the next day.
    func nextDay() {
        guard phase == .dawn else { return }
        night += 1; rack = refill(rack); freeSwap = true; bonusSwapLeft = perks.contains("swap"); phase = .day; rerolls = max(0, rerolls - 1); rerollsToday = 0
        // past the last wave there is no more building: the next wave simply comes
        if endless { beginNight() }
    }
    /// Run the whole night at once (tests and bots).
    func runNight() -> Phase {
        beginNight()
        while phase == .night { _ = nightTick() }
        if phase == .dawn { nextDay() }
        return phase
    }
}
/// Tiles: "." open ground, "~" sea, "X" the blank (where gaps come from), "#" rock, "T" pines,
/// "w" inland water, "=" bridge, "o" tar, "s" salt, "g" sea glass.
struct RefIsland {
    var g: [[Character]]
    var lanes: [Lane]
    var paths: [[Cell]]
    var attempt: Int
    var tier: Int

    func at(_ c: Int, _ r: Int) -> Character {
        if c < 0 || r < 0 || c >= COLS || r >= ROWS { return "~" }
        return g[r][c]
    }
}

private func smooth(_ t: Double) -> Double { return t * t * (3 - 2 * t) }

/// A soft random field over the grid, from a coarse lattice of random values.
private func noiseField(_ rng: inout RNG, _ gw: Int, _ gh: Int) -> [[Double]] {
    var lat = [[Double]](repeating: [Double](repeating: 0, count: gw), count: gh)
    for j in 0..<gh { for i in 0..<gw { lat[j][i] = rng.unit() } }
    var out = [[Double]](repeating: [Double](repeating: 0, count: COLS), count: ROWS)
    for r in 0..<ROWS {
        for c in 0..<COLS {
            let fx = (Double(c) + 0.5) / Double(COLS) * Double(gw) - 0.5
            let fy = (Double(r) + 0.5) / Double(ROWS) * Double(gh) - 0.5
            let x0 = Int(floor(fx)), y0 = Int(floor(fy))
            let tx = smooth(fx - Double(x0)), ty = smooth(fy - Double(y0))
            func v(_ i: Int, _ j: Int) -> Double { return lat[min(gh - 1, max(0, j))][min(gw - 1, max(0, i))] }
            let a = v(x0, y0) * (1 - tx) + v(x0 + 1, y0) * tx
            let b = v(x0, y0 + 1) * (1 - tx) + v(x0 + 1, y0 + 1) * tx
            // stretch the contrast a little: plain interpolation is flatter than the lattice
            out[r][c] = min(1, max(0, 0.5 + (a * (1 - ty) + b * ty - 0.5) * 1.35))
        }
    }
    return out
}

private func wobble(_ rng: inout RNG, _ knots: Int, _ n: Int) -> [Int] {
    var k = [Double]()
    for _ in 0..<knots { k.append(rng.unit()) }
    var out = [Int]()
    for i in 0..<n {
        let f = (Double(i) + 0.5) / Double(n) * Double(knots) - 0.5
        let i0 = Int(floor(f))
        let t = smooth(f - Double(i0))
        let a = k[min(knots - 1, max(0, i0))], b = k[min(knots - 1, max(0, i0 + 1))]
        out.append(a * (1 - t) + b * t > 0.5 ? 1 : 0)
    }
    return out
}

/// Word -> seeded island built from barriers with gates, so lanes and chokepoints are deliberate.
func refGenerateIsland(_ rawWord: String) -> RefIsland {
    let word = rawWord.lowercased()
    let tier = wordTier(word)
    var attempt = 0
    while true {
        if let isl = tryIsland(word, tier, attempt) { return isl }
        attempt += 1
        if attempt > 400 { return fallbackIsland(tier) }
    }
}

private func fallbackIsland(_ tier: Int) -> RefIsland {
    var g = [[Character]](repeating: [Character](repeating: ".", count: COLS), count: ROWS)
    for r in 0..<ROWS { g[r][COLS - 1] = "X"; g[r][COLS - 2] = "X" }
    for r in 0..<ROWS where r != 3 && r != 8 { g[r][22] = "#" }
    g[5][8] = "o"; g[5][9] = "o"; g[2][14] = "s"; g[9][14] = "g"
    let lanes = [Lane(c: COLS - 3, r: 3, side: "E", count: 10 + 4 * tier), Lane(c: COLS - 3, r: 8, side: "E", count: 10 + 4 * tier)]
    return RefIsland(g: g, lanes: lanes, paths: [[Cell(COLS - 3, 3), Cell(17, 5)], [Cell(COLS - 3, 8), Cell(17, 6)]], attempt: -1, tier: tier)
}

private func tryIsland(_ word: String, _ tier: Int, _ attempt: Int) -> RefIsland? {
    var rng = RNG(UInt64(fnv(word)) &+ UInt64(attempt) &* 7919)
    var g = [[Character]](repeating: [Character](repeating: ".", count: COLS), count: ROWS)
    let main: Character = rng.unit() < 0.5 ? "E" : "W"
    var sides: [Character] = [main]
    if tier >= 4 { sides.append(rng.unit() < 0.5 ? "N" : "S") }
    if tier >= 8 { sides.append(main == "E" ? "W" : "E") }
    let low = noiseField(&rng, 6, 4), mid = noiseField(&rng, 11, 6)
    for r in 0..<ROWS {
        for c in 0..<COLS {
            var nx = (Double(c) + 0.5 - Double(COLS) / 2) / (Double(COLS) / 2)
            var ny = (Double(r) + 0.5 - Double(ROWS) / 2) / (Double(ROWS) / 2)
            if (nx > 0 && sides.contains("E")) || (nx < 0 && sides.contains("W")) { nx *= 0.25 }
            if (ny > 0 && sides.contains("S")) || (ny < 0 && sides.contains("N")) { ny *= 0.25 }
            let v = nx * nx * 0.9 + ny * ny * 0.9 + (low[r][c] - 0.5) * 0.6 + (mid[r][c] - 0.5) * 0.22
            if v > 0.8 { g[r][c] = "~" }
        }
    }
    let wobR = wobble(&rng, 4, ROWS), wobC = wobble(&rng, 7, COLS)
    for r in 0..<ROWS {
        for c in 0..<COLS {
            if (sides.contains("E") && c >= COLS - 2 - wobR[r]) || (sides.contains("W") && c <= 1 + wobR[r])
                || (sides.contains("N") && r <= wobC[c]) || (sides.contains("S") && r >= ROWS - 1 - wobC[c]) { g[r][c] = "X" }
        }
    }
    func A(_ c: Int, _ r: Int) -> Character {
        if c < 0 || r < 0 || c >= COLS || r >= ROWS { return "~" }
        return g[r][c]
    }
    func free(_ c: Int, _ r: Int) -> Bool { return A(c, r) == "." }
    var reserved = Set<Cell>()
    let nerasure = 1 + (tier + 1) / 3
    var usedRiver = false

    func barrier(_ vertical: Bool, _ pos: Int) {
        let n = vertical ? ROWS : COLS
        var line: [Cell] = []
        var p = pos
        for k in 0..<n {
            if k % 3 == 2 && rng.unit() < 0.6 {
                let p2 = min(pos + 2, max(pos - 2, p + (rng.unit() < 0.5 ? -1 : 1)))
                if p2 != p { line.append(vertical ? Cell(p, k) : Cell(k, p)); p = p2 }
            }
            line.append(vertical ? Cell(p, k) : Cell(k, p))
        }
        let idx = line.indices.filter { free(line[$0].c, line[$0].r) }
        if idx.count < 6 { return }
        let river = !usedRiver && rng.unit() < 0.55
        if river { usedRiver = true }
        // split the barrier into stretches, one gate in each
        var chunks: [[Int]] = []
        let q = idx.count / nerasure, rem = idx.count % nerasure
        var start = 0
        for i in 0..<nerasure {
            let len = q + (i < rem ? 1 : 0)
            chunks.append(Array(idx[start..<(start + len)]))
            start += len
        }
        var gates = Set<Int>()
        for ch in chunks where !ch.isEmpty {
            let lo = ch.count / 4, hi = max(ch.count / 4 + 1, 3 * ch.count / 4)
            let gi = ch[rng.int(lo, hi)]
            gates.insert(gi)
            if !river && tier >= 5 && rng.unit() < 0.5 && idx.contains(gi + 1) { gates.insert(gi + 1) }
        }
        var mats: [Character] = []
        for _ in chunks { mats.append(rng.unit() < 0.6 ? "#" : "T") }
        for (ci, ch) in chunks.enumerated() {
            for i in ch {
                let cell = line[i]
                if gates.contains(i) {
                    if river { g[cell.r][cell.c] = "=" }
                    for a in -1...1 { for b in -1...1 { reserved.insert(Cell(cell.c + a, cell.r + b)) } }
                } else {
                    g[cell.r][cell.c] = river ? "w" : mats[ci]
                }
            }
        }
        if river {      // a bridge needs open ground at both ends
            for i in gates {
                let cell = line[i]
                let ends: [(Int, Int)] = vertical ? [(-1, 0), (1, 0)] : [(0, -1), (0, 1)]
                for (a, b) in ends {
                    let ch = A(cell.c + a, cell.r + b)
                    if ch == "#" || ch == "T" || ch == "w" { g[cell.r + b][cell.c + a] = "." }
                }
            }
        }
    }
    if main == "E" {
        barrier(true, Int(Double(COLS) * 0.68))
        if tier >= 2 { barrier(true, Int(Double(COLS) * 0.36)) }
    } else {
        barrier(true, Int(Double(COLS) * 0.32))
        if tier >= 2 { barrier(true, Int(Double(COLS) * 0.64)) }
    }
    if sides.contains("N") { barrier(false, Int(Double(ROWS) * 0.36)) }
    if sides.contains("S") { barrier(false, Int(Double(ROWS) * 0.62)) }

    func cells() -> [Cell] {
        var out: [Cell] = []
        for r in 0..<ROWS { for c in 0..<COLS where g[r][c] == "." && !reserved.contains(Cell(c, r)) { out.append(Cell(c, r)) } }
        return out
    }
    func coastal(_ c: Int, _ r: Int) -> Bool {
        for (a, b) in fourWays where A(c + a, r + b) == "~" { return true }
        return false
    }
    // loose rocks and copses for cover and variety
    for _ in 0..<(4 + tier / 2) {
        let cs = cells()
        if cs.isEmpty { break }
        let o = cs[rng.int(cs.count)]
        let m: Character = rng.unit() < 0.55 ? "#" : "T"
        let shape: [(Int, Int)] = [(0, 0), (1, 0), (0, 1), (1, 1), (-1, 0)]
        let n = rng.int(1, m == "#" ? 4 : 5)
        for (a, b) in shape.prefix(n) where free(o.c + a, o.r + b) && !reserved.contains(Cell(o.c + a, o.r + b)) {
            g[o.r + b][o.c + a] = m
        }
    }
    func grow(_ ch: Character, _ startCell: Cell, _ n: Int) {
        var todo = [startCell]
        var placed = 0
        while !todo.isEmpty && placed < n {
            let p = todo.remove(at: rng.int(todo.count))
            if free(p.c, p.r) && !reserved.contains(p) {
                g[p.r][p.c] = ch
                placed += 1
                todo += [Cell(p.c + 1, p.r), Cell(p.c - 1, p.r), Cell(p.c, p.r + 1), Cell(p.c, p.r - 1)]
            }
        }
    }
    let size = max(2, 6 - tier / 2)
    let inland = cells().filter { p in
        if coastal(p.c, p.r) { return false }
        for a in [-2, 0, 2] { for b in [-2, 0, 2] { let ch = A(p.c + a, p.r + b); if ch == "~" || ch == "X" { return false } } }
        return true
    }
    if !inland.isEmpty { grow("o", inland[rng.int(inland.count)], size) }
    var shore = cells().filter { coastal($0.c, $0.r) }
    if !shore.isEmpty { grow("s", shore[rng.int(shore.count)], size) }
    shore = cells().filter { coastal($0.c, $0.r) }
    if !shore.isEmpty { grow("g", shore[rng.int(shore.count)], max(2, size - 1)) }

    // check it plays: one connected island, and every lane opens onto it
    func walk(_ c: Int, _ r: Int) -> Bool { let ch = A(c, r); return ch == "." || ch == "=" }
    var ground: [Cell] = []
    for r in 0..<ROWS { for c in 0..<COLS where walk(c, r) { ground.append(Cell(c, r)) } }
    var visited = Set<Cell>()
    var best: [Cell] = []
    for p in ground where !visited.contains(p) {
        var stack = [p]
        var cur = [p]
        visited.insert(p)
        while let q = stack.popLast() {
            for (a, b) in fourWays {
                let n = Cell(q.c + a, q.r + b)
                if walk(n.c, n.r) && !visited.contains(n) { visited.insert(n); stack.append(n); cur.append(n) }
            }
        }
        if cur.count > best.count { best = cur }
    }
    let seen = Set(best)
    let spawn = best.filter { p in
        if g[p.r][p.c] != "." { return false }
        for (a, b) in fourWays where A(p.c + a, p.r + b) == "X" { return true }
        return false
    }
    if spawn.count < 4 || ground.count < 150 || Double(seen.count) < 0.88 * Double(ground.count) { return nil }
    // need some room to build, and all three resources reachable
    var haveO = false, haveS = false, haveG = false
    for p in best {
        for (a, b) in fourWays {
            let ch = A(p.c + a, p.r + b)
            if ch == "o" { haveO = true } else if ch == "s" { haveS = true } else if ch == "g" { haveG = true }
        }
    }
    if !(haveO && haveS && haveG) { return nil }

    // lanes: runs of open tiles along the blank edge
    var runs: [[Cell]] = []
    var left = Set(spawn)
    let order = spawn.sorted { ($0.c, $0.r) < ($1.c, $1.r) }
    for s in order where left.contains(s) {
        left.remove(s)
        var stack = [s]
        var run = [s]
        while let q = stack.popLast() {
            for a in -1...1 { for b in -1...1 {
                let n = Cell(q.c + a, q.r + b)
                if left.contains(n) { left.remove(n); stack.append(n); run.append(n) }
            } }
        }
        runs.append(run.sorted { ($0.c, $0.r) < ($1.c, $1.r) })
    }
    func sortRuns() { runs = runs.enumerated().sorted { $0.element.count != $1.element.count ? $0.element.count > $1.element.count : $0.offset < $1.offset }.map { $0.element } }
    sortRuns()
    let want = (tier + 1) / 2
    while runs.count < want && runs[0].count >= 6 {
        let big = runs.removeFirst()
        runs.append(Array(big[0..<(big.count / 2 - 1)]))
        runs.append(Array(big[(big.count / 2 + 1)...]))
        sortRuns()
    }
    let nl = min(runs.count, want)
    let total = 14 + 5 * tier
    var totLen = 0
    for run in runs.prefix(nl) { totLen += run.count }
    var sx = 0.0, sy = 0.0
    for p in best { sx += Double(p.c); sy += Double(p.r) }
    let cx = sx / Double(best.count), cy = sy / Double(best.count)
    var target = best[0]
    var bd = Double.infinity
    for p in best.sorted(by: { ($0.r, $0.c) < ($1.r, $1.c) }) {
        let d = (Double(p.c) - cx) * (Double(p.c) - cx) + (Double(p.r) - cy) * (Double(p.r) - cy)
        if d < bd { bd = d; target = p }
    }
    var par: [Cell: Cell] = [:]
    var known: Set<Cell> = [target]
    var queue = [target]
    var head = 0
    while head < queue.count {
        let cur = queue[head]; head += 1
        for (a, b) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let n = Cell(cur.c + a, cur.r + b)
            if walk(n.c, n.r) && !known.contains(n) { known.insert(n); par[n] = cur; queue.append(n) }
        }
    }
    var lanes: [Lane] = []
    var paths: [[Cell]] = []
    for run in runs.prefix(nl) {
        if run.isEmpty { return nil }
        let m = run[run.count / 2]
        var side = sides[0]
        var sd = Int.max
        for s in sides {
            let d: Int
            switch s { case "E": d = COLS - 1 - m.c; case "W": d = m.c; case "N": d = m.r; default: d = ROWS - 1 - m.r }
            if d < sd { sd = d; side = s }
        }
        let share = (Double(total) * Double(run.count) / Double(totLen)).rounded(.toNearestOrEven)
        lanes.append(Lane(c: m.c, r: m.r, side: side, count: max(3, Int(share))))
        var path: [Cell] = []
        var cur: Cell? = m
        while let c0 = cur, known.contains(c0) { path.append(c0); cur = par[c0] }
        paths.append(path)
    }
    if lanes.count < want { return nil }
    for p in paths where p.count < 6 { return nil }
    return RefIsland(g: g, lanes: lanes, paths: paths, attempt: attempt, tier: tier)
}
// ---- reference engine: end ----

// =====================================================================================================================
// The check. Old and new engines play the same games side by side; after every action and every beat the whole
// observable state of both is written out as a list of whole numbers and the two lists are compared.
//   core_test equiv_engine            2,000 games (EQUIV_GAMES=n for another count, EQUIV_FROM=k to start at game k)
// Prints "games N, actions A, beats B, comparisons C, different D". D must be 0. Ends with controls that must differ.
// The bot is seeded by the game's number alone and never reads a dictionary or set in hash order, so every run plays
// the same games whatever the hash seed; the engines' own dictionaries and sets are seeded per process as usual.
// =====================================================================================================================

protocol EqLandmark: AnyObject {
    var word: String { get }
    var c: Int { get }
    var r: Int { get }
    var kind: Character { get }
    var base: Int { get }
    var bonus: Int { get }
    var tells: [String] { get }
    var atkAdd: Int { get set }
    var hpAdd: Int { get set }
    var grow: Int { get }
    var healAdd: Int { get }
    var gifts: [Power] { get }
    var combos: [Synergy] { get }
    var powers: [Power] { get }
    var reachAdd: Double { get }
    var hp: Int { get set }
    var maxhp: Int { get }
    var atk: Int { get }
    var yields: Int { get }
    var heal: Int { get }
    var thorn: Int { get }
    var reach: Double { get }
    var dealt: Int { get }
    var cell: Cell { get }
    var initial: Character { get }
    var sig: Power? { get }
    var litReach: Double { get }
    var inspired: Bool { get }
    var kin: Bool { get }
    var aim: Int { get set }
    var lineBoost: Int { get }
    var vulgar: Int { get }
    var cursed: Bool { get }
    var slots: Int { get }
    var curios: Set<Curio> { get }
    var nodes: [Cell] { get }
    var harvests: Int { get }
    var warcried: Bool { get }
    var power: Int { get }
    func has(_ g: Power) -> Bool
    func syn(_ y: Synergy) -> Bool
    func stats()
}
protocol EqErasure: AnyObject {
    var id: Int { get }
    var p: Cell { get }
    var from: Cell { get }
    var hp: Int { get set }
    var maxhp: Int { get }
    var atk: Int { get }
    var every: Int { get }
    var stun: Int { get }
    var burn: Int { get }
    var burnDmg: Int { get }
    var slow: Int { get }
    var poison: Int { get }
    var poisonDmg: Int { get }
    var pushCD: Int { get }
    var cursed: Int { get }
    var stuns: Int { get }
    var kind: Int { get }
    var dead: Bool { get }
}
protocol EqIsland {
    var g: [[Character]] { get set }
    var lanes: [Lane] { get }
    var paths: [[Cell]] { get }
    var attempt: Int { get }
    var tier: Int { get }
    func at(_ c: Int, _ r: Int) -> Character
}
/// Everything Core/Game.swift exports. That both classes conform is itself a check that no signature changed.
protocol EqGame: AnyObject {
    associatedtype S: EqLandmark
    associatedtype G: EqErasure
    associatedtype I: EqIsland
    static func restore(lex: Lexicon, from o: [String: Any]) -> Self?
    static func inRange(_ reach: Double, _ c: Int, _ r: Int, _ gc: Int, _ gr: Int) -> Bool
    static func price(_ list: [Int], _ n: Int) -> Int
    var lex: Lexicon { get }
    var word: String { get }
    var tier: Int { get }
    var island: I { get set }
    var rng: RNG { get set }
    var landmarks: [S] { get }
    var night: Int { get set }
    var phase: Phase { get set }
    var rackSize: Int { get set }
    var buildLimit: Int { get set }
    var rack: [Character] { get set }
    var res: [String: Int] { get set }
    var blockHP: [Cell: Int] { get set }
    var freeLandmarks: [String] { get set }
    var kills: Int { get set }
    var bearings: [(word: String, cells: [Cell])] { get set }
    var freeSwap: Bool { get set }
    var letterBonus: [Int] { get set }
    var report: DawnReport { get set }
    var terrainVersion: Int { get set }
    var wealthKills: Int { get set }
    var longestLine: Int { get set }
    var perks: Set<String> { get set }
    var mastered: Set<String> { get set }
    var endless: Bool { get set }
    var depleted: Int { get set }
    var nodeStock: [Cell: Int] { get set }
    var score: Int { get }
    var bossTonight: Bool { get }
    var nightGained: [String: Int] { get set }
    var erasures: [G] { get }
    var tick: Int { get }
    var erasuresToCome: Int { get }
    var engraveCost: Int { get }
    var curios: [Curio] { get }
    var curioOffer: [Curio] { get set }
    var rerolls: Int { get set }
    var harvestBonus: Int { get set }
    var rackBuys: Int { get set }
    var harvestBuys: Int { get set }
    var letterBuys: Int { get set }
    var hintsUsed: Int { get set }
    var rerollsToday: Int { get set }
    var rackCost: Int { get }
    var harvestCost: Int { get }
    var draftCost: Int { get }
    var rerollCost: Int { get }
    var harvestAmount: Int { get }
    var undoWord: String? { get }
    var hintCost: Int { get }
    var bonusSwapLeft: Bool { get set }
    var canFight: Bool { get }
    func stayOn()
    func power(_ w: String) -> Int
    func letterValue(_ ch: Character) -> Int
    func letterTier(_ ch: Character) -> Int
    func tierCost(_ ch: Character) -> Int?
    func engrave(_ ch: Character) -> Bool
    func buyRack() -> Bool
    func buyHarvest() -> Bool
    func openDraft() -> Bool
    func reroll() -> Bool
    func pickCurio(_ i: Int) -> Bool
    func addCurio(_ r: Curio)
    func canMove(_ cell: Cell) -> Bool
    func move(from: Cell, to: Cell) -> String?
    func bearingPreview(_ ch: Character, at cell: Cell, ignoring: Cell?) -> (word: String, bonus: Int)?
    func shuffleRack(keeping usedIdx: [Int]) -> [Int]
    func undoPlace() -> String?
    func rawDraw() -> [Character]
    func draw() -> [Character]
    func refill(_ kept: [Character]) -> [Character]
    func at(_ c: Int, _ r: Int) -> Character
    func landmark(_ c: Int, _ r: Int) -> S?
    func isOpen(_ c: Int, _ r: Int) -> Bool
    func canSpell(_ w: String) -> Bool
    func place(_ raw: String, _ c: Int, _ r: Int, free: Bool) -> String?
    func tell(_ raw: String, _ c: Int, _ r: Int) -> String?
    func giftFor(_ w: String, on s: S?) -> Power?
    func tellingEffect(_ w: String, on s: S?) -> String
    func rebearing()
    func inBearing(_ cell: Cell) -> Bool
    func payHint(free: Bool) -> Bool
    func swapRack(keeping held: [Int]) -> Bool
    func snapshot() -> [String: Any]
    func gather(c: Int, r: Int, reach: Double, cap: Int) -> [String: Int]
    func walk(_ c: Int, _ r: Int) -> Bool
    func routes(ifLandmarkAt cell: Cell?, without: Cell?) -> [[Cell]]
    func field() -> [Cell: Int]
    func predictedRoute(_ lane: Lane) -> [Cell]
    func laneCount(_ lane: Lane, night n: Int) -> Int
    func beginNight()
    func laneMix(_ lane: Lane, night n: Int) -> (plain: Int, heavy: Int, quick: Int)
    func nightTick() -> [NightEvent]
    func nextDay()
    func runNight() -> Phase
}
extension RefLandmark: EqLandmark {}
extension RefErasure: EqErasure {}
extension RefIsland: EqIsland {}
extension RefGame: EqGame {}
extension Landmark: EqLandmark {}
extension Erasure: EqErasure {}
extension Island: EqIsland {}
extension Game: EqGame {}

/// The state of an engine, written out as whole numbers. `marks` remembers where each part starts, to name a difference.
private struct EqRec {
    var v: [Int] = []
    /// The distance field: each tile that has a way and its steps, sorted by tile.
    var field: [Int] = []
    /// The distance field once more, in dictionary order (filled only under deterministic hashing).
    var order: [Int] = []
    var marks: [(Int, String)] = []
    var events = [Int](repeating: 0, count: 7)
    var unknown = 0
    mutating func clear() { v.removeAll(keepingCapacity: true); field.removeAll(keepingCapacity: true); order.removeAll(keepingCapacity: true); marks.removeAll(keepingCapacity: true); for i in 0..<7 { events[i] = 0 } }
    mutating func mark(_ name: String) { marks.append((v.count, name)) }
    mutating func i(_ x: Int) { v.append(x) }
    mutating func b(_ x: Bool) { v.append(x ? 1 : 0) }
    mutating func d(_ x: Double) { v.append(Int(truncatingIfNeeded: x.bitPattern)) }
    mutating func s(_ x: String) { v.append(x.utf8.count); for u in x.utf8 { v.append(Int(u)) } }
    mutating func os(_ x: String?) { if let x = x { v.append(1); s(x) } else { v.append(0) } }
    mutating func ch(_ x: Character) { if let a = x.asciiValue { v.append(Int(a)) } else { v.append(-1); s(String(x)) } }
    mutating func chars(_ x: [Character]) { v.append(x.count); for c in x { ch(c) } }
    mutating func cell(_ p: Cell) { v.append(p.c); v.append(p.r) }
    mutating func cells(_ x: [Cell]) { v.append(x.count); for p in x { cell(p) } }
    mutating func strs(_ x: [String]) { v.append(x.count); for t in x { s(t) } }
    mutating func si(_ m: [String: Int]) { v.append(m.count); for k in m.keys.sorted() { s(k); v.append(m[k]!) } }
    mutating func ci(_ m: [Cell: Int]) {
        v.append(m.count)
        for k in m.keys.sorted(by: { ($0.c, $0.r) < ($1.c, $1.r) }) { cell(k); v.append(m[k]!) }
    }
    /// A snapshot as bytes that do not depend on dictionary order: keys sorted, every value with its type.
    mutating func canon(_ x: Any) {
        if let t = x as? Int { v.append(3); v.append(t) }
        else if let t = x as? String { v.append(1); s(t) }
        else if let t = x as? Bool { v.append(2); b(t) }
        else if let t = x as? Double { v.append(4); d(t) }
        else if let t = x as? [String: Any] { v.append(6); v.append(t.count); for k in t.keys.sorted() { s(k); canon(t[k]!) } }
        else if let t = x as? [Any] { v.append(5); v.append(t.count); for e in t { canon(e) } }
        else { unknown += 1 }
    }
    mutating func event(_ e: NightEvent) {
        switch e {
        case .shot(let from, let to, let splash): events[0] += 1; v.append(100); cell(from); cell(to); b(splash)
        case .struck(let landmark): events[1] += 1; v.append(101); cell(landmark)
        case .landmarkLost(let c, let word): events[2] += 1; v.append(102); cell(c); s(word)
        case .erasureGone(let c): events[3] += 1; v.append(103); cell(c)
        case .unmade(let c): events[4] += 1; v.append(104); cell(c)
        case .harvest(let c, let kind, let amount, let emptied):
            events[5] += 1; v.append(105); cell(c); s(kind); v.append(amount)
            if let e = emptied { v.append(1); cell(e) } else { v.append(0) }
        case .bossGone(let c): events[6] += 1; v.append(106); cell(c)
        }
    }
    func part(at index: Int) -> String {
        var name = "start"
        for m in marks where m.0 <= index { name = m.1 }
        return name
    }
}

private func eqPhase(_ p: Phase) -> Int {
    switch p { case .day: return 0; case .night: return 1; case .dawn: return 2; case .won: return 3; case .lost: return 4 }
}

private func eqLandmark<S: EqLandmark>(_ s: S, _ o: inout EqRec) {
    o.s(s.word); o.i(s.c); o.i(s.r); o.ch(s.kind); o.i(s.base); o.i(s.bonus); o.strs(s.tells)
    o.i(s.atkAdd); o.i(s.hpAdd); o.i(s.grow); o.i(s.healAdd)
    o.strs(s.gifts.map { $0.rawValue }); o.strs(s.combos.map { $0.rawValue }); o.strs(s.powers.map { $0.rawValue })
    o.d(s.reachAdd); o.i(s.hp); o.i(s.maxhp); o.i(s.atk); o.i(s.yields); o.i(s.heal); o.i(s.thorn); o.d(s.reach); o.i(s.dealt)
    o.cell(s.cell); o.ch(s.initial); o.s(s.sig?.rawValue ?? "-"); o.d(s.litReach); o.b(s.inspired); o.b(s.kin); o.i(s.aim)
    o.i(s.lineBoost); o.i(s.vulgar); o.b(s.cursed); o.i(s.slots); o.strs(s.curios.map { $0.rawValue }.sorted())
    o.cells(s.nodes); o.i(s.harvests); o.b(s.warcried); o.i(s.power)
}

private func eqErasure<G: EqErasure>(_ g: G, _ o: inout EqRec) {
    o.i(g.id); o.cell(g.p); o.cell(g.from); o.i(g.hp); o.i(g.maxhp); o.i(g.atk); o.i(g.every); o.i(g.stun); o.i(g.burn); o.i(g.burnDmg)
    o.i(g.slow); o.i(g.poison); o.i(g.poisonDmg); o.i(g.pushCD); o.i(g.cursed); o.i(g.stuns); o.i(g.kind); o.b(g.dead)
}

private let eqDeterministic = ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] == "1"

/// The distance field as `field()` returns it, sorted by tile.
/// Under SWIFT_DETERMINISTIC_HASHING=1 the order a dictionary gives its keys up in depends only on what was put in and in
/// which order, so there the order is written down too. Otherwise every dictionary is seeded by its own address (two
/// calls of the old `field` already disagree with each other), and there is no order to keep.
private func eqField<E: EqGame>(_ g: E, _ o: inout EqRec) {
    let f = g.field()
    for k in f.keys.sorted(by: { ($0.c, $0.r) < ($1.c, $1.r) }) { o.field.append(k.c); o.field.append(k.r); o.field.append(f[k]!) }
    if eqDeterministic { for (k, d) in f { o.order.append(k.c); o.order.append(k.r); o.order.append(d) } }
}

/// Compared after every action and every beat.
private func eqCore<E: EqGame>(_ g: E, _ o: inout EqRec) {
    o.mark("scalars")
    o.i(eqPhase(g.phase)); o.i(g.night); o.i(g.tick); o.i(g.rackSize); o.i(g.buildLimit); o.chars(g.rack); o.si(g.res)
    o.strs(g.freeLandmarks); o.i(g.kills); o.b(g.freeSwap); o.i(g.letterBonus.count); for x in g.letterBonus { o.i(x) }
    let rep = g.report
    o.i(rep.night); o.i(rep.kills); o.strs(rep.lost); o.si(rep.gained)
    o.i(g.terrainVersion); o.i(g.wealthKills); o.i(g.longestLine); o.strs(g.perks.sorted()); o.strs(g.mastered.sorted())
    o.b(g.endless); o.i(g.depleted); o.ci(g.nodeStock); o.ci(g.blockHP); o.i(g.score); o.b(g.bossTonight); o.si(g.nightGained)
    o.i(g.erasuresToCome); o.strs(g.curios.map { $0.rawValue }); o.strs(g.curioOffer.map { $0.rawValue })
    o.i(g.rerolls); o.i(g.harvestBonus); o.i(g.rackBuys); o.i(g.harvestBuys); o.i(g.letterBuys); o.i(g.hintsUsed); o.i(g.rerollsToday)
    o.i(g.engraveCost); o.i(g.rackCost); o.i(g.harvestCost); o.i(g.draftCost); o.i(g.rerollCost); o.i(g.harvestAmount); o.i(g.hintCost)
    o.os(g.undoWord); o.b(g.bonusSwapLeft); o.b(g.canFight); o.i(Int(truncatingIfNeeded: g.rng.s))
    o.mark("bearings")
    let be = g.bearings
    o.i(be.count); for x in be { o.s(x.word); o.cells(x.cells) }
    o.mark("landmarks")
    let landmarks = g.landmarks
    o.i(landmarks.count); for s in landmarks { eqLandmark(s, &o) }
    o.mark("erasures")
    let erasures = g.erasures
    o.i(erasures.count); for x in erasures { eqErasure(x, &o) }
    o.mark("tiles")
    // every tile of the map: what stands there, whether it can be walked or built on, which landmark holds it
    for r in 0..<ROWS {
        for c in 0..<COLS {
            o.ch(g.at(c, r))
            var idx = -1
            if let s = g.landmark(c, r) { idx = -2; for (i, t) in landmarks.enumerated() where t === s { idx = i } }
            o.i((g.walk(c, r) ? 1 : 0) + (g.isOpen(c, r) ? 2 : 0) + 4 * (idx + 2))
        }
    }
    o.mark("snapshot")
    o.canon(g.snapshot())
}

/// What the bot asks both engines after every day action (and every thirty-second beat).
private struct EqProbe {
    var cells: [Cell] = []
    var word = ""
    var telling = ""
    var letter: Character = "a"
    var ghost: Cell? = nil
    var without: Cell? = nil
    /// Whether this asking includes the routes (one lane's predicted route, and all of them with a ghost landmark).
    var routes = false
    var lane = 0
}

private func eqHeavy<E: EqGame>(_ g: E, _ p: EqProbe, _ o: inout EqRec) {
    o.mark("island")
    let isl = g.island
    o.i(isl.attempt); o.i(isl.tier); o.i(isl.lanes.count)
    for l in isl.lanes {
        o.i(l.c); o.i(l.r); o.ch(l.side); o.i(l.count); o.i(g.laneCount(l, night: g.night))
        let m = g.laneMix(l, night: g.night); o.i(m.plain); o.i(m.heavy); o.i(m.quick)
    }
    o.i(isl.paths.count); for q in isl.paths { o.cells(q) }
    for r in 0..<ROWS { o.chars(isl.g[r]); for c in 0..<COLS { o.ch(isl.at(c, r)) } }
    o.ch(isl.at(-1, 0)); o.ch(isl.at(0, ROWS)); o.ch(isl.at(COLS, 3))
    o.mark("beyond the map")
    for r in -2..<(ROWS + 2) { for c in -2..<(COLS + 2) where c < 0 || r < 0 || c >= COLS || r >= ROWS {
        o.ch(g.at(c, r)); o.i((g.walk(c, r) ? 1 : 0) + (g.isOpen(c, r) ? 2 : 0) + (g.landmark(c, r) == nil ? 0 : 4))
    } }
    if p.routes {
        o.mark("routes")
        if !isl.lanes.isEmpty { o.cells(g.predictedRoute(isl.lanes[p.lane % isl.lanes.count])) }
        let rt = g.routes(ifLandmarkAt: p.ghost, without: p.without)
        o.i(rt.count); for q in rt { o.cells(q) }
    }
    o.mark("per tile")
    for r in -1...ROWS { for c in -1...COLS {
        let cell = Cell(c, r)
        o.i((g.canMove(cell) ? 1 : 0) + (g.inBearing(cell) ? 2 : 0))
    } }
    o.mark("queries")
    for (n, cell) in p.cells.enumerated() {
        o.si(g.gather(c: cell.c, r: cell.r, reach: Double(n % 4) + 0.5 * Double(n % 2), cap: 1 + n % 3))
        if let bp = g.bearingPreview(p.letter, at: cell, ignoring: n % 2 == 0 ? nil : p.cells[(n + 1) % p.cells.count]) { o.s(bp.word); o.i(bp.bonus) } else { o.i(-1) }
        o.b(E.inRange(Double(n), cell.c, cell.r, p.cells[0].c, p.cells[0].r))
    }
    o.i(g.power(p.word)); o.b(g.canSpell(p.word)); o.b(g.canSpell(p.telling))
    for u in UInt8(96)...UInt8(123) {
        let ch = Character(UnicodeScalar(u))
        o.i(g.letterValue(ch)); o.i(g.letterTier(ch)); o.i(g.tierCost(ch) ?? -1)
    }
    o.i(E.price([8, 16, 32], g.letterBuys)); o.i(E.price([50, 100], g.rackBuys + 3))
    o.s(g.giftFor(p.telling, on: nil)?.rawValue ?? "-"); o.s(g.tellingEffect(p.telling, on: nil))
    for s in g.landmarks {
        o.s(g.giftFor(p.telling, on: s)?.rawValue ?? "-"); o.s(g.tellingEffect(p.telling, on: s))
        var bits = 0
        for (i, q) in Power.allCases.enumerated() where s.has(q) { bits |= 1 << i }
        o.i(bits)
        bits = 0
        for (i, y) in Synergy.allCases.enumerated() where s.syn(y) { bits |= 1 << i }
        o.i(bits)
    }
}

private enum EqAction {
    case place(String, Int, Int, Bool), setRack([Character]), move(Cell, Cell), undo, tell(String, Int, Int)
    case swap([Int]), shuffle([Int]), buyRack, buyHarvest, engrave(Character), openDraft, reroll, pick(Int), payHint(Bool)
    case addCurio(Curio), aim(Int, Int), boost(Int, Int, Int), setHP(Int, Int), terrain(Int, Int, Character), addRes(Int, Int, Int)
    case draw, rawDraw, refill(Int), rebearing, stayOn, nextDay, beginNight, tick, runNight
    var name: String {
        switch self {
        case .place(_, _, _, let free): return free ? "place free" : "place"
        case .setRack: return "set rack"; case .move: return "move"; case .undo: return "undo"; case .tell: return "tell"
        case .swap: return "swap"; case .shuffle: return "shuffle"; case .buyRack: return "buy rack"; case .buyHarvest: return "buy harvest"
        case .engrave: return "letter upgrade"; case .openDraft: return "open draft"; case .reroll: return "reroll"; case .pick: return "pick curio"
        case .payHint: return "pay hint"; case .addCurio: return "add curio"; case .aim: return "aim"; case .boost: return "strengthen"
        case .setHP: return "wound"; case .terrain: return "edit tile"; case .addRes: return "add stores"; case .draw: return "draw"
        case .rawDraw: return "raw draw"; case .refill: return "refill"; case .rebearing: return "rebearing"; case .stayOn: return "stay on"
        case .nextDay: return "next day"; case .beginNight: return "begin night"; case .tick: return "beat"; case .runNight: return "run night"
        }
    }
}

/// Does one thing to an engine and writes down what the call returned. Returns whether the engine accepted it.
@discardableResult
private func eqAct<E: EqGame>(_ g: E, _ a: EqAction, _ o: inout EqRec) -> Bool {
    o.mark("result of " + a.name)
    switch a {
    case .place(let w, let c, let r, let free): let x = g.place(w, c, r, free: free); o.os(x); return x == nil
    case .setRack(let r): g.rack = r
    case .move(let f, let t): let x = g.move(from: f, to: t); o.os(x); return x == nil
    case .undo: let x = g.undoPlace(); o.os(x); return x != nil
    case .tell(let w, let c, let r): let x = g.tell(w, c, r); o.os(x); return x == nil
    case .swap(let k): let x = g.swapRack(keeping: k); o.b(x); return x
    case .shuffle(let k): let n = g.shuffleRack(keeping: k); o.i(n.count); for x in n { o.i(x) }
    case .buyRack: let x = g.buyRack(); o.b(x); return x
    case .buyHarvest: let x = g.buyHarvest(); o.b(x); return x
    case .engrave(let ch): let x = g.engrave(ch); o.b(x); return x
    case .openDraft: let x = g.openDraft(); o.b(x); return x
    case .reroll: let x = g.reroll(); o.b(x); return x
    case .pick(let i): let x = g.pickCurio(i); o.b(x); return x
    case .payHint(let f): let x = g.payHint(free: f); o.b(x); return x
    case .addCurio(let r): g.addCurio(r)
    case .aim(let i, let v): if i < g.landmarks.count { g.landmarks[i].aim = v }
    case .boost(let i, let atk, let hp): if i < g.landmarks.count { let s = g.landmarks[i]; s.atkAdd += atk; s.hpAdd += hp; s.stats() }
    case .setHP(let i, let hp): if i < g.landmarks.count { let s = g.landmarks[i]; s.hp = max(1, min(s.maxhp, hp)) }
    case .terrain(let c, let r, let ch): g.island.g[r][c] = ch
    case .addRes(let t, let s, let gl): g.res["tar"]! += t; g.res["salt"]! += s; g.res["glass"]! += gl
    case .draw: o.chars(g.draw())
    case .rawDraw: o.chars(g.rawDraw())
    case .refill(let n): o.chars(g.refill(Array(g.rack.prefix(n))))
    case .rebearing: g.rebearing()
    case .stayOn: g.stayOn()
    case .nextDay: g.nextDay()
    case .beginNight: g.beginNight()
    case .tick: let ev = g.nightTick(); o.i(ev.count); for e in ev { o.event(e) }
    case .runNight: o.i(eqPhase(g.runNight()))
    }
    return true
}

/// A saved game, damaged in a way the bot chose, to see that both engines refuse or repair it alike.
private func eqDamage(_ snap: [String: Any], _ kind: Int, _ n: Int) -> [String: Any] {
    var o = snap
    var grid = o["grid"] as? [String] ?? []
    var st = o["stones"] as? [[String: Any]] ?? []
    let odd: [Character] = ["#", "T", ".", "w", "~", "=", "o", "s", "g", "X", "K", "\u{212A}", "é", "Z", " "]
    switch kind {
    case 1, 2:      // other tiles, some of them no tile the game knows
        for k in 0..<(kind == 1 ? 3 : 40) where !grid.isEmpty {
            let r = (n + k * 7) % grid.count
            var row = Array(grid[r])
            if row.isEmpty { continue }
            row[(n / 3 + k * 11) % row.count] = odd[(n + k * (kind == 1 ? 1 : 5)) % (kind == 1 ? 10 : odd.count)]
            grid[r] = String(row)
        }
        o["grid"] = grid
    case 3: if !st.isEmpty { st[n % st.count]["c"] = 99; o["stones"] = st } else { o["rack"] = nil }
    case 4: if !st.isEmpty { st.append(st[n % st.count]); o["stones"] = st } else { o["night"] = 5000 }
    case 5: if !grid.isEmpty { grid[n % grid.count] += "~"; o["grid"] = grid }
    case 6:
        o["rackSize"] = 99; o["res"] = ["tar": -5, "salt": 12, "glass": 3]; o["bonus"] = [Int](repeating: 12, count: 26)
        o["relics"] = (o["relics"] as? [String] ?? []) + ["compass", "bell"]; o["rack"] = "abC é" + (o["rack"] as? String ?? "")
        o["perks"] = ["swap", "nothing"]; o["rng"] = "seven"; o["lbuys"] = -4
    case 7: if !st.isEmpty { st[n % st.count]["hp"] = n % 2 == 0 ? -40 : 100000; st[n % st.count]["reach"] = 1.5; st[n % st.count]["gifts"] = ["burn", "nonsense", "chain"]; o["stones"] = st }
    case 8: if !st.isEmpty { st[n % st.count]["w"] = "quickly"; o["stones"] = st } else { o["word"] = "quickly" }
    case 9: o["free"] = ["oak", "quickly", "zzzz"]; o["offer"] = ["bell", "bell", "nope"]; o["kills"] = "many"; o["freeSwap"] = 1
    default: break
    }
    return o
}

private func eqRestore<E: EqGame>(_ g: E, _ lex: Lexicon, json: Bool, damage: Int, n: Int) -> E? {
    var snap = eqDamage(g.snapshot(), damage, n)
    if json {
        guard let data = try? JSONSerialization.data(withJSONObject: snap), let back = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        snap = back
    }
    return E.restore(lex: lex, from: snap)
}

/// A word with its letters as a set, so the bot can find what a rack spells without calling the engines.
struct EqWord {
    let word: String
    let mask: UInt32
    let bytes: [UInt8]
    init(_ w: String) {
        word = w; bytes = Array(w.utf8)
        var m: UInt32 = 0
        for u in bytes where u >= 97 && u <= 122 { m |= 1 << UInt32(u - 97) }
        mask = m
    }
}

struct EqLists {
    let lex: Lexicon
    var landmarks: [EqWord] = []
    var tellings: [EqWord] = []
    var byTier = [[String]](repeating: [], count: 9)
    var byKind: [[String]] = []
    var byInitial = [[String]](repeating: [], count: 26)
    var powerLandmarks: [String] = []
    var gifts: [String] = []
    var plainTellings: [String] = []
    var lineWords: [String] = []
    static let kindLetters: [Character] = Array("HBWNSKTRDX")
    init(_ lex: Lexicon) {
        self.lex = lex
        byKind = [[String]](repeating: [], count: EqLists.kindLetters.count)
        for w in lex.landmarkWords {
            byTier[wordTier(w)].append(w)
            if w.utf8.count <= 7 {
                landmarks.append(EqWord(w))
                if let k = lex.kind(w), let i = EqLists.kindLetters.firstIndex(of: k) { byKind[i].append(w) }
                if let a = w.utf8.first, a >= 97, a <= 122 { byInitial[Int(a) - 97].append(w) }
            }
        }
        for w in lex.entries.keys.sorted() {
            if lex.flags(w) != 0 && w.utf8.count <= 8 { tellings.append(EqWord(w)); if powerOf(w) == nil { plainTellings.append(w) } }
            if w.utf8.count >= 3 && w.utf8.count <= 4 { lineWords.append(w) }
        }
        for w in lexPowers.keys.sorted() {
            if lex.isLandmark(w) { powerLandmarks.append(w) }
            if lex.flags(w) != 0 { gifts.append(w) }
        }
    }
    func find(_ list: [EqWord], _ rack: [Character], _ bot: inout RNG) -> String? {
        if list.isEmpty { return nil }
        var counts = [Int](repeating: 0, count: 26)
        var have: UInt32 = 0
        for ch in rack { if let a = ch.asciiValue, a >= 97, a <= 122 { counts[Int(a) - 97] += 1; have |= 1 << UInt32(a - 97) } }
        let start = bot.int(list.count)
        var i = start
        repeat {
            let w = list[i]
            if w.mask & ~have == 0 && w.bytes.count <= rack.count {
                var left = counts
                var ok = true
                for u in w.bytes { let k = Int(u) - 97; if k < 0 || k > 25 { ok = false; break }; left[k] -= 1; if left[k] < 0 { ok = false; break } }
                if ok { return w.word }
            }
            i += 1
            if i == list.count { i = 0 }
        } while i != start
        return nil
    }
}

struct EqStats {
    var games = 0, gamesDifferent = 0, actions = 0, beats = 0, compares = 0, different = 0, numbers = 0
    var fieldsAsked = 0
    var restores = 0, restoresRefused = 0, restoresAdopted = 0, nights = 0, endlessWaves = 0, won = 0, lost = 0, capped = 0, unknown = 0
    var maxNight = 0, maxTick = 0, maxLandmarks = 0, maxErasures = 0
    var tiers = [Int](repeating: 0, count: 9)
    var done: [String: Int] = [:], refused: [String: Int] = [:]
    var events = [Int](repeating: 0, count: 7)
    var notes: [String] = []
    var digest: UInt64 = 0xcbf29ce484222325
    /// Games left at the beat where the old engine holds an erasure that can never act again (`nightFrozen`).
    var setAside = 0
}

/// One whole game on both engines. `control` 1 and 2 tamper with the new engine once, to show a difference is seen.
/// Since the endless-night fix the engines are meant to differ once the old one holds an erasure that can never act
/// again (`nightFrozen`, Linux/equiv/equiv_night.swift): with `apart` the game is left at that beat and counted in
/// `setAside`; without it the game is played on, and `after` is given both engines, the first difference and the
/// first such beat when the game is over (`equiv_night` examines exactly those games).
func eqPlay(_ gi: Int, _ L: EqLists, _ st: inout EqStats, control: Int = 0, nightCap: Int = 3000, apart: Bool = true,
            after: ((RefGame, Game, _ difference: String?, _ frozen: String?) -> Void)? = nil) {
    var bot = RNG(UInt64(gi) &* 0x9E3779B1 &+ 4242)
    let tier = gi % 8 + 1
    let word = L.byTier[tier][bot.int(L.byTier[tier].count)]
    let seed = UInt64(bot.int(1 << 16))
    var loadout: [String] = []
    if bot.int(3) == 0 { for _ in 0..<(1 + bot.int(3)) { loadout.append(L.landmarks[bot.int(L.landmarks.count)].word) } }
    talentExtraSlot = bot.int(4) == 0
    var a = RefGame(lex: L.lex, word: word, seed: seed, loadout: loadout)
    var b = Game(lex: L.lex, word: word, seed: seed, loadout: loadout)
    var perks = Set<String>()
    for p in ["salvor", "studious", "seasoned", "swap"] where bot.int(3) == 0 { perks.insert(p) }
    a.perks = perks; b.perks = perks
    if !loadout.isEmpty && bot.int(2) == 0 { a.mastered = [loadout[0]]; b.mastered = [loadout[0]] }
    let rich = bot.int(2) == 0, strong = bot.int(5) < 2, stays = bot.int(10) < 7
    let wavesWanted = 2 + bot.int(4)
    st.games += 1; st.tiers[tier] += 1
    var ra = EqRec(), rb = EqRec()
    var fieldCells: [Int] = [], fieldRows: [[Character]] = [], fieldKept: [Int] = [], orderKept: [Int] = []
    var ok = true
    var tampered = false
    var firstDifference: String? = nil, frozen: String? = nil

    func probe() -> EqProbe {
        var p = EqProbe()
        for _ in 0..<5 { p.cells.append(Cell(bot.int(-1, COLS + 1), bot.int(-1, ROWS + 1))) }
        if let s = a.landmarks.last { p.cells.append(Cell(s.c + bot.int(-1, 2), s.r + bot.int(-1, 2))) } else { p.cells.append(Cell(3, 3)) }
        p.word = L.landmarks[bot.int(L.landmarks.count)].word
        p.telling = bot.int(2) == 0 ? L.gifts[bot.int(L.gifts.count)] : L.tellings[bot.int(L.tellings.count)].word
        p.letter = Character(UnicodeScalar(UInt8(97 + bot.int(26))))
        if bot.int(3) > 0 { p.ghost = p.cells[bot.int(p.cells.count)] }
        if bot.int(3) == 0, !a.landmarks.isEmpty { p.without = a.landmarks[bot.int(a.landmarks.count)].cell } else if bot.int(6) == 0 { p.without = p.cells[0] }
        p.routes = bot.int(2) == 0; p.lane = bot.int(8)
        return p
    }
    /// Compares what was written for the two engines; on a difference the game is given up.
    func compare(_ what: String) {
        st.compares += 1; st.numbers += ra.v.count; st.unknown += ra.unknown + rb.unknown
        // a running digest of everything the old engine did, so runs under different hash seeds can be compared with each other
        var h = st.digest
        for x in ra.v { h = (h ^ UInt64(truncatingIfNeeded: x)) &* 0x100000001b3 }
        st.digest = h
        for x in ra.field { h = (h ^ UInt64(truncatingIfNeeded: x)) &* 0x100000001b3 }
        st.digest = h
        if ra.v == rb.v && ra.field == rb.field && ra.order == rb.order { return }
        ok = false; st.different += 1
        firstDifference = "night \(a.night) beat \(a.tick) after \(what)"
        if ra.v == rb.v {
            if st.notes.count < 12 && control == 0 { st.notes.append("game \(gi) (\(word)) night \(a.night) beat \(a.tick) after \(what): the distance field differs" + (ra.field == rb.field ? " only in dictionary order" : "")) }
            return
        }
        var k = 0
        while k < min(ra.v.count, rb.v.count) && ra.v[k] == rb.v[k] { k += 1 }
        if st.notes.count < 12 && control == 0 {
            st.notes.append("game \(gi) (\(word), tier \(tier)) night \(a.night) beat \(a.tick) after \(what): first difference in \"\(ra.part(at: k))\" at number \(k) of \(ra.v.count) / \(rb.v.count)")
        }
    }
    @discardableResult
    func step(_ action: EqAction, heavy: Bool = true) -> Bool {
        ra.clear(); rb.clear()
        let accepted = eqAct(a, action, &ra)
        eqAct(b, action, &rb)
        if control == 1 && !tampered && st.actions >= 4 { tampered = true; b.res["glass"]! += 1 }
        if control == 2 && !tampered, let g = b.erasures.first { tampered = true; g.hp += 1 }
        if heavy { let p = probe(); eqHeavy(a, p, &ra); eqHeavy(b, p, &rb) }
        eqCore(a, &ra); eqCore(b, &rb)
        // The new engine's field is asked after every action and every beat. The old engine's is a function of where its
        // landmarks stand and of its tiles alone (RefGame.field reads nothing else), and one call costs 850,000
        // instructions; so it is asked again whenever either has changed since it was last asked, after every action
        // by day, and on every sixteenth beat regardless; otherwise the answer it gave for the same landmarks and tiles stands.
        eqField(b, &rb)
        let cells = a.landmarks.map { $0.c * 64 + $0.r }, rows = a.island.g
        var isBeat = false
        if case .tick = action { isBeat = true }
        if !isBeat || a.tick % 16 == 0 || cells != fieldCells || rows != fieldRows {
            eqField(a, &ra)
            fieldCells = cells; fieldRows = rows; fieldKept = ra.field; orderKept = ra.order; st.fieldsAsked += 1
        } else { ra.field = fieldKept; ra.order = orderKept }
        if case .tick = action { st.beats += 1; for i in 0..<7 { st.events[i] += ra.events[i] } } else {
            st.actions += 1
            if accepted { st.done[action.name, default: 0] += 1 } else { st.refused[action.name, default: 0] += 1 }
        }
        compare(action.name)
        return accepted
    }
    /// Saves both, restores both and compares the restored pair; `adopt` plays on with the restored games.
    func restore(json: Bool, damage: Int, adopt: Bool) {
        let n = bot.int(10000)
        let na = eqRestore(a, L.lex, json: json, damage: damage, n: n), nb = eqRestore(b, L.lex, json: json, damage: damage, n: n)
        st.restores += 1; st.actions += 1
        ra.clear(); rb.clear()
        ra.mark("restore"); rb.mark("restore")
        ra.b(na != nil); rb.b(nb != nil)
        if let x = na { let p = probe(); eqHeavy(x, p, &ra); eqCore(x, &ra); eqField(x, &ra); if let y = nb { eqHeavy(y, p, &rb); eqCore(y, &rb); eqField(y, &rb) } } else { st.restoresRefused += 1 }
        compare("restore (damage \(damage)\(json ? ", through JSON" : ""))")
        if ok && adopt, let x = na, let y = nb {
            // what a restore does not carry (talents, mastered words) is given to both again, as the app does for talents
            x.perks = a.perks; y.perks = b.perks
            a = x; b = y; st.restoresAdopted += 1
        }
    }
    func spot() -> Cell {
        let k = bot.int(10)
        if k < 4, !a.landmarks.isEmpty { let s = a.landmarks[bot.int(a.landmarks.count)]; let w = fourWays[bot.int(4)]; return Cell(s.c + w.0, s.r + w.1) }
        if k < 8, !a.island.paths.isEmpty {
            let p = a.island.paths[bot.int(a.island.paths.count)]
            let m = p[min(p.count - 1, max(0, p.count * 2 / 3 + bot.int(-3, 3)))]
            return Cell(m.c + bot.int(-2, 3), m.r + bot.int(-2, 3))
        }
        if k == 8 { return Cell(bot.int(-2, COLS + 2), bot.int(-2, ROWS + 2)) }
        for _ in 0..<60 { let c = Cell(bot.int(COLS), bot.int(ROWS)); if a.isOpen(c.c, c.r) { return c } }
        return Cell(0, 0)
    }
    func padded(_ w: String) -> [Character] {
        var r = Array(w)
        for _ in 0..<bot.int(4) { r.append(BAG[bot.int(BAG.count)]) }
        return r
    }
    func dayAction() {
        let k = bot.int(100)
        switch k {
        case 0..<16:        // a word the hand really spells
            if let w = L.find(L.landmarks, a.rack, &bot) { let p = spot(); step(.place(w, p.c, p.r, false)) } else { step(.place("oak", 2, 2, false)) }
        case 16..<26:       // a chosen word: every kind, and the words with a power of their own
            let w: String
            if bot.int(2) == 0 { w = L.powerLandmarks[bot.int(L.powerLandmarks.count)] } else { let kk = L.byKind[bot.int(L.byKind.count)]; w = kk.isEmpty ? "oak" : kk[bot.int(kk.count)] }
            step(.setRack(padded(w)), heavy: false)
            let p = spot(); step(.place(bot.int(12) == 0 ? w.uppercased() : w, p.c, p.r, false))
        case 26..<30:
            if let w = a.freeLandmarks.first { let p = spot(); step(.place(w, p.c, p.r, true)) } else { let p = spot(); step(.place("oak", p.c, p.r, true)) }
        case 30..<34:       // three or four landmarks in a row whose first letters read as a word
            let lw = Array(L.lineWords[bot.int(L.lineWords.count)].utf8)
            let o = spot(), down = bot.int(2) == 0
            for (i, u) in lw.enumerated() where ok && u >= 97 && u <= 122 {
                let pool = L.byInitial[Int(u) - 97]
                if pool.isEmpty { continue }
                let w = pool[bot.int(pool.count)]
                step(.setRack(padded(w)), heavy: false)
                if ok { step(.place(w, o.c + (down ? 0 : i), o.r + (down ? i : 0), false), heavy: i == lw.count - 1) }
            }
        case 34..<40:
            if !a.landmarks.isEmpty, bot.int(5) > 0 { let s = a.landmarks[bot.int(a.landmarks.count)]; let t = bot.int(4) == 0 ? s.cell : spot(); step(.move(s.cell, t)) }
            else { step(.move(spot(), spot())) }
        case 40..<45: step(.undo)
        case 45..<51:       // a modifier the hand spells
            let t = a.landmarks.isEmpty || bot.int(8) == 0 ? spot() : a.landmarks[bot.int(a.landmarks.count)].cell
            if let w = L.find(L.tellings, a.rack, &bot) { step(.tell(w, t.c, t.r)) } else { step(.tell("quickly", t.c, t.r)) }
        case 51..<63:       // a chosen modifier: the ones that lend a power, and plain ones
            let w = bot.int(3) > 0 ? L.gifts[bot.int(L.gifts.count)] : L.plainTellings[bot.int(L.plainTellings.count)]
            let t = a.landmarks.isEmpty || bot.int(10) == 0 ? spot() : a.landmarks[bot.int(a.landmarks.count)].cell
            step(.setRack(padded(w)), heavy: false)
            step(.tell(bot.int(12) == 0 ? w.uppercased() : w, t.c, t.r))
        case 63..<67:
            var keep: [Int] = []
            for i in 0..<a.rack.count where bot.int(3) == 0 { keep.append(i) }
            if bot.int(5) == 0 { keep.append(bot.int(-3, 30)) }
            step(.swap(keep))
        case 67..<70:
            var keep: [Int] = []
            for i in 0..<a.rack.count where bot.int(3) == 0 { keep.append(i) }
            step(.shuffle(keep))
        case 70..<73: step(bot.int(2) == 0 ? .buyRack : .buyHarvest)
        case 73..<77:
            let ch: Character = bot.int(6) == 0 ? ["?", "A", "é", " "][bot.int(4)] : (a.rack.isEmpty || bot.int(3) == 0 ? Character(UnicodeScalar(UInt8(97 + bot.int(26)))) : a.rack[bot.int(a.rack.count)])
            step(.engrave(ch))
        case 77..<81: step(.openDraft)
        case 81..<83: step(.reroll)
        case 83..<87: step(.pick(bot.int(-1, 4)))
        case 87..<89: step(.payHint(bot.int(4) == 0))
        case 89: step(.addCurio(Curio.allCases[bot.int(Curio.allCases.count)]))
        case 90..<92: if !a.landmarks.isEmpty { step(.aim(bot.int(a.landmarks.count), bot.int(3))) }
        case 92: if !a.landmarks.isEmpty { let i = bot.int(a.landmarks.count); step(.setHP(i, 1 + bot.int(max(1, a.landmarks[i].maxhp)))) }
        case 93:
            switch bot.int(6) {
            case 0: step(.draw); case 1: step(.rawDraw); case 2: step(.refill(bot.int(a.rack.count + 1))); case 3: step(.rebearing)
            case 4: step(.stayOn); default: step(.tick)
            }
        case 94: restore(json: bot.int(2) == 0, damage: 0, adopt: bot.int(2) == 0)
        case 95: let d = 1 + bot.int(9); restore(json: bot.int(2) == 0, damage: d, adopt: d <= 2 && bot.int(2) == 0)
        case 96: if bot.int(4) == 0 { step(.terrain(bot.int(COLS), bot.int(ROWS), Array("#T.w~=osg.")[bot.int(10)])) }
        default: step(.nextDay)      // refused by day
        }
    }

    step(.rebearing)        // the state as the game opens
    var rounds = 0
    var waves = 0
    var cappedHere = false
    play: while ok {
        rounds += 1
        if rounds > 60 { break }
        switch a.phase {
        case .day:
            if rich { step(.addRes(bot.int(40), 20 + bot.int(160), 10 + bot.int(60)), heavy: false) }
            let n = 3 + bot.int(12)
            for _ in 0..<n where ok && a.phase == .day { dayAction() }
            if !ok || a.phase != .day { continue play }
            // a day never ends with nothing standing if the hand can help it
            var tries = 0
            while ok && a.landmarks.isEmpty && tries < 6 {
                tries += 1
                if let w = L.find(L.landmarks, a.rack, &bot) { let p = spot(); step(.place(w, p.c, p.r, false)) } else { step(.setRack(padded("lantern")), heavy: false) }
            }
            if ok && strong { for i in 0..<a.landmarks.count where ok && bot.int(2) == 0 { step(.boost(i, bot.int(6) * a.night, bot.int(40) * a.night), heavy: false) } }
            if ok { if bot.int(40) == 0 { st.nights += 1; step(.runNight) } else { step(.beginNight) } }
        case .night:
            st.nights += 1
            if a.endless { st.endlessWaves += 1 }
            st.maxNight = max(st.maxNight, a.night)
            var beat = 0
            let restoreAt = bot.int(12) == 0 ? 5 + bot.int(60) : -1
            while ok && a.phase == .night {
                beat += 1
                if beat > nightCap { cappedHere = true; break play }
                if frozen == nil, let why = nightFrozen(a) {
                    frozen = "night \(a.night) beat \(a.tick): \(why)"
                    if apart { st.setAside += 1; break play }
                }
                step(.tick, heavy: beat % 32 == 0)
                st.maxTick = max(st.maxTick, a.tick); st.maxLandmarks = max(st.maxLandmarks, a.landmarks.count); st.maxErasures = max(st.maxErasures, a.erasures.count)
                if !ok || a.phase != .night { break }
                if beat == restoreAt { restore(json: bot.int(2) == 0, damage: bot.int(3) == 0 ? 1 : 0, adopt: bot.int(3) == 0) }
                else if bot.int(60) == 0 {
                    // by night: the aim can be changed; everything else is refused, alike
                    switch bot.int(8) {
                    case 0: let p = spot(); step(.place("oak", p.c, p.r, false))
                    case 1: step(.undo); case 2: step(.swap([])); case 3: step(.buyRack); case 4: step(.openDraft)
                    case 5: if let s = a.landmarks.first { step(.tell("quickly", s.c, s.r)) }
                    case 6: if let s = a.landmarks.last { step(.move(s.cell, spot())) }
                    default: if !a.landmarks.isEmpty { step(.aim(bot.int(a.landmarks.count), bot.int(3))) }
                    }
                }
            }
        case .dawn:
            if a.endless { waves += 1; if waves > wavesWanted { break play } }
            step(.nextDay)
        case .won:
            st.won += 1
            if !stays { break play }
            step(.stayOn)
        case .lost:
            st.lost += 1
            step(.nextDay); step(.beginNight); step(.tick)       // nothing moves after the end
            break play
        }
    }
    if cappedHere { st.capped += 1 }
    if !ok { st.gamesDifferent += 1 }
    after?(a, b, firstDifference, frozen)
    talentExtraSlot = false
}

/// The ten tile letters equal no other character, so a tile's ASCII code answers what comparing characters answered:
/// tried for every Unicode scalar. (A character of several scalars never equals a single ASCII one: canonical
/// decomposition does not make a text shorter. That part is reasoned, not run.)
private func eqTileCodes() -> Int {
    var cases = 0, different = 0
    var others: [String] = []
    let tiles = Array(".~X#Tw=osg".utf8)
    let ascii = (0..<128).map { Character(UnicodeScalar(UInt8($0))) }
    for v in UInt32(0)...UInt32(0x10FFFF) {
        guard let u = UnicodeScalar(v) else { continue }
        let ch = Character(u), code = asciiCode(ch)
        for t in tiles { cases += 1; if (ch == ascii[Int(t)]) != (code == t) { different += 1 } }
        // for the record: which ASCII characters do have an equal that is not ASCII
        if v >= 128 { for a in 0..<128 where ch == ascii[a] { others.append("U+" + String(v, radix: 16, uppercase: true) + " = \"\(ascii[a])\"") } }
        else if code != UInt8(v) { different += 1 }
    }
    print("tile codes: every Unicode scalar against the ten tile letters: cases \(cases), different \(different)")
    print("  characters that are not ASCII and equal an ASCII one (none of them a tile letter):", others.joined(separator: ", "))
    return different
}

/// Island generation, old against new, for every stone word and a few other strings.
private func eqIslands(_ lex: Lexicon) -> Int {
    var cases = 0, different = 0, fallbacks = 0
    var attempts = 0
    var first: [String] = []
    for w in lex.landmarkWords + ["", "a", "OAK", "Zephyr", "not a word", "été", "x1", "zzzzzzzzzzzzzzzzzzzz"] {
        let a = refGenerateIsland(w), b = generateIsland(w)
        cases += 1
        attempts += a.attempt
        if a.attempt < 0 { fallbacks += 1 }
        var same = a.g == b.g && a.attempt == b.attempt && a.tier == b.tier && a.paths == b.paths && a.lanes.count == b.lanes.count
        if same { for (x, y) in zip(a.lanes, b.lanes) where x.c != y.c || x.r != y.r || x.side != y.side || x.count != y.count { same = false } }
        if same {
            for r in -1...ROWS { for c in -1...COLS where a.at(c, r) != b.at(c, r) { same = false } }
            // the flat copies say what the rows say
            for r in 0..<ROWS { for c in 0..<COLS where b.tiles[r * COLS + c] != b.g[r][c] || b.codes[r * COLS + c] != asciiCode(b.g[r][c]) { same = false } }
        }
        if same && cases % 97 == 0 {
            // and they follow a tile changed afterwards
            var m = b, n = a
            let r = cases % ROWS, c = cases % COLS
            let ch: Character = ["#", ".", "é", "X"][cases % 4]
            m.g[r][c] = ch; n.g[r][c] = ch
            for rr in 0..<ROWS { for cc in 0..<COLS where m.at(cc, rr) != n.at(cc, rr) || m.codes[rr * COLS + cc] != asciiCode(n.g[rr][cc]) { same = false } }
        }
        if !same { different += 1; if first.count < 5 { first.append(w) } }
    }
    print("islands: every stone word and 8 other strings, old generator against new (tiles, lanes, paths, attempt, tier, at): cases \(cases), different \(different)" + (first.isEmpty ? "" : " first: \(first)"))
    print("  attempts beyond the first, in all: \(attempts); fallback islands: \(fallbacks)")
    return different
}

func equivEngine() {
    let lex = loadLex()
    let L = EqLists(lex)
    let env = ProcessInfo.processInfo.environment
    var before = 0
    if env["EQUIV_SKIP_ISLANDS"] != "1" { before = eqTileCodes() + eqIslands(lex) }
    let games = Int(env["EQUIV_GAMES"] ?? "") ?? 2000, from = Int(env["EQUIV_FROM"] ?? "") ?? 0
    print("hashing:", env["SWIFT_DETERMINISTIC_HASHING"] == "1" ? "deterministic" : "seeded per process", " a dictionary's order here:", ["tar": 1, "salt": 2, "glass": 3, "ink": 4, "shell": 5].keys.joined(separator: " "))
    var st = EqStats()
    let t0 = Date()
    for gi in from..<(from + games) {
        eqPlay(gi, L, &st)
        if (gi - from + 1) % 250 == 0 { print("  ... \(gi - from + 1) games, \(st.actions) actions, \(st.beats) beats, different \(st.different), \(Int(Date().timeIntervalSince(t0))) s") }
    }
    for n in st.notes { print("DIFFERENT:", n) }
    print("games by tier 1...8:", st.tiers[1...8].map { String($0) }.joined(separator: " "), " nights \(st.nights) (highest \(st.maxNight), endless waves \(st.endlessWaves)), won \(st.won), lost \(st.lost), cut short at 3,000 beats \(st.capped), left where the old engine's night freezes (equiv_night plays those on) \(st.setAside)")
    print("most at once: beat \(st.maxTick), landmarks \(st.maxLandmarks), erasures \(st.maxErasures)")
    print("actions accepted:", st.done.keys.sorted().map { "\($0) \(st.done[$0]!)" }.joined(separator: ", "))
    print("actions refused:", st.refused.keys.sorted().map { "\($0) \(st.refused[$0]!)" }.joined(separator: ", "))
    print("restores \(st.restores) (refused \(st.restoresRefused), played on from \(st.restoresAdopted))")
    print("events: shots \(st.events[0]), landmark struck \(st.events[1]), landmark lost \(st.events[2]), erasure gone \(st.events[3]), tile unmade \(st.events[4]), harvests \(st.events[5]), boss gone \(st.events[6])")
    print("the old engine's distance field was worked out \(st.fieldsAsked) times (the new engine's after every action and beat)")
    print("snapshot values of a type the check cannot write out: \(st.unknown)")
    print("equiv_engine: games \(st.games), actions \(st.actions), beats \(st.beats), comparisons \(st.compares) (\(st.numbers) numbers), different \(st.different), games with a difference \(st.gamesDifferent)")
    print("old engine's whole history, as one digest (the same under every hash seed if no result depends on dictionary or set order): \(String(st.digest, radix: 16))")
    // controls: the same games with the new engine tampered with once must be seen to differ
    var c1 = EqStats(), c2 = EqStats()
    for gi in 0..<8 { eqPlay(gi, L, &c1, control: 1); eqPlay(gi, L, &c2, control: 2) }
    print("controls: one glass added to the new engine's stores, games \(c1.games), seen to differ \(c1.gamesDifferent); one point of health added to its first erasure, games \(c2.games), seen to differ \(c2.gamesDifferent)")
    if before != 0 || st.different != 0 || st.unknown != 0 || c1.gamesDifferent != c1.games || c2.gamesDifferent == 0 { print("EQUIV FAILED"); exit(1) }
}
