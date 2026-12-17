// The rules engine. One `Game` is one island being played: the rack of letters, landmarks, erasures, resources, purchases,
// the day and night phases, and the beat-by-beat simulation of a night (`nightTick`). No drawing and no platform code.
// The resource keys "salt", "tar", "glass" are what players see as Timber, Ink and Shells; they and the other
// string keys of `snapshot()` ("stones", "relics", ...) are the save format, so they keep their first names.

import Foundation

/// Waves on an island. The reference's own screens show levels of 10 and of 12 waves.
let NIGHTS = 10
// night tuning, as in the Python reference
var HP_A = 3.4, HP_T = 0.35
/// Each wave is tougher than the last by this factor, and hits harder by ATK_G: growth that compounds, so a defence has to compound too.
var HP_G = 1.38, ATK_G = 1.15, HP_GT = 0.0, ATK_A = 2.0, ATK_T = 0.25
/// How hard each difficulty presses, in the reference's own proportions (Normal 0.07 up to Void 3).
let INTENSITY: [Double] = [0.07, 0.07, 0.18, 0.35, 0.65, 0.99, 1.5, 2, 3]
/// Beats between one erasure and the next from the same place: later waves come closer together.
func spawnGap(_ night: Int) -> Int { return night >= 3 ? 2 : 3 }
let CNT_A = 0.10, CNT_N = 0.18
/// Erasure health multiplier, raised when stones gained real range so nights stay as hard as before.
var ERASURE_HP = 3.6
let BAG: [Character] = Array("eeeeeeeeeeeeaaaaaaaaaiiiiiiiioooooooonnnnnnrrrrrrttttttsssssllllddddgggmmhhccbbppyyffuuuuwvkjxqz")

func pyRound(_ x: Double) -> Int { return Int(x.rounded(.toNearestOrEven)) }
func ceilDiv(_ a: Int, _ b: Int) -> Int { return (a + b - 1) / b }

/// The Annotated talent: every landmark takes one more modifier.
var talentExtraSlot = false

final class Landmark {
    let word: String
    var c: Int
    var r: Int
    let kind: Character
    let base: Int
    var bonus = 0
    var tells: [String] = []
    var atkAdd = 0, hpAdd = 0, grow = 0, healAdd = 0
    /// Powers lent by modifiers whose meaning is a power: HEAL, BURN, SHARP.
    var gifts: [Power] = [] { didSet { powerBits = Landmark.bits(sig, gifts) } }
    /// One bit for every power the stone has, its own and the lent ones, kept in step with `gifts`. `has` asks it.
    fileprivate var powerBits: UInt32 = 0
    private static func bits(_ sig: Power?, _ gifts: [Power]) -> UInt32 {
        var b = sig?.bit ?? 0
        for g in gifts { b |= g.bit }
        return b
    }
    func has(_ g: Power) -> Bool { return powerBits & g.bit != 0 }
    /// The kind as its ASCII code, for the kinds the night asks about (0 for any other). Found by comparing characters,
    /// so `kindCode == UInt8(ascii: "R")` is `kind == "R"` whatever the character.
    fileprivate let kindCode: UInt8
    /// What the kind gives, looked up once (`kinds` never changes).
    private let info: KindInfo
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
        var code: UInt8 = 0
        for u in "HBWNSKTRDX".utf8 where kind == Character(UnicodeScalar(u)) { code = u }
        kindCode = code
        info = kinds[kind] ?? kinds["X"]!       // `kinds` is a constant table that has the kind "X" (Words.swift)
        powerBits = Landmark.bits(sig, [])
        stats()
        hp = maxhp
    }
    var power: Int { return base + (curios.contains(.signalFlags) ? (bonus * 3 + 1) / 2 : bonus) + grow }
    func stats() {
        let P = power
        let k = info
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

final class Erasure {
    let id: Int
    let maxhp: Int
    let atk: Int
    let every: Int
    let kind: Int           // 0 gap, 1 big, 2 quick
    /// Everything about an erasure that changes while it lives, in one value. A beat takes it out, works on it and puts it
    /// back: two guarded accesses to the object where field by field there were a dozen.
    fileprivate struct State {
        var p: Cell
        var from: Cell
        var hp: Int
        var stun = 0
        var burn = 0, burnDmg = 0, slow = 0
        var poison = 0, poisonDmg = 0, pushCD = 0, cursed = 0, stuns = 0
        var dead = false
        /// Stun it, unless it is a boss that has learned better.
        mutating func stunFor(_ n: Int, kind: Int) { if kind == 7 { return }; if kind == 3 { stuns += 1; if stuns > 2 { return } }; stun = n }
    }
    fileprivate var state: State
    var p: Cell { get { return state.p } set { state.p = newValue } }
    /// Where it stood last beat, for drawing the move.
    var from: Cell { get { return state.from } set { state.from = newValue } }
    var hp: Int { get { return state.hp } set { state.hp = newValue } }
    var stun: Int { get { return state.stun } set { state.stun = newValue } }
    var burn: Int { get { return state.burn } set { state.burn = newValue } }
    var burnDmg: Int { get { return state.burnDmg } set { state.burnDmg = newValue } }
    var slow: Int { get { return state.slow } set { state.slow = newValue } }
    var poison: Int { get { return state.poison } set { state.poison = newValue } }
    var poisonDmg: Int { get { return state.poisonDmg } set { state.poisonDmg = newValue } }
    var pushCD: Int { get { return state.pushCD } set { state.pushCD = newValue } }
    var cursed: Int { get { return state.cursed } set { state.cursed = newValue } }
    var stuns: Int { get { return state.stuns } set { state.stuns = newValue } }
    var dead: Bool { get { return state.dead } set { state.dead = newValue } }
    /// Stun it, unless it is a boss that has learned better.
    func stunFor(_ n: Int) { state.stunFor(n, kind: kind) }
    init(id: Int, p: Cell, hp: Int, atk: Int, every: Int, kind: Int) {
        self.id = id; self.state = State(p: p, from: p, hp: hp); self.maxhp = hp; self.atk = atk; self.every = every; self.kind = kind
    }
}

private extension Power {
    /// The power's own bit in `Landmark.powerBits`.
    @inline(__always) var bit: UInt32 {
        switch self {
        case .burn: return 1 << 0; case .poison: return 1 << 1; case .slow: return 1 << 2; case .toll: return 1 << 3
        case .pierce: return 1 << 4; case .blast: return 1 << 5; case .chain: return 1 << 6; case .push: return 1 << 7
        case .haste: return 1 << 8; case .far: return 1 << 9; case .volley: return 1 << 10; case .reap: return 1 << 11
        case .rage: return 1 << 12; case .leech: return 1 << 13; case .armour: return 1 << 14; case .thorns: return 1 << 15
        case .regen: return 1 << 16; case .lure: return 1 << 17; case .healer: return 1 << 18; case .feed: return 1 << 19
        case .inspire: return 1 << 20; case .light: return 1 << 21; case .weaken: return 1 << 22; case .tool: return 1 << 23
        case .wealth: return 1 << 24; case .grow: return 1 << 25; case .curse: return 1 << 26
        }
    }
}

/// The two bits of each combo the night asks about, read once from `Synergy.pair`.
private struct ComboBits {
    let blight = ComboBits.of(.blight), inferno = ComboBits.of(.inferno), miasma = ComboBits.of(.miasma), shockwave = ComboBits.of(.shockwave)
    let plague = ComboBits.of(.plague), icicle = ComboBits.of(.icicle), steam = ComboBits.of(.steam), deepFreeze = ComboBits.of(.deepFreeze)
    let conductor = ComboBits.of(.conductor), storm = ComboBits.of(.storm), frenzy = ComboBits.of(.frenzy), executioner = ComboBits.of(.executioner)
    let knell = ComboBits.of(.knell)
    static func of(_ y: Synergy) -> UInt32 { let p = y.pair; return p.0.bit | p.1.bit }
}

enum NightEvent {
    case shot(from: Cell, to: Cell, splash: Bool)
    case struck(landmark: Cell)
    case landmarkLost(cell: Cell, word: String)
    case erasureGone(cell: Cell)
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
}

/// What one beat carries from step to step. A value handed on `inout`, so nothing in it is a class property; the game
/// keeps it between beats, so its lists keep their room and a beat allocates nothing but the events it returns.
private struct Beat {
    var ev: [NightEvent] = []
    // the curios the night asks about
    var blotter = false, obscene = false, wreckersLuck = false, skewering = false, replenishing = false, sheathing = false
    /// The erasures as last read: who they are and, for each of them, where it stands and whether it is rubbed out
    /// (`at` and `gone` may be longer than `seen`; what lies beyond is left over). A landmark looking for a target reads
    /// these and touches no erasure. `stale` once one has died, split or been pushed: `Game.look` reads again. While the
    /// landmarks act erasures are only ever added at the end, so a place in `seen` stays the same erasure's.
    var seen: [Erasure] = []
    var at: [Cell] = []
    var gone: [Bool] = []
    var stale = true
    /// A rubbed-out erasure is still in `gaps`.
    var sawDead = false
    /// The erasures within one landmark's range (by their place in `seen`), with what orders them.
    var inR: [(d: Int, hp: Int, i: Int)] = []
    /// The landmarks that weaken blows struck near them.
    var weak: [(landmark: Landmark, c: Int, r: Int, reach: Double)] = []

    mutating func add(_ e: NightEvent) {
        if ev.isEmpty { ev.reserveCapacity(16) }
        ev.append(e)
    }
    @inline(__always) mutating func note(_ i: Int, _ p: Cell, _ dead: Bool) {
        if i < at.count { at[i] = p; gone[i] = dead } else { at.append(p); gone.append(dead) }
    }
    /// Ready for the next beat: nothing is kept but room.
    mutating func clear() {
        ev = []; seen = []
        if !weak.isEmpty { weak.removeAll(keepingCapacity: true) }
        blotter = false; obscene = false; wreckersLuck = false; skewering = false; replenishing = false; sheathing = false
        stale = true; sawDead = false
    }
}

final class Game {
    let lex: Lexicon
    let word: String
    let tier: Int
    /// The map. Its two flat lists of tiles are held here as well (the same lists, not copies), because a list of the
    /// game's own is read without the island being taken out of the game each time.
    var island: Island { didSet { tiles = island.tiles; codes = island.codes } }
    private var tiles: [Character] = []
    private var codes: [UInt8] = []
    var rng: RNG
    private(set) var landmarks: [Landmark] = []
    /// The landmark standing on each tile of the map, row after row. Landmarks stand only on the map: `place` and `move`
    /// ask for an open tile and `restore` for one inside it.
    private var landmarkGrid = [Landmark?](repeating: nil, count: COLS * ROWS)
    var night = 1
    var phase: Phase = .day
    /// A rack starts at ten tiles, as in the reference.
    var rackSize = 10
    /// How many landmarks an island holds at once.
    var buildLimit = 20
    var rack: [Character] = []
    /// The keeper lands with enough for one or two first choices; the rest has to be harvested.
    /// Always holds these three keys (nothing removes one, and `restore` writes these three only), so `default: 0` is never used.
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
    private let combo = ComboBits()
    private var scratch = Beat()
    static let nodeSize = 40
    /// Worked-out resource tiles times nights held.
    var score: Int { return depleted * max(0, phase == .won || phase == .dawn ? night : night - 1) }
    /// Whether something larger is still to come tonight.
    var bossTonight: Bool { return queues.contains { $0.1.contains(3) } }
    func stayOn() { if phase == .won { endless = true; phase = .dawn } }
    var nightGained: [String: Int] = [:]
    // night state
    private var queues: [(Cell, [Int])] = []
    private(set) var erasures: [Erasure] = []
    /// Steps from each tile of the map, row after row, to the nearest tile beside a landmark; negative where there is no way.
    private var dist = [Int](repeating: -1, count: COLS * ROWS)
    private(set) var tick = 0
    private var nextErasure = 0
    private var nightKills = 0
    private var nightLost: [String] = []
    var erasuresToCome: Int { var n = 0; for q in queues { n += q.1.count }; return n }

    init(lex: Lexicon, word: String, seed: UInt64 = 0, loadout: [String] = []) {
        self.lex = lex
        self.word = word.lowercased()
        self.tier = wordTier(self.word)
        self.island = generateIsland(self.word)
        self.rng = RNG(UInt64(fnv(self.word)) &* 31 &+ seed)
        self.freeLandmarks = loadout
        tiles = island.tiles; codes = island.codes
        self.rack = draw()
    }
    /// The ASCII code of a tile; beyond the map lies sea, as for `at`.
    private func code(_ c: Int, _ r: Int) -> UInt8 {
        if c < 0 || r < 0 || c >= COLS || r >= ROWS { return UInt8(ascii: "~") }
        return codes[r * COLS + c]
    }
    private func landmarkOn(_ c: Int, _ r: Int) -> Landmark? {
        if c < 0 || r < 0 || c >= COLS || r >= ROWS { return nil }
        return landmarkGrid[r * COLS + c]
    }
    private func landmarkOn(_ p: Cell) -> Landmark? { return landmarkOn(p.c, p.r) }
    private func setLandmark(_ s: Landmark?, at p: Cell) {
        if p.c < 0 || p.r < 0 || p.c >= COLS || p.r >= ROWS { return }
        landmarkGrid[p.r * COLS + p.c] = s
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
        guard phase == .day, let a = ch.asciiValue, a >= 97, a <= 122, let cost = tierCost(ch), res["tar", default: 0] >= cost else { return false }
        res["tar", default: 0] -= cost; letterBuys += 1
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
    var rackCost: Int { return Game.price(Game.rackPrices, rackBuys) }
    var harvestCost: Int { return Game.price(Game.harvestPrices, harvestBuys) }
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
        guard phase == .day, rackSize < Game.maxRack, res["salt", default: 0] >= rackCost else { return false }
        res["salt", default: 0] -= rackCost; rackBuys += 1; rackSize = min(Game.maxRack + (curios.contains(.almanac) ? 1 : 0), rackSize + 2)
        while rack.count < rackSize { rack.append(BAG[rng.int(BAG.count)]) }
        return true
    }
    /// Timber: every harvester brings in one more each time.
    func buyHarvest() -> Bool {
        guard phase == .day, res["salt", default: 0] >= harvestCost else { return false }
        res["salt", default: 0] -= harvestCost; harvestBuys += 1; harvestBonus += 1
        return true
    }
    private func drawOffer() {
        var pool = Curio.allCases.filter { !curios.contains($0) }
        curioOffer = []
        while curioOffer.count < 3 && !pool.isEmpty { curioOffer.append(pool.remove(at: rng.int(pool.count))) }
    }
    /// Shells: three curios are laid out, one to keep.
    func openDraft() -> Bool {
        guard phase == .day, curioOffer.isEmpty, curios.count < Game.maxCurios, curios.count < Curio.allCases.count, res["glass", default: 0] >= draftCost else { return false }
        res["glass", default: 0] -= draftCost
        drawOffer()
        return !curioOffer.isEmpty
    }
    func reroll() -> Bool {
        guard phase == .day, !curioOffer.isEmpty, res["glass", default: 0] >= rerollCost, Curio.allCases.count - curios.count > 3 else { return false }
        res["glass", default: 0] -= rerollCost; rerolls += 1; rerollsToday += 1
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
    private var placedToday: [(Landmark, Bool)] = []
    /// The last stone placed today can be taken back, as long as nothing has been told to it.
    var undoWord: String? {
        guard phase == .day, let last = placedToday.last, last.0.tells.isEmpty, landmarkOn(last.0.cell) === last.0 else { return nil }
        return last.0.word
    }
    /// A stone placed today, with nothing told to it, can still be picked up and moved.
    func canMove(_ cell: Cell) -> Bool {
        if curios.contains(.nomadic), phase == .day, let hs = landmarkOn(cell), hs.yields > 0 { return true }
        guard phase == .day else { return false }
        return placedToday.contains { $0.0.cell == cell && $0.0.tells.isEmpty && landmarkOn(cell) === $0.0 }
    }
    @discardableResult
    func move(from: Cell, to: Cell) -> String? {
        guard canMove(from), let s = landmarkOn(from) else { return "that landmark is set" }
        if s.yields > 0 { return "a harvester stays where it first gathered" }
        if from == to { return nil }
        if !isOpen(to.c, to.r) { return "tile not open" }
        setLandmark(nil, at: from)
        s.c = to.c; s.r = to.r
        setLandmark(s, at: to)
        rebearing()
        return nil
    }
    /// The strongest bearing a stone starting with this letter would join if placed here.
    func bearingPreview(_ ch: Character, at cell: Cell, ignoring: Cell? = nil) -> (word: String, bonus: Int)? {
        func letter(_ p: Cell) -> Character? {
            if p == cell { return ch }
            if let ig = ignoring, ig == p { return nil }
            return landmarkOn(p)?.initial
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
                        if best.map({ b > $0.bonus }) ?? true { best = (w, b) }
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
            if q.words >= Game.minWords && q.fighters >= Game.minFighters && (night > 1 || !landmarks.isEmpty || q.harvesters >= 1) { return rack }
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
        return tiles[r * COLS + c]
    }
    func landmark(_ c: Int, _ r: Int) -> Landmark? { return landmarkOn(c, r) }
    func isOpen(_ c: Int, _ r: Int) -> Bool { return code(c, r) == UInt8(ascii: ".") && landmarkOn(c, r) == nil }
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
        let s = Landmark(word: w, c: c, r: r, kind: k, base: free && mastered.contains(w) ? (power(w) * 7 + 4) / 5 : power(w))
        s.curios = Set(curios); s.stats(); s.hp = s.maxhp
        landmarks.append(s); setLandmark(s, at: s.cell)
        placedToday.append((s, free))
        rebearing()
        return nil
    }
    @discardableResult
    func tell(_ raw: String, _ c: Int, _ r: Int) -> String? {
        let w = raw.lowercased()
        if phase != .day { return "not day" }
        let f = lex.flags(w)
        if !lex.isWord(w) || f == 0 { return "not a telling" }
        guard let s = landmarkOn(c, r) else { return "no landmark there" }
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
    func giftFor(_ w: String, on s: Landmark?) -> Power? {
        guard let gift = powerOf(w), lex.flags(w) != 0 else { return nil }
        guard let s = s else { return gift }
        if s.has(gift) && gift != .healer { return nil }
        if s.atk == 0 && gift.needsAttack { return nil }
        if s.reach == 0 && [.toll, .weaken, .healer, .feed].contains(gift) { return nil }
        if gift == .tool && s.kind == "N" { return nil }
        return gift
    }
    func tellingEffect(_ w: String, on s: Landmark? = nil) -> String {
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
    private func removeLandmark(_ s: Landmark) {
        setLandmark(nil, at: s.cell)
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
                while landmarkOn(cc - dc, rr - dr) != nil { cc -= dc; rr -= dr }
                var run: [Cell] = []
                var letters: [Character] = []
                while let s = landmarkOn(cc, rr) { run.append(Cell(cc, rr)); letters.append(s.initial); seen.insert(Cell(cc, rr)); cc += dc; rr += dr }
                if run.count < 3 { continue }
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
        if res["tar", default: 0] < hintCost { return false }
        res["tar", default: 0] -= hintCost; hintsUsed += 1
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
            if q.words >= Game.minWords && q.fighters >= Game.minFighters && v >= 2 { break }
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
                "relics": curios.map { $0.rawValue }, "offer": curioOffer.map { $0.rawValue }, "rerolls": rerolls, "lbuys": letterBuys,
                    "hints": hintsUsed, "rrt": rerollsToday, "perks": Array(perks).sorted(), "bswap": bonusSwapLeft, "endless": endless,
                    "depleted": depleted, "hb": harvestBonus, "rb": rackBuys, "hbuys": harvestBuys]
    }
    /// Rebuilds a day from a snapshot. Returns nil if the snapshot does not hold together.
    static func restore(lex: Lexicon, from o: [String: Any]) -> Game? {
        guard let word = o["word"] as? String, lex.isLandmark(word), let night = o["night"] as? Int, night >= 1, night <= 999,
              let rackS = o["rack"] as? String, let grid = o["grid"] as? [String], grid.count == ROWS,
              let st = o["stones"] as? [[String: Any]] else { return nil }
        let g = Game(lex: lex, word: word)
        var rows = g.island.g
        for (r, row) in grid.enumerated() { let chars = Array(row); if chars.count != COLS { return nil }; rows[r] = chars }
        g.island.g = rows
        g.night = night
        g.rackSize = min(Game.handCap, max(7, o["rackSize"] as? Int ?? 8))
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
                  c >= 0, r >= 0, c < COLS, r < ROWS, g.landmarkOn(c, r) == nil else { return nil }
            let s = Landmark(word: w, c: c, r: r, kind: k, base: (d["base"] as? Int) ?? g.power(w))
            s.grow = d["grow"] as? Int ?? 0; s.atkAdd = d["atk"] as? Int ?? 0; s.hpAdd = d["hpAdd"] as? Int ?? 0
            s.reachAdd = (d["reach"] as? NSNumber)?.doubleValue ?? 0; s.tells = d["tells"] as? [String] ?? []
            s.curios = Set(g.curios); s.kin = d["kin"] as? Bool ?? false; s.aim = d["aim"] as? Int ?? 0; s.healAdd = d["heal"] as? Int ?? 0; s.gifts = (d["gifts"] as? [String] ?? []).compactMap { Power(rawValue: $0) }
            g.landmarks.append(s); g.setLandmark(s, at: s.cell)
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
    var canFight: Bool { return landmarks.contains { $0.atk > 0 } }

    // ---- night ----
    /// A stone being considered but not yet placed, so routes can be previewed with it standing.
    private var ghostLandmark: Cell? = nil
    func walk(_ c: Int, _ r: Int) -> Bool {
        let ch = code(c, r)
        if let g = ghostLandmark, g.c == c, g.r == r { return false }
        return (ch == UInt8(ascii: ".") || ch == UInt8(ascii: "=")) && landmarkOn(c, r) == nil
    }
    /// The routes silences would take if a stone stood on `cell` as well (or instead of `without`).
    func routes(ifLandmarkAt cell: Cell?, without: Cell? = nil) -> [[Cell]] {
        var lifted: Landmark? = nil
        var liftedAt = 0
        if let w = without, let s = landmarkOn(w), let i = landmarks.firstIndex(where: { $0 === s }) { lifted = s; liftedAt = i; setLandmark(nil, at: w); landmarks.remove(at: i) }
        ghostLandmark = cell
        // nothing changes between one lane and the next, so one field serves them all
        let d = distances().steps
        let out = island.lanes.map { route($0, d) }
        ghostLandmark = nil
        if let s = lifted { setLandmark(s, at: s.cell); landmarks.insert(s, at: liftedAt) }      // back in its old place: order decides who acts first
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
    /// The same field for the tiles of the map row after row (negative: no way from there), and the tiles that have a
    /// way, in the order a breadth-first search from the landmarks reaches them. Each walkable tile is given its distance
    /// once and then looks at its four neighbours once.
    private func distances() -> (steps: [Int], reached: [Int]) {
        let codes = self.codes, grid = landmarkGrid
        // -1: can be walked, not reached yet; -2: cannot be walked
        var steps = [Int](repeating: -2, count: COLS * ROWS)
        for i in 0..<(COLS * ROWS) where grid[i] == nil && (codes[i] == UInt8(ascii: ".") || codes[i] == UInt8(ascii: "=")) { steps[i] = -1 }
        // erasures take the shortest way to the nearest landmark of any kind, harvesters included
        var seeds = landmarks.map { $0.cell }
        if let g = ghostLandmark {
            seeds.append(g)
            if g.c >= 0 && g.r >= 0 && g.c < COLS && g.r < ROWS { steps[g.r * COLS + g.c] = -2 }
        }
        var reached: [Int] = []
        reached.reserveCapacity(COLS * ROWS)
        // first the tiles beside a landmark, then from each tile reached to its neighbours: east, west, south, north
        for p in seeds {
            for k in 0..<4 {
                let c = p.c + (k == 0 ? 1 : k == 1 ? -1 : 0), r = p.r + (k == 2 ? 1 : k == 3 ? -1 : 0)
                if c < 0 || r < 0 || c >= COLS || r >= ROWS { continue }
                if steps[r * COLS + c] == -1 { steps[r * COLS + c] = 0; reached.append(r * COLS + c) }
            }
        }
        var head = 0
        while head < reached.count {
            let cur = reached[head]; head += 1
            let c = cur % COLS, d = steps[cur] + 1
            if c + 1 < COLS && steps[cur + 1] == -1 { steps[cur + 1] = d; reached.append(cur + 1) }
            if c > 0 && steps[cur - 1] == -1 { steps[cur - 1] = d; reached.append(cur - 1) }
            if cur + COLS < COLS * ROWS && steps[cur + COLS] == -1 { steps[cur + COLS] = d; reached.append(cur + COLS) }
            if cur >= COLS && steps[cur - COLS] == -1 { steps[cur - COLS] = d; reached.append(cur - COLS) }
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
            // the neighbour with the fewest steps to go (ties: the lesser column, then row); Int.max while there is none
            var bestD = Int.max
            var bestP = cur
            for (a, b) in fourWays {
                let p = Cell(cur.c + a, cur.r + b)
                let v = steps(p)
                if v >= 0 {
                    if v < bestD || (v == bestD && (p.c, p.r) < (bestP.c, bestP.r)) { bestD = v; bestP = p }
                }
            }
            if bestD >= here { break }
            cur = bestP; out.append(cur)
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
        erasures = []; dist = distances().steps; tick = 0; nightKills = 0; nightLost = []
        for s in landmarks {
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
    /// An erasure is rubbed out. A tear leaves two scratches behind; a boss is counted.
    private func broke(_ g: Erasure, _ b: inout Beat) {
        let st = g.state
        if st.dead { return }
        g.state.dead = true; kills += 1; nightKills += 1; b.add(.erasureGone(cell: st.p))
        if g.kind == 3 { b.add(.bossGone(cell: st.p)) }
        if g.kind == 5 {
            for _ in 0..<2 { nextErasure += 1; erasures.append(Erasure(id: nextErasure, p: st.p, hp: max(1, g.maxhp * 2 / 5), atk: max(1, g.atk * 2 / 3), every: 1, kind: 2)) }
        }
        b.stale = true; b.sawDead = true
    }
    /// Reads where every erasure stands, if any has died, split or been pushed since the last reading.
    private func look(_ b: inout Beat) {
        if !b.stale { return }
        b.seen = erasures
        for i in 0..<b.seen.count { let st = b.seen[i].state; b.note(i, st.p, st.dead) }
        b.stale = false
    }
    private func hurt(_ g: Erasure, _ d0: Int, _ src: Landmark, _ bits: UInt32, _ b: inout Beat) {
        let st = g.state
        if st.dead { return }
        var d = st.cursed > 0 ? (b.obscene ? d0 * 3 / 2 : d0 * 5 / 4) : d0
        if g.kind == 6 { d = max(1, d * 2 / 3) }
        let hp = st.hp - d
        g.state.hp = hp; src.dealt += d
        if b.wreckersLuck && rng.int(100) < 7 { let k = ["tar", "salt", "glass"][rng.int(3)]; res[k, default: 0] += 1; nightGained[k, default: 0] += 1 }
        if bits & Power.leech.bit != 0 && src.hp < src.maxhp { src.hp = min(src.maxhp, src.hp + max(1, bits & combo.frenzy == combo.frenzy ? d * 2 / 3 : d / 3)) }
        if hp <= 0 {
            broke(g, &b)
            if bits & combo.blight == combo.blight && (st.burn > 0 || st.poison > 0) {
                for o in erasures where o !== g && !o.dead && abs(o.p.c - st.p.c) + abs(o.p.r - st.p.r) <= 1 {
                    o.burn = max(o.burn, 3); o.burnDmg = max(o.burnDmg, st.burnDmg, 1)
                    o.poison = max(o.poison, 8); o.poisonDmg = max(o.poisonDmg, st.poisonDmg, 1)
                }
            }
            if bits & Power.wealth.bit != 0 {
                wealthKills += 1
                if wealthKills % 3 == 0 { let k = ["tar", "salt", "glass"][(wealthKills / 3) % 3]; res[k, default: 0] += 1; nightGained[k, default: 0] += 1 }
            }
        }
    }
    /// What a hit of `d` from a stone leaves on an erasure besides the damage.
    private func afflict(_ o: Erasure, _ d: Int, _ s: Landmark, _ bits: UInt32, _ b: inout Beat) {
        var st = o.state
        if st.dead { return }
        if s.kindCode == UInt8(ascii: "D") && st.stun == 0 { st.stunFor(4, kind: o.kind) }
        if bits & combo.steam == combo.steam && st.stun == 0 { st.stunFor(2, kind: o.kind) }
        if bits & Power.curse.bit != 0 { st.cursed = 8 }
        if bits & Power.burn.bit != 0 { st.burn = 3; st.burnDmg = max(st.burnDmg, max(1, d / 3)) }
        if bits & Power.poison.bit != 0 { st.poison = bits & combo.plague == combo.plague ? 16 : 8; st.poisonDmg = max(st.poisonDmg, max(1, d / 5)) }
        if bits & Power.slow.bit != 0 && o.kind != 7 { st.slow = 4 }
        if bits & Power.push.bit != 0 && st.pushCD == 0 && o.kind != 3, steps(st.p) >= 0 {
            // back the way it came: the neighbouring tile furthest from the stones
            var bestD = steps(st.p), bestP: Cell? = nil
            for (a, w) in fourWays {
                let q = Cell(st.p.c + a, st.p.r + w)
                let dd = steps(q)
                if dd > bestD, landmarkOn(q) == nil { bestD = dd; bestP = q }
            }
            if let q = bestP { st.p = q; st.pushCD = 5; b.stale = true }
        }
        o.state = st
    }
    /// Steps from a tile to the nearest landmark, by the field as it stands; negative where there is no way.
    private func steps(_ p: Cell) -> Int { return p.c < 0 || p.r < 0 || p.c >= COLS || p.r >= ROWS ? -1 : dist[p.r * COLS + p.c] }
    /// One blow from a stone, with everything its powers add to it.
    private func strike(_ s: Landmark, _ bits: UInt32, _ target: Erasure, _ dmg: Int, _ b: inout Beat) {
        var d = dmg
        let ts = target.state
        if bits & Power.reap.bit != 0 && (bits & combo.executioner == combo.executioner ? ts.hp * 4 < target.maxhp * 3 : ts.hp * 2 < target.maxhp) { d *= 2 }
        if (bits & combo.icicle == combo.icicle && ts.slow > 0) || (bits & combo.knell == combo.knell && ts.stun > 0) { d = d * 3 / 2 }
        let burst = s.kindCode == UInt8(ascii: "S") || bits & Power.blast.bit != 0
        let tp = ts.p
        if burst {
            let carries = bits & combo.inferno == combo.inferno || bits & combo.miasma == combo.miasma || bits & combo.shockwave == combo.shockwave
            // Nothing done to one erasure here moves or rubs out another, so where they stood when the blow landed is where
            // each stands at its turn.
            look(&b)
            let seen = b.seen
            for i in 0..<seen.count where !b.gone[i] && abs(b.at[i].c - tp.c) + abs(b.at[i].r - tp.r) <= 1 {
                let o = seen[i]
                if o === target || o.kind == 3 { continue }
                hurt(o, max(1, d / 2), s, bits, &b)
                if carries { afflict(o, d, s, bits, &b) }
            }
        }
        b.add(.shot(from: s.cell, to: tp, splash: burst))
        hurt(target, d, s, bits, &b)
        if bits & Power.chain.bit != 0 {
            var n = 0
            let most = bits & combo.conductor == combo.conductor || bits & combo.storm == combo.storm ? 4 : 2
            look(&b)
            let seen = b.seen
            for i in 0..<seen.count where n < most && !b.gone[i] && abs(b.at[i].c - tp.c) + abs(b.at[i].r - tp.r) <= 2 {
                let o = seen[i]
                if o === target { continue }
                b.add(.shot(from: tp, to: b.at[i], splash: false)); hurt(o, max(1, d / 2), s, bits, &b); n += 1
                if b.skewering && rng.int(4) == 0 { hurt(o, max(1, d / 2), s, bits, &b) }
            }
        }
        afflict(target, d, s, bits, &b)
    }
    /// A harvester works through the night, one draw at a time; a tile gives out when it is emptied.
    private func harvest(_ s: Landmark, _ b: inout Beat) {
        s.nodes.removeAll { let ch = code($0.c, $0.r); return !(ch == UInt8(ascii: "o") || ch == UInt8(ascii: "s") || ch == UInt8(ascii: "g")) }
        if s.nodes.isEmpty { return }
        let cell = s.nodes[s.harvests % s.nodes.count]; s.harvests += 1
        let ch = code(cell.c, cell.r)
        let k = ch == UInt8(ascii: "o") ? "tar" : ch == UInt8(ascii: "s") ? "salt" : "glass"
        let left = nodeStock[cell] ?? Game.nodeSize
        let amt = min(left, harvestAmount * s.yields)
        res[k, default: 0] += amt; nightGained[k, default: 0] += amt
        nodeStock[cell] = left - amt
        let gone = left - amt <= 0
        if gone { island.g[cell.r][cell.c] = "."; depleted += 1; terrainVersion += 1; pendingField = true }
        b.add(.harvest(cell: s.cell, kind: k, amount: amt, emptied: gone ? cell : nil))
        if b.replenishing { s.hp = s.maxhp }
    }
    /// One beat of the night. Returns what happened, for drawing.
    func nightTick() -> [NightEvent] {
        guard phase == .night else { return [] }
        var b = Beat()
        swap(&b, &scratch)
        beat(&b)
        let ev = b.ev
        b.clear()
        swap(&b, &scratch)
        return ev
    }
    private func beat(_ b: inout Beat) {
        tick += 1
        let tick = self.tick
        for r in curios {
            switch r {
            case .blotter: b.blotter = true; case .obscene: b.obscene = true; case .wreckersLuck: b.wreckersLuck = true
            case .skewering: b.skewering = true; case .replenishing: b.replenishing = true; case .sheathing: b.sheathing = true
            default: break
            }
        }
        let n = night, t = tier
        if (tick - 1) % spawnGap(n) == 0 && erasuresToCome > 0 {
            // harder islands start tougher; every night after the first is tougher by a share of that, so the first nights can be held bare and the last cannot
            let hp0 = (HP_A + HP_T * Double(t)) * pow(HP_G + HP_GT * INTENSITY[min(8, max(1, t))], Double(n - 1)) * ERASURE_HP
            let atk0 = (ATK_A + ATK_T * Double(t)) * pow(ATK_G, Double(n - 1))
            for i in queues.indices where !queues[i].1.isEmpty {
                let kd = queues[i].1.removeFirst()
                let m = erasureStats[min(kd, erasureStats.count - 1)]
                nextErasure += 1
                erasures.append(Erasure(id: nextErasure, p: queues[i].0, hp: pyRound(hp0 * m.0 * (b.blotter ? 0.85 : 1)), atk: max(1, pyRound(atk0 * m.1)), every: m.2, kind: kd))
            }
        }
        // Every erasure is looked at once: where it stands now is where it will be drawn moving from, and what is alight
        // keeps burning, what is poisoned keeps failing. The same look tells the landmarks where each one stands.
        b.seen = erasures
        for i in 0..<b.seen.count {
            let g = b.seen[i]
            var st = g.state
            st.from = st.p
            if st.dead { g.state = st; b.sawDead = true; b.note(i, st.p, true); continue }
            if st.burn > 0 { st.burn -= 1; st.hp -= st.burnDmg }
            if st.poison > 0 { st.poison -= 1; st.hp -= st.poisonDmg }
            if st.pushCD > 0 { st.pushCD -= 1 }
            if st.cursed > 0 { st.cursed -= 1 }
            if g.kind == 4 && st.burn == 0 && st.poison == 0 && st.hp < g.maxhp { st.hp = min(g.maxhp, st.hp + max(1, g.maxhp / 30)) }
            g.state = st
            if st.hp <= 0 { broke(g, &b) }
            b.note(i, st.p, st.hp <= 0)
        }
        // a tear rubbed out just now left two scratches the reading above does not hold
        b.stale = erasures.count != b.seen.count
        // stones act
        let landmarks = self.landmarks
        for s in landmarks {
            let bits = s.powerBits
            if tick % 3 == 0 && s.yields > 0 { harvest(s, &b) }
            if bits & Power.regen.bit != 0 && tick % 2 == 0 && s.hp < s.maxhp { s.hp = min(s.maxhp, s.hp + max(1, s.maxhp / 40)) }
            let heal = s.heal
            if heal > 0 {
                if bits & Power.healer.bit != 0 {
                    for o in landmarks where o !== s && o.hp < o.maxhp && Game.inRange(s.reach, s.c, s.r, o.c, o.r) { o.hp = min(o.maxhp, o.hp + heal) }
                } else {
                    for (a, w) in fourWays {
                        if let o = landmarkOn(s.c + a, s.r + w), o.hp < o.maxhp { o.hp = min(o.maxhp, o.hp + heal) }
                    }
                }
            }
            let atk = s.atk
            if atk == 0 && bits & (Power.weaken.bit | Power.toll.bit) == 0 { continue }
            let reach = s.reach, sc = s.c, sr = s.r
            if bits & Power.weaken.bit != 0 { b.weak.append((s, sc, sr, reach)) }
            if bits & Power.toll.bit != 0 && tick % 6 == 0 {
                look(&b)
                for i in 0..<b.seen.count where !b.gone[i] && Game.inRange(reach, sc, sr, b.at[i].c, b.at[i].r) {
                    let g = b.seen[i]
                    if g.stun == 0 { g.stunFor(bits & combo.deepFreeze == combo.deepFreeze ? 4 : 2) }
                }
            }
            if atk == 0 || (s.kindCode == UInt8(ascii: "R") && tick % 2 == 1) { continue }
            let strikes = (s.kindCode == UInt8(ascii: "H") ? 2 : 1) * (bits & Power.haste.bit != 0 ? 2 : 1)
            var dmg = atk
            if bits & Power.rage.bit != 0 { let hp = s.hp, maxhp = s.maxhp; dmg += atk * (maxhp - hp) / max(1, maxhp) }
            let r2 = (reach + 0.5) * (reach + 0.5)
            let volley = bits & Power.volley.bit != 0, pierce = bits & Power.pierce.bit != 0
            // Whom it strikes first: 1 the strongest, 2 the weakest, anything else the nearest (then the weaker). No two
            // erasures share a number, so each order has exactly one first. The aim is asked once there is a choice.
            var aim = 0, nearest = true, aimKnown = false
            for _ in 0..<strikes {
                look(&b)
                let seen = b.seen
                if !(volley || pierce) {
                    // one blow at the first in its order: picked out as the erasures are passed, no list made
                    var first = -1, firstD = 0, firstHP = 0, hpKnown = false
                    for i in 0..<seen.count where !b.gone[i] {
                        let d = (b.at[i].c - sc) * (b.at[i].c - sc) + (b.at[i].r - sr) * (b.at[i].r - sr)      // straight-line distance, squared
                        if Double(d) > r2 { continue }
                        if first < 0 { first = i; firstD = d; continue }
                        if !aimKnown { aim = s.aim; nearest = aim != 1 && aim != 2; aimKnown = true }
                        if nearest && d != firstD {
                            if d < firstD { first = i; firstD = d; hpKnown = false }
                            continue
                        }
                        if !hpKnown { firstHP = seen[first].hp; hpKnown = true }
                        let hp = seen[i].hp
                        if hp != firstHP ? (aim == 1 ? hp > firstHP : hp < firstHP) : seen[i].id < seen[first].id { first = i; firstD = d; firstHP = hp }
                    }
                    if first < 0 { break }
                    strike(s, bits, seen[first], dmg, &b)
                    continue
                }
                b.inR.removeAll(keepingCapacity: true)
                for i in 0..<seen.count where !b.gone[i] {
                    let d = (b.at[i].c - sc) * (b.at[i].c - sc) + (b.at[i].r - sr) * (b.at[i].r - sr)
                    if Double(d) <= r2 { b.inR.append((d, 0, i)) }
                }
                if b.inR.isEmpty { break }
                if b.inR.count > 1 {
                    if !aimKnown { aim = s.aim; nearest = aim != 1 && aim != 2; aimKnown = true }
                    let aim = aim, nearest = nearest
                    for j in b.inR.indices { b.inR[j].hp = seen[b.inR[j].i].hp }
                    b.inR.sort { x, y in
                        if nearest && x.d != y.d { return x.d < y.d }
                        return x.hp != y.hp ? (aim == 1 ? x.hp > y.hp : x.hp < y.hp) : seen[x.i].id < seen[y.i].id
                    }
                }
                let n = volley ? min(3, b.inR.count) : 1
                let each = n > 1 ? max(1, dmg * 6 / 10) : dmg
                // the blows change who stands where, but not whom this landmark chose
                for k in 0..<n { strike(s, bits, seen[b.inR[k].i], each, &b) }
                if pierce && b.inR.count > n { strike(s, bits, seen[b.inR[n].i], each, &b) }
            }
        }
        if pendingField { pendingField = false; dist = distances().steps }
        b.seen = []
        if b.sawDead { erasures.removeAll { $0.dead }; b.sawDead = false }
        // gaps act
        var changed = false
        var grid = landmarkGrid
        let dist = self.dist
        for g in erasures {
            var st = g.state
            if st.dead { continue }
            if st.stun > 1 { g.state.stun = st.stun - 1; continue }
            var touched = false
            if st.stun == 1 { st.stun = 0; touched = true }
            var acts = tick % g.every == 0
            if acts && st.slow > 0 { st.slow -= 1; touched = true; if tick % (2 * g.every) != 0 { acts = false } }        // slowed: every other turn
            if touched { g.state = st }
            if !acts { continue }
            let c = st.p.c, r = st.p.r
            var tg: Landmark? = nil
            for k in 0..<4 {
                // an Object beside a silence draws the attack; otherwise the weakest stone is struck
                let nc = c + (k == 0 ? 1 : k == 1 ? -1 : 0), nr = r + (k == 2 ? 1 : k == 3 ? -1 : 0)      // east, west, south, north
                if nc < 0 || nr < 0 || nc >= COLS || nr >= ROWS { continue }
                guard let s = grid[nr * COLS + nc] else { continue }
                guard let held = tg else { tg = s; continue }
                let sObj = s.kindCode == UInt8(ascii: "W") || s.powerBits & Power.lure.bit != 0
                let tObj = held.kindCode == UInt8(ascii: "W") || held.powerBits & Power.lure.bit != 0
                if (sObj && !tObj) || (sObj == tObj && s.hp < held.hp) { tg = s }
            }
            // An erasure that comes in on a landmark's own tile steps off it northward and strikes from there. On the top
            // row that step leads off the map, and it used to stand there for ever: it strikes the landmark under it.
            if tg == nil && r == 0 && c >= 0 && c < COLS { tg = grid[c] }
            if let s = tg {
                var blow = g.atk
                // a wave that drags on turns ugly: no stalemates
                if tick > 600 { blow *= 1 << min(6, (tick - 500) / 100) }
                if b.weak.contains(where: { Game.inRange($0.reach, $0.c, $0.r, c, r) }) { blow = max(1, blow * 2 / 3) }
                if b.sheathing { blow = max(1, blow * 4 / 5) }
                if g.kind == 3 { blow = min(blow, max(1, s.maxhp / 4)) }
                let hp = s.hp - (s.powerBits & Power.armour.bit != 0 ? max(1, blow * 2 / 3) : blow)
                s.hp = hp
                b.add(.struck(landmark: s.cell))
                let thorn = s.thorn
                if thorn > 0 {
                    g.state.hp = st.hp - thorn; s.dealt += thorn
                    if st.hp - thorn <= 0 { broke(g, &b) }
                } else if st.hp <= 0 { broke(g, &b) }
                if hp <= 0 {
                    grid = []       // the only holder of the table while a landmark is taken off it
                    removeLandmark(s); changed = true; nightLost.append(s.word); b.add(.landmarkLost(cell: s.cell, word: s.word))
                    grid = landmarkGrid; b.weak.removeAll { $0.landmark === s }
                }
                continue
            }
            let here = c < 0 || r < 0 || c >= COLS || r >= ROWS ? -1 : dist[r * COLS + c]
            if here >= 0 {
                // as in `route`: bestD is Int.max while no neighbour has a way
                var bestD = Int.max
                var bc = c, br = r
                for k in 0..<4 {
                    let nc = c + (k == 0 ? 1 : k == 1 ? -1 : 0), nr = r + (k == 2 ? 1 : k == 3 ? -1 : 0)
                    if nc < 0 || nr < 0 || nc >= COLS || nr >= ROWS { continue }
                    let d = dist[nr * COLS + nc]
                    if d >= 0 {
                        if d < bestD || (d == bestD && (nc, nr) < (bc, br)) { bestD = d; bc = nc; br = nr }
                    }
                }
                if bestD < here { g.state.p = Cell(bc, br) }
                continue
            }
            // no route: head straight for the nearest stone and unmake whatever is in the way
            if self.landmarks.isEmpty { break }
            var near = self.landmarks[0].cell
            var nd = Int.max
            for s in self.landmarks {
                let d = abs(s.c - c) + abs(s.r - r)
                if d < nd { nd = d; near = s.cell }
            }
            let step: Cell
            if abs(near.c - c) >= abs(near.r - r) && near.c != c { step = Cell(c + (near.c > c ? 1 : -1), r) }
            else { step = Cell(c, r + (near.r > r ? 1 : -1)) }
            let ch = code(step.c, step.r)
            if let blocker = landmarkOn(step) {
                // a stone in the way of a silence with no other route is struck, whatever it is
                blocker.hp -= g.atk
                b.add(.struck(landmark: blocker.cell))
                if blocker.hp <= 0 {
                    grid = []
                    removeLandmark(blocker); changed = true; nightLost.append(blocker.word); b.add(.landmarkLost(cell: blocker.cell, word: blocker.word))
                    grid = landmarkGrid; b.weak.removeAll { $0.landmark === blocker }
                }
            }
            else if walk(step.c, step.r) { g.p = step }
            else if ch == UInt8(ascii: "X") { g.p = step }
            else if step.c >= 0 && step.r >= 0 && step.c < COLS && step.r < ROWS {
                // whatever else is in the way is unmade: rock, trees, water, the stores, and a tile that is none of the
                // ten (a damaged save can hold one; an erasure used to stand before it for ever)
                let left = (blockHP[step] ?? 24) - g.atk
                blockHP[step] = left
                if left <= 0 { island.g[step.r][step.c] = "."; changed = true; terrainVersion += 1; b.add(.unmade(cell: step)) }
            }
        }
        if b.sawDead { erasures.removeAll { $0.dead } }
        if changed { rebearing(); self.dist = distances().steps }
        if self.landmarks.isEmpty { phase = .lost; finishReport(); return }
        if erasures.isEmpty && erasuresToCome == 0 { dawn() }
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
            let fed = landmarks.contains { $0 !== s && $0.has(.feed) && Game.inRange($0.reach, $0.c, $0.r, s.c, s.r) }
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
