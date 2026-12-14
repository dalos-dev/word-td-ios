import Foundation

/// Waves on an island. The reference's own screens show levels of 10 and of 12 waves.
let NIGHTS = 10
// night tuning, as in the Python reference
var HP_A = 3.4, HP_T = 0.35, HP_N = 0.65
/// Each wave is tougher than the last by this factor, and hits harder by ATK_G: growth that compounds, so a defence has to compound too.
var HP_G = 1.38, ATK_G = 1.15, HP_GT = 0.0, ATK_A = 2.0, ATK_T = 0.25
/// How hard each difficulty presses, in the reference's own proportions (Normal 0.07 up to Void 3).
let INTENSITY: [Double] = [0.07, 0.07, 0.18, 0.35, 0.65, 0.99, 1.5, 2, 3]
/// Beats between one erasure and the next from the same place: later waves come closer together.
func spawnGap(_ night: Int) -> Int { return night >= 3 ? 2 : 3 }
let CNT_A = 0.10, CNT_N = 0.18
/// Gap health multiplier, raised when stones gained real range so nights stay as hard as before.
var GAP_HP = 3.6
var ATK_DIV = 6
let BAG: [Character] = Array("eeeeeeeeeeeeaaaaaaaaaiiiiiiiioooooooonnnnnnrrrrrrttttttsssssllllddddgggmmhhccbbppyyffuuuuwvkjxqz")

func pyRound(_ x: Double) -> Int { return Int(x.rounded(.toNearestOrEven)) }
func ceilDiv(_ a: Int, _ b: Int) -> Int { return (a + b - 1) / b }

/// The Annotated talent: every landmark takes one more modifier.
var talentExtraSlot = false

final class Stone {
    let word: String
    var c: Int
    var r: Int
    let kind: Character
    let base: Int
    var bonus = 0
    var tells: [String] = []
    var atkAdd = 0, hpAdd = 0, grow = 0, healAdd = 0
    /// Powers lent by modifiers whose meaning is a power: HEAL, BURN, SHARP.
    var gifts: [Signature] = []
    func has(_ g: Signature) -> Bool { return sig == g || gifts.contains(g) }
    /// The combos this stone's powers make.
    var combos: [Synergy] { return Synergy.allCases.filter { has($0.pair.0) && has($0.pair.1) } }
    func syn(_ y: Synergy) -> Bool { return has(y.pair.0) && has(y.pair.1) }
    /// Every power this stone has, its own first.
    var powers: [Signature] { return (sig.map { [$0] } ?? []) + gifts.filter { $0 != sig } }
    var reachAdd = 0.0
    var hp = 0, maxhp = 0, atk = 0, yields = 0, heal = 0, thorn = 0
    /// Range in tiles, in a straight line: a gap is in range when its tile centre is this close.
    var reach = 0.0
    var dealt = 0
    var cell: Cell { return Cell(c, r) }
    var initial: Character { return word.first ?? "?" }

    /// What this particular word does beyond its kind, if it is one of the words with a power of its own.
    let sig: Signature?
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
    var relics = Set<Relic>()
    /// The resource tiles a harvester reaches, and how many times it has drawn from them tonight.
    var nodes: [Cell] = []
    var harvests = 0
    var warcried = false
    var trait: String { return sig?.text ?? (kinds[kind] ?? kinds["X"]!).trait }
    /// The kind's trait plus every power, for the inspector.
    var fullTrait: String { let p = powers.map { $0.short }; return p.isEmpty ? trait : (sig == nil ? (kinds[kind] ?? kinds["X"]!).trait + " · " : "") + p.joined(separator: ", ") }

    init(word: String, c: Int, r: Int, kind: Character, base: Int? = nil) {
        self.word = word; self.c = c; self.r = r; self.kind = kind
        self.sig = powerOf(word)
        self.base = base ?? wordPower(word)
        stats()
        hp = maxhp
    }
    var power: Int { return base + (relics.contains(.signalFlags) ? (bonus * 3 + 1) / 2 : bonus) + grow }
    func stats() {
        let P = power
        let k = kinds[kind] ?? kinds["X"]!
        let oldMax = maxhp
        maxhp = pyRound(Double(12 + 4 * P) * k.health * (relics.contains(.ballast) ? 1.5 : 1) * (cursed ? 0.75 : 1)) + hpAdd
        atk = k.attack > 0 ? max(1, pyRound((1 + Double(P) * 0.5) * k.attack)) + atkAdd : 0
        if kin && atk > 0 { atk = relics.contains(.poetic) ? atk * 2 : (atk * 3 + 1) / 2 }
        if atk > 0 && lineBoost + vulgar > 0 { atk = (atk * (20 + 2 * lineBoost + 3 * vulgar) + 19) / 20 }
        if relics.contains(.whetstone) && atk > 0 { atk = (atk * 5 + 3) / 4 }
        if inspired && atk > 0 { atk = warcried ? (atk * 3 + 1) / 2 : (atk * 5 + 3) / 4 }
        reach = k.reach > 0 ? k.reach + reachAdd + litReach + (has(.far) ? 2 : 0) + (relics.contains(.spyglass) ? 1 : 0) : 0
        yields = (kind == "N" || has(.tool)) ? (syn(.bounty) || syn(.harvestMoon) ? 2 : 1) : 0
        heal = ((kind == "K" ? max(1, ceilDiv(P, 3)) : 0) + healAdd) * (syn(.wellspring) || syn(.hearth) ? 2 : 1)
        if relics.contains(.bell) { heal = (heal * 3 + 1) / 2 }
        thorn = ((kind == "T" ? max(1, ceilDiv(P, 3)) : 0) + (has(.thorns) ? max(1, ceilDiv(P, 3)) : 0)) * (syn(.bastion) || syn(.briar) ? 2 : 1)
        // a landmark made stronger gains the health it was given: whole stays whole, hurt stays hurt by the same amount
        if hp > 0 && oldMax > 0 && maxhp > oldMax { hp += maxhp - oldMax }
        if hp > 0 { hp = min(hp, maxhp) }
    }
}

final class Gap {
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

enum NightEvent {
    case shot(from: Cell, to: Cell, splash: Bool)
    case struck(stone: Cell)
    case stoneLost(cell: Cell, word: String)
    case gapGone(cell: Cell)
    case unmade(cell: Cell)
    case harvest(cell: Cell, kind: String, amount: Int, emptied: Cell?)
    case bossGone(cell: Cell)
}

enum Phase { case day, night, dawn, won, lost }

struct DawnReport {
    var night = 0
    var kills = 0
    var lost: [String] = []
    var gained: [String: Int] = [:]
    var grew = 0
}

final class Game {
    let lex: Lexicon
    let word: String
    let tier: Int
    /// The map. Every change of a tile, from here or from outside, goes through this property, so the two flat copies
    /// kept beside it always hold the island's own tiles.
    var island: Island { didSet { readTiles() } }
    /// The tiles of `island.g`, row after row: each as it stands, and each as its ASCII code (0 for a tile that is not ASCII;
    /// no such character equals one of the ten tile letters, so asking the code is asking the tile).
    private var tileChars: [Character] = []
    private var tileCodes: [UInt8] = []
    var rng: RNG
    private(set) var stones: [Stone] = []
    /// The landmark standing on each tile of the map, row after row. Landmarks stand only on the map: `place` and `move`
    /// ask for an open tile and `restore` for one inside it.
    private var stoneGrid = [Stone?](repeating: nil, count: COLS * ROWS)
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
    var freeStones: [String]
    var kills = 0
    var bearings: [(word: String, cells: [Cell])] = []
    var freeSwap = true
    /// Extra value engraved into each letter for this island (index 0 is A).
    var letterBonus = [Int](repeating: 0, count: 26)
    /// Rallies left tonight.
    var report = DawnReport()
    var terrainVersion = 0
    var wealthKills = 0
    var bossKills = 0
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
    private(set) var gaps: [Gap] = []
    /// Steps from each tile of the map, row after row, to the nearest tile beside a landmark; -1 where there is no way.
    private var dist = [Int](repeating: -1, count: COLS * ROWS)
    private(set) var tick = 0
    private var nextGap = 0
    private var nightKills = 0
    private var nightLost: [String] = []
    var gapsToCome: Int { var n = 0; for q in queues { n += q.1.count }; return n }

    init(lex: Lexicon, word: String, seed: UInt64 = 0, loadout: [String] = []) {
        self.lex = lex
        self.word = word.lowercased()
        self.tier = wordTier(self.word)
        self.island = generateIsland(self.word)
        self.rng = RNG(UInt64(fnv(self.word)) &* 31 &+ seed)
        self.freeStones = loadout
        readTiles()
        self.rack = draw()
    }
    private func readTiles() {
        var chars = [Character](repeating: "~", count: COLS * ROWS)
        var codes = [UInt8](repeating: UInt8(ascii: "~"), count: COLS * ROWS)
        let g = island.g
        for r in 0..<min(ROWS, g.count) {
            let row = g[r]
            for c in 0..<min(COLS, row.count) { chars[r * COLS + c] = row[c]; codes[r * COLS + c] = row[c].asciiValue ?? 0 }
        }
        tileChars = chars; tileCodes = codes
    }
    /// The ASCII code of a tile; beyond the map lies sea, as for `at`.
    private func code(_ c: Int, _ r: Int) -> UInt8 {
        if c < 0 || r < 0 || c >= COLS || r >= ROWS { return UInt8(ascii: "~") }
        return tileCodes[r * COLS + c]
    }
    private func stoneOn(_ c: Int, _ r: Int) -> Stone? {
        if c < 0 || r < 0 || c >= COLS || r >= ROWS { return nil }
        return stoneGrid[r * COLS + c]
    }
    private func stoneOn(_ p: Cell) -> Stone? { return stoneOn(p.c, p.r) }
    private func setStone(_ s: Stone?, at p: Cell) {
        if p.c < 0 || p.r < 0 || p.c >= COLS || p.r >= ROWS { return }
        stoneGrid[p.r * COLS + p.c] = s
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
    var engraveCost: Int { return Game.price(Game.letterPrices, letterBuys) }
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
    private(set) var relics: [Relic] = []
    var relicOffer: [Relic] = []
    var rerolls = 0, harvestBonus = 0, rackBuys = 0, harvestBuys = 0
    static let maxRack = 16, maxRelics = 15
    /// Prices as the reference has them: each purchase of a kind costs more than the last.
    static let rackPrices = [50, 100, 200, 400, 540, 729], harvestPrices = [50, 150, 300, 600, 1200, 2400], letterPrices = [8, 16, 32, 64, 86, 117]
    static func price(_ list: [Int], _ n: Int) -> Int { return n < list.count ? list[n] : Int(Double(list[list.count - 1]) * pow(1.36, Double(n - list.count + 1))) }
    var letterBuys = 0, hintsUsed = 0, rerollsToday = 0
    var rackCost: Int { return Game.price(Game.rackPrices, rackBuys) }
    var harvestCost: Int { return Game.price(Game.harvestPrices, harvestBuys) }
    var draftCost: Int { return max(5, 20 + 10 * relics.count - (perks.contains("salvor") ? 5 : 0)) }
    /// Rerolling the three on offer doubles in price each time and halves again each dawn.
    /// The first look at three others each day is free; after that 1, 2, 4, 8, 16.
    var rerollCost: Int { return rerollsToday == 0 ? 0 : 1 << min(rerollsToday - 1, 10) }
    /// What one harvest brings in.
    var harvestAmount: Int {
        var a = 2 + harvestBonus + (relics.contains(.lodestone) ? 1 : 0)
        if relics.contains(.luckyCoin) { a = (a * 3 + 1) / 2 }
        return a
    }
    /// Timber: two more tiles on the rack.
    func buyRack() -> Bool {
        guard phase == .day, rackSize < Game.maxRack, res["salt"]! >= rackCost else { return false }
        res["salt"]! -= rackCost; rackBuys += 1; rackSize = min(Game.maxRack + (relics.contains(.almanac) ? 1 : 0), rackSize + 2)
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
        var pool = Relic.allCases.filter { !relics.contains($0) }
        relicOffer = []
        while relicOffer.count < 3 && !pool.isEmpty { relicOffer.append(pool.remove(at: rng.int(pool.count))) }
    }
    /// Shells: three curios are laid out, one to keep.
    func openDraft() -> Bool {
        guard phase == .day, relicOffer.isEmpty, relics.count < Game.maxRelics, relics.count < Relic.allCases.count, res["glass"]! >= draftCost else { return false }
        res["glass"]! -= draftCost
        drawOffer()
        return !relicOffer.isEmpty
    }
    func reroll() -> Bool {
        guard phase == .day, !relicOffer.isEmpty, res["glass"]! >= rerollCost, Relic.allCases.count - relics.count > 3 else { return false }
        res["glass"]! -= rerollCost; rerolls += 1; rerollsToday += 1
        drawOffer()
        return true
    }
    func pickRelic(_ i: Int) -> Bool {
        guard phase == .day, i >= 0, i < relicOffer.count else { return false }
        let r = relicOffer[i]
        relicOffer = []
        addRelic(r)
        return true
    }
    func addRelic(_ r: Relic) {
        if relics.contains(r) { return }
        relics.append(r)
        if r == .almanac { rackSize += 1; if phase == .day { rack.append(BAG[rng.int(BAG.count)]) } }
        for s in stones { s.relics = Set(relics) }
        rebearing()
    }
    /// What was set down today, in order, so it can be moved or taken back.
    private var placedToday: [(Stone, Bool)] = []
    private var firstLoad: [Cell: [String: Int]] = [:]
    /// What the last placed harvester brought in at once (for the interface to announce).
    func firstLoadAt(_ c: Cell) -> [String: Int] { return firstLoad[c] ?? [:] }
    /// The last stone placed today can be taken back, as long as nothing has been told to it.
    var undoWord: String? {
        guard phase == .day, let last = placedToday.last, last.0.tells.isEmpty, stoneOn(last.0.cell) === last.0 else { return nil }
        return last.0.word
    }
    /// A stone placed today, with nothing told to it, can still be picked up and moved.
    func canMove(_ cell: Cell) -> Bool {
        if relics.contains(.nomadic), phase == .day, let hs = stoneOn(cell), hs.yields > 0 { return true }
        guard phase == .day else { return false }
        return placedToday.contains { $0.0.cell == cell && $0.0.tells.isEmpty && stoneOn(cell) === $0.0 }
    }
    @discardableResult
    func move(from: Cell, to: Cell) -> String? {
        guard canMove(from), let s = stoneOn(from) else { return "that landmark is set" }
        if s.yields > 0 { return "a harvester stays where it first gathered" }
        if from == to { return nil }
        if !isOpen(to.c, to.r) { return "tile not open" }
        setStone(nil, at: from)
        s.c = to.c; s.r = to.r
        setStone(s, at: to)
        rebearing()
        return nil
    }
    /// The strongest bearing a stone starting with this letter would join if placed here.
    func bearingPreview(_ ch: Character, at cell: Cell, ignoring: Cell? = nil) -> (word: String, bonus: Int)? {
        func letter(_ p: Cell) -> Character? {
            if p == cell { return ch }
            if let ig = ignoring, ig == p { return nil }
            return stoneOn(p)?.initial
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
        removeStone(last.0)
        if last.1 { freeStones.append(w) } else { rack.append(contentsOf: Array(w)) }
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
            if q.words >= Game.minWords && q.fighters >= Game.minFighters && (night > 1 || !stones.isEmpty || q.harvesters >= 1) { return rack }
        }
        // a known good rack, should the bag ever fail 400 times running
        var rack = Array("lantern")
        while rack.count < rackSize { rack.append("s") }
        return Array(rack.prefix(max(8, rackSize)))
    }
    /// Tomorrow's hand: every letter you did not use stays, and the hand is filled back up around them.
    /// Salt can take it past a full hand, up to the cap.
    func refill(_ kept: [Character]) -> [Character] {
        let keep = Array(kept.prefix(Game.handCap))
        let need = rackSize - keep.count
        if need <= 0 { return keep }
        var best = keep, bestQ = -1
        for _ in 0..<120 {
            var rack = keep
            for _ in 0..<need { rack.append(BAG[rng.int(BAG.count)]) }
            let q = lex.rackQuality(rack)
            let score = min(q.words, Game.minWords) + min(q.fighters, Game.minFighters) * 2
            if score > bestQ { bestQ = score; best = rack }
            if q.words >= Game.minWords && q.fighters >= Game.minFighters { break }
        }
        return best
    }
    func at(_ c: Int, _ r: Int) -> Character {
        if c < 0 || r < 0 || c >= COLS || r >= ROWS { return "~" }
        return tileChars[r * COLS + c]
    }
    func stone(_ c: Int, _ r: Int) -> Stone? { return stoneOn(c, r) }
    func isOpen(_ c: Int, _ r: Int) -> Bool { return code(c, r) == UInt8(ascii: ".") && stoneOn(c, r) == nil }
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
        if stones.count >= buildLimit { return "This island holds \(buildLimit) landmarks. Strengthen the ones you have." }
        if free {
            guard let i = freeStones.firstIndex(of: w) else { return "not in loadout" }
            freeStones.remove(at: i)
        } else {
            if !canSpell(w) { return "letters missing" }
            spend(w)
        }
        let s = Stone(word: w, c: c, r: r, kind: k, base: free && mastered.contains(w) ? (power(w) * 7 + 4) / 5 : power(w))
        s.relics = Set(relics); s.stats(); s.hp = s.maxhp
        stones.append(s); setStone(s, at: s.cell)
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
        guard let s = stoneOn(c, r) else { return "no landmark there" }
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
    func giftFor(_ w: String, on s: Stone?) -> Signature? {
        guard let gift = powerOf(w), lex.flags(w) != 0 else { return nil }
        guard let s = s else { return gift }
        if s.has(gift) && gift != .healer { return nil }
        if s.atk == 0 && gift.needsAttack { return nil }
        if s.reach == 0 && [.toll, .weaken, .healer, .feed].contains(gift) { return nil }
        if gift == .tool && s.kind == "N" { return nil }
        return gift
    }
    func tellingEffect(_ w: String, on s: Stone? = nil) -> String {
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
    private func removeStone(_ s: Stone) {
        setStone(nil, at: s.cell)
        stones.removeAll { $0 === s }
    }
    /// Touching stones whose first letters read as a word (3+ letters), across or down, each gain that word's power.
    func rebearing() {
        var best: [Cell: Int] = [:]
        var found: [(word: String, cells: [Cell])] = []
        let sorted = stones.map { $0.cell }.sorted { ($0.c, $0.r) < ($1.c, $1.r) }
        for horiz in [true, false] {
            let dc = horiz ? 1 : 0, dr = horiz ? 0 : 1
            var seen = Set<Cell>()
            for start in sorted where !seen.contains(start) {
                var cc = start.c, rr = start.r
                while stoneOn(cc - dc, rr - dr) != nil { cc -= dc; rr -= dr }
                var run: [Cell] = []
                while stoneOn(cc, rr) != nil { run.append(Cell(cc, rr)); seen.insert(Cell(cc, rr)); cc += dc; rr += dr }
                if run.count < 3 { continue }
                let letters = run.map { stoneOn($0)!.initial }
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
        let lights = stones.filter { $0.has(.light) }
        let leaders = stones.filter { $0.has(.inspire) }
        let lineN = Set(found.map { $0.word }).count
        longestLine = found.map { $0.word.count }.max() ?? 0
        let cursedN = relics.contains(.vulgar) ? stones.filter { $0.cursed }.count : 0
        for s in stones {
            s.bonus = best[s.cell] ?? 0
            s.lineBoost = lineN; s.vulgar = cursedN
            s.inspired = leaders.contains { $0 !== s && abs($0.c - s.c) <= 1 && abs($0.r - s.r) <= 1 }
            s.warcried = leaders.contains { $0 !== s && $0.syn(.warcry) && abs($0.c - s.c) <= 1 && abs($0.r - s.r) <= 1 }
            s.litReach = 0
            for l in lights where l !== s && Game.inRange(2, l.c, l.r, s.c, s.r) { s.litReach = max(s.litReach, l.syn(.lighthouse) ? 2 : 1) }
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
    let swapCost = 2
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
            if q.words >= Game.minWords && q.fighters >= Game.minFighters && v >= 2 { break }
        }
        rack = best
        placedToday = []
        return true
    }
    // ---- saving a run, so an interrupted island can be picked up again ----
    func snapshot() -> [String: Any] {
        var st: [[String: Any]] = []
        for s in stones {
            st.append(["w": s.word, "c": s.c, "r": s.r, "base": s.base, "hp": s.hp, "grow": s.grow, "atk": s.atkAdd, "hpAdd": s.hpAdd, "reach": s.reachAdd, "tells": s.tells, "kin": s.kin, "aim": s.aim, "heal": s.healAdd, "gifts": s.gifts.map { $0.rawValue }])
        }
        return ["word": word, "night": night, "rackSize": rackSize, "rack": String(rack), "res": res, "free": freeStones,
                "freeSwap": freeSwap, "kills": kills, "bonus": letterBonus, "rng": String(rng.s), "grid": island.g.map { String($0) }, "stones": st,
                "relics": relics.map { $0.rawValue }, "offer": relicOffer.map { $0.rawValue }, "rerolls": rerolls, "lbuys": letterBuys, "hints": hintsUsed, "rrt": rerollsToday, "perks": Array(perks).sorted(), "bswap": bonusSwapLeft, "endless": endless, "depleted": depleted, "hb": harvestBonus, "rb": rackBuys, "hbuys": harvestBuys]
    }
    /// Rebuilds a day from a snapshot. Returns nil if the snapshot does not hold together.
    static func restore(lex: Lexicon, from o: [String: Any]) -> Game? {
        guard let word = o["word"] as? String, lex.isStone(word), let night = o["night"] as? Int, night >= 1, night <= 999,
              let rackS = o["rack"] as? String, let grid = o["grid"] as? [String], grid.count == ROWS,
              let st = o["stones"] as? [[String: Any]] else { return nil }
        let g = Game(lex: lex, word: word)
        var isl = g.island
        for (r, row) in grid.enumerated() { let chars = Array(row); if chars.count != COLS { return nil }; isl.g[r] = chars }
        g.island = isl
        g.night = night
        g.rackSize = min(Game.handCap, max(7, o["rackSize"] as? Int ?? 8))
        g.relics = (o["relics"] as? [String] ?? []).compactMap { Relic(rawValue: $0) }
        g.letterBuys = max(0, o["lbuys"] as? Int ?? 0); g.hintsUsed = max(0, o["hints"] as? Int ?? 0); g.rerollsToday = max(0, o["rrt"] as? Int ?? 0)
        g.perks = Set(o["perks"] as? [String] ?? []); g.bonusSwapLeft = o["bswap"] as? Bool ?? false
        g.endless = o["endless"] as? Bool ?? false; g.depleted = max(0, o["depleted"] as? Int ?? 0)
        g.relicOffer = (o["offer"] as? [String] ?? []).compactMap { Relic(rawValue: $0) }
        g.rerolls = max(0, o["rerolls"] as? Int ?? 0); g.harvestBonus = max(0, o["hb"] as? Int ?? 0); g.rackBuys = max(0, o["rb"] as? Int ?? 0); g.harvestBuys = max(0, o["hbuys"] as? Int ?? 0)
        g.rack = Array(rackS).filter { $0.isASCII && $0.isLowercase }
        if let res = o["res"] as? [String: Int] { for k in ["tar", "salt", "glass"] { g.res[k] = max(0, res[k] ?? 0) } }
        g.freeStones = (o["free"] as? [String] ?? []).filter { lex.isStone($0) }
        g.freeSwap = o["freeSwap"] as? Bool ?? true
        g.kills = o["kills"] as? Int ?? 0
        if let b = o["bonus"] as? [Int], b.count == 26 { g.letterBonus = b.map { min(9, max(0, $0)) } }
        if let rs = o["rng"] as? String, let v = UInt64(rs) { g.rng.s = v }
        for d in st {
            guard let w = d["w"] as? String, let k = lex.kind(w), k != "-", let c = d["c"] as? Int, let r = d["r"] as? Int,
                  c >= 0, r >= 0, c < COLS, r < ROWS, g.stoneOn(c, r) == nil else { return nil }
            let s = Stone(word: w, c: c, r: r, kind: k, base: (d["base"] as? Int) ?? g.power(w))
            s.grow = d["grow"] as? Int ?? 0; s.atkAdd = d["atk"] as? Int ?? 0; s.hpAdd = d["hpAdd"] as? Int ?? 0
            s.reachAdd = (d["reach"] as? NSNumber)?.doubleValue ?? 0; s.tells = d["tells"] as? [String] ?? []
            s.relics = Set(g.relics); s.kin = d["kin"] as? Bool ?? false; s.aim = d["aim"] as? Int ?? 0; s.healAdd = d["heal"] as? Int ?? 0; s.gifts = (d["gifts"] as? [String] ?? []).compactMap { Signature(rawValue: $0) }
            g.stones.append(s); g.setStone(s, at: s.cell)
            s.stats(); s.hp = max(1, min(s.maxhp, d["hp"] as? Int ?? s.maxhp))
        }
        g.rebearing()
        for s in g.stones { s.hp = max(1, min(s.maxhp, s.hp)) }
        if g.rack.isEmpty && g.stones.isEmpty && g.freeStones.isEmpty { g.rack = g.draw() }
        return g
    }
    /// What a Material stone standing here would bring in at dawn: one of each resource per tile of it inside the
    /// stone's range, up to `cap` of each. So a harvester wants to sit where its circle covers the most.
    func gather(c: Int, r: Int, reach: Double, cap: Int) -> [String: Int] {
        var n: [String: Int] = [:]
        let span = Int(reach + 1)
        if reach <= 0 || span < 1 { return n }
        for dr in -span...span {
            for dc in -span...span where Game.inRange(reach, c, r, c + dc, r + dr) {
                let ch = code(c + dc, r + dr)
                let k: String? = ch == UInt8(ascii: "o") ? "tar" : ch == UInt8(ascii: "s") ? "salt" : ch == UInt8(ascii: "g") ? "glass" : nil
                if let k = k { n[k, default: 0] += 1 }
            }
        }
        for (k, v) in n { n[k] = min(v, cap) }
        return n
    }
    /// True when at least one stone can attack: a board without one cannot survive a night.
    var canFight: Bool { return stones.contains { $0.atk > 0 } }

    // ---- night ----
    /// A stone being considered but not yet placed, so routes can be previewed with it standing.
    private var ghostStone: Cell? = nil
    func walk(_ c: Int, _ r: Int) -> Bool {
        let ch = code(c, r)
        if let g = ghostStone, g.c == c, g.r == r { return false }
        return (ch == UInt8(ascii: ".") || ch == UInt8(ascii: "=")) && stoneOn(c, r) == nil
    }
    /// The routes silences would take if a stone stood on `cell` as well (or instead of `without`).
    func routes(ifStoneAt cell: Cell?, without: Cell? = nil) -> [[Cell]] {
        var lifted: Stone? = nil
        var liftedAt = 0
        if let w = without, let s = stoneOn(w), let i = stones.firstIndex(where: { $0 === s }) { lifted = s; liftedAt = i; setStone(nil, at: w); stones.remove(at: i) }
        ghostStone = cell
        // nothing changes between one lane and the next, so one field serves them all
        let d = distances().steps
        let out = island.lanes.map { route($0, d) }
        ghostStone = nil
        if let s = lifted { setStone(s, at: s.cell); stones.insert(s, at: liftedAt) }      // back in its old place: order decides who acts first
        return out
    }
    /// Steps from every walkable tile to the nearest tile beside a stone.
    func field() -> [Cell: Int] {
        let (steps, reached) = distances()
        // entered in the order the search reached them, as they always were, so the dictionary comes out the same
        var d: [Cell: Int] = [:]
        for i in reached { d[Cell(i % COLS, i / COLS)] = steps[i] }
        return d
    }
    /// The same field for the tiles of the map row after row (-1: no way from there), and the tiles that have a way, in the
    /// order a breadth-first search from the landmarks reaches them. Each tile of the map is looked at a fixed number of
    /// times: once from each landmark beside it, and once from each neighbour that has a way.
    private func distances() -> (steps: [Int], reached: [Int]) {
        let codes = tileCodes, grid = stoneGrid
        var ghost = -1
        if let g = ghostStone, g.c >= 0, g.r >= 0, g.c < COLS, g.r < ROWS { ghost = g.r * COLS + g.c }
        var steps = [Int](repeating: -1, count: COLS * ROWS)
        var reached: [Int] = []
        reached.reserveCapacity(COLS * ROWS)
        /// Gives tile (c, r) its distance if it can be walked and has none yet.
        func reach(_ c: Int, _ r: Int, _ d: Int) {
            if c < 0 || r < 0 || c >= COLS || r >= ROWS { return }
            let i = r * COLS + c
            if steps[i] >= 0 || i == ghost || grid[i] != nil || (codes[i] != UInt8(ascii: ".") && codes[i] != UInt8(ascii: "=")) { return }
            steps[i] = d; reached.append(i)
        }
        // erasures take the shortest way to the nearest landmark of any kind, harvesters included
        for s in stones { reach(s.c + 1, s.r, 0); reach(s.c - 1, s.r, 0); reach(s.c, s.r + 1, 0); reach(s.c, s.r - 1, 0) }
        if let g = ghostStone { reach(g.c + 1, g.r, 0); reach(g.c - 1, g.r, 0); reach(g.c, g.r + 1, 0); reach(g.c, g.r - 1, 0) }
        var head = 0
        while head < reached.count {
            let cur = reached[head]; head += 1
            let c = cur % COLS, r = cur / COLS, d = steps[cur] + 1
            reach(c + 1, r, d); reach(c - 1, r, d); reach(c, r + 1, d); reach(c, r - 1, d)
        }
        return (steps, reached)
    }
    /// The way a gap entering at a lane would walk right now, for the day-time route preview.
    func predictedRoute(_ lane: Lane) -> [Cell] { return route(lane, distances().steps) }
    /// The way down a field of distances from a lane's entry.
    private func route(_ lane: Lane, _ d: [Int]) -> [Cell] {
        func steps(_ p: Cell) -> Int { return p.c < 0 || p.r < 0 || p.c >= COLS || p.r >= ROWS ? -1 : d[p.r * COLS + p.c] }
        var cur = Cell(lane.c, lane.r)
        var out = [cur]
        for _ in 0..<200 {
            let here = steps(cur)
            if here <= 0 { break }
            var bestD = Int.max
            var bestP: Cell? = nil
            for (a, b) in fourWays {
                let p = Cell(cur.c + a, cur.r + b)
                let v = steps(p)
                if v >= 0 {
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
        if stones.isEmpty { phase = .lost; return }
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
        gaps = []; dist = distances().steps; tick = 0; nightKills = 0; nightLost = []
        for s in stones {
            s.nodes = []; s.harvests = 0
            if s.yields == 0 || s.reach <= 0 { continue }
            let n = Int(s.reach) + 1
            for dr in -n...n { for dc in -n...n where Game.inRange(s.reach, s.c, s.r, s.c + dc, s.r + dr) {
                let ch = code(s.c + dc, s.r + dr)
                if ch == UInt8(ascii: "o") || ch == UInt8(ascii: "s") || ch == UInt8(ascii: "g") { s.nodes.append(Cell(s.c + dc, s.r + dr)) }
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
        func broke(_ g: Gap) {
            if g.dead { return }
            g.dead = true; kills += 1; nightKills += 1; ev.append(.gapGone(cell: g.p))
            if g.kind == 3 { bossKills += 1; ev.append(.bossGone(cell: g.p)) }
            if g.kind == 5 {
                for _ in 0..<2 { nextGap += 1; gaps.append(Gap(id: nextGap, p: g.p, hp: max(1, g.maxhp * 2 / 5), atk: max(1, g.atk * 2 / 3), every: 1, kind: 2)) }
            }
        }
        let n = night, t = tier
        /// Steps from a tile to the nearest landmark, by the field as it stands; -1 where there is no way.
        func steps(_ p: Cell) -> Int { return p.c < 0 || p.r < 0 || p.c >= COLS || p.r >= ROWS ? -1 : dist[p.r * COLS + p.c] }
        // harder islands start tougher; every night after the first is tougher by a share of that, so the first nights can be held bare and the last cannot
        let hp0 = (HP_A + HP_T * Double(t)) * pow(HP_G + HP_GT * INTENSITY[min(8, max(1, t))], Double(n - 1)) * GAP_HP
        let atk0 = (ATK_A + ATK_T * Double(t)) * pow(ATK_G, Double(n - 1))
        for g in gaps { g.from = g.p }
        if (tick - 1) % spawnGap(n) == 0 {
            for i in queues.indices where !queues[i].1.isEmpty {
                let kd = queues[i].1.removeFirst()
                let m = erasureStats[min(kd, erasureStats.count - 1)]
                nextGap += 1
                gaps.append(Gap(id: nextGap, p: queues[i].0, hp: pyRound(hp0 * m.0 * (relics.contains(.blotter) ? 0.85 : 1)), atk: max(1, pyRound(atk0 * m.1)), every: m.2, kind: kd))
            }
        }
        // what is alight keeps burning, what is poisoned keeps failing
        for g in gaps where !g.dead {
            if g.burn > 0 { g.burn -= 1; g.hp -= g.burnDmg }
            if g.poison > 0 { g.poison -= 1; g.hp -= g.poisonDmg }
            if g.pushCD > 0 { g.pushCD -= 1 }
            if g.cursed > 0 { g.cursed -= 1 }
            if g.kind == 4 && g.burn == 0 && g.poison == 0 && g.hp < g.maxhp { g.hp = min(g.maxhp, g.hp + max(1, g.maxhp / 30)) }
            if g.hp <= 0 { broke(g) }
        }
        func hurt(_ g: Gap, _ d0: Int, _ src: Stone) {
            if g.dead { return }
            var d = g.cursed > 0 ? (relics.contains(.obscene) ? d0 * 3 / 2 : d0 * 5 / 4) : d0
            if g.kind == 6 { d = max(1, d * 2 / 3) }
            g.hp -= d; src.dealt += d
            if relics.contains(.wreckersLuck) && rng.int(100) < 7 { let k = ["tar", "salt", "glass"][rng.int(3)]; res[k]! += 1; nightGained[k, default: 0] += 1 }
            if src.has(.leech) && src.hp < src.maxhp { src.hp = min(src.maxhp, src.hp + max(1, src.syn(.frenzy) ? d * 2 / 3 : d / 3)) }
            if g.hp <= 0 {
                broke(g)
                if src.syn(.blight) && (g.burn > 0 || g.poison > 0) {
                    for o in gaps where o !== g && !o.dead && abs(o.p.c - g.p.c) + abs(o.p.r - g.p.r) <= 1 {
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
        func strike(_ s: Stone, _ target: Gap, _ dmg: Int) {
            var d = dmg
            if s.has(.reap) && (s.syn(.executioner) ? target.hp * 4 < target.maxhp * 3 : target.hp * 2 < target.maxhp) { d *= 2 }
            if (s.syn(.icicle) && target.slow > 0) || (s.syn(.knell) && target.stun > 0) { d = d * 3 / 2 }
            /// What a hit leaves on an erasure besides the damage.
            func afflict(_ o: Gap) {
                if o.dead { return }
                if s.kind == "D" && o.stun == 0 { o.stunFor(4) }
                if s.syn(.steam) && o.stun == 0 { o.stunFor(2) }
                if s.has(.curse) { o.cursed = 8 }
                if s.has(.burn) { o.burn = 3; o.burnDmg = max(o.burnDmg, max(1, d / 3)) }
                if s.has(.poison) { o.poison = s.syn(.plague) ? 16 : 8; o.poisonDmg = max(o.poisonDmg, max(1, d / 5)) }
                if s.has(.slow) && o.kind != 7 { o.slow = 4 }
                if s.has(.push) && o.pushCD == 0 && o.kind != 3, steps(o.p) >= 0 {
                    // back the way it came: the neighbouring tile furthest from the stones
                    var bestD = steps(o.p), bestP: Cell? = nil
                    for (a, b) in fourWays {
                        let q = Cell(o.p.c + a, o.p.r + b)
                        let dd = steps(q)
                        if dd > bestD, stoneOn(q) == nil { bestD = dd; bestP = q }
                    }
                    if let q = bestP { o.p = q; o.pushCD = 5 }
                }
            }
            let burst = s.kind == "S" || s.has(.blast)
            let carries = s.syn(.inferno) || s.syn(.miasma) || s.syn(.shockwave)
            if burst {
                for o in gaps where o !== target && !o.dead && o.kind != 3 && abs(o.p.c - target.p.c) + abs(o.p.r - target.p.r) <= 1 {
                    hurt(o, max(1, d / 2), s)
                    if carries { afflict(o) }
                }
            }
            ev.append(.shot(from: s.cell, to: target.p, splash: burst))
            hurt(target, d, s)
            if s.has(.chain) {
                var n = 0
                let most = s.syn(.conductor) || s.syn(.storm) ? 4 : 2
                for o in gaps where o !== target && !o.dead && n < most && abs(o.p.c - target.p.c) + abs(o.p.r - target.p.r) <= 2 {
                    ev.append(.shot(from: target.p, to: o.p, splash: false)); hurt(o, max(1, d / 2), s); n += 1
                    if relics.contains(.skewering) && rng.int(4) == 0 { hurt(o, max(1, d / 2), s) }
                }
            }
            afflict(target)
        }
        // stones act
        for s in stones {
            if s.yields > 0 && tick % 3 == 0 {
                // a harvester works through the night, one draw at a time; a tile gives out when it is emptied
                s.nodes.removeAll { let ch = code($0.c, $0.r); return !(ch == UInt8(ascii: "o") || ch == UInt8(ascii: "s") || ch == UInt8(ascii: "g")) }
                if !s.nodes.isEmpty {
                    let cell = s.nodes[s.harvests % s.nodes.count]; s.harvests += 1
                    let ch = code(cell.c, cell.r)
                    let k = ch == UInt8(ascii: "o") ? "tar" : ch == UInt8(ascii: "s") ? "salt" : "glass"
                    let left = nodeStock[cell] ?? Game.nodeSize
                    let amt = min(left, harvestAmount * s.yields)
                    res[k]! += amt; nightGained[k, default: 0] += amt
                    nodeStock[cell] = left - amt
                    let gone = left - amt <= 0
                    if gone { island.g[cell.r][cell.c] = "."; depleted += 1; terrainVersion += 1; pendingField = true }
                    ev.append(.harvest(cell: s.cell, kind: k, amount: amt, emptied: gone ? cell : nil))
                    if relics.contains(.replenishing) { s.hp = s.maxhp }
                }
            }
            if s.has(.regen) && tick % 2 == 0 && s.hp < s.maxhp { s.hp = min(s.maxhp, s.hp + max(1, s.maxhp / 40)) }
            if s.heal > 0 {
                if s.has(.healer) {
                    for o in stones where o !== s && o.hp < o.maxhp && Game.inRange(s.reach, s.c, s.r, o.c, o.r) { o.hp = min(o.maxhp, o.hp + s.heal) }
                } else {
                    for (a, b) in fourWays {
                        if let o = stoneOn(s.c + a, s.r + b), o.hp < o.maxhp { o.hp = min(o.maxhp, o.hp + s.heal) }
                    }
                }
            }
            if s.has(.toll) && tick % 6 == 0 {
                for g in gaps where !g.dead && g.stun == 0 && Game.inRange(s.reach, s.c, s.r, g.p.c, g.p.r) { g.stunFor(s.syn(.deepFreeze) ? 4 : 2) }
            }
            if s.atk == 0 || (s.kind == "R" && tick % 2 == 1) { continue }
            let strikes = (s.kind == "H" ? 2 : 1) * (s.has(.haste) ? 2 : 1)
            var dmg = s.atk
            if s.has(.rage) { dmg += s.atk * (s.maxhp - s.hp) / max(1, s.maxhp) }
            let r2 = (s.reach + 0.5) * (s.reach + 0.5)
            for _ in 0..<strikes {
                var inR: [(Int, Gap)] = []
                for g in gaps where !g.dead {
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
        if pendingField { pendingField = false; dist = distances().steps }
        gaps.removeAll { $0.dead }
        // gaps act
        var changed = false
        var fighters = false; _ = fighters
        for g in gaps {
            if g.dead { continue }
            if g.stun > 1 { g.stun -= 1; continue }
            if g.stun == 1 { g.stun = 0 }
            if tick % g.every != 0 { continue }
            if g.slow > 0 { g.slow -= 1; if tick % (2 * g.every) != 0 { continue } }        // slowed: every other turn
            let c = g.p.c, r = g.p.r
            var tg: Stone? = nil
            for (a, b) in fourWays {
                // an Object beside a silence draws the attack; otherwise the weakest stone is struck
                guard let s = stoneOn(c + a, r + b) else { continue }
                if tg == nil { tg = s; continue }
                let sObj = s.kind == "W" || s.has(.lure), tObj = tg!.kind == "W" || tg!.has(.lure)
                if (sObj && !tObj) || (sObj == tObj && s.hp < tg!.hp) { tg = s }
            }
            if let s = tg {
                var blow = g.atk
                // a wave that drags on turns ugly: no stalemates
                if tick > 600 { blow *= 1 << min(6, (tick - 500) / 100) }
                if stones.contains(where: { $0.has(.weaken) && Game.inRange($0.reach, $0.c, $0.r, c, r) }) { blow = max(1, blow * 2 / 3) }
                if relics.contains(.sheathing) { blow = max(1, blow * 4 / 5) }
                if g.kind == 3 { blow = min(blow, max(1, s.maxhp / 4)) }
                s.hp -= s.has(.armour) ? max(1, blow * 2 / 3) : blow
                ev.append(.struck(stone: s.cell))
                if s.thorn > 0 { g.hp -= s.thorn; s.dealt += s.thorn }
                if g.hp <= 0 { broke(g) }
                if s.hp <= 0 { removeStone(s); changed = true; nightLost.append(s.word); ev.append(.stoneLost(cell: s.cell, word: s.word)); fighters = stones.contains { $0.kind != "N" } }
                continue
            }
            let here = steps(g.p)
            if here >= 0 {
                var bestD = Int.max
                var bestP: Cell? = nil
                for (a, b) in fourWays {
                    let p = Cell(c + a, r + b)
                    let d = steps(p)
                    if d >= 0 {
                        if d < bestD || (d == bestD && (p.c, p.r) < (bestP!.c, bestP!.r)) { bestD = d; bestP = p }
                    }
                }
                if let p = bestP, bestD < here { g.p = p }
                continue
            }
            // no route: head straight for the nearest stone and unmake whatever is in the way
            if stones.isEmpty { break }
            var near = stones[0].cell
            var nd = Int.max
            for s in stones {
                let d = abs(s.c - c) + abs(s.r - r)
                if d < nd { nd = d; near = s.cell }
            }
            let step: Cell
            if abs(near.c - c) >= abs(near.r - r) && near.c != c { step = Cell(c + (near.c > c ? 1 : -1), r) }
            else { step = Cell(c, r + (near.r > r ? 1 : -1)) }
            let ch = code(step.c, step.r)
            if let blocker = stoneOn(step) {
                // a stone in the way of a silence with no other route is struck, whatever it is
                blocker.hp -= g.atk
                ev.append(.struck(stone: blocker.cell))
                if blocker.hp <= 0 { removeStone(blocker); changed = true; nightLost.append(blocker.word); ev.append(.stoneLost(cell: blocker.cell, word: blocker.word)); fighters = stones.contains { $0.kind != "N" } }
            }
            else if walk(step.c, step.r) { g.p = step }
            else if "#Tw~osg".utf8.contains(ch) && step.c >= 0 && step.r >= 0 && step.c < COLS && step.r < ROWS {
                let left = (blockHP[step] ?? 24) - g.atk
                blockHP[step] = left
                if left <= 0 { island.g[step.r][step.c] = "."; changed = true; terrainVersion += 1; ev.append(.unmade(cell: step)) }
            } else if ch == UInt8(ascii: "X") { g.p = step }
        }
        gaps.removeAll { $0.dead }
        if changed { rebearing(); dist = distances().steps }
        if stones.isEmpty { phase = .lost; finishReport(); return ev }
        if gaps.isEmpty && gapsToCome == 0 { dawn() }
        return ev
    }
    private func finishReport() {
        report = DawnReport()
        report.night = night; report.kills = nightKills; report.lost = nightLost
    }
    private func dawn() {
        finishReport()
        for s in stones {
            if s.kind == "B" { let g = max(1, s.base / 8); s.grow += g; report.grew += 1 }
            if s.has(.grow) { s.grow += s.syn(.evergreen) ? 4 : 2; report.grew += 1 }
            s.stats()
            // a night's wear mostly stays: stones mend a tenth by themselves, far more beside something that feeds them
            if s.cursed { continue }
            let fed = stones.contains { $0 !== s && $0.has(.feed) && Game.inRange($0.reach, $0.c, $0.r, s.c, s.r) }
            s.hp = min(s.maxhp, s.hp + ceilDiv(s.maxhp * ((fed ? 3 : 0) + (relics.contains(.oilskin) ? 2 : 0) + (perks.contains("seasoned") ? 1 : 0)), 10))
        }
        for (k, v) in nightGained { report.gained[k, default: 0] += v }
        nightGained = [:]
        gaps = []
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
