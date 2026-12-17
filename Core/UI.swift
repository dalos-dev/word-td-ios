// Every screen. `App` holds the interface state and, each frame, `build()` turns it into a flat list of drawing commands
// (`Cmd`: rect, stroke, text, image, line) on an 844 x 390 point landscape screen; touches come in through `touch...` methods.
// The platform layer (iOS/main.swift, or the Linux harness) only draws commands and forwards touches.
// The layout system (spacing, type sizes, panel and key styles) is at the top: `enum UI`, `enum Metrics`, `enum Ink`.

import Foundation

/// One drawing instruction in the 844 x 390 logical screen. The platform layer only has to draw these.
struct Cmd {
    enum Kind: Int { case rect = 0, stroke, text, image, line }
    var k: Kind
    var x = 0.0, y = 0.0, w = 0.0, h = 0.0
    var color: UInt32 = 0
    var alpha = 1.0
    var radius = 0.0
    var lw = 1.0
    var s = ""
    var size = 12.0
    var weight = 500
    var align = 0          // 0 left, 1 centre, 2 right
    var font = 0           // 0 interface sans, 1 serif (letters, titles)
    var dash = 0.0
}

protocol Storage {
    func read() -> Data?
    func write(_ data: Data)
}

let SCREEN_W = 844.0, SCREEN_H = 390.0
let MAP_Y = 0.0
let BAR_Y = 288.0

/// The interface's measures. Every screen draws from these; a number that is not one of them needs a reason beside it.
enum UI {
    /// Spacing: 4 inside a group, 8 between controls, 12 the screen margin and panel padding, 16 between groups.
    static let s1 = 4.0, s2 = 8.0, s3 = 12.0, s4 = 16.0
    /// Type, in points. Sans: 9 only for names pinned to the map, 10 for capitals and key sublabels, 11 secondary text,
    /// 12 body text, 13 button labels. Serif: 16 a card's title, 20 a panel's or screen's title, 26 display.
    static let micro = 9.0, label = 10.0, small = 11.0, body = 12.0, key = 13.0, title = 16.0, head = 20.0, display = 26.0
    /// One corner radius for panels, paper, keys and tiles. Counts and passing messages are pills (half their height).
    static let radius = 4.0
    /// The smallest touch target, and the heights of a paper tag.
    static let touch = 44.0, tagH = 20.0, tagSmall = 14.0
    /// The two rows of the desk under the map: 4 + 44 + 4 + 46 + 4 = 102.
    static let row1 = 44.0, row2 = 46.0
}

enum Ink {
    /// The one shadow colour (cool slate; nothing in the interface is pure black), the dim behind a panel, disabled ink,
    /// secondary text on chrome, and the two greens of a chosen row on paper.
    static let shadow: UInt32 = 0x0a141c, scrim: UInt32 = 0x0b111b, off: UInt32 = 0x7d7668, body: UInt32 = 0xd6d0c0, paperOn: UInt32 = 0xdfe6bd, moss: UInt32 = 0x55702f
    static let panel: UInt32 = 0x121d23, panel2: UInt32 = 0x213238, line: UInt32 = 0x2c4047
    static let cream: UInt32 = 0xefe6cc, mute: UInt32 = 0xa69f8e, amber: UInt32 = 0xe2a94a, red: UInt32 = 0xb8402f
    static let paper: UInt32 = 0xe9e0c6, paperD: UInt32 = 0xc9bd9c, ink: UInt32 = 0x1d2836, inkMute: UInt32 = 0x6b6450, brass: UInt32 = 0xc19a48, wood: UInt32 = 0x17242a, well: UInt32 = 0x0d161a
    static let dark: UInt32 = 0x141c20, teal: UInt32 = 0x7fc4bb, green: UInt32 = 0x9cc46a, sea: UInt32 = 0x55797d
}

/// Advance widths of the four faces the interface is set in, in thousandths of the type size, for the printable ASCII
/// characters from space to tilde (measured from the font files in Resources/Fonts). With these the layout can know how
/// wide a line will be, so it wraps and cuts text itself and the platform never has to shrink a line to fit its box.
enum Metrics {
    static let sans500: [UInt16] = [280, 281, 301, 655, 594, 927, 705, 160, 300, 300, 433, 602, 205, 368, 205, 377, 648,
        402, 549, 574, 614, 583, 598, 510, 615, 598, 205, 205, 553, 602, 553, 520, 780, 626, 619, 656, 673, 567, 548, 710,
        690, 414, 510, 627, 539, 820, 689, 727, 601, 753, 618, 596, 558, 690, 589, 840, 623, 595, 607, 315, 377, 315, 552,
        396, 268, 526, 566, 500, 564, 539, 311, 560, 546, 278, 254, 490, 239, 841, 546, 552, 566, 576, 340, 471, 324, 536,
        441, 654, 461, 429, 460, 319, 233, 319, 555]
    static let sans800: [UInt16] = [320, 283, 410, 783, 619, 977, 702, 222, 366, 366, 434, 618, 243, 374, 243, 442, 652,
        448, 586, 605, 626, 612, 632, 543, 625, 561, 243, 243, 573, 618, 573, 614, 754, 690, 639, 673, 686, 580, 544, 719,
        679, 458, 560, 659, 537, 842, 700, 764, 626, 781, 654, 619, 617, 663, 656, 883, 699, 687, 621, 333, 442, 333, 589,
        430, 314, 553, 596, 520, 596, 566, 367, 597, 572, 315, 259, 567, 314, 886, 572, 573, 596, 601, 372, 534, 379, 570,
        526, 723, 533, 518, 516, 370, 234, 370, 533]
    static let serif500: [UInt16] = [300, 330, 404, 660, 669, 1028, 877, 214, 454, 454, 635, 530, 268, 460, 247, 520, 603,
        536, 590, 542, 556, 534, 566, 535, 546, 566, 235, 254, 560, 560, 560, 555, 1072, 872, 762, 816, 836, 769, 735, 880,
        902, 436, 606, 886, 735, 1059, 886, 841, 706, 841, 798, 682, 780, 854, 872, 1196, 877, 799, 762, 336, 520, 336, 545,
        560, 395, 576, 654, 554, 654, 559, 400, 612, 671, 346, 307, 635, 329, 944, 687, 579, 652, 642, 506, 514, 373, 674,
        593, 872, 602, 632, 546, 286, 300, 283, 688]
    static let serif800: [UInt16] = [300, 378, 524, 660, 708, 1146, 906, 272, 489, 488, 635, 530, 326, 460, 297, 520, 658,
        580, 674, 594, 624, 614, 634, 580, 614, 634, 235, 254, 560, 560, 560, 576, 1126, 926, 822, 840, 894, 818, 788, 925,
        976, 521, 682, 944, 766, 1160, 934, 888, 770, 888, 903, 722, 800, 910, 926, 1260, 906, 858, 794, 384, 520, 384, 545,
        560, 395, 659, 710, 602, 710, 606, 442, 666, 727, 406, 371, 738, 402, 1046, 750, 626, 710, 698, 610, 559, 450, 742,
        652, 922, 686, 689, 575, 345, 300, 330, 688]
    static let other: [Character: [UInt16]] = ["·": [235, 301, 214, 287], "×": [528, 539, 508, 534], "−": [602, 594, 612, 612], "…": [696, 803, 650, 864], "—": [800, 842, 1062, 1062], "’": [235, 277, 255, 322]]
    /// The width of `s` set at `size` points.
    static func width(_ s: String, _ size: Double, bold: Bool = false, serif: Bool = false) -> Double {
        let table = serif ? (bold ? serif800 : serif500) : (bold ? sans800 : sans500)
        let col = (serif ? 2 : 0) + (bold ? 1 : 0)
        var n = 0
        for ch in s {
            if let a = ch.asciiValue, a >= 32, a < 127 { n += Int(table[Int(a) - 32]) }
            else if let o = other[ch] { n += Int(o[col]) }
            else { n += 620 }
        }
        return Double(n) * size / 1000
    }
}

let shoreWords = ["tide", "sea", "tar", "net", "oar", "salt", "sand", "reef", "eel", "tern", "seal", "rain", "star", "dune",
    "isle", "moon", "ant", "ear", "tin", "nest", "stone", "tree", "road", "door", "rose", "toad", "hand", "anchor", "lantern",
    "harbor", "gull", "kelp", "wreck", "storm", "beacon", "shell", "rope", "mast", "hull", "crab", "cove", "wave", "fog",
    "boat", "sail", "ship", "coast", "shore", "cloud", "bird", "fish", "compass", "driftwood", "cormorant", "lighthouse",
    "shingle", "whale", "squall", "jetty", "quay", "buoy", "wharf", "skiff", "kayak", "pebble", "barnacle", "foghorn", "mackerel",
    "shipwreck", "jellyfish", "puffin", "walrus", "zephyr", "quartz", "flotsam", "bulwark", "keeper", "sailor", "pilot",
    "bell", "candle", "window", "garden", "hammer", "bridge", "river", "forest", "winter", "silver", "copper", "thunder",
    "shadow", "whisper", "journey", "kitchen", "blanket", "chimney", "hawk", "fox", "wolf", "moth", "wax", "jar", "key",
    "box", "lamp", "torch", "clock", "ladder", "basket", "bottle", "bucket", "button", "cabin", "castle", "cellar", "chapel",
    "cliff", "cradle", "dagger", "feather", "fiddle", "flame", "flour", "ghost", "glove", "harp", "helmet", "hinge", "honey",
    "island", "ivory", "jacket", "kettle", "knife", "lemon", "letter", "mirror", "needle", "orchard", "oyster", "paddle",
    "pepper", "pillow", "pocket", "rabbit", "ribbon", "saddle", "shovel", "sparrow", "spider", "thimble", "thistle", "tunnel",
    "velvet", "violin", "wagon", "walnut", "whistle", "willow", "wizard", "anvil", "badger", "beetle", "bramble", "cobweb",
    "cricket", "falcon", "heron", "juniper", "lichen", "magpie", "marsh", "nettle", "otter", "pigeon", "plover", "quill",
    "raven", "sedge", "thrush", "weasel", "harpoon", "lobster", "mussel", "osprey", "pelican", "sextant", "trawler", "urchin",
    "vessel", "whelk", "zenith", "jackdaw", "kingfisher", "quicksand", "breakwater"]

final class App {
    let lex: Lexicon
    let storage: Storage
    enum Screen { case logbook, chart, play, archipelago }
    enum DragItem { case word, free(String), move(Cell), tile(Int) }
    /// Small moving touches: rings, flashes, rising labels.
    private struct Fx { var kind: Int; var x: Double; var y: Double; var t0: Double; var dur: Double; var s: String }
    private var fx: [Fx] = []
    private var clock = 0.0
    /// Haptics for the platform layer to play and clear: 0 tick, 1 light, 2 medium, 3 heavy, 4 error, 5 success.
    var feedback: [Int] = []
    private var hoverCell: Cell? = nil
    /// Logical pixels at each side that the device hides (notch, rounded corners). Set by the platform layer.
    var safeL = 0.0 { didSet { if oldValue != safeL { dirty = true } } }
    var safeR = 0.0 { didSet { if oldValue != safeR { dirty = true } } }
    private var showMenu = false
    private var warnedDrag = false
    private var confirmWeak = false
    // a short message over the map, for feedback and refusals
    private var toast = ""
    private var toastBad = false
    private var toastAt = -10.0
    private let toastFor = 2.8
    private var toastWasShowing = false
    var haptics = true
    var soundOn = true
    private var coached = false
    private var engraving = false
    private var liveRoutes: [[Cell]]? = nil
    private var liveRoutesFor: Cell? = nil
    private var pills: [(Double, Double, Int)] = []
    // the Strand
    private var archipelago: Archipelago? = nil
    private var archipelagoCanvas: Canvas? = nil
    private var archipelagoKept = -1
    private var archipelagoVersion = 0
    private var archipelagoPick: Int? = nil
    private var archipelagoT: (Double, Double, Double) = (1, 0, 0)
    /// Where the archipelago chart is looking: screen pixels per word, and the word at the centre of the view.
    private var archipelagoZoom = 1.0, archipelagoCX = Double(Archipelago.W) / 2, archipelagoCY = Double(Archipelago.H) / 2
    private var archipelagoViewKey = ""
    private var archipelagoViewVersion = 0
    private var archipelagoPanning = false, archipelagoMoved = false
    private var archipelagoLast = (0.0, 0.0)
    static let archipelagoMaxZoom = 64.0
    /// True while a finger is moving something, so the screen redraws at full rate.
    var interacting: Bool { return dragging || (archipelagoPanning && archipelagoMoved) }
    private var pausedBeforeMenu = false
    /// The day last saved for the island in play, so a closed app can pick it up again.
    private var runSnap: [String: Any]? = nil
    private lazy var everyday = Set(shoreWords)
    private let dragLift = 34.0
    /// The rack letter being dragged, if one is.
    private var tileDrag: Int? { if dragging, case .tile(let i)? = dragItem { return i }; return nil }
    /// Where the lifted stone is drawn: it glides to the tile it will land on rather than jumping.
    private var ghostAX = 0.0, ghostAY = 0.0, ghostTX = 0.0, ghostTY = 0.0, ghostAOn = false
    var helpPage = 0
    /// Which leaf of the Powers page is open: 0 what a landmark's hits do, 1 what it does by standing.
    private var helpLeaf = 0
    /// Small numbers that rise off a harvester as it gathers.
    private var pops: [(Double, Double, String, UInt32, Double)] = []
    private var showDraft = false
    /// The play screen's card of the frame being drawn, for the parts that give way to it.
    private var cardNow: Card? = nil
    // ---- the keeper: quests, done once each, and the talents they pay for ----
    private var tally: [String: Int] = [:]
    private(set) var talents = Set<String>()
    private var questsDone = Set<String>()
    private var showKeeper = false
    private var runLost = 0
    static let questList: [(String, String, Int)] = [
        ("chart3", "Chart 3 islands", 3), ("chart10", "Chart 10 islands", 10), ("chart25", "Chart 25 islands", 25),
        ("hard", "Chart a Hard island", 5), ("brutal", "Chart a Brutal island", 7),
        ("combo3", "Find 3 combos", 3), ("combo10", "Find 10 combos", 10), ("master", "Master a word", 1),
        ("boss", "Break a Deletion", 1), ("nights10", "Hold one island for 10 nights", 10), ("score10", "Score 10 on one island", 10),
        ("flawless", "Chart an island without losing a landmark", 1), ("line5", "Stand a line of 5 letters", 5),
        ("kin5", "Make 5 kin modifiers", 5), ("curio3", "Hold 3 curios at once", 3)]
    static let talentList: [(String, String, String, Int)] = [
        ("studious", "Studious", "hints cost a fifth less", 1), ("provisioned", "Provisioned", "land with 10 timber", 1),
        ("swap", "Second wind", "a second swap each day", 1), ("salvor", "Salvor", "curios cost 5 fewer shells", 1),
        ("seasoned", "Seasoned", "landmarks mend a further tenth each dawn", 2), ("longrack", "Long rack", "start every island with 11 letters", 2),
        ("annotated", "Annotated", "every landmark takes a third modifier", 3)]
    private func questValue(_ id: String) -> Int {
        switch id {
        case "chart3", "chart10", "chart25": return unlocked.count
        case "hard", "brutal": return rank
        case "combo3", "combo10": return foundCombos.count
        case "master": return charts.values.filter { $0 >= 3 }.count
        case "nights10": return tally["nights"] ?? 0
        case "score10": return tally["score"] ?? 0
        case "line5": return tally["line"] ?? 0
        case "kin5": return tally["kin"] ?? 0
        case "curio3": return tally["curios"] ?? 0
        default: return tally[id] ?? 0
        }
    }
    var talentPoints: Int { return questsDone.count - App.talentList.filter { talents.contains($0.0) }.reduce(0) { $0 + $1.3 } }
    private func checkQuests() {
        var fresh: [String] = []
        for q in App.questList where !questsDone.contains(q.0) && questValue(q.0) >= q.2 { questsDone.insert(q.0); fresh.append(q.1) }
        if let f = fresh.first { save(); say("Quest done: \(f). A talent point is yours."); buzz(5) }
    }
    /// What a run adds to the record: longest line, most curios, nights held, score.
    private func noteRun(_ g: Game, nightOver: Bool) {
        tally["line"] = max(tally["line"] ?? 0, g.longestLine)
        tally["curios"] = max(tally["curios"] ?? 0, g.curios.count)
        if nightOver {
            tally["nights"] = max(tally["nights"] ?? 0, g.phase == .lost ? g.night - 1 : g.night)
            tally["score"] = max(tally["score"] ?? 0, g.score)
        }
        checkQuests()
    }
    private func applyTalents(_ g: Game, landing: Bool) {
        if landing {
            g.perks = talents
            if talents.contains("provisioned") { g.res["salt", default: 0] += 10 }
            if talents.contains("longrack") { g.rackSize = 11; g.rack = g.refill(g.rack) }
            g.bonusSwapLeft = talents.contains("swap")
        }
        talentExtraSlot = g.perks.contains("annotated")
    }
    private func drawKeeper() {
        scrim()
        let m = modal(780, 374), x = m.x, y = m.y, w = m.w, p = UI.s4
        panel(x, y, w, m.h)
        text("The keeper", x + p, y + 8, 160, 30, size: UI.head, weight: 800, color: Ink.amber, serif: true)
        let pts = talentPoints
        text("Rank \(rank) · \(questsDone.count) of \(App.questList.count) quests", x + p + 136, y + 13, 200, 22, size: UI.small, color: Ink.mute)
        button("Close", x + w - p - 76, y + 8, 76, 32, size: UI.body) { [unowned self] in self.showKeeper = false }
        let colL = ((w - p * 3) * 0.48).rounded(), colR = w - p * 3 - colL, rx = x + p * 2 + colL
        caps("Quests", x + p, y + 48, colL)
        for (i, q) in App.questList.enumerated() {
            let ly = y + 64 + Double(i) * 20.4
            let done = questsDone.contains(q.0)
            if i % 2 == 0 { rect(x + p - 6, ly, colL + 12, 20, Ink.cream, 0.035, r: 3) }
            rect(x + p, ly + 5, 10, 10, done ? Ink.green : Ink.well, 1, r: 2); stroke(x + p, ly + 5, 10, 10, done ? Ink.green : Ink.brass, done ? 1 : 0.5, r: 2)
            text(fit(q.1, colL - 86, UI.small), x + p + 18, ly, colL - 86, 20, size: UI.small, color: done ? Ink.mute : Ink.cream)
            text(done ? "done" : "\(min(questValue(q.0), q.2)) of \(q.2)", x + p + colL - 64, ly, 64, 20, size: UI.small, color: done ? Ink.green : Ink.mute, align: 2)
        }
        caps("Talents", rx, y + 48, 80)
        text(pts == 0 ? "each quest pays one point" : "\(pts) \(pts == 1 ? "point" : "points") to spend", rx + 60, y + 47, colR - 60, 14, size: UI.small, weight: pts > 0 ? 800 : 500, color: pts > 0 ? Ink.amber : Ink.mute, align: 2)
        for (i, t) in App.talentList.enumerated() {
            let ly = y + 64 + Double(i) * 43.6
            let own = talents.contains(t.0)
            rect(rx, ly, colR, 40, own ? 0x26382e : Ink.well, own ? 1 : 0.75, r: UI.radius)
            text(t.1, rx + 10, ly + 4, colR - 110, 16, size: UI.body, weight: 800, color: own ? Ink.green : Ink.cream)
            text(fit(t.2.prefix(1).uppercased() + t.2.dropFirst(), colR - 110, UI.small), rx + 10, ly + 20, colR - 110, 16, size: UI.small, color: Ink.body)
            if own { text("Learned", rx + colR - 92, ly, 84, 40, size: UI.small, weight: 800, color: Ink.green, align: 1) }
            else {
                button("Learn", rx + colR - 90, ly + 3, 86, 34, style: pts >= t.3 ? 0 : 2, sub: "\(t.3) \(t.3 == 1 ? "point" : "points")", size: UI.body) { [unowned self] in
                    if self.talentPoints >= t.3 { self.talents.insert(t.0); self.save(); self.buzz(5) }
                }
            }
        }
    }
    /// How many times each word's island has been charted. Three makes the word mastered.
    private var charts: [String: Int] = [:]
    /// The hardest tier charted so far. It opens more starting landmarks.
    var rank: Int { return unlocked.map { wordTier($0) }.max() ?? 0 }
    /// Starting landmarks by rank, as the reference gives loadout slots: a 2nd at rank 2, a 3rd at 3, a 4th at 6, a 5th at 7.
    var loadoutCap: Int { return 1 + (rank >= 2 ? 1 : 0) + (rank >= 3 ? 1 : 0) + (rank >= 6 ? 1 : 0) + (rank >= 7 ? 1 : 0) }
    /// Combos the player has made at least once, on any island.
    private(set) var foundCombos = Set<String>()
    /// Every word has one role, fixed by the dictionary: nouns stand as stones, other words modify a stone.
    private var asModifier: Bool {
        if armedFree != nil || word.isEmpty || !lex.isTelling(word) { return false }
        return !lex.isLandmark(word)
    }
    private var dragIsModifier: Bool {
        if case .word? = dragItem { return asModifier }
        return false
    }
    // drawing transform, used to fit the full-width screens inside the safe area
    private var tk = 1.0, tx = 0.0, ty = 0.0
    /// The screen margins: 12 points, or 6 inside the device's safe area where that is further in.
    private var L: Double { return max(UI.s3, safeL + 6) }
    private var R: Double { return SCREEN_W - max(UI.s3, safeR + 6) }
    /// The desk under the map is two rows. On the right, a block as wide as the five spending keys; on the left, the
    /// spelling block: the word being spelled over the rack it is spelled from.
    private var blockW: Double { return 5 * 58 + 4 * UI.s1 }
    private var blockX: Double { return R - blockW }               // left edge of the button block
    private var leftW: Double { return blockX - UI.s2 - L }        // width of the spelling block
    private var row1: Double { return BAR_Y + UI.s1 }
    private var row2: Double { return BAR_Y + UI.s1 + UI.row1 + UI.s1 }
    /// Where rack tile i of n sits. The rack has the whole spelling block: ten letters get 44 points each or more.
    func rackFrame(_ i: Int, _ n: Int) -> (x: Double, y: Double, w: Double, h: Double) {
        let pitch = rackPitch(n)
        return (L + Double(i) * pitch, row2, pitch - (pitch < 30 ? 2 : 4), UI.row2)
    }
    private func rackPitch(_ n: Int) -> Double { return min(48, leftW / Double(max(1, n))) }
    var trayFrame: (x: Double, y: Double, w: Double, h: Double) { return (L, row1, leftW, UI.row1) }
    var screen: Screen = .logbook
    var showHelp = false
    var game: Game?
    var cmds: [Cmd] = []
    private var hits: [(Double, Double, Double, Double, () -> Void, String)] = []
    private var dragZones: [(Double, Double, Double, Double, DragItem)] = []
    private var lastX = 0.0, lastY = 0.0
    var images: [String: (canvas: Canvas, version: Int)] = [:]
    var dirty = true
    // saved
    var unlocked: [String] = []
    var loadout: [String] = []
    var offerSeed = 1
    var seenHelp = false
    // logbook
    private var offers: [String] = []
    private var offerIslands: [String: Island] = [:]
    /// The painted picture of each island now on offer: its thumbnail was sampled from it, and it is the play map if the player sails there.
    private var offerMaps: [String: Canvas] = [:]
    private var page = 0
    private var typed = ""
    // play
    private var word = ""
    private var used: [Int] = []           // rack positions used by the word in progress
    private var selected: Cell? = nil
    private var pending: Cell? = nil
    private var armedFree: String? = nil
    private var note = ""
    private var noteBad = false
    private var inspect: (String, String)? = nil
    private var routes: [[Cell]] = []
    private var possible: (count: Int, best: String?) = (0, nil)
    private var confirmLeave = false
    private var mapVersion = 0
    private var terrainSeen = -1
    // dragging
    private var downAt: (Double, Double)? = nil
    private var dragItem: DragItem? = nil
    private(set) var dragging = false
    private var dragX = 0.0, dragY = 0.0
    // night
    var speed = 1.0
    private var paused = false
    private var beat = 0.0
    private var shots: [(Cell, Cell, Bool)] = []
    private var struck: Set<Cell> = []
    private var lastLine = ""
    private var nightTotal = 1
    private var saved = false

    init(lex: Lexicon, storage: Storage) {
        self.lex = lex; self.storage = storage
        load()
        makeOffers()
    }

    // ---- saving ----
    private func load() {
        guard let d = storage.read(), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return }
        unlocked = (o["unlocked"] as? [String] ?? []).filter { lex.isLandmark($0) }
        loadout = (o["loadout"] as? [String] ?? []).filter { unlocked.contains($0) }
        offerSeed = o["offerSeed"] as? Int ?? 1
        seenHelp = o["seenHelp"] as? Bool ?? false
        runSnap = o["run"] as? [String: Any]
        haptics = o["haptics"] as? Bool ?? true
        soundOn = o["sound"] as? Bool ?? true
        coached = o["coached"] as? Bool ?? false
        foundCombos = Set(o["combos"] as? [String] ?? [])
        charts = o["charts"] as? [String: Int] ?? [:]
        tally = o["tally"] as? [String: Int] ?? [:]
        talents = Set(o["talents"] as? [String] ?? [])
        questsDone = Set(o["quests"] as? [String] ?? [])
        let sp = (o["speed"] as? NSNumber)?.doubleValue ?? 1
        speed = sp == 2 || sp == 4 ? sp : 1
    }
    private func save() {
        var o: [String: Any] = ["unlocked": unlocked, "loadout": loadout, "offerSeed": offerSeed, "seenHelp": seenHelp, "haptics": haptics,
            "sound": soundOn, "coached": coached, "speed": speed, "combos": Array(foundCombos).sorted(), "charts": charts,
            "tally": tally, "talents": Array(talents).sorted(), "quests": Array(questsDone).sorted()]
        if let r = runSnap { o["run"] = r }
        if let d = try? JSONSerialization.data(withJSONObject: o) { storage.write(d) }
    }
    /// Keep the island in play on disk whenever it is day, so nothing is lost if the app is closed.
    private func keepRun() {
        guard screen == .play, let g = game, g.phase == .day else { return }
        runSnap = g.snapshot()
        save()
    }
    private func leaveIsland() { game = nil; screen = .logbook; showMenu = false; runSnap = nil; save(); makeOffers() }
    private func resumeRun() {
        guard let snap = runSnap, let g = Game.restore(lex: lex, from: snap) else { runSnap = nil; save(); return }
        game = g
        screen = .play; clearWord(); used = []; selected = nil; pending = nil; armedFree = nil; note = ""; inspect = nil
        confirmWeak = false
        applyTalents(g, landing: false); runLost = 1
        paused = false; showMenu = false; lastLine = ""; saved = false; terrainSeen = -1; fx = []; confirmWeak = false; engraving = false
        refreshDay()
        say("Welcome back. Night \(g.night) is still ahead.")
    }
    /// Tests: a reason the player could be unable to go on, or nil. Every state must offer a way forward.
    func stuckReason() -> String? {
        if showHelp || showMenu { return nil }                       // both have a way out, checked by the tests pressing it
        guard screen == .play, let g = game else { return nil }       // logbook and word picker always offer islands and Back
        switch g.phase {
        case .day:
            if !g.landmarks.isEmpty { return nil }                       // Begin night is live
            if !g.freeLandmarks.isEmpty { return nil }                   // a free stone can be placed
            var open = false
            for r in 0..<ROWS { for c in 0..<COLS where g.isOpen(c, r) { open = true } }
            if !open { return "no open tile" }
            if lex.rackQuality(g.rack).words > 0 { return nil }       // a stone word can be spelled
            if !g.rack.isEmpty && g.freeSwap { return nil }
            return "day with no landmark, no word in \(String(g.rack)) and no swap"
        case .night: return paused && !hits.contains(where: { $0.5 == "Resume" }) ? "paused with no resume" : nil
        case .dawn, .won, .lost: return hits.contains(where: { $0.5.hasPrefix("Start day") || $0.5.hasPrefix("Send night") || $0.5.hasPrefix("Back to the logbook") || $0.5.hasPrefix("Try again") }) ? nil : "summary with no button"
        }
    }
    private func makeOffers() {
        var rng = RNG(UInt64(offerSeed) &* 7717)
        var out: [String] = []
        let targets: [[Int]] = [[1], [2], [3], [4], [5, 6], [7, 8]]
        let pool = shoreWords.filter { lex.isLandmark($0) }
        for ts in targets {
            let fit = pool.filter { ts.contains(wordTier($0)) && !out.contains($0) && !unlocked.contains($0) }
            if !fit.isEmpty { out.append(fit[rng.int(fit.count)]); continue }
            for _ in 0..<4000 {
                let w = lex.landmarkWords[rng.int(lex.landmarkWords.count)]
                if ts.contains(wordTier(w)) && w.count >= 3 && w.count <= 7 && !out.contains(w) { out.append(w); break }
            }
        }
        offers = out
        for w in offers where offerIslands[w] == nil {
            let isl = generateIsland(w)
            offerIslands[w] = isl
            // one painting serves both the thumbnail and, if the player sails there, the map
            let full = renderIsland(isl)
            offerMaps[w] = full
            images["thumb-" + w] = (thumbOfPicture(full, isl, 5), 1)
        }
        // only the pictures of the islands now on offer are kept: at most six, 6 x 844 x 288 x 4 = 5,833,728 bytes.
        // An island whose picture was dropped is painted again if it is sailed to, exactly as an island never offered is.
        offerMaps = offerMaps.filter { offers.contains($0.key) }
    }

    // ---- drawing helpers ----
    private func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: UInt32, _ alpha: Double = 1, r: Double = 0) {
        var c = Cmd(k: .rect); c.x = x * tk + tx; c.y = y * tk + ty; c.w = w * tk; c.h = h * tk; c.color = color; c.alpha = alpha; c.radius = r * tk; cmds.append(c)
    }
    private func stroke(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: UInt32, _ alpha: Double = 1, r: Double = 0, lw: Double = 1) {
        var c = Cmd(k: .stroke); c.x = x * tk + tx; c.y = y * tk + ty; c.w = w * tk; c.h = h * tk; c.color = color; c.alpha = alpha; c.radius = r * tk; c.lw = lw; cmds.append(c)
    }
    private func text(_ s: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double, size: Double = UI.small, weight: Int = 500, color: UInt32 = Ink.cream, align: Int = 0, alpha: Double = 1, serif: Bool = false) {
        var c = Cmd(k: .text); c.s = s; c.font = serif ? 1 : 0; c.x = x * tk + tx; c.y = y * tk + ty; c.w = w * tk; c.h = h * tk; c.size = size * tk; c.weight = weight; c.color = color; c.align = align; c.alpha = alpha; cmds.append(c)
    }
    private func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ color: UInt32, _ alpha: Double = 1, lw: Double = 1, dash: Double = 0) {
        var c = Cmd(k: .line); c.x = x1 * tk + tx; c.y = y1 * tk + ty; c.w = x2 * tk + tx; c.h = y2 * tk + ty; c.color = color; c.alpha = alpha; c.lw = lw; c.dash = dash; cmds.append(c)
    }
    private func image(_ id: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double, alpha: Double = 1) {
        var c = Cmd(k: .image); c.s = id; c.alpha = alpha; c.x = x * tk + tx; c.y = y * tk + ty; c.w = w * tk; c.h = h * tk; cmds.append(c)
    }
    private func hit(_ x: Double, _ y: Double, _ w: Double, _ h: Double, label: String = "", _ f: @escaping () -> Void) { hits.append((x * tk + tx, y * tk + ty, w * tk, h * tk, f, label)) }

    // ---- the system: every screen is built from these ----
    /// How wide a line of interface text will be.
    private func tw(_ s: String, _ size: Double, bold: Bool = false, serif: Bool = false) -> Double { return Metrics.width(s, size, bold: bold, serif: serif) }
    /// `s`, cut with an ellipsis if it is wider than `w`. Text is never left for the platform to shrink.
    private func fit(_ s: String, _ w: Double, _ size: Double, bold: Bool = false, serif: Bool = false) -> String {
        if tw(s, size, bold: bold, serif: serif) <= w { return s }
        var t = s
        while !t.isEmpty && tw(t + "…", size, bold: bold, serif: serif) > w { t.removeLast() }
        while t.hasSuffix(" ") || t.hasSuffix(",") || t.hasSuffix("·") { t.removeLast() }
        return t + "…"
    }
    /// `s` broken into lines no wider than `w`.
    private func lines(_ s: String, _ w: Double, _ size: Double, bold: Bool = false) -> [String] {
        var out: [String] = []
        var cur = ""
        for word in s.split(separator: " ") {
            let next = cur.isEmpty ? String(word) : cur + " " + word
            if tw(next, size, bold: bold) > w && !cur.isEmpty { out.append(cur); cur = String(word) } else { cur = next }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
    /// A paragraph, wrapped to `w`. Returns the y under its last line.
    @discardableResult private func para(_ s: String, _ x: Double, _ y: Double, _ w: Double, size: Double = UI.small, lh: Double = 0, color: UInt32 = Ink.mute, align: Int = 0, max: Int = 99) -> Double {
        let lh = lh > 0 ? lh : (size * 1.36).rounded()
        var ls = lines(s, w, size)
        if ls.count > max { ls = Array(ls.prefix(max)); ls[max - 1] = fit(ls[max - 1] + " …", w, size) }
        for (i, l) in ls.enumerated() { text(l, x, y + Double(i) * lh, w, lh, size: size, color: color, align: align) }
        return y + Double(ls.count) * lh
    }
    /// A small heading in capitals over a group.
    private func caps(_ s: String, _ x: Double, _ y: Double, _ w: Double, color: UInt32 = Ink.mute) {
        text(s.uppercased(), x, y, w, 12, size: UI.label, weight: 800, color: color)
    }
    /// The one shadow: cool slate, thrown down and to the right by the light from the north-west.
    private func shadow(_ x: Double, _ y: Double, _ w: Double, _ h: Double, r: Double = UI.radius, _ alpha: Double = 0.34) {
        rect(x + 1, y + 2, w, h, Ink.shadow, alpha, r: r)
    }
    /// A hairline between groups inside a panel.
    private func rule(_ x: Double, _ y: Double, _ w: Double) { rect(x, y, w, 1, Ink.cream, 0.10) }
    /// Chart-table chrome: a dark slate panel in a thin brass frame, for menus, cards and anything laid over the map.
    private func panel(_ x: Double, _ y: Double, _ w: Double, _ h: Double) {
        shadow(x, y, w, h, 0.4)
        rect(x, y, w, h, Ink.panel, 0.98, r: UI.radius); stroke(x, y, w, h, Ink.brass, 0.45, r: UI.radius)
        rect(x + UI.radius, y + 1, w - UI.radius * 2, 1, Ink.cream, 0.07)
    }
    /// A sunk field inside chrome: a stat cell, a list row, a slot.
    private func well(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ alpha: Double = 0.75) {
        rect(x, y, w, h, Ink.well, alpha, r: UI.radius)
    }
    /// The dim laid over a screen when a panel opens on top of it. It swallows touches.
    private func scrim() {
        rect(0, 0, SCREEN_W, SCREEN_H, Ink.scrim, 0.64)
        hit(0, 0, SCREEN_W, SCREEN_H) { }
    }
    /// Where a panel of the wanted size sits: centred in the safe area, and never wider than it.
    private func modal(_ w: Double, _ h: Double) -> (x: Double, y: Double, w: Double, h: Double) {
        let mw = min(w, R - L), mh = min(h, SCREEN_H - 16)
        return (((L + R - mw) / 2).rounded(), ((SCREEN_H - mh) / 2).rounded(), mw, mh)
    }
    /// A sheet of chart paper: cards and pages on the logbook.
    private func paper(_ x: Double, _ y: Double, _ w: Double, _ h: Double, on: Bool = false) {
        shadow(x, y, w, h)
        rect(x, y, w, h, Ink.paperD, 1, r: UI.radius)
        rect(x, y, w, h - 2, on ? Ink.paperOn : Ink.paper, 1, r: UI.radius)
        stroke(x, y, w, h, on ? Ink.moss : Ink.inkMute, on ? 0.9 : 0.45, r: UI.radius, lw: on ? 1.5 : 1)
    }
    /// A paper tag: the one way anything is written on the map. `small` is for names pinned to things on the island;
    /// the larger one is for the notes at the map's edges. Returns the rectangle it took.
    @discardableResult private func tag(_ s: String, _ x: Double, _ y: Double, w: Double? = nil, small: Bool = false, align: Int = 1) -> (Double, Double, Double, Double) {
        let h = small ? UI.tagSmall : UI.tagH, size = small ? UI.micro : UI.small
        let ww = w ?? (tw(s, size, bold: true) + (small ? 10 : 16)).rounded(.up)
        shadow(x, y, ww, h, r: 3, 0.28)
        rect(x, y, ww, h, Ink.paper, 0.97, r: 3); rect(x + 2, y + h - 1.5, ww - 4, 1.5, Ink.paperD)
        text(s, x + (align == 1 ? 0 : small ? 5 : 8), y, ww - (align == 1 ? 0 : small ? 10 : 16), h - 1, size: size, weight: 800, color: Ink.ink, align: align)
        return (x, y, ww, h)
    }
    /// A letter tile. `stone` draws it as a carved stone face, the way a placed word shows its first letter.
    private func tile(_ ch: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double, size: Double, landmark: Bool = false, shadow sh: Bool = true) {
        let lip = max(3, (h * 0.1).rounded())
        if sh { shadow(x, y, w, h, 0.32) }
        if landmark {
            rect(x, y, w, h, 0x1d2836, 1, r: UI.radius)
            rect(x + 1, y + 1, w - 2, h - lip - 3, 0x596777, 1, r: 3)
            rect(x + 2, y + 1, w - 4, 1, 0x8794a0, 0.9)
            rect(x + 1, y + h - lip - 2, w - 2, lip + 1, 0x2c3748, 1, r: 2)
            text(ch, x, y, w, h - lip - 1, size: size, weight: 800, color: Ink.cream, align: 1, serif: true)
        } else {
            rect(x, y, w, h, 0xc4b894, 1, r: UI.radius)
            rect(x, y, w, h - lip, 0xefe6cc, 1, r: UI.radius)
            rect(x + 2, y + 1, w - 4, 1, 0xfffbee, 0.95)
            text(ch, x, y + 1, w, h - lip - 1, size: size, weight: 800, color: Ink.ink, align: 1, serif: true)
        }
    }
    /// The one button family. style: 0 secondary (a slate key), 1 primary (the brass plate: one a screen),
    /// 2 disabled (a flat outline, takes no touch), 3 chosen (the slate key held down, with a brass line).
    /// The touch target is never smaller than 44 points, whatever the key's drawn size. `tap` is the name tests press it by.
    private func button(_ label: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double, style: Int = 0, sub: String? = nil, size: Double = UI.key, tap: String? = nil, swatch: UInt32? = nil, _ f: @escaping () -> Void) {
        let r = UI.radius
        if style == 1 {
            shadow(x, y, w, h, 0.4)
            rect(x, y, w, h, 0x7a5a1e, 1, r: r)
            rect(x, y, w, h - 2, 0xd0a04e, 1, r: r)
            rect(x + r, y + 1, w - r * 2, 1, 0xf4dfa6, 0.85)
        } else if style == 0 {
            shadow(x, y, w, h)
            rect(x, y, w, h, 0x0e181d, 1, r: r)
            rect(x, y, w, h - 2, Ink.panel2, 1, r: r)
            rect(x + r, y + 1, w - r * 2, 1, Ink.cream, 0.10)
            stroke(x, y, w, h - 1, Ink.brass, 0.32, r: r)
        } else if style == 3 {
            rect(x, y + 1, w, h - 1, 0x2b4047, 1, r: r)
            rect(x + r, y + 2, w - r * 2, 1, Ink.shadow, 0.5)
            stroke(x, y + 1, w, h - 1, Ink.brass, 0.95, r: r, lw: 1.5)
        } else {
            rect(x, y, w, h, 0x0e181d, 0.35, r: r)
            stroke(x, y, w, h, Ink.cream, 0.07, r: r)
        }
        let ink: UInt32 = style == 1 ? Ink.dark : style == 2 ? Ink.off : style == 3 ? 0xe9cf8c : Ink.cream
        let subInk: UInt32 = style == 1 ? 0x3a2c10 : style == 2 ? Ink.off : Ink.mute
        let th = style == 2 ? h : style == 3 ? h + 1 : h - 2
        if let sub = sub {
            let lh = (size * 1.2).rounded(), sh = 12.0, top = y + (th - lh - sh) / 2 + (style == 3 ? 1 : 0)
            text(label, x + 2, top, w - 4, lh, size: size, weight: 800, color: ink, align: 1)
            if let sw = swatch {
                // a cost: the resource's own swatch, then the number
                let sww = tw(sub, UI.label) + 10, sx = x + (w - sww) / 2
                rect(sx, top + lh + 3, 6, 6, sw, style == 2 ? 0.55 : 1, r: 1.5); stroke(sx, top + lh + 3, 6, 6, Ink.cream, style == 2 ? 0.2 : 0.45, r: 1.5)
                text(sub, sx + 10, top + lh, sww, sh, size: UI.label, weight: 500, color: subInk)
            } else {
                text(sub, x + 2, top + lh, w - 4, sh, size: UI.label, weight: 500, color: subInk, align: 1)
            }
        } else {
            text(label, x + 2, y + (style == 3 ? 1 : 0), w - 4, th, size: size, weight: 800, color: ink, align: 1)
        }
        if style != 2 {
            let ex = max(0, (UI.touch - w) / 2), ey = max(0, (UI.touch - h) / 2)
            hit(x - ex, y - ey, w + ex * 2, h + ey * 2, label: tap ?? label, f)
        }
    }
    private func ensureDecor() {
        if images["desk"] == nil { images["desk"] = (renderDesk(Int(SCREEN_W), Int(SCREEN_H - BAR_Y)), 1) }
        if images["chart"] == nil { images["chart"] = (renderChart(Int(SCREEN_W), Int(SCREEN_H)), 1) }
    }
    /// The desk the letters sit on, under the map.
    private func desk() {
        rect(0, BAR_Y, SCREEN_W, SCREEN_H - BAR_Y + 40, Ink.wood)
        image("desk", 0, BAR_Y, SCREEN_W, SCREEN_H - BAR_Y)
    }

    // ---- input ----
    func tap(_ x: Double, _ y: Double) {
        lastX = x; lastY = y
        for h in hits.reversed() where x >= h.0 && y >= h.1 && x < h.0 + h.2 && y < h.1 + h.3 {
            h.4()
            dirty = true
            keepRun()
            return
        }
    }
    /// Tests: press the button whose label starts with this text.
    /// Tests and screenshots: where a finger can land this frame.
    var hitBoxes: [(x: Double, y: Double, w: Double, h: Double, label: String)] { return hits.map { ($0.0, $0.1, $0.2, $0.3, $0.5) } }
    func tapLabel(_ prefix: String, exact: Bool = false) -> Bool {
        for h in hits.reversed() where !h.5.isEmpty && (exact ? h.5 == prefix : h.5.hasPrefix(prefix)) { tap(h.0 + h.2 / 2, h.1 + h.3 / 2); return true }
        return false
    }
    func touchDown(_ x: Double, _ y: Double) {
        downAt = (x, y); dragging = false; dragItem = nil
        archipelagoPanning = false; archipelagoMoved = false
        if screen == .archipelago && !showHelp {
            // a touch on the chart itself (not on a button over it) may become a pan
            if let h = hits.last(where: { x >= $0.0 && y >= $0.1 && x < $0.0 + $0.2 && y < $0.1 + $0.3 }), h.5 == "chart" { archipelagoPanning = true; archipelagoLast = (x, y) }
            return
        }
        for z in dragZones.reversed() where x >= z.0 && y >= z.1 && x < z.0 + z.2 && y < z.1 + z.3 { dragItem = z.4; break }
        // a stone placed today can be picked up again
        if dragItem == nil, screen == .play, !showHelp, let g = game, g.phase == .day, y >= MAP_Y, y < MAP_Y + Double(MAP_H) {
            let cell = Cell(Int(floor((x - Double(MAP_X0)) / Double(TILE))), Int((y - MAP_Y) / Double(TILE)))
            if g.canMove(cell) { dragItem = .move(cell) }
        }
    }
    func touchMove(_ x: Double, _ y: Double) {
        guard let d = downAt else { return }
        if archipelagoPanning {
            if !archipelagoMoved && abs(x - d.0) + abs(y - d.1) > 6 { archipelagoMoved = true }
            if archipelagoMoved {
                let k = archipelagoZoom * archipelagoT.0
                archipelagoCX -= (x - archipelagoLast.0) / k; archipelagoCY -= (y - archipelagoLast.1) / k
                clampArchipelago(); dirty = true
            }
            archipelagoLast = (x, y)
            return
        }
        if dragItem == nil {
            // dragging a stone from an earlier day: say why it stays put, once per touch
            if !warnedDrag, screen == .play, !showHelp, !showMenu, let g = game, g.phase == .day, abs(x - d.0) + abs(y - d.1) > 14, d.1 < MAP_Y + Double(MAP_H) {
                let cell = Cell(Int(floor((d.0 - Double(MAP_X0)) / Double(TILE))), Int((d.1 - MAP_Y) / Double(TILE)))
                if g.landmark(cell.c, cell.r) != nil && !g.canMove(cell) { warnedDrag = true; say("Only landmarks placed today can be moved", bad: true) }
            }
            return
        }
        if !dragging && abs(x - d.0) + abs(y - d.1) > 8 {
            dragging = true; pending = nil; selected = nil; inspect = nil; note = ""; confirmLeave = false
            if case .free(let f)? = dragItem { armedFree = f }
            if case .move? = dragItem { clearWord(); armedFree = nil }
            hoverCell = nil; buzz(1)
        }
        if dragging {
            dragX = x; dragY = y; dirty = true
            if tileDrag != nil { return }
            let h = dragTarget()?.0
            if h != hoverCell { hoverCell = h; if h != nil { buzz(0) } }
        }
    }
    func touchUp(_ x: Double, _ y: Double) {
        ghostAOn = false
        if dragging, case .tile(let i)? = dragItem, let g = game {
            dropTile(g, i, x, y)
            downAt = nil; dragItem = nil; dragging = false; warnedDrag = false; dirty = true
            return
        }
        if dragging, let item = dragItem {
            dragX = x; dragY = y
            if let (cell, ok) = dragTarget() {
                let mod = dragIsModifier
                if !ok { say(mod ? "Drop a modifier on a landmark" : game?.landmark(cell.c, cell.r) != nil ? "That tile already has a landmark" : "Landmarks need open ground", bad: true) }
                else {
                    switch item {
                    case .word: commit(word, free: false, at: cell, modifier: mod)
                    case .free(let f): commit(f, free: true, at: cell, modifier: false)
                    case .move(let from): moveLandmark(from, cell)
                    case .tile: break
                    }
                }
            }
            if case .free = item { armedFree = nil }
            keepRun()
        } else if downAt != nil && !(archipelagoPanning && archipelagoMoved) {
            tap(x, y)
        }
        downAt = nil; dragItem = nil; dragging = false; warnedDrag = false; dirty = true
        archipelagoPanning = false; archipelagoMoved = false
    }
    /// Two fingers on the archipelago chart: zoom about the point between them.
    func pinch(_ factor: Double, _ x: Double, _ y: Double) {
        guard screen == .archipelago, !showHelp, factor > 0 else { return }
        zoomArchipelago(to: archipelagoZoom * factor, atX: x, y: y)
        archipelagoMoved = true          // a pinch is never also a tap
    }
    private func zoomArchipelago(to z: Double, atX x: Double, y: Double) {
        let t = archipelagoT
        let vx = (x - t.1) / t.0 - Double(Archipelago.W) / 2, vy = (y - t.2) / t.0 - Double(Archipelago.H) / 2      // from the view's centre, in view units
        let wx = archipelagoCX + vx / archipelagoZoom, wy = archipelagoCY + vy / archipelagoZoom                               // the word under the fingers
        archipelagoZoom = min(App.archipelagoMaxZoom, max(1, z))
        archipelagoCX = wx - vx / archipelagoZoom; archipelagoCY = wy - vy / archipelagoZoom
        clampArchipelago(); dirty = true
    }
    private func clampArchipelago() {
        let hw = Double(Archipelago.W) / 2 / archipelagoZoom, hh = Double(Archipelago.H) / 2 / archipelagoZoom
        archipelagoCX = min(Double(Archipelago.W) - hw, max(hw, archipelagoCX)); archipelagoCY = min(Double(Archipelago.H) - hh, max(hh, archipelagoCY))
    }
    /// A rack letter let go: over the word it joins the word; along the rack it takes that place.
    private func dropTile(_ g: Game, _ i: Int, _ x: Double, _ y: Double) {
        guard i < g.rack.count else { return }
        if y < row2 - 2 {
            if !used.contains(i) && word.count < 9 { used.append(i); word.append(g.rack[i]); note = ""; buzz(0) }
            return
        }
        let n = g.rack.count
        let j = tileSlot(g, x, start: i)
        if j == i { return }
        var order = Array(0..<n)
        order.remove(at: i); order.insert(i, at: j)
        var newIndex = [Int](repeating: 0, count: n)
        for (k, old) in order.enumerated() { newIndex[old] = k }
        let ch = g.rack.remove(at: i); g.rack.insert(ch, at: j)
        used = used.map { newIndex[$0] }
        buzz(1); keepRun()
    }
    /// The place on the rack nearest `x`. `start` is the answer when no place is nearer than infinity, which takes
    /// an `x` that is not a finite number.
    private func tileSlot(_ g: Game, _ x: Double, start: Int = 0) -> Int {
        let n = g.rack.count
        var j = start, bd = Double.infinity
        for k in 0..<n { let f = rackFrame(k, n); let d = abs(f.x + f.w / 2 - x); if d < bd { bd = d; j = k } }
        return j
    }
    func touchCancel() {
        ghostAOn = false
        if dragging, case .free? = dragItem { armedFree = nil }
        downAt = nil; dragItem = nil; dragging = false; warnedDrag = false; dirty = true
        archipelagoPanning = false; archipelagoMoved = false
    }
    /// Where a dragged word would land, and whether it may. The target sits above the finger so the finger does not
    /// hide it, and it snaps to the nearest tile that would accept the drop when the finger is a little off.
    private func dragTarget() -> (Cell, Bool)? {
        guard let g = game else { return nil }
        let T = Double(TILE)
        let fx = (dragX - Double(MAP_X0)) / T, fy = (dragY - dragLift - MAP_Y) / T
        if fy < -0.6 || fy > Double(ROWS) + 0.4 || fx < -0.6 || fx > Double(COLS) + 0.6 { return nil }
        let raw = Cell(min(COLS - 1, max(0, Int(floor(fx)))), min(ROWS - 1, max(0, Int(floor(fy)))))
        let mod = dragIsModifier
        var moving: Cell? = nil
        if case .move(let from)? = dragItem { moving = from }
        func valid(_ c: Cell) -> Bool {
            if mod { return g.landmark(c.c, c.r) != nil }
            return g.isOpen(c.c, c.r) || c == moving
        }
        if valid(raw) { return (raw, true) }
        let reach = mod ? 1.7 : 1.15
        var best: Cell? = nil
        var bd = reach * reach
        for dr in -2...2 {
            for dc in -2...2 {
                let c = Cell(raw.c + dc, raw.r + dr)
                if c.c < 0 || c.r < 0 || c.c >= COLS || c.r >= ROWS || !valid(c) { continue }
                let d = (Double(c.c) + 0.5 - fx) * (Double(c.c) + 0.5 - fx) + (Double(c.r) + 0.5 - fy) * (Double(c.r) + 0.5 - fy)
                if d < bd { bd = d; best = c }
            }
        }
        if let b = best { return (b, true) }
        return (raw, false)
    }
    private func say(_ s: String, bad: Bool = false) {
        note = ""; inspect = nil
        toast = s; toastBad = bad; toastAt = s.isEmpty ? -10 : clock; dirty = true
        if bad && !s.isEmpty { buzz(4); addFx(3, 0, 0, 0.3) }
    }
    /// Cues for the platform layer: it plays each as a vibration, a sound, or both, as the switches allow.
    private func buzz(_ k: Int) { if feedback.count < 6 { feedback.append(k) } }
    private func addFx(_ kind: Int, _ x: Double, _ y: Double, _ dur: Double, _ s: String = "") {
        fx.append(Fx(kind: kind, x: x, y: y, t0: clock, dur: dur, s: s)); dirty = true
    }
    private func fxAt(_ c: Cell, _ kind: Int, _ dur: Double, _ s: String = "") {
        let (x, y) = tileXY(c.c, c.r)
        addFx(kind, x, y, dur, s)
    }

    private func moveLandmark(_ from: Cell, _ to: Cell) {
        guard let g = game, let st = g.landmark(from.c, from.r) else { return }
        if from == to { selected = to; return }
        let before = Set(g.bearings.map { $0.word })
        if g.move(from: from, to: to) != nil { say("Landmarks need open ground", bad: true); return }
        selected = to
        refreshDay()
        say("Moved \(st.word.uppercased())")
        placedFeedback(g, to, before)
    }
    private func placedFeedback(_ g: Game, _ cell: Cell, _ before: Set<String>) {
        fx.removeAll { $0.kind == 0 }
        confirmWeak = false
        buzz(2); fxAt(cell, 0, 0.28)
        if let nb = g.bearings.first(where: { !before.contains($0.word) && $0.cells.contains(cell) }) {
            say("Line \(nb.word.uppercased()): +\(g.power(nb.word)) power to each of its \(nb.cells.count) landmarks")
            for c in nb.cells { fxAt(c, 4, 0.9, "+\(g.power(nb.word))") }
            buzz(5)
        }
    }

    /// Put a word on the island: as a stone on open ground, or as a modifier on a stone. Never a stone on a stone.
    private func commit(_ w: String, free: Bool, at cell: Cell, modifier: Bool) {
        guard let g = game, g.phase == .day, !w.isEmpty else { return }
        pending = nil
        if modifier {
            guard let st = g.landmark(cell.c, cell.r) else { say("Drop a modifier on a landmark", bad: true); return }
            let effect = g.tellingEffect(w, on: st)
            let hadKin = st.kin
            if let err = g.tell(w, cell.c, cell.r) { say(err == "full" ? "\(st.word.uppercased()) has no room: \(st.slots == 1 ? "a cursed word takes one modifier" : "two modifiers at most")" : err, bad: true); return }
            say("\(st.word.uppercased()) gains \(effect)"); clearWord(); selected = cell; refreshDay()
            if st.kin && !hadKin { tally["kin", default: 0] += 1; save(); checkQuests() }
            let fresh = st.combos.filter { !foundCombos.contains($0.rawValue) }
            if let c = fresh.first {
                for f in fresh { foundCombos.insert(f.rawValue) }
                save(); say("New combo: \(c.name)! \(c.pair.0.short) and \(c.pair.1.short) on one landmark."); buzz(5)
            }
            buzz(2); fxAt(cell, 0, 0.28); fxAt(cell, 4, 0.9, effect.components(separatedBy: ",").first ?? "")
            return
        }
        if g.landmark(cell.c, cell.r) != nil { say("That tile already has a landmark", bad: true); return }
        if !lex.isWord(w) { say("\(w.uppercased()) is not a word", bad: true); return }
        if !lex.isLandmark(w) { say("\(w.uppercased()) is a modifier: drop it on a landmark", bad: true); return }
        if !g.isOpen(cell.c, cell.r) { say("Landmarks need open ground", bad: true); return }
        let before = Set(g.bearings.map { $0.word })
        if let err = g.place(w, cell.c, cell.r, free: free) { say(err, bad: true); return }
        if free { armedFree = nil } else { clearWord() }
        selected = cell
        refreshDay()
        say("Placed \(w.uppercased())")
        placedFeedback(g, cell, before)
    }

    func update(_ dt: Double) {
        clock += dt
        if !fx.isEmpty {
            fx.removeAll { clock - $0.t0 > $0.dur }
            dirty = true
        }
        if dragging && ghostAOn {
            let k = 1 - exp(-dt * 26), dx = ghostTX - ghostAX, dy = ghostTY - ghostAY
            if abs(dx) + abs(dy) > 0.3 { ghostAX += dx * k; ghostAY += dy * k; dirty = true }
        }
        let showing = clock - toastAt < toastFor
        if showing != toastWasShowing || (showing && clock - toastAt > toastFor - 0.5) { toastWasShowing = showing; dirty = true }
        guard let g = game, g.phase == .night, !paused else { return }
        beat += dt * speed / 0.34
        var steps = 0
        while beat >= 1 && g.phase == .night && steps < 8 {
            beat -= 1; steps += 1
            shots = []; struck = []
            for e in g.nightTick() {
                switch e {
                case .shot(let from, let to, let splash): shots.append((from, to, splash))
                case .struck(let s): struck.insert(s)
                case .landmarkLost(let c, let w): runLost += 1; lastLine = "\(w.uppercased()) was lost"; fxAt(c, 2, 0.8, w.uppercased()); buzz(3); if selected == c { selected = nil }
                case .unmade(let c): lastLine = "The erasures broke through to a walled-in landmark"; fxAt(c, 2, 0.5)
                case .erasureGone(let c): fxAt(c, 1, 0.3)
                case .harvest(let c, let k, let amt, let emptied):
                    let (hx, hy) = tileXY(c.c, c.r)
                    pops.removeAll { abs($0.0 - (hx + 12)) < 44 && abs($0.1 - (hy - 6)) < 30 }       // one number at a time in any one spot
                    pops.append((hx + 12, (hx < 260 && hy - 6 < MAP_Y + 62) ? MAP_Y + 62 : hy - 6, "+\(amt)", App.resColour(k) == 0x2a3350 ? 0xaab8e8 : App.resColour(k), clock))
                    if let e = emptied { fxAt(e, 1, 0.5); lastLine = "A patch of \(App.resName(k)) is worked out" }
                case .bossGone(let c): fxAt(c, 0, 0.8); tally["boss", default: 0] += 1; say("The Deletion is broken"); buzz(5); checkQuests()
                }
            }
        }
        pops.removeAll { clock - $0.4 > 0.7 }
        if g.phase != .night { shots = []; struck = []; finishNight() }
        dirty = true
    }
    private func finishNight() {
        guard let g = game else { return }
        if g.phase == .won || g.phase == .lost { runSnap = nil }
        if g.phase == .won && !saved { buzz(5) }
        if g.phase == .lost && !saved { buzz(4) }
        if g.phase == .won && !saved {
            saved = true
            if !unlocked.contains(g.word) { unlocked.append(g.word) }
            charts[g.word, default: 0] += 1
            if runLost == 0 { tally["flawless"] = 1 }
            offerSeed += 1
            save()
        }
        if g.phase == .lost && !saved { saved = true; save() }      // the offers stay, so the island can be tried again
        noteRun(g, nightOver: true)
    }
    private func start(_ w: String) {
        let g = Game(lex: lex, word: w, seed: UInt64(offerSeed), loadout: loadout)
        g.mastered = Set(charts.filter { $0.value >= 3 }.map { $0.key })
        applyTalents(g, landing: true); runLost = 0
        game = g
        screen = .play; word = ""; used = []; selected = nil; pending = nil; armedFree = nil; note = ""; inspect = nil; confirmLeave = false
        paused = false; showMenu = false; lastLine = ""; saved = false; terrainSeen = -1; fx = []; engraving = false; toastAt = -10
        refreshDay()
    }
    private func refreshDay() {
        guard let g = game else { return }
        if terrainSeen != g.terrainVersion {
            terrainSeen = g.terrainVersion; mapVersion += 1
            // renderIsland depends on nothing but the island, so the picture kept for an equal island is the picture it would paint
            if let kept = offerMaps[g.word], let isl = offerIslands[g.word], sameIsland(isl, g.island) { images["map"] = (kept, mapVersion) }
            else { images["map"] = (renderIsland(g.island), mapVersion) }
        }
        routes = g.landmarks.isEmpty ? g.island.paths : g.island.lanes.map { g.predictedRoute($0) }
        possible = lex.spellable(g.rack)
    }
    private func clearWord() { word = ""; used = []; pending = nil }

    /// Colour for the screen area outside the 844 x 390 canvas.
    var backdrop: UInt32 { return screen == .play ? Ink.panel : 0x3a5967 }

    // ---- frame ----
    func build() {
        cmds = []; hits = []; dragZones = []
        ensureDecor()
        rect(0, 0, SCREEN_W, SCREEN_H, Ink.sea)
        tk = 1; tx = 0; ty = 0
        if screen != .play {
            rect(0, 0, SCREEN_W, SCREEN_H, 0x3a5967)
            image("chart", 0, 0, SCREEN_W, SCREEN_H)
        }
        switch screen {
        case .logbook: drawLogbook()
        case .chart: drawChart()
        case .play: drawPlay()
        case .archipelago: drawArchipelago()
        }
        tk = 1; tx = 0; ty = 0
        if showDraft && screen == .play, let g = game, g.phase == .day, !g.curioOffer.isEmpty { drawDraft(g) } else { showDraft = false }
        if showMenu && screen == .play { drawMenu() }
        if showKeeper && screen == .logbook { drawKeeper() } else { showKeeper = false }
        if showHelp { drawHelp() }
        dirty = false
    }

    private func drawLogbook() {
        let top = UI.s3
        // the name, spelled the way the game is played: letters, the last of them set as stones
        for (i, ch) in "ARCHIPELINGO".enumerated() { tile(String(ch), L + Double(i) * 23, top, 21, 28, size: 15, landmark: i >= 7) }
        let helpW = 108.0, nameEnd = L + 12 * 23
        button("How to play", R - helpW, top - 2, helpW, 32, size: UI.body) { [unowned self] in self.showHelp = true }
        if let snap = runSnap, let w = snap["word"] as? String, let n = snap["night"] as? Int {
            // an island left half-way is the one thing this screen most wants pressed
            let cw = min(300, R - helpW - UI.s2 - nameEnd - UI.s4)
            button(fit("Continue \(w.uppercased()) · night \(n) of \(NIGHTS)", cw - 16, UI.key, bold: true), R - helpW - UI.s2 - cw, top - 2, cw, 32, style: 1, tap: "Continue") { [unowned self] in self.resumeRun() }
        } else {
            text("build 0.28", R - helpW - UI.s2 - 80, top - 2, 80, 32, size: UI.label, color: Ink.body, align: 2, alpha: 0.7)
        }
        let y0 = 52.0, bottom = SCREEN_H - UI.s3, cw = R - L
        // your words: a page of the keeper's logbook
        let pw = cw >= 800 ? 240.0 : cw >= 740 ? 224.0 : 208.0, px = L
        paper(px, y0, pw, bottom - y0)
        rect(px + 22, y0 + 2, 1, bottom - y0 - 6, Ink.red, 0.35)
        let tx0 = px + 32, tw0 = pw - 44
        text("Your words", tx0, y0 + 8, 120, 20, size: UI.title, weight: 800, color: Ink.ink, serif: true)
        text("\(unlocked.count) charted", tx0, y0 + 10, tw0, 16, size: UI.small, color: Ink.inkMute, align: 2)
        let per = 5, rowH = 44.0, rows0 = y0 + 52
        let pages = max(1, (unlocked.count + per - 1) / per)
        if page >= pages { page = 0 }
        if unlocked.isEmpty {
            rect(px + 8, rows0 - 8, pw - 16, 0.75, Ink.inkMute, 0.3)
            text("No words yet", tx0, rows0, tw0, 16, size: UI.body, weight: 800, color: Ink.ink)
            var y = para("Hold an island for \(NIGHTS) nights to chart it. A charted word can start on any later island as a free landmark.", tx0, rows0 + 20, tw0, color: Ink.inkMute)
            // four landmarks whose first letters spell a word, as they would stand on an island
            let sw = Double(LANDMARK_W) * 2, sh = Double(LANDMARK_H) * 2, step = min(50, (tw0 - sw) / 3)
            for (i, ch) in Array("isle").enumerated() {
                let key = landmarkKey(kind: "X", powers: [], combos: [], bearing: true, kin: false, letter: ch)
                if images[key] == nil { images[key] = (renderLandmark(kind: "X", powers: [], combos: [], bearing: true, kin: false, letter: ch), 1) }
                image(key, tx0 + Double(i) * step, y + 10, sw, sh)
            }
            y += 10 + sh + 8
            para("Landmarks side by side whose first letters spell a word stand in a line, and each gains that word's power.", tx0, y, tw0, color: Ink.inkMute)
        } else {
            text(fit("Tap up to \(loadoutCap) to bring along", tw0, UI.small), tx0, y0 + 30, tw0, 16, size: UI.small, color: Ink.inkMute)
            for k in 0...per { rect(px + 8, rows0 + Double(k) * rowH, pw - 16, 0.75, Ink.inkMute, 0.3) }
            let shown = Array(unlocked.reversed().dropFirst(page * per).prefix(per))
            for (i, w) in shown.enumerated() {
                let y = rows0 + Double(i) * rowH
                let on = loadout.contains(w)
                if on { rect(px + 5, y + 3, pw - 10, rowH - 5, Ink.paperOn, 1, r: 3); stroke(px + 5, y + 3, pw - 10, rowH - 5, Ink.moss, 0.9, r: 3) }
                tile(String(w.prefix(1)).uppercased(), tx0, y + 9, 22, 27, size: 14, landmark: true, shadow: false)
                text(fit(w.uppercased(), tw0 - 30, UI.title, bold: true, serif: true), tx0 + 30, y + 4, tw0 - 30, 20, size: UI.title, weight: 800, color: Ink.ink, serif: true)
                guard let k = kinds[lex.kind(w) ?? "X"] ?? kinds["X"] else { continue }
                let n = charts[w] ?? 1
                text(on ? "Starting landmark" : n >= 3 ? "\(k.name) · mastered, +40%" : "\(k.name) · charted \(n) of 3", tx0 + 30, y + 24, tw0 - 30, 15, size: UI.small, weight: on ? 800 : 500, color: on ? 0x3f5a1f : Ink.inkMute)
                hit(px + 4, y, pw - 8, rowH, label: "word " + w) { [unowned self] in
                    if let j = self.loadout.firstIndex(of: w) { self.loadout.remove(at: j) }
                    else if self.loadout.count < self.loadoutCap { self.loadout.append(w) }
                    self.save()
                }
            }
            let fy = rows0 + Double(per) * rowH
            if pages > 1 {
                // paper controls: a turned corner either side of the page number
                text("Page \(page + 1) of \(pages)", px, fy + 10, pw, 32, size: UI.small, weight: 800, color: Ink.inkMute, align: 1)
                for (dir, bx) in [(-1, px + 26), (1, px + pw - 58)] {
                    rect(bx, fy + 10, 46, 32, Ink.paperD, 0.55, r: UI.radius); stroke(bx, fy + 10, 46, 32, Ink.inkMute, 0.45, r: UI.radius)
                    text(dir < 0 ? "‹" : "›", bx, fy + 8, 46, 32, size: UI.head, weight: 800, color: Ink.ink, align: 1)
                    hit(bx - 2, fy + 4, 50, 44, label: dir < 0 ? "Previous page" : "Next page") { [unowned self] in self.page = (self.page + dir + pages) % pages }
                }
            } else {
                para("Chart a word three times to master it.", tx0, fy + 12, tw0, color: Ink.inkMute)
            }
        }
        // offers: one chart card per island
        let ox = px + pw + UI.s3, ow = R - ox
        text("Choose an island", ox, y0, 160, 20, size: UI.title, weight: 800, color: Ink.cream, serif: true)
        text(fit("Every word is an island. Hold one for \(NIGHTS) nights to chart it.", ow - 168, UI.small), ox + 168, y0 + 2, ow - 168, 16, size: UI.small, color: Ink.body, align: 2)
        let rowB = bottom - 34.0                                     // the keys along the bottom
        let cardW = ((ow - UI.s2 * 2) / 3).rounded(.down), cardH = ((rowB - UI.s2 - (y0 + 24) - UI.s2) / 2).rounded(.down)
        for (i, w) in offers.enumerated() {
            let x = ox + Double(i % 3) * (cardW + UI.s2) + (i % 3 == 2 ? ow - cardW * 3 - UI.s2 * 2 : 0), y = y0 + 24 + Double(i / 3) * (cardH + UI.s2)
            paper(x, y, cardW, cardH)
            let iw = cardW - 12, ih = (iw * 58 / 171).rounded()
            rect(x + 5, y + 5, iw + 2, ih + 2, Ink.ink)
            image("thumb-" + w, x + 6, y + 6, iw, ih)
            let t = wordTier(w), lanes = offerIslands[w]?.lanes.count ?? 1
            if unlocked.contains(w) { tag("CHARTED", x + 9, y + 9, small: true) }
            else if t >= 5 && unlocked.count < 2 { tag("BRING LANDMARKS", x + 9, y + 9, small: true) }
            let ty = y + ih + 10
            text(fit(w.uppercased(), cardW - 20, UI.title, bold: true, serif: true), x + 10, ty, cardW - 20, 22, size: UI.title, weight: 800, color: Ink.ink, serif: true)
            for p in 0..<8 { rect(x + 10 + Double(p) * 8, ty + 28, 6, 6, p < t ? App.tierColour(t) : 0xcbbf9d, 1, r: 1.5) }
            text(difficultyName(t), x + 80, ty + 23, cardW - 90, 16, size: UI.small, weight: 800, color: Ink.ink)
            text(fit("\(factionNames[factionOf(w)]) · \(lanes) \(lanes == 1 ? "lane" : "lanes")", cardW - 20, UI.small), x + 10, ty + 40, cardW - 20, 16, size: UI.small, color: Ink.inkMute)
            hit(x, y, cardW, cardH, label: "island " + w) { [unowned self] in self.start(w) }
        }
        let bw = ((ow - UI.s2 * 3) / 4).rounded(.down)
        func key(_ i: Int) -> Double { return i == 3 ? R - bw : ox + Double(i) * (bw + UI.s2) }
        button("Show others", key(0), rowB, bw, 34, size: UI.body) { [unowned self] in self.offerSeed += 1; self.makeOffers(); self.save() }
        button("Choose a word", key(1), rowB, bw, 34, size: UI.body) { [unowned self] in self.typed = ""; self.screen = .chart }
        button("The Archipelago", key(2), rowB, bw, 34, size: UI.body) { [unowned self] in self.openArchipelago() }
        button("Keeper", key(3), rowB, bw, 34, size: UI.body) { [unowned self] in self.showKeeper = true }
        if talentPoints > 0 {
            // points waiting to be spent: a count on the key, not a second brass plate
            rect(key(3) + bw - 26, rowB + 8, 18, 16, Ink.amber, 1, r: 8)
            text("\(talentPoints)", key(3) + bw - 26, rowB + 8, 18, 16, size: UI.label, weight: 800, color: Ink.dark, align: 1)
        }
    }
    private func openArchipelago() {
        if archipelago == nil { archipelago = Archipelago(lex: lex) }
        screen = .archipelago
        if archipelagoPick == nil, let last = unlocked.last, let i = archipelago?.index(of: last) { archipelagoPick = i }
        refreshArchipelago(force: true)
    }
    private func refreshArchipelago(force: Bool = false) {
        guard let st = archipelago else { return }
        if force || archipelagoKept != unlocked.count || archipelagoCanvas == nil {
            archipelagoKept = unlocked.count
            let cv = st.render(kept: Set(unlocked))
            archipelagoCanvas = cv; archipelagoVersion += 1; archipelagoViewKey = ""
        }
        let key = "\(archipelagoVersion) \(archipelagoZoom) \(archipelagoCX) \(archipelagoCY)"
        if key != archipelagoViewKey, let cv = archipelagoCanvas {
            archipelagoViewKey = key; archipelagoViewVersion += 1
            images["strand"] = (archipelagoZoom == 1 ? cv : st.view(from: cv, cx: archipelagoCX, cy: archipelagoCY, zoom: archipelagoZoom, w: Archipelago.W, h: Archipelago.H), archipelagoViewVersion)
        }
        if let i = archipelagoPick, let cv = archipelagoCanvas {
            images["glass"] = (st.glass(around: i, from: cv, w: 35, h: 15), archipelagoVersion * 100000 + i)
        }
    }
    /// The Archipelago: the chart of every word in the game, each one an islet around the home island.
    private func drawArchipelago() {
        guard let st = archipelago else { screen = .logbook; return }
        refreshArchipelago()
        let VW = Double(Archipelago.W), VH = Double(Archipelago.H), z = archipelagoZoom
        // the chart fills the left of the screen to its edge; the panels stand in a column inside the right margin.
        // On a narrow safe area the chart slides left under the edge rather than under the panels.
        let pw = R - L >= 740 ? 288.0 : 264.0, px = R - pw
        let ix = min(0, px - UI.s2 - VW)
        tx = ix; archipelagoT = (1, ix, 0)
        image("strand", 0, 0, VW, VH)
        // chart to view
        func vx(_ wx: Double) -> Double { return (wx - archipelagoCX) * z + VW / 2 }
        func vy(_ wy: Double) -> Double { return (wy - archipelagoCY) * z + VH / 2 }
        let keptSet = Set(unlocked)
        let seenL = L - ix                                            // the first chart pixel clear of the screen's edge
        if z >= 30 {
            // close enough to read: every islet carries its word
            let c0 = max(0, Int(archipelagoCX - VW / 2 / z)), c1 = min(Archipelago.W - 1, Int(archipelagoCX + VW / 2 / z))
            let r0 = max(0, Int(archipelagoCY - VH / 2 / z)), r1 = min(Archipelago.H - 1, Int(archipelagoCY + VH / 2 / z))
            if c0 <= c1 && r0 <= r1 {
                for r in r0...r1 { for c in c0...c1 {
                    let wi = st.wordAt[r * Archipelago.W + c]
                    if wi < 0 { continue }
                    let x = vx(Double(c)), y = vy(Double(r))
                    if x + z / 2 < seenL - 6 || y < 0 || x + z > VW || y + z > VH { continue }       // off the chart, or under the screen's edge
                    if (y < 50 && x < seenL + 84) || (y < 48 && x + z > VW - 168) || (y + z > VH - 62 && x + z > VW - 216) { continue }      // under Back, the title and the zoom keys
                    let w = st.words[Int(wi)]
                    let mine = keptSet.contains(w)
                    let size = min(UI.micro, z * 0.2)
                    text(fit(w.uppercased(), z - 3, size, bold: true), x + 1.5, y, z - 3, z, size: size, weight: 800, color: mine ? Ink.ink : 0xeaf2ee, align: 1, alpha: mine ? 1 : 0.85)
                } }
            }
        }
        for l in st.labels {
            let x = vx(l.1), y = vy(l.2)
            if x > seenL + 4 && y > 10 && x < VW - 10 && y < VH - 10 { text(l.0, x - 8, y - 8, 16, 16, size: UI.small, weight: 800, color: 0xcfe0dc, align: 1, alpha: 0.9) }
        }
        hit(0, 0, VW, VH, label: "chart") { [unowned self] in
            let t = self.archipelagoT
            let wx = self.archipelagoCX + ((self.lastX - t.1) / t.0 - VW / 2) / self.archipelagoZoom, wy = self.archipelagoCY + ((self.lastY - t.2) / t.0 - VH / 2) / self.archipelagoZoom
            // a speck is a small thing to hit: a tap on open sea takes the nearest islet on the way in to the lighthouse
            for k in 0..<16 {
                let f = Double(k) * 4 / max(1, self.archipelagoZoom)
                let dx = Double(Archipelago.CX) - wx, dy = Double(Archipelago.CY) - wy, d = max(1, (dx * dx + dy * dy).squareRoot())
                if f > d { break }
                if let i = st.grain(nearX: Int((wx + dx / d * f).rounded(.down)), y: Int((wy + dy / d * f).rounded(.down))) { self.archipelagoPick = i; self.refreshArchipelago(); self.buzz(0); break }
            }
        }
        if let i = archipelagoPick {
            let (sx, sy) = st.position(i)
            let x = vx(Double(sx)), y = vy(Double(sy)), d = max(11, z + 4)
            let ox = x + z / 2 - d / 2, oy = y + z / 2 - d / 2
            if ox > -d && oy > -d && ox < VW && oy < VH && ox + d <= VW + 2 { stroke(ox, oy, d, d, Ink.amber, 1, r: z < 6 ? d / 2 : 2, lw: z < 6 ? 1.5 : 2) }
        }
        tx = 0
        let mapR = VW + ix                                            // the chart's right edge on screen
        button("Back", L, UI.s3, 72, 32, size: UI.body) { [unowned self] in self.screen = .logbook }
        // the name sits in the one corner the ring of letters leaves clear
        shadow(mapR - 160, UI.s3, 152, 32, 0.28)
        rect(mapR - 160, UI.s3, 152, 32, Ink.paper, 0.97, r: UI.radius); rect(mapR - 158, UI.s3 + 30, 148, 2, Ink.paperD, 1)
        text("The Archipelago", mapR - 160, UI.s3 - 1, 152, 32, size: UI.title, weight: 800, color: Ink.ink, align: 1, serif: true)
        // zoom: pinch, or these
        let zy = SCREEN_H - UI.s3 - 44, zx = mapR - UI.s2 - 44
        button("+", zx, zy, 44, 44, style: z < App.archipelagoMaxZoom ? 0 : 2, size: UI.head) { [unowned self] in
            // zoom towards the chosen word if it is in view, else the middle
            let t = self.archipelagoT
            var ax = VW / 2, ay = VH / 2
            if let i = self.archipelagoPick { let (sx, sy) = st.position(i); let qx = vx(Double(sx) + 0.5), qy = vy(Double(sy) + 0.5); if qx > 0 && qy > 0 && qx < VW && qy < VH { ax = qx; ay = qy } }
            self.zoomArchipelago(to: self.archipelagoZoom * 2, atX: t.1 + ax * t.0, y: t.2 + ay * t.0)
        }
        button("−", zx - 48, zy, 44, 44, style: z > 1 ? 0 : 2, size: UI.head) { [unowned self] in
            let t = self.archipelagoT; self.zoomArchipelago(to: self.archipelagoZoom / 2, atX: t.1 + VW / 2 * t.0, y: t.2 + VH / 2 * t.0)
        }
        if z > 1 {
            button("Whole chart", zx - 48 - 108, zy, 104, 44, size: UI.body) { [unowned self] in self.archipelagoZoom = 1; self.clampArchipelago() }
        }
        // the tally
        let p = UI.s3, y1 = UI.s3, h1 = 126.0
        panel(px, y1, pw, h1)
        let total = st.words.count
        text("\(unlocked.count)", px + p, y1 + 6, 100, 26, size: UI.head, weight: 800)
        text("of \(grouped(total)) islands charted", px + p + tw("\(unlocked.count)", UI.head, bold: true) + 6, y1 + 10, 220, 20, size: UI.small, color: Ink.mute)
        var have = [0, 0, 0, 0], all = [0, 0, 0, 0]
        for i in 0..<total { let t = st.tier(i); all[t <= 2 ? 0 : t <= 4 ? 1 : t <= 6 ? 2 : 3] += 1 }
        for w in unlocked { let t = wordTier(w); have[t <= 2 ? 0 : t <= 4 ? 1 : t <= 6 ? 2 : 3] += 1 }
        let barX = px + p + 56, barW = pw - p * 2 - 56 - 92
        for (b, name) in ["Easy", "Medium", "Hard", "Brutal"].enumerated() {
            let y = y1 + 34 + Double(b) * 17
            text(name, px + p, y, 56, 16, size: UI.small, weight: 800)
            rect(barX, y + 5, barW, 6, Ink.well, 1, r: 3)
            rect(barX, y + 5, max(have[b] > 0 ? 3 : 0, barW * Double(have[b]) / Double(max(1, all[b]))), 6, 0xead9a6, 1, r: 3)
            text("\(have[b]) of \(grouped(all[b]))", px + pw - p - 90, y, 90, 16, size: UI.small, color: Ink.mute, align: 2)
        }
        rule(px + p, y1 + 104, pw - p * 2)
        let ly = y1 + 106
        rect(px + p, ly + 5, 8, 8, 0xead9a6, 1, r: 2); text("Charted", px + p + 12, ly, 50, 18, size: UI.label, weight: 800)
        rect(px + p + 62, ly + 5, 8, 8, 0x5f868d, 1, r: 2); text("Uncharted", px + p + 74, ly, 60, 18, size: UI.label, weight: 800)
        text("Harder further out", px + pw - p - 110, ly, 110, 18, size: UI.label, color: Ink.mute, align: 2)
        // the word under the glass
        let y2 = y1 + h1 + UI.s2, h2 = SCREEN_H - UI.s3 - y2
        panel(px, y2, pw, h2)
        if let i = archipelagoPick {
            let w = st.words[i]
            let gw = pw - p * 2, gh = (gw * 15 / 35).rounded()
            let gx = px + p, gy = y2 + p
            image("glass", gx, gy, gw, gh)
            let cell = gw / 35
            for k in 0...35 { rect(gx + Double(k) * cell, gy, 0.5, gh, 0x16202e, 0.5) }
            for k in 0...15 { rect(gx, gy + Double(k) * gh / 15, gw, 0.5, 0x16202e, 0.5) }
            stroke(gx + 17 * cell - 1, gy + 7 * gh / 15 - 1, cell + 2, gh / 15 + 2, Ink.amber, 1, lw: 2)
            let kept = unlocked.contains(w)
            text(fit(w.uppercased(), gw, UI.head, bold: true, serif: true), gx, gy + gh + 4, gw, 24, size: UI.head, weight: 800, serif: true)
            // its difficulty and whether it is charted, then its neighbours in the sand
            let state = "\(difficultyName(st.tier(i))) · \(kept ? "charted" : "uncharted")"
            let sw = tw(state, UI.small, bold: true)
            text(state, gx, gy + gh + 28, sw + 2, 16, size: UI.small, weight: 800, color: kept ? Ink.green : Ink.cream)
            let (sx, sy) = st.position(i)
            var near: [String] = []
            for (a, b) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let x = sx + a, y = sy + b
                if x >= 0 && y >= 0 && x < Archipelago.W && y < Archipelago.H, st.wordAt[y * Archipelago.W + x] >= 0 { near.append(st.words[Int(st.wordAt[y * Archipelago.W + x])].uppercased()) }
            }
            // as many neighbours as fit whole
            var beside = ""
            for n in stride(from: min(3, near.count), to: 0, by: -1) { beside = "beside " + near.prefix(n).joined(separator: ", "); if tw(beside, UI.small) <= gw - sw - 10 { break } }
            if !near.isEmpty { text(fit(beside, gw - sw - 10, UI.small), gx + sw + 10, gy + gh + 28, gw - sw - 10, 16, size: UI.small, color: Ink.mute) }
            button(fit(kept ? "Sail to \(w.uppercased()) again" : "Sail to \(w.uppercased())", gw - 12, UI.key, bold: true), gx, y2 + h2 - p - 44, gw, 44, style: 1, tap: "Sail to") { [unowned self] in self.start(w) }
        } else {
            text("Every word is an island", px + p, y2 + p, pw - p * 2, 22, size: UI.title, weight: 800, serif: true)
            let y = para("This is all of them, around the lighthouse. A word's first letter sets its bearing; harder words lie further out, in deeper water.", px + p, y2 + p + 28, pw - p * 2, lh: 16)
            let yb = para("Hold an island for \(NIGHTS) nights and it is charted: its speck turns to sand.", px + p, y + 8, pw - p * 2, lh: 16)
            para("Pinch to zoom, drag to move. Tap a speck to choose it.", px + p, yb + 8, pw - p * 2, lh: 16, color: Ink.cream)
        }
    }

    private func drawChart() {
        let cx = ((L + R) / 2).rounded()
        button("Back", L, UI.s3, 72, 32, size: UI.body) { [unowned self] in self.screen = .logbook }
        text("Choose a word", L + 84, UI.s3, 300, 32, size: UI.head, weight: 800, serif: true)
        let pw = min(500, R - L), px = cx - pw / 2
        paper(px, 54, pw, 88)
        if typed.isEmpty { text("Type a noun", px, 60, pw, 44, size: UI.display, weight: 800, color: Ink.inkMute, align: 1, alpha: 0.6, serif: true) }
        else {
            let n = Double(typed.count), x0 = cx - n * 20 + 2
            for (i, ch) in typed.enumerated() { tile(String(ch).uppercased(), x0 + Double(i) * 40, 62, 36, 42, size: 24, landmark: i == 0 && lex.isLandmark(typed)) }
        }
        var ok = false
        var msg = "Any noun of 3 to 9 letters has its own island. Harder words make harder islands."
        if typed.count >= MIN_WORD {
            let t = wordTier(typed)
            if lex.isLandmark(typed) { ok = true; msg = "\(difficultyName(t)) island · \(factionNames[factionOf(typed)])" }
            else if lex.isWord(typed) { msg = "\(typed.uppercased()) is not a noun, so it has no island." }
            else { msg = "\(typed.uppercased()) is not in the word list." }
        } else if !typed.isEmpty { msg = "Keep going: 3 letters or more." }
        text(fit(msg, pw - 24, UI.body, bold: ok), px + 12, 110, pw - 24, 24, size: UI.body, weight: ok ? 800 : 500, color: ok ? 0x8a5a10 : Ink.inkMute, align: 1)
        // a keyboard laid out as on the phone, the delete key where the hand expects it
        let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        for (ri, row) in rows.enumerated() {
            let x0 = cx - Double(row.count) * 26 - (ri == 2 ? 26 : 0)
            for (i, ch) in row.enumerated() {
                let x = x0 + Double(i) * 52, y = 154.0 + Double(ri) * 48
                tile(String(ch).uppercased(), x + 2, y, 48, 44, size: 20)
                hit(x, y - 2, 52, 48, label: String(ch).uppercased()) { [unowned self] in if self.typed.count < 9 { self.typed.append(ch); self.buzz(0) } }
            }
        }
        button("Delete", cx + 7 * 26 - 26 + 6, 250, 98, 44, style: typed.isEmpty ? 2 : 0) { [unowned self] in if !self.typed.isEmpty { self.typed.removeLast() } }
        let w = typed
        button(ok ? "Sail to \(w.uppercased())" : "Sail", cx - 130, 310, 260, 48, style: ok ? 1 : 2, size: UI.title) { [unowned self] in self.start(w) }
    }

    private func tileXY(_ c: Int, _ r: Int) -> (Double, Double) { return (Double(MAP_X0 + c * TILE), MAP_Y + Double(r * TILE)) }

    /// A stone drawn with its tile's top-left corner at (tx, ty).
    private func ring(_ cx: Double, _ cy: Double, _ r: Double, _ col: UInt32, _ a: Double, lw: Double = 1.5) {
        stroke(cx - r, cy - r, r * 2, r * 2, col, a, r: r, lw: lw)
    }
    /// The name under which a landmark's picture is kept. The picture is painted the first time it is asked for.
    private func landmarkPicture(_ s: Landmark, bearing: Bool) -> String {
        let combos = s.combos
        let key = landmarkKey(kind: s.kind, powers: s.powers, combos: combos, bearing: bearing, kin: s.kin, letter: s.initial)
        if images[key] == nil { images[key] = (renderLandmark(kind: s.kind, powers: s.powers, combos: combos, bearing: bearing, kin: s.kin, letter: s.initial), 1) }
        return key
    }
    /// A stone drawn with its tile's top-left corner at (tx, ty). The picture is built from the stone's kind, its powers
    /// and its combos, so two stones look alike only if they are alike.
    private func drawLandmarkAt(_ s: Landmark, _ tx: Double, _ ty: Double, ghost: Bool = false, bearing: Bool = false) {
        let x = tx + 2, y = ty - 2
        let a = ghost ? 0.7 : 1.0
        let key = landmarkPicture(s, bearing: bearing)
        let live = !ghost && s.c >= 0
        let night = game?.phase == .night
        if live && (night || selected == s.cell) {
            // what a stone gives off to others shows around it
            let pulse = 0.5 + 0.5 * sin(clock * 3 + Double(s.c + s.r))
            if s.has(.light) { ring(x + 10, y + 12, 16 + pulse * 2, Power.light.colour, 0.4) }
            if s.has(.healer) { ring(x + 10, y + 12, 13 + pulse * 5, Power.healer.colour, 0.45 * (1 - pulse * 0.6)) }
            if s.has(.weaken) { ring(x + 10, y + 12, 18 - pulse * 3, 0x3a2f5a, 0.5, lw: 2.5) }
            if s.has(.inspire) { ring(x + 10, y + 12, 20, Power.inspire.colour, 0.25 + 0.2 * pulse, lw: 1) }
            if s.has(.toll) && night { ring(x + 10, y + 12, 14 + (clock * 14).truncatingRemainder(dividingBy: 14), Power.toll.colour, 0.3, lw: 1) }
        }
        // its shadow falls south-east, longest at the foot
        rect(x + 2, y + 23, 21, 3, 0x1a2230, 0.30 * a); rect(x + 5, y + 26, 19, 2, 0x1a2230, 0.18 * a); rect(x + 20, y + 8, 3, 15, 0x1a2230, 0.22 * a); rect(x + 23, y + 12, 2, 12, 0x1a2230, 0.12 * a)
        image(key, x - Double(LANDMARK_OX), y - Double(LANDMARK_OY), Double(LANDMARK_W), Double(LANDMARK_H))
        if live && s.has(.rage) && s.hp < s.maxhp { rect(x + 1, y + 1, 18, 17, 0xe04a3a, 0.5 * (1 - Double(s.hp) / Double(max(1, s.maxhp)))) }
        if live && night && s.has(.burn) { rect(x + 4 + Double(Int(clock * 9) % 2), y + 11 - Double(Int(clock * 7) % 2), 1, 1, 0xfff0a0) }
        if live && night && s.has(.chain) && Int(clock * 6) % 3 == 0 { rect(x + 7, y + 18, 1, 2, 0xffffff) }
        if !s.tells.isEmpty {
            // a modified stone wears a badge with the number of modifiers
            rect(x + 15, y + 12, 9, 9, Ink.teal, a, r: 4.5)
            text("\(s.tells.count)", x + 15, y + 12, 9, 9, size: 7.5, weight: 800, color: Ink.dark, align: 1, alpha: a)
        }
        if !ghost && s.hp < s.maxhp {
            let f = max(0, Double(s.hp) / Double(max(1, s.maxhp)))
            rect(x + 1, y + 26, 18, 4, 0x1d2836)
            rect(x + 2, y + 27, max(1, 16 * f), 2, f > 0.5 ? Ink.green : f > 0.25 ? Ink.amber : Ink.red)
        }
        if !ghost && struck.contains(s.cell) { rect(x, y, 20, 25, 0xffffff, 0.35) }
    }
    /// The island is never quite still: light moves on the open sea, and flecks of bare paper drift in from the unwritten edge.
    private func drawIdle(_ g: Game) {
        if idleFor != g.word {
            idleFor = g.word; seaSpots = []; edgeSpots = []
            for r in 0..<ROWS { for c in 0..<COLS {
                let ch = g.at(c, r)
                if ch == "~" {
                    var open = true
                    for a in -1...1 { for b in -1...1 where g.at(c + a, r + b) != "~" { open = false } }
                    if open && hash2(c, r, 201) > 0.55 { seaSpots.append((Double(MAP_X0 + c * TILE) + hash2(c, r, 202) * 16, MAP_Y + Double(r * TILE) + hash2(c, r, 203) * 20, hash2(c, r, 204) * 6.28)) }
                } else if ch != "X" {
                    for (a, b) in fourWays where g.at(c + a, r + b) == "X" && c + a >= 0 && c + a < COLS && r + b >= 0 && r + b < ROWS {
                        edgeSpots.append((Double(MAP_X0 + (c + a) * TILE) + 12, MAP_Y + Double((r + b) * TILE) + 12, Double(-a), Double(-b), hash2(c, r, 205)))
                    }
                }
            } }
        }
        for (x, y, ph) in seaSpots {
            let k = sin(clock * 0.9 + ph)
            if k > 0.55 { rect(x, y, 5, 1, 0xbfd8cc, (k - 0.55) * 1.6) }
        }
        for (x, y, dx, dy, ph) in edgeSpots {
            let t = (clock * 0.11 + ph).truncatingRemainder(dividingBy: 1)
            let side = (ph * 37).truncatingRemainder(dividingBy: 1) * 22 - 11
            let px = (x + dx * (8 + t * 44) + dy * side).rounded(), py = (y + dy * (8 + t * 44) + dx * side + sin(clock + ph * 9) * 2).rounded()
            rect(px, py, 2, 2, 0xf2ecda, 0.85 * (1 - t) * min(1, t * 6))
        }
    }
    private var idleFor = ""
    private var seaSpots: [(Double, Double, Double)] = []
    private var edgeSpots: [(Double, Double, Double, Double, Double)] = []
    /// A power's seal, the same shape that is set into the landmark, drawn at interface size.
    private func seal(_ p: Power, _ x: Double, _ y: Double, _ px: Double) {
        guard let g = sealGlyph[p] else { return }
        let raw = RGB(p.colour), lum = (Int(raw.r) * 3 + Int(raw.g) * 6 + Int(raw.b)) / 10
        func lift(_ v: UInt8, _ t: Double) -> Int { return Int(Double(v) * (1 - t) + 255 * t) }
        let t = lum < 90 ? 0.55 : lum < 150 ? 0.3 : 0.0
        let col = UInt32(lift(raw.r, t)) << 16 | UInt32(lift(raw.g, t)) << 8 | UInt32(lift(raw.b, t))
        for (gy, row) in g.enumerated() { for (gx, ch) in row.enumerated() where ch == "#" { rect(x + Double(gx) * px, y + Double(gy) * px, px + 0.05, px + 0.05, col) } }
    }
    private func kindColour(_ k: Character) -> UInt32 {
        return k == "N" ? 0xa98660 : Ink.brass
    }
    private func drawLandmark(_ s: Landmark, ghost: Bool = false) {
        let (tx, ty) = tileXY(s.c, s.r)
        drawLandmarkAt(s, tx, ty, ghost: ghost, bearing: !ghost && (game?.inBearing(s.cell) ?? false))
    }

    /// The area a stone covers: a disc, with the walkable tiles inside it lit so it reads against the grid.
    private func rangeDisc(_ c: Int, _ r: Int, _ reach: Double, gather: Bool = false) {
        guard reach > 0, let g = game else { return }
        let T = Double(TILE)
        let (x, y) = tileXY(c, r)
        let rad = (reach + 0.5) * T
        let n = Int(reach + 1)
        for dr in -n...n {
            for dc in -n...n where Game.inRange(reach, c, r, c + dc, r + dr) && !(dc == 0 && dr == 0) {
                let ch = g.at(c + dc, r + dr)
                let (px, py) = tileXY(c + dc, r + dr)
                if gather {
                    // a harvester's circle: the resource tiles it reaches are the ones that matter
                    if ch == "o" || ch == "s" || ch == "g" { stroke(px + 1, py + 1, T - 2, T - 2, Ink.amber, 1, lw: 2) }
                } else if ch == "." || ch == "=" {
                    rect(px + 1, py + 1, T - 2, T - 2, 0xfff6dc, 0.14)
                }
            }
        }
        rect(x + T / 2 - rad, y + T / 2 - rad, rad * 2, rad * 2, 0xfff6dc, 0.07, r: rad)
        stroke(x + T / 2 - rad, y + T / 2 - rad, rad * 2, rad * 2, Ink.amber, 0.9, r: rad, lw: 1.5)
    }
    /// A name or a word pinned to something on the map. Names are paper tags; what is said under a moving finger
    /// (a refusal, a bonus) is a dark chip so its colour reads. Returns nil, drawing nothing, if it would cover `avoid`.
    @discardableResult
    private func mapLabel(_ s: String, _ cx: Double, _ y: Double, color: UInt32 = Ink.cream, avoid: [(Double, Double, Double, Double)] = [], chosen: Bool = false) -> (Double, Double, Double, Double)? {
        let h = UI.tagSmall, w = (tw(s, UI.micro, bold: true) + 10).rounded(.up)
        let x = min(SCREEN_W - safeR - w - 2, max(safeL + 2, (cx - w / 2).rounded()))
        let yy = max(MAP_Y + 2, y)
        for b in avoid where x < b.0 + b.2 + 1 && x + w > b.0 - 1 && yy < b.1 + b.3 + 1 && yy + h > b.1 - 1 { return nil }
        if color == Ink.cream {
            tag(s, x, yy, w: w, small: true)
            if chosen { stroke(x - 1, yy - 1, w + 2, h + 1, Ink.amber, 1, r: 3, lw: 1.5) }
        } else {
            rect(x, yy, w, h, Ink.panel, 0.94, r: 3)
            text(s, x, yy, w, h, size: UI.micro, weight: 800, color: color, align: 1)
        }
        return (x, yy, w, h)
    }

    private func drawPlay() {
        guard let g = game else { screen = .logbook; drawLogbook(); return }
        let T = Double(TILE)
        if images["map"] == nil || terrainSeen != g.terrainVersion { refreshDay() }
        image("map", 0, MAP_Y, Double(MAP_W), Double(MAP_H))
        drawIdle(g)
        let day = g.phase == .day
        // the card is worked out once a frame, here; nothing below changes what cardSpec reads, so the labels, the lane
        // counts and the message are all placed against this one
        let card = cardSpec(g)
        cardNow = card
        let cardAvoid: [(Double, Double, Double, Double)] = card.map { [($0.x, $0.y, $0.w, $0.h)] } ?? []
        // resource labels
        var seenRes = Set<Character>()
        for r in 0..<ROWS { for c in 0..<COLS {
            let ch = g.at(c, r)
            if (ch == "o" || ch == "s" || ch == "g") && !seenRes.contains(ch) {
                seenRes.insert(ch)
                let (x, y) = tileXY(c, r)
                // above its first tile, or under it where the island's slip or a card is in the way
                let name = ch == "o" ? "INK" : ch == "s" ? "TIMBER" : "SHELLS", clear = cardAvoid + [hudRect(g)]
                if mapLabel(name, x + T / 2, r == 0 ? y + 2 : y - 11, avoid: clear) == nil { mapLabel(name, x + T / 2, y + T + 2, avoid: clear) }
            }
        } }
        // routes and lanes
        if day {
            var shown = routes
            if dragging, !dragIsModifier, let (cell, ok) = dragTarget(), ok {
                var from: Cell? = nil
                if case .move(let f)? = dragItem { from = f }
                if liveRoutesFor != cell || liveRoutes == nil { liveRoutes = g.routes(ifLandmarkAt: cell, without: from); liveRoutesFor = cell }
                shown = liveRoutes ?? routes
            } else { liveRoutes = nil; liveRoutesFor = nil }
            for p in shown where p.count > 1 {
                for i in 1..<p.count {
                    let (x1, y1) = tileXY(p[i - 1].c, p[i - 1].r), (x2, y2) = tileXY(p[i].c, p[i].r)
                    line(x1 + T / 2, y1 + T / 2, x2 + T / 2, y2 + T / 2, 0xfff6dc, 0.6, lw: 1.5, dash: 3)
                }
            }
            var placedPills: [(Double, Double, Double, Double)] = []
            pills = []
            for l in g.island.lanes {
                let (x, y) = tileXY(l.c, l.r)
                let n = g.laneCount(l, night: g.night)
                let px0 = min(SCREEN_W - safeR - 66, max(safeL + 2, x + (l.side == "E" ? 18 : l.side == "W" ? -52 : -19)))
                let py0 = min(MAP_Y + Double(MAP_H) - 20, max(MAP_Y + 2, y + (l.side == "N" ? -15 : l.side == "S" ? 22 : 3)))
                var px = px0, py = py0, found = false
                var busy = reserved(g, card) + placedPills
                for st in g.landmarks { let (sx, sy) = tileXY(st.c, st.r); busy.append((sx, sy - 8, 24, 34)) }      // never on a stone
                search: for (dx, dy) in [(0.0, 0.0), (0, 20), (0, -20), (66, 0), (-66, 0), (0, 40), (0, -40), (66, 20), (-66,
                    -20), (66, -20), (-66, 20), (132, 0), (-132, 0), (0, 60), (0, -60), (198, 0), (-198, 0), (132, 40), (-132,
                    40), (0, 80), (0, -80), (264, 0), (-264, 0), (198, 60), (-198, 60)] {
                    let cx = min(SCREEN_W - safeR - 66, max(safeL + 2, px0 + dx)), cy = min(MAP_Y + Double(MAP_H) - 20, max(MAP_Y + 2, py0 + dy))
                    for b in busy where cx < b.0 + b.2 + 2 && cx + 64 > b.0 - 2 && cy < b.1 + b.3 + 2 && cy + 18 > b.1 - 2 { continue search }
                    px = cx; py = cy; found = true
                    break
                }
                // nowhere clear of the title, the card and the stones: leave it out (the total is on Begin night)
                if !found { continue }
                placedPills.append((px, py, 64, 18))
                pills.append((px, py, n))
            }
        }
        // what is being placed, and where
        var ghost: Landmark? = nil
        var ghostBad = false
        var floating: Landmark? = nil
        var tellTarget: Cell? = nil
        var carried: String = armedFree ?? word
        var moving: Cell? = nil
        if dragging, case .move(let from)? = dragItem, let st = g.landmark(from.c, from.r) { carried = st.word; moving = from }
        var dropAt: Cell? = nil
        let modDrag = dragging && dragIsModifier
        if day && dragging && tileDrag == nil {
            let kind = lex.kind(carried)
            if let (cell, ok) = dragTarget() {
                dropAt = cell
                if modDrag { tellTarget = cell; ghostBad = !ok }
                else if let k = kind, k != "-" { ghost = Landmark(word: carried, c: cell.c, r: cell.r, kind: k); ghostBad = !ok }
                else { tellTarget = cell; ghostBad = true }
            }
            let k: Character = kind == "-" ? "X" : kind ?? "X"
            if ghost == nil || ghostBad { floating = Landmark(word: carried.isEmpty ? "?" : carried, c: 0, r: 0, kind: k) }
        } else if day, let p = pending, g.isOpen(p.c, p.r), let k = lex.kind(carried), k != "-", !asModifier {
            ghost = Landmark(word: carried, c: p.c, r: p.r, kind: k)
        }
        if let s = selected, let st = g.landmark(s.c, s.r), !dragging { rangeDisc(st.c, st.r, st.reach, gather: st.kind == "N") }
        if let s = ghost, !ghostBad { rangeDisc(s.c, s.r, s.reach, gather: s.kind == "N") }
        // stones, back to front
        for s in g.landmarks.sorted(by: { ($0.r, $0.c) < ($1.r, $1.c) }) { drawLandmark(s, ghost: moving == s.cell) }
        if let s = selected, let st = g.landmark(s.c, s.r), !dragging {
            let (x, y) = tileXY(s.c, s.r)
            stroke(x - 1, y - 5, 26, 30, Ink.amber, 1, r: 2, lw: 1.5)
            // names keep clear of the card, the island's slip and the lane counts
            var taken: [(Double, Double, Double, Double)] = cardAvoid + [hudRect(g)] + (day ? pills.map { ($0.0, $0.1, 64.0, 18.0) } : [])
            if let r0 = mapLabel(st.word.uppercased(), x + T / 2, y - 20, chosen: true) ?? mapLabel(st.word.uppercased(), x + T / 2, y + 27, chosen: true) { taken.append(r0) }
            // the other stones' names go wherever they do not cover a name already shown: above, else below
            for o in g.landmarks where o !== st {
                let (ox, oy) = tileXY(o.c, o.r)
                if let r1 = mapLabel(o.word.uppercased(), ox + T / 2, oy - 19, avoid: taken) ?? mapLabel(o.word.uppercased(), ox + T / 2, oy + 26, avoid: taken) { taken.append(r1) }
            }
        }
        if day && dragging && tileDrag == nil && !modDrag, let ini = carried.first, lex.isLandmark(carried) {
            // where this word would complete a line with stones already standing
            var seenSpot = Set<Cell>()
            for st in g.landmarks { for (a, b) in fourWays {
                let t = Cell(st.c + a, st.r + b)
                if seenSpot.contains(t) || !g.isOpen(t.c, t.r) || t == dropAt { continue }
                seenSpot.insert(t)
                if g.bearingPreview(ini, at: t, ignoring: moving) != nil {
                    let (lx, ly) = tileXY(t.c, t.r)
                    stroke(lx + 7, ly + 7, T - 14, T - 14, Ink.amber, 0.9, r: 2, lw: 1.5); rect(lx + 10, ly + 10, T - 20, T - 20, Ink.amber, 0.9)
                }
            } }
        }
        if let s = ghost {
            let (x, y) = tileXY(s.c, s.r)
            if dragging {
                if !ghostAOn { ghostAX = dragX - 12; ghostAY = dragY - dragLift - 12; ghostAOn = true }
                ghostTX = x; ghostTY = y
            }
            if !ghostBad { if dragging { drawLandmarkAt(s, ghostAX, ghostAY, ghost: true) } else { drawLandmark(s, ghost: true) } }
            stroke(x, y, T, T, ghostBad ? Ink.red : Ink.amber, 1, lw: 2)
            if ghostBad { rect(x, y, T, T, Ink.red, 0.3); if dragging { mapLabel(g.landmark(s.c, s.r) != nil ? "TAKEN" : "BLOCKED", x + T / 2, y - 16, color: 0xffb4a6) } }
            else if let b = g.bearingPreview(s.initial, at: s.cell, ignoring: moving) { mapLabel("\(b.word.uppercased()) +\(b.bonus)", x + T / 2, y - 19, color: Ink.amber) }
            else if dragging && s.kind == "N" {
                // say what this harvester would bring in from here
                let got = g.gather(c: s.c, r: s.r, reach: s.reach, cap: s.yields)
                let parts = ["tar", "salt", "glass"].compactMap { k -> String? in let v = got[k] ?? 0; return v > 0 ? App.resName(k).uppercased() : nil }
                mapLabel(parts.isEmpty ? "NOTHING IN RANGE" : parts.joined(separator: " "), x + T / 2, y - 19, color: parts.isEmpty ? 0xffb4a6 : Ink.amber)
            }
            else if dragging {
                mapLabel(s.word.uppercased(), x + T / 2, y - 19)
            }
        }
        if modDrag {
            // every stone is a possible target for a modifier
            for st in g.landmarks where tellTarget != st.cell {
                let (x, y) = tileXY(st.c, st.r)
                stroke(x - 1, y - 5, 26, 30, Ink.teal, 0.55, r: 2, lw: 1)
            }
        }
        if let c = tellTarget {
            let (x, y) = tileXY(c.c, c.r)
            stroke(x - 2, y - 6, 28, 32, ghostBad ? Ink.red : Ink.teal, 1, r: 3, lw: 2.5)
            if !ghostBad { mapLabel(g.tellingEffect(carried, on: g.landmark(c.c, c.r)).uppercased(), x + T / 2, y - 20, color: Ink.teal) }
            else if dragging { mapLabel(modDrag ? "NEEDS A LANDMARK" : "NOT A LANDMARK WORD", x + T / 2, y - 18, color: 0xffb4a6) }
        }
        // gaps and shots
        if g.phase == .night {
            let t = min(1, max(0, beat))
            for (from, to, splash) in shots where t < 0.6 {
                // a shot wears the colours of what it carries; chained shots jump in a zigzag; a burst rings where it lands
                let (x1, y1) = tileXY(from.c, from.r), (x2, y2) = tileXY(to.c, to.r)
                let st = g.landmark(from.c, from.r)
                var cols: [UInt32] = []
                if let st = st { for p in [Power.burn, .poison, .slow, .chain, .push, .leech, .reap] where st.has(p) { cols.append(p.colour) } }
                else { cols = [Power.chain.colour] }
                if cols.isEmpty { cols = [splash ? Ink.teal : Ink.amber] }
                let sx = x1 + T / 2, sy = st == nil ? y1 + T / 2 : y1 + 6, ex = x2 + T / 2, ey = y2 + T / 2
                let jag = (st?.has(.chain) ?? true) ? 4.0 : 0.0
                let segs = max(cols.count * 2, jag > 0 ? 4 : 1)
                let lw = (st?.has(.pierce) ?? false) ? 3.5 : splash ? 3.0 : 2.0
                let len = max(1, ((ex - sx) * (ex - sx) + (ey - sy) * (ey - sy)).squareRoot())
                var px = sx, py = sy
                for k in 1...segs {
                    let f = Double(k) / Double(segs)
                    var qx = sx + (ex - sx) * f, qy = sy + (ey - sy) * f
                    if jag > 0 && k < segs { let off = k % 2 == 0 ? jag : -jag; qx += -(ey - sy) / len * off; qy += (ex - sx) / len * off }
                    line(px, py, qx, qy, cols[(k - 1) % cols.count], 1 - t / 0.6, lw: lw)
                    px = qx; py = qy
                }
                if splash { let rr = 8 + 16 * t; ring(ex, ey, rr, cols[0], (1 - t / 0.6) * 0.8, lw: 2) }
            }
            for gp in g.erasures {
                let (x1, y1) = tileXY(gp.from.c, gp.from.r), (x2, y2) = tileXY(gp.p.c, gp.p.r)
                let e = t * t * (3 - 2 * t)
                let cx = x1 + (x2 - x1) * e + T / 2, cy = y1 + (y2 - y1) * e + T / 2
                let key = "er-\(gp.kind)"
                if images[key] == nil { images[key] = (renderErasure(gp.kind), 1) }
                let n = Double(erasureSize(gp.kind))
                let jx = gp.kind == 3 ? 0 : Double((gp.id * 7) % 5) - 2, jy = gp.kind == 3 ? 0 : Double((gp.id * 3) % 5) - 2
                let bob = gp.stun > 0 ? 0 : sin(clock * 5 + Double(gp.id)) * 1.0
                rect(cx - n / 4 + jx + 1, cy + n / 4 + jy, n / 2, 4, Ink.shadow, 0.26, r: 2)
                image(key, cx - n / 2 + jx, cy - n / 2 + jy + bob, n, n)
                // what has been done to it sits above it, one pip each
                var marks: [UInt32] = []
                if gp.burn > 0 { marks.append(Power.burn.colour) }
                if gp.poison > 0 { marks.append(Power.poison.colour) }
                if gp.slow > 0 { marks.append(Power.slow.colour) }
                if gp.stun > 0 { marks.append(Power.toll.colour) }
                if gp.cursed > 0 { marks.append(Power.curse.colour) }
                for (k, col) in marks.enumerated() {
                    let mx = cx + jx - Double(marks.count) * 3 + Double(k) * 6
                    rect(mx, cy - n / 2 + jy - 5, 5, 5, 0x16202e); rect(mx + 1, cy - n / 2 + jy - 4, 3, 3, col)
                }
                if gp.hp < gp.maxhp && gp.kind != 3 {
                    let f = max(0, Double(gp.hp) / Double(gp.maxhp)), bw = n * 0.6
                    rect(cx - bw / 2 + jx - 1, cy + n / 2 + jy - 4, bw + 2, 4, 0x16202e); rect(cx - bw / 2 + jx, cy + n / 2 + jy - 3, bw * f, 2, Ink.red)
                }
            }
            if let boss = g.erasures.first(where: { $0.kind == 3 }) {
                // the Deletion's health, where it cannot be missed
                let f = max(0, Double(boss.hp) / Double(max(1, boss.maxhp)))
                let b = bossRect(g)
                panel(b.0, b.1, b.2, b.3)
                caps("Deletion", b.0 + 10, b.1 + 4, 64, color: Ink.cream)
                rect(b.0 + 76, b.1 + 7, b.2 - 86, 6, Ink.well, 1, r: 3); rect(b.0 + 76, b.1 + 7, max(3, (b.2 - 86) * f), 6, Ink.red, 1, r: 3)
            }
        }
        for p in pops {
            let a = min(1, max(0, 1 - (clock - p.4) / 0.7))
            text(p.2, p.0 - 20, p.1 - 8 - (1 - a) * 14, 40, 12, size: UI.micro, weight: 800, color: p.3, align: 1, alpha: a)
        }
        // lane counts go on last, over anything else on the map, and were placed clear of stones and panels
        if day && !dragging {
            let tr = toastRect(card)
            for p in pills {
                if let t = tr, p.0 < t.0 + t.2 && p.0 + 64 > t.0 && p.1 < t.1 + t.3 && p.1 + 18 > t.1 { continue }
                // a count is a pill: how many erasures this lane sends tonight
                shadow(p.0, p.1, 64, 18, r: 9, 0.3)
                rect(p.0, p.1, 64, 18, Ink.red, 1, r: 9)
                text(p.2 == 1 ? "1 erasure" : "\(p.2) erasures", p.0, p.1, 64, 18, size: UI.label, weight: 800, color: 0xfff4ea, align: 1)
            }
        }
        // passing effects
        for f in fx {
            let p = min(1, max(0, (clock - f.t0) / f.dur))
            switch f.kind {
            case 0:
                let grow = 4 + 10 * p
                stroke(f.x - grow, f.y - grow, T + 2 * grow, T + 2 * grow, 0xfff6dc, 0.9 * (1 - p), r: 4, lw: 2)
                rect(f.x + 2, f.y - 2, 20, 25, 0xffffff, 0.5 * (1 - p))
            case 1:
                let sz = 10 + 14 * p
                stroke(f.x + T / 2 - sz / 2, f.y + T / 2 - sz / 2, sz, sz, 0xece6d4, 0.9 * (1 - p), lw: 1.5)
            case 2:
                rect(f.x, f.y, T, T, Ink.red, 0.55 * (1 - p))
                if !f.s.isEmpty && !underHUD(f.x, f.y - 22) { text(f.s, f.x - 30, f.y - 8 - 14 * p, T + 60, 12, size: UI.micro, weight: 800, color: 0xffb4a6, align: 1, alpha: 1 - p * p) }
            case 4:
                if !underHUD(f.x, f.y - 26) { text(f.s, f.x - 30, f.y - 10 - 16 * p, T + 60, 12, size: UI.micro, weight: 800, color: Ink.amber, align: 1, alpha: 1 - p * p) }
            default: break
            }
        }
        hit(0, MAP_Y, SCREEN_W, Double(MAP_H)) { [unowned self] in self.tapMap(self.lastX, self.lastY) }
        if !dragging { drawHUD(g) }
        if day { drawDayBar(g); drawCoach(g) } else if g.phase == .dawn { drawDawnBar(g) } else { drawNightBar(g) }
        if let c = card { drawCard(g, c) }
        drawToast(card)
        if dragging {
            // a stem from the finger to where the word will land, so the lift above the finger reads as intended
            if let c = dropAt {
                let (x, y) = tileXY(c.c, c.r)
                line(dragX, dragY - 6, x + T / 2, y + T / 2 + 6, ghostBad ? Ink.red : modDrag ? Ink.teal : Ink.amber, 0.7, lw: 1.5, dash: 2)
            }
            if let s = floating {
                if modDrag {
                    // a modifier rides the finger as a paper tag: it is written onto a landmark, not stood on the ground
                    let w = tw(s.word.uppercased(), UI.small, bold: true) + 16
                    tag(s.word.uppercased(), dragX - w / 2, dragY - dragLift - 10, w: w)
                } else if dropAt == nil { drawLandmarkAt(s, dragX - 12, dragY - dragLift - 12, ghost: true); ghostAX = dragX - 12; ghostAY = dragY - dragLift - 12; ghostAOn = true }
            }
        }
        if g.phase == .won || g.phase == .lost { drawDawn(g) }
    }

    private func describe(_ g: Game, _ c: Int, _ r: Int) -> (String, String) {
        if let l = g.island.lanes.first(where: { $0.c == c && $0.r == r }) {
            let m = g.laneMix(l, night: g.night)
            var parts = ["\(m.plain) ordinary"]
            if m.heavy > 0 { parts.append("\(m.heavy) heavy (slow, tough)") }
            if m.quick > 0 { parts.append("\(m.quick) quick (fast, frail)") }
            return ("Lane: \(g.laneCount(l, night: g.night)) erasures tonight", parts.joined(separator: ", ") + ". They follow the dotted route.")
        }
        switch g.at(c, r) {
        case ".": return ("Open ground", "Landmarks go here. Erasures cross it.")
        case "#": return ("Rock", "Blocks landmarks and erasures.")
        case "T": return ("Pines", "Block landmarks and erasures.")
        case "w": return ("Channel", "Water. Erasures can only cross at a bridge.")
        case "=": return ("Bridge", "Erasures cross the channel here. Landmarks cannot stand on it.")
        case "X": return ("The Margin", "The pale edge where the chart runs out. Erasures come out of it at the red lanes.")
        case "o": return ("Ink seep", "Any landmark with this in its range gathers 1 ink at dawn; a Material (SAND, IRON, CLAY) gathers much more.")
        case "s": return ("Driftwood", "Any landmark with this in its range gathers 1 timber at dawn; a Material (SAND, IRON, CLAY) gathers much more.")
        case "g": return ("Shell bed", "Any landmark with this in its range gathers 1 shells at dawn; a Material (SAND, IRON, CLAY) gathers much more.")
        default: return ("Sea", "Nothing crosses open sea.")
        }
    }

    /// The landmark standing nearest a point of the screen, if one stands within 0.85 of a tile of it (measured to a
    /// spot a little above the tile's centre, where the landmark is drawn). Of two equally near, the earlier set down.
    private func landmarkNear(_ g: Game, _ x: Double, _ y: Double) -> Landmark? {
        let fx0 = (x - Double(MAP_X0)) / Double(TILE), fy0 = (y - MAP_Y) / Double(TILE)
        var near: Landmark? = nil
        var nd = 0.85 * 0.85
        for st in g.landmarks {
            let d = (Double(st.c) + 0.5 - fx0) * (Double(st.c) + 0.5 - fx0) + (Double(st.r) + 0.4 - fy0) * (Double(st.r) + 0.4 - fy0)
            if d < nd { nd = d; near = st }
        }
        return near
    }
    /// A tap on the map: select a stone, read a tile, or place by tapping the same open tile twice.
    private func tapMap(_ x: Double, _ y: Double) {
        guard screen == .play, let g = game else { return }
        let c = Int(floor((x - Double(MAP_X0)) / Double(TILE))), r = Int((y - MAP_Y) / Double(TILE))
        if c < 0 || r < 0 || c >= COLS || r >= ROWS { return }
        if g.phase != .day {
            // at night you can still look at a stone
            if g.phase == .night {
                var pick: Cell? = g.landmark(c, r) != nil ? Cell(c, r) : nil
                if pick == nil { pick = landmarkNear(g, x, y)?.cell }
                selected = pick
                if pick != nil { buzz(0) }
            }
            return
        }
        confirmLeave = false
        let cell = Cell(c, r)
        let carried = armedFree ?? word
        if g.landmark(c, r) != nil {
            pending = nil
            if asModifier {
                if selected == cell { commit(word, free: false, at: cell, modifier: true) }
                else { selected = cell; inspect = nil; buzz(0); if let st = g.landmark(c, r) { say("Tap \(st.word.uppercased()) again to use \(word.uppercased()) on it") } }
            } else { selected = cell; inspect = nil; note = ""; buzz(0) }
            return
        }
        if carried.isEmpty {
            // nothing in hand: a tap just beside a stone still selects it, since a tile is a small target
            if let st = landmarkNear(g, x, y) { selected = st.cell; inspect = nil; pending = nil; buzz(0); return }
        }
        selected = nil
        if carried.isEmpty || !lex.isLandmark(carried) || !g.isOpen(c, r) || asModifier {
            pending = nil; note = ""
            if asModifier || (!carried.isEmpty && lex.isWord(carried) && !lex.isLandmark(carried)) { say("\(carried.uppercased()) is a modifier: drop it on a landmark", bad: true) }
            else if !carried.isEmpty && lex.isLandmark(carried) { say("Landmarks need open ground", bad: true) }
            else { inspect = describe(g, c, r) }
            return
        }
        if pending == cell { commit(carried, free: armedFree != nil, at: cell, modifier: false) }
        else { pending = cell; buzz(0); say("Tap the tile again to place \(carried.uppercased())") }
    }

    /// What the player calls each resource, and its colour.
    /// The colour of a difficulty: one for each of its four names.
    static func tierColour(_ t: Int) -> UInt32 { return t <= 2 ? 0x5d8a34 : t <= 4 ? 0xc0851f : t <= 6 ? 0xb5602a : 0xa83a2c }
    static func resName(_ k: String) -> String { return k == "tar" ? "ink" : k == "salt" ? "timber" : "shells" }
    static func resColour(_ k: String) -> UInt32 { return k == "tar" ? 0x2a3350 : k == "salt" ? 0xa8855e : 0xf0b8c8 }
    private func storesRect() -> (Double, Double, Double, Double) { return (safeL + 4, 22, 196, 15) }
    /// The island's name and night, as the slip says them.
    private func hudTitle(_ g: Game) -> String { return "\(g.word.uppercased()) · \(difficultyName(g.tier)) · Night \(g.night)\(g.endless ? "" : " of \(NIGHTS)")" }
    /// What is in store: swatch, name and count for timber, ink and shells.
    private func storeCells(_ g: Game) -> [(UInt32, String, String)] {
        return ["salt", "tar", "glass"].map { (App.resColour($0), App.resName($0).capitalized, "\(g.res[$0] ?? 0)") }
    }
    /// The map's top-left corner: the menu key, and beside it one paper slip with the island's name over its stores.
    private func hudRect(_ g: Game) -> (Double, Double, Double, Double) {
        var sw = -10.0
        for c in storeCells(g) { sw += 11 + tw(c.1, UI.label) + 3 + tw(c.2, UI.small, bold: true) + 10 }
        let w = max(sw, tw(hudTitle(g), UI.small, bold: true)) + 20
        return (L, 6, 44 + w.rounded(.up), 40)
    }
    private func drawHUD(_ g: Game) {
        let r = hudRect(g)
        button("", r.0, r.1, 40, 40, tap: "Menu") { [unowned self] in
            self.pausedBeforeMenu = g.phase == .night ? self.paused : false
            if g.phase == .night { self.paused = true }
            self.showMenu = true; self.confirmLeave = false
        }
        for k in 0..<3 { rect(r.0 + 12, r.1 + 12 + Double(k) * 6, 16, 2, Ink.cream, 1, r: 1) }
        let x = r.0 + 44, w = r.2 - 44
        shadow(x, r.1, w, r.3, 0.28)
        rect(x, r.1, w, r.3, Ink.paper, 0.97, r: UI.radius); rect(x + 2, r.1 + r.3 - 1.5, w - 4, 1.5, Ink.paperD)
        text(hudTitle(g), x + 10, r.1 + 1, w - 20, 19, size: UI.small, weight: 800, color: Ink.ink)
        rect(x + 8, r.1 + 20, w - 16, 0.75, Ink.inkMute, 0.35)
        var cx = x + 10
        for c in storeCells(g) {
            rect(cx, r.1 + 26, 7, 7, c.0, 1, r: 1.5); stroke(cx, r.1 + 26, 7, 7, Ink.ink, 0.6, r: 1.5)
            let nw = tw(c.1, UI.label), vw = tw(c.2, UI.small, bold: true)
            text(c.1, cx + 11, r.1 + 21, nw + 2, 17, size: UI.label, color: Ink.inkMute)
            text(c.2, cx + 11 + nw + 3, r.1 + 21, vw + 2, 17, size: UI.small, weight: 800, color: Ink.ink)
            cx += 11 + nw + 3 + vw + 10
        }
    }
    /// Whether a word rising from the tile at (x, y) would pass under the island's slip.
    private func underHUD(_ x: Double, _ y: Double) -> Bool {
        guard let g = game, !dragging else { return false }
        let h = hudRect(g)
        return x - 30 < h.0 + h.2 && y < h.1 + h.3
    }
    /// The Deletion's health, where it cannot be missed: top centre, clear of the island's slip.
    private func bossRect(_ g: Game) -> (Double, Double, Double, Double) {
        let h = hudRect(g)
        return (max(h.0 + h.2 + UI.s2, SCREEN_W / 2 - 110), 6, 220, 20)
    }
    /// What resources buy: the top row of the button block.
    /// Timber builds (a longer rack, better harvesters), ink improves a letter, shells buy a curio. Each key shows its
    /// price beside the swatch of what pays for it, the same swatch as on the island's slip.
    private func drawSpendRow(_ g: Game) {
        let day = g.phase == .day
        let y = row1, bw = 58.0, h = UI.row1
        func kx(_ i: Int) -> Double { return blockX + Double(i) * (bw + UI.s1) }
        let ink = g.res["tar"] ?? 0, timber = g.res["salt"] ?? 0, shells = g.res["glass"] ?? 0
        let rackFull = g.rackSize >= Game.maxRack
        button("Rack +2", kx(0), y, bw, h, style: day && !rackFull && timber >= g.rackCost ? 0 : 2, sub: rackFull ? "full" : "\(g.rackCost)", size: UI.label, swatch: rackFull ? nil : App.resColour("salt")) { [unowned self] in
            if g.buyRack() { self.refreshDay(); self.say("Your rack now holds \(g.rackSize) letters"); self.buzz(2) }
        }
        button("Harvest +1", kx(1), y, bw, h, style: day && timber >= g.harvestCost ? 0 : 2, sub: "\(g.harvestCost)", size: UI.label, swatch: App.resColour("salt")) { [unowned self] in
            if g.buyHarvest() { self.refreshDay(); self.say("Every harvester now brings in \(g.harvestAmount) at a time"); self.buzz(2) }
        }
        let canEngrave = day && ink >= g.engraveCost
        button(engraving ? "Pick one" : "Letter up", kx(2), y, bw, h, style: engraving ? 3 : canEngrave ? 0 : 2, sub: engraving ? "tap a letter" : "\(g.engraveCost)", size: UI.label, swatch: engraving ? nil : App.resColour("tar")) { [unowned self] in
            self.engraving = !self.engraving
            self.clearWord(); self.armedFree = nil; self.selected = nil
            self.say(self.engraving ? "Tap a letter to raise it a tier (Silver, Gold, Diamond) for \(g.engraveCost) ink. Each upgrade costs more than the last." : "")
        }
        let offering = !g.curioOffer.isEmpty
        let canDraft = day && (offering || (shells >= g.draftCost && g.curios.count < min(Game.maxCurios, Curio.allCases.count)))
        button(offering ? "Choose" : "Curio", kx(3), y, bw, h, style: offering ? 3 : canDraft ? 0 : 2, sub: offering ? "one waits" : "\(g.draftCost)", size: UI.label, swatch: offering ? nil : App.resColour("glass")) { [unowned self] in
            if g.curioOffer.isEmpty { if !g.openDraft() { return }; self.buzz(2); self.keepRun() }
            self.showDraft = true; self.clearWord(); self.selected = nil
        }
        let canSwap = day && g.rack.count > used.count && (g.freeSwap || g.bonusSwapLeft)
        button("Swap", kx(4), y, bw, h, style: canSwap ? 0 : 2, sub: g.freeSwap || g.bonusSwapLeft ? (g.perks.contains("swap") ? "twice a day" : "once a day") : "used today", size: UI.label) { [unowned self] in
            let held = self.used
            if g.swapRack(keeping: held) {
                // the word being spelled keeps its letters; only what is still on the rack is swapped
                let w = self.word
                self.refreshDay(); self.used = held; self.word = w
                self.say(held.isEmpty ? "Your \(g.rack.count) letters were swapped for new ones" : "Swapped the \(g.rack.count - held.count) letters on the rack. \(w.uppercased()) kept its own."); self.buzz(2)
            } else if !held.isEmpty && held.count == g.rack.count { self.say("Every letter is in your word. Put some back to swap them.", bad: true) }
        }
    }
    /// Three curios laid out, one to keep.
    private func drawDraft(_ g: Game) {
        scrim()
        let m = modal(620, 288), x = m.x, y = m.y, w = m.w, p = UI.s4
        panel(x, y, w, m.h)
        text("Choose a curio", x + p, y + 10, 220, 28, size: UI.head, weight: 800, color: Ink.amber, serif: true)
        text("It lasts for the rest of this island.", x + p, y + 38, 240, 16, size: UI.small, color: Ink.mute)
        if !g.curios.isEmpty { text(fit("Held: " + g.curios.map { $0.name }.joined(separator: ", "), w - p * 2 - 250, UI.small), x + p + 250, y + 38, w - p * 2 - 250, 16, size: UI.small, color: Ink.mute, align: 2) }
        let cw = ((w - p * 2 - UI.s2 * 2) / 3).rounded(.down), cy = y + 64, ch = 148.0
        for (i, r) in g.curioOffer.enumerated() {
            let cx = i == 2 ? x + w - p - cw : x + p + Double(i) * (cw + UI.s2)
            let keep: () -> Void = { [unowned self] in
                if g.pickCurio(i) { self.showDraft = false; self.refreshDay(); self.noteRun(g, nightOver: false); self.say("\(r.name): \(r.text)"); self.buzz(5); self.keepRun() }
            }
            paper(cx, cy, cw, ch)
            text(fit(r.name, cw - 24, UI.title, bold: true, serif: true), cx + 12, cy + 8, cw - 24, 24, size: UI.title, weight: 800, color: Ink.ink, serif: true)
            para(r.text.prefix(1).uppercased() + r.text.dropFirst(), cx + 12, cy + 36, cw - 24, lh: 15, color: Ink.inkMute, max: 5)
            hit(cx, cy, cw, ch, label: "Keep this", keep)
            button("Keep this", cx + 12, cy + ch - 46, cw - 24, 34, size: UI.body, keep)
        }
        let by = cy + ch + UI.s3
        let canRe = (g.res["glass"] ?? 0) >= g.rerollCost && Curio.allCases.count - g.curios.count > 3
        button("Three others", x + p, by, 160, 44, style: canRe ? 0 : 2, sub: g.rerollCost == 0 ? "free once a day" : "\(g.rerollCost)", swatch: g.rerollCost == 0 ? nil : App.resColour("glass")) { [unowned self] in
            if g.reroll() { self.buzz(1); self.keepRun() }
        }
        button("Decide later", x + w - p - 160, by, 160, 44) { [unowned self] in self.showDraft = false }
    }

    /// The two lines beside the word being spelled: (title, detail, detail colour).
    private func wordInfo(_ g: Game) -> (String, String, UInt32) {
        let noteCol: UInt32 = noteBad ? 0xe58a7a : Ink.amber
        if armedFree != nil {
            return ("Free starting landmark", note.isEmpty ? "Drag it to the island" : note, note.isEmpty ? Ink.amber : noteCol)
        }
        if word.isEmpty {
            if let s = selected, let st = g.landmark(s.c, s.r), let k = kinds[st.kind] ?? kinds["X"] {
                let l2 = g.phase == .day && g.canMove(st.cell) ? "Set down today: drag it to move it" : "Its card is open on the map"
                return ("\(st.word.uppercased()) · \(k.name)", note.isEmpty ? l2 : note, note.isEmpty ? Ink.mute : noteCol)
            }
            if let i = inspect { return (i.0, i.1, Ink.cream) }
            if !note.isEmpty { return ("Spell a noun", note, noteCol) }
            if possible.count == 0 { return ("No nouns in these letters", "Swap them, or draw another", Ink.amber) }
            return ("Spell a noun", g.landmarks.isEmpty ? "Tap your letters. \(possible.count) words possible." : "\(possible.count) words possible, or begin the night", Ink.mute)
        }
        let w = word
        var l1 = w.count < MIN_WORD ? "3 letters or more" : "Not a word"
        var l2 = w.count < MIN_WORD ? "Keep spelling" : "Tap a letter to take it back"
        var col = Ink.mute
        if let k = lex.kind(w) {
            if k != "-", !asModifier, let ki = kinds[k] {
                l1 = "\(ki.name) · power \(g.power(w))"
                l2 = "Drag it onto open ground"
            } else {
                let sel = selected.flatMap { g.landmark($0.c, $0.r) }
                if let gift = powerOf(w) {
                    l1 = "Modifier · \(gift.short)"
                    if let st = sel, g.giftFor(w, on: st) == nil { l1 = "Modifier · \(st.word.uppercased()) cannot use that: \(g.tellingEffect(w, on: st))" }
                } else {
                    l1 = "Modifier · \(g.tellingEffect(w))"
                }
                l2 = "Drag it onto a landmark"
            }
            col = Ink.amber
        }
        if !note.isEmpty { l2 = note; col = noteCol }
        return (l1, l2, col)
    }

    /// Free starting landmarks still to place: a strip of chrome on the map's lower-left edge, a key for each.
    private func freeKeys(_ g: Game) -> [(String, Double)] { return g.freeLandmarks.map { ($0, max(72, tw($0.uppercased(), UI.body, bold: true) + 24).rounded(.up)) } }
    private func freePanelRect(_ g: Game) -> (Double, Double, Double, Double)? {
        if g.phase != .day || g.freeLandmarks.isEmpty { return nil }
        var w = 12 + tw("FREE LANDMARKS", UI.label, bold: true) + 12
        for k in freeKeys(g) { w += k.1 + UI.s1 }
        return (L, BAR_Y - 46, min(R - L, (w + 4).rounded(.up)), 40)
    }
    private func drawFreePanel(_ g: Game, overlay: Bool) {
        guard let r = freePanelRect(g) else { return }
        panel(r.0, r.1, r.2, r.3)
        caps("Free landmarks", r.0 + 12, r.1 + 14, 110)
        var bx = r.0 + 12 + tw("FREE LANDMARKS", UI.label, bold: true) + 12
        for (f, bw) in freeKeys(g) where bx + bw <= r.0 + r.2 - 4 {
            let on = armedFree == f
            button(f.uppercased(), bx, r.1 + 4, bw, 32, style: on ? 3 : 0, size: UI.body) { [unowned self] in
                self.armedFree = on ? nil : f; self.pending = nil; self.selected = nil; self.clearWord()
                self.say(on ? "" : "Drag \(f.uppercased()) to the island, or tap a tile twice")
            }
            if !overlay { dragZones.append((bx, r.1, bw, r.3, .free(f))) }
            bx += bw + UI.s1
        }
    }
    private func drawDayBar(_ g: Game) {
        desk()
        let overlay = showHelp || showMenu
        drawFreePanel(g, overlay: overlay)
        // the word being spelled
        let tf = trayFrame
        var (l1, l2, col) = wordInfo(g)
        let carried = armedFree ?? word
        let canDrag = !carried.isEmpty && lex.isWord(carried)
        var bx = tf.x
        if let sh = fx.last(where: { $0.kind == 3 }) { let p = (clock - sh.t0) / sh.dur; bx += sin(p * 18.85) * 4 * (1 - p) }
        // a felt-lined slot cut into the desk: lit rim below, shadow under its upper lip
        rect(bx, tf.y, tf.w, tf.h, 0x4a392c, 1, r: UI.radius)
        rect(bx, tf.y, tf.w, tf.h - 1, canDrag ? 0x263a36 : Ink.well, 1, r: UI.radius)
        rect(bx + UI.radius, tf.y + 1, tf.w - UI.radius * 2, 2, Ink.shadow, 0.5)
        if canDrag { stroke(bx, tf.y, tf.w, tf.h, Ink.amber, 0.9, r: UI.radius, lw: 1.5) }
        var infoX = bx + 12, infoR = bx + tf.w - 12
        if !carried.isEmpty {
            let landmarkable = lex.isLandmark(carried)
            for (i, ch) in carried.enumerated() {
                let lx = bx + 8 + Double(i) * 30
                tile(String(ch).uppercased(), lx, tf.y + 6, 28, 32, size: 17, landmark: i == 0 && landmarkable && !asModifier, shadow: false)
                if armedFree == nil {
                    hit(lx - 1, tf.y, 30, tf.h) { [unowned self] in
                        // tap a letter of the word to put it back
                        if i < self.used.count { self.used.remove(at: i); self.word.remove(at: self.word.index(self.word.startIndex, offsetBy: i)); self.note = ""; self.pending = nil; self.buzz(0) }
                    }
                }
            }
            infoX = bx + 8 + Double(carried.count) * 30 + 8
            if !overlay && canDrag { dragZones.append((tf.x, tf.y - 4, tf.w, tf.h + 6, .word)) }
            if armedFree == nil {
                // take back the last letter: the key sits where the next letter would go
                button("", infoX - 2, tf.y + 6, 32, 32, tap: "Delete") { [unowned self] in
                    if !self.word.isEmpty { self.word.removeLast(); self.used.removeLast(); self.note = ""; self.pending = nil; self.buzz(0) }
                }
                let ax = infoX + 6, ay = tf.y + 21
                line(ax, ay, ax + 6, ay - 6, Ink.cream, 1, lw: 1.5); line(ax, ay, ax + 6, ay + 6, Ink.cream, 1, lw: 1.5)
                line(ax + 6, ay - 6, ax + 18, ay - 6, Ink.cream, 1, lw: 1.5); line(ax + 6, ay + 6, ax + 18, ay + 6, Ink.cream, 1, lw: 1.5); line(ax + 18, ay - 6, ax + 18, ay + 6, Ink.cream, 1, lw: 1.5)
                line(ax + 9, ay - 3, ax + 15, ay + 3, Ink.cream, 1, lw: 1.5); line(ax + 15, ay - 3, ax + 9, ay + 3, Ink.cream, 1, lw: 1.5)
                infoX += 40
            }
        }
        let quiet = carried.isEmpty && selected == nil && inspect == nil
        if word.isEmpty && armedFree == nil {
            // the two keys for finding a word: they give way to the word once one is being spelled
            let n = g.rack.count
            button("Hint", bx + tf.w - 62, tf.y + 6, 56, 32, style: possible.count > 0 ? 0 : 2, size: UI.body) { [unowned self] in self.giveHint(g) }
            button("Shuffle", bx + tf.w - 62 - 72, tf.y + 6, 68, 32, style: n - used.count > 1 ? 0 : 2, size: UI.body) { [unowned self] in
                self.used = g.shuffleRack(keeping: self.used); self.note = ""; self.buzz(1)
            }
            infoR = bx + tf.w - 62 - 72 - 10
        }
        let iw = max(40, infoR - infoX)
        if tw(l2, UI.small) > iw || tw(l1, UI.body, bold: true) > iw {
            // a long word leaves little room: the card has the facts, so the slot keeps only what to do next
            let ls = lines(l2, iw, UI.small)
            for (k, l) in ls.prefix(2).enumerated() { text(k == 1 ? fit(l, iw, UI.small) : l, infoX, tf.y + (ls.count > 1 ? 8 : 15) + Double(k) * 14, iw, 14, size: UI.small, color: col == Ink.mute ? Ink.cream : col) }
        } else {
            l1 = fit(l1, iw, UI.body, bold: true); l2 = fit(l2, iw, UI.small)
            text(l1, infoX, tf.y + 6, iw, 17, size: UI.body, weight: 800, color: quiet ? Ink.mute : Ink.cream)
            text(l2, infoX, tf.y + 23, iw, 15, size: UI.small, color: col)
        }
        // the rack: each letter has its own well in the desk; a letter in use leaves its well empty
        let n = g.rack.count, pitch = rackPitch(n)
        for (i, ch) in g.rack.enumerated() {
            let f = rackFrame(i, n)
            let taken = used.contains(i)
            rect(f.x - 1, f.y - 1, f.w + 2, f.h + 2, 0x4a392c, 1, r: UI.radius + 1)
            rect(f.x - 1, f.y - 1, f.w + 2, f.h + 1, Ink.well, 1, r: UI.radius + 1)
            rect(f.x + 3, f.y, f.w - 6, 2, Ink.shadow, 0.5)
            if !taken && !overlay && !engraving { dragZones.append((f.x, f.y, f.w, f.h + 2, .tile(i))) }
            if !taken && tileDrag != i {
                tile(String(ch).uppercased(), f.x, f.y, f.w, f.h - 1, size: min(26, (f.w * 0.6).rounded()), shadow: false)
                let v = g.letterValue(ch)
                let raised = v > letterValues[Int(ch.asciiValue ?? 97) - 97]
                let vw = min(14, f.w - 4)
                if raised { rect(f.x + f.w - vw - 2, f.y + f.h - 19, vw, 12, [0xc8d0d8, 0xc8d0d8, 0xe2a94a, 0x9fe8f0][min(3, g.letterTier(ch))], 1, r: 3) }
                text("\(v)", f.x + f.w - vw - 2, f.y + f.h - 19, vw - (raised ? 0 : 2), 12, size: UI.micro, weight: 800, color: raised ? Ink.dark : 0x6b6248, align: raised ? 1 : 2)
                if engraving { stroke(f.x, f.y, f.w, f.h - 1, Ink.amber, 1, r: UI.radius, lw: 2) }
            }
            // the touch target is the whole pitch and the full height of the row, so there is no dead strip between letters
            hit(f.x - (pitch - f.w) / 2, f.y - 3, pitch, f.h + 6) { [unowned self] in
                self.confirmLeave = false; self.armedFree = nil; self.note = ""; self.pending = nil; self.inspect = nil; self.selected = nil; self.buzz(0)
                if self.engraving {
                    self.engraving = false
                    if g.engrave(ch) { self.refreshDay(); self.say("\(String(ch).uppercased()) is now \(Game.tierName[max(0, g.letterTier(ch) - 1)]): worth \(g.letterValue(ch)) in new words"); self.buzz(5) }
                    else { self.say(g.tierCost(ch).map { "\(Game.tierName[g.letterTier(ch)]) costs \($0) ink" } ?? "That letter is already Diamond", bad: true) }
                    return
                }
                if let j = self.used.firstIndex(of: i) {
                    self.used.remove(at: j); self.word.remove(at: self.word.index(self.word.startIndex, offsetBy: j))
                } else if self.word.count < 9 { self.used.append(i); self.word.append(ch) }
            }
        }
        if let i = tileDrag, i < n {
            // the lifted letter rides above the finger; a bar shows where it would go
            let f = rackFrame(i, n)
            if dragY >= row2 - 2 {
                let j = tileSlot(g, dragX), tf2 = rackFrame(j, n)
                rect(j > i ? tf2.x + tf2.w + 0.5 : tf2.x - 3.5, tf2.y - 2, 3, tf2.h + 4, Ink.amber, 1, r: 1.5)
            }
            tile(String(g.rack[i]).uppercased(), dragX - f.w / 2, dragY - f.h - 6, f.w, f.h - 1, size: min(26, (f.w * 0.6).rounded()))
        }
        // buttons
        drawSpendRow(g)
        let x = blockX
        if word.isEmpty, armedFree == nil, let u = g.undoWord {
            button("Undo", x, row2, 84, UI.row2, sub: fit(u.uppercased(), 76, UI.label)) { [unowned self] in
                if let w = g.undoPlace() { self.selected = nil; self.refreshDay(); self.say("\(w.uppercased()) taken back"); self.buzz(1) }
            }
        } else {
            button("Clear", x, row2, 84, UI.row2, style: word.isEmpty ? 2 : 0, sub: "the word") { [unowned self] in self.clearWord(); self.note = "" }
        }
        let ready = !g.landmarks.isEmpty
        var coming = 0
        for l in g.island.lanes { coming += g.laneCount(l, night: g.night) }
        let weak = ready && !g.canFight
        button(weak && confirmWeak ? "Begin anyway" : "Begin night \(g.night)", x + 88, row2, blockW - 88, UI.row2, style: ready ? 1 : 2, sub: !ready ? "place a landmark first" : weak ? "none of your landmarks can attack" : "\(coming) \(coming == 1 ? "erasure is" : "erasures are") coming", size: UI.title) { [unowned self] in
            if weak && !self.confirmWeak {
                self.confirmWeak = true
                self.say("No landmark here can attack, so the night will be lost. Add one that can, or tap again.", bad: true)
                return
            }
            self.confirmWeak = false
            self.clearWord(); self.selected = nil; self.armedFree = nil; self.note = ""; self.inspect = nil; self.lastLine = ""
            g.beginNight(); self.beat = 1; self.paused = false; self.buzz(2)
            if !self.coached { self.coached = true; self.save() }
            self.engraving = false
            self.nightTotal = max(1, g.erasuresToCome)
        }
    }

    /// Spell an ordinary word the rack can make, for when nothing comes to mind.
    private func giveHint(_ g: Game) {
        guard let w = lex.hint(g.rack, prefer: everyday) else { say("No words in these letters. Swap them.", bad: true); return }
        // hints are free only until the first island is charted
        guard g.payHint(free: unlocked.isEmpty) else { say("The first hint was free. The next costs \(g.hintCost) ink.", bad: true); return }
        clearWord(); armedFree = nil; selected = nil; inspect = nil
        var free = Array(g.rack.indices)
        for ch in w {
            guard let j = free.first(where: { g.rack[$0] == ch }) else { clearWord(); return }
            free.removeAll { $0 == j }
            used.append(j); word.append(ch)
        }
        say("One idea: \(w.uppercased()). There may be stronger words.")
        buzz(1)
    }

    /// Everything worth knowing about one stone or one word, laid out to be read at a glance.
    struct Card {
        var x = 0.0, y = 0.0, w = 272.0, h = 0.0
        var landmark: Landmark? = nil
        var title = "", tag = "", tagColour: UInt32 = 0
        var preview = false
        var rows: [(UInt32?, String, [String])] = []
        /// What the landmark aims at, if it can be changed: shown as a key at the foot of the card.
        var aim: String? = nil
        /// Seal, name, text; the last row or two may be a plain line of advice with no name.
        static let nameW = 76.0, textX = 92.0
        var height: Double {
            var hh = 38.0 + (landmark != nil ? 42 : 0)
            for r in rows { hh += Double(max(1, r.2.count)) * 14 + 4 }
            return hh + (aim != nil ? 34 : 0) + 6
        }
    }
    /// What the card should show right now, if anything: the stone you tapped, or the word you are spelling or carrying.
    private func cardSpec(_ g: Game) -> Card? {
        if showMenu || showHelp || showDraft || tileDrag != nil || g.phase == .won || g.phase == .lost { return nil }
        var c = Card()
        var st: Landmark? = nil
        var w = ""
        var column = COLS            // where the subject is, to put the card on the other side
        if dragging, case .move(let from)? = dragItem { st = g.landmark(from.c, from.r) }
        else if dragging { w = armedFree ?? word }
        else if let sel = selected, let s0 = g.landmark(sel.c, sel.r) { st = s0 }
        else if g.phase == .day { w = armedFree ?? word }
        if st == nil && (w.count < MIN_WORD || !lex.isWord(w)) { return nil }
        var raw: [(UInt32?, String, String)] = []
        func row(_ col: UInt32?, _ label: String, _ t: String) { raw.append((col, label, label.isEmpty ? t : t.prefix(1).uppercased() + t.dropFirst())) }
        if st == nil, let k = lex.kind(w), k != "-" { st = Landmark(word: w, c: -9, r: -9, kind: k, base: g.power(w)); c.preview = true }
        if let s = st {
            c.landmark = s; c.title = s.word.uppercased()
            c.tag = "power \(s.power)"
            if let k = kinds[s.kind] ?? kinds["X"] { row(kindColour(s.kind), k.name, k.trait) }
            for p in s.powers { row(p.colour, p.short, p.text) }
            for y in s.combos { row(y.colour, y.name, "combo: " + y.text) }
            if s.kin { row(0xffffff, "Kin", "a modifier that means what it means: half as much damage again") }
            if !c.preview { row(Ink.teal, "Modifiers", s.tells.isEmpty ? "none yet, room for \(s.slots)" : s.tells.map { $0.uppercased() }.joined(separator: ", ") + " (\(s.tells.count) of \(s.slots))") }
            if s.lineBoost > 0 && s.atk > 0 { row(Ink.amber, "Lines", "+\(s.lineBoost * 10)% damage from \(s.lineBoost) \(s.lineBoost == 1 ? "line" : "lines") on the island") }
            if s.bonus > 0 { row(Ink.amber, "Line", "+\(s.bonus) power from the line it stands in") }
            if s.inspired { row(Power.inspire.colour, "Inspired", "hits a quarter harder beside its neighbour") }
            if g.phase != .day && s.dealt > 0 { row(nil, "Tonight", "\(s.dealt) damage dealt") }
            if c.preview { row(nil, "", dragging ? "Let go on open ground" : "Drag it onto open ground") }
            if !c.preview && s.atk > 0 { c.aim = ["nearest", "strongest", "weakest"][min(2, max(0, s.aim))] }
            if !c.preview { column = s.c }
        } else {
            c.title = w.uppercased(); c.tag = "modifier"; c.tagColour = Ink.teal
            let target: Landmark? = dragging ? hoverCell.flatMap { g.landmark($0.c, $0.r) } : nil
            if let p = powerOf(w) { row(p.colour, p.short, p.text) }
            else { row(Ink.teal, "Plain", g.tellingEffect(w)) }
            if let t = target {
                let usable = powerOf(w) == nil || g.giftFor(w, on: t) != nil
                row(usable ? nil : Ink.red, fit("On \(t.word.uppercased())", Card.nameW, UI.small, bold: true), usable ? g.tellingEffect(w, on: t) : "cannot use that, so it gives \(g.tellingEffect(w, on: t)) instead")
            } else { row(nil, "", dragging ? "Let go on a landmark" : "Drag it onto a landmark") }
        }
        // Where the card goes. The right has the map's full height; the left hangs under the island's slip. The card
        // never covers the landmark it describes and never runs onto the desk: it takes the first place where it fits
        // whole (right, right and wider, left, left and wider), and failing that the roomiest, where long rows give up lines.
        let subjectX = Double(MAP_X0 + column * TILE)
        func clear(_ right: Bool, _ w: Double) -> Bool {
            if dragging { return right == (dragX < SCREEN_W / 2) }
            if column >= COLS { return right }
            return right ? subjectX + Double(TILE) + 8 < R - w : subjectX - 8 > L + w
        }
        func wrapRows(_ cap: Int) {
            c.rows = raw.map { r in
                let w = r.1.isEmpty ? c.w - 24 : c.w - 24 - Card.textX
                var ls = lines(r.2, w, UI.small)
                if ls.count > cap { ls = Array(ls.prefix(cap)); ls[cap - 1] = fit(ls[cap - 1] + " …", w, UI.small) }
                return (r.0, r.1, ls)
            }
        }
        var floor = BAR_Y - 6
        func place(_ right: Bool, _ w: Double) {
            c.w = w; c.x = right ? R - w : L
            c.y = right || dragging ? 6 : 52
            floor = BAR_Y - 6
            if !right, let r = freePanelRect(g) { floor = min(floor, r.1 - 4) }
            wrapRows(6)
        }
        let places: [(Bool, Double)] = [(true, 272), (true, 336), (false, 272), (false, 336)].filter { clear($0.0, $0.1) }
        var placed = false
        for p in places { place(p.0, p.1); if c.height <= floor - c.y { placed = true; break } }
        if !placed {
            let p = places.last(where: { $0.0 }) ?? places.last ?? (true, 272)
            place(p.0, p.1)
            var cap = 6
            while c.height > floor - c.y && cap > 1 { cap -= 1; wrapRows(cap) }
        }
        c.h = c.height
        return c
    }
    private func drawCard(_ g: Game, _ c: Card) {
        panel(c.x, c.y, c.w, c.h)
        let px = c.x + 12, pw = c.w - 24
        var y = c.y + 8
        let tagW = tw(c.tag, UI.small, bold: true)
        var titleX = px
        if let s = c.landmark {
            let key = landmarkPicture(s, bearing: false)
            image(key, px - Double(LANDMARK_OX), y - Double(LANDMARK_OY), Double(LANDMARK_W), Double(LANDMARK_H))
            titleX = px + 28
        }
        let titleW = px + pw - tagW - 8 - titleX
        text(fit(c.title, titleW, UI.title, bold: true, serif: true), titleX, y, titleW, 24, size: UI.title, weight: 800, serif: true)
        text(c.tag, px + pw - tagW, y + 3, tagW, 20, size: UI.small, weight: 800, color: c.tagColour == 0 ? Ink.amber : c.tagColour, align: 2)
        y += 30
        if let s = c.landmark {
            // three numbers, each with its name: nothing to decode
            let cw = ((pw - 8) / 3).rounded(.down)
            let gathers = s.yields > 0 && s.atk == 0
            let cells: [(String, String)] = [(gathers ? "Harvest" : "Attack", gathers ? "\(g.harvestAmount * s.yields) a dawn" : s.atk == 0 ? "none" : "\(s.atk)" + (s.kind == "H" || s.has(.haste) ? " ×\((s.kind == "H" ? 2 : 1) * (s.has(.haste) ? 2 : 1))" : "")),
                                             ("Health", c.preview ? "\(s.maxhp)" : "\(s.hp)/\(s.maxhp)"), ("Range", s.reach > 0 ? "\(Int(s.reach))" : "none")]
            for (i, cell) in cells.enumerated() {
                let cx = i == 2 ? px + pw - cw : px + Double(i) * (cw + 4)
                well(cx, y, cw, 36)
                caps(cell.0, cx + 8, y + 4, cw - 16)
                text(fit(cell.1, cw - 16, UI.key, bold: true), cx + 8, y + 15, cw - 16, 17, size: UI.key, weight: 800)
                if i == 1 && !c.preview {
                    let f = max(0, Double(s.hp) / Double(max(1, s.maxhp)))
                    rect(cx + 8, y + 32, cw - 16, 2, Ink.shadow, 0.6)
                    rect(cx + 8, y + 32, (cw - 16) * f, 2, f > 0.5 ? Ink.green : f > 0.25 ? Ink.amber : Ink.red)
                }
            }
            y += 42
        }
        for r in c.rows {
            if let col = r.0 {
                if let sig = Power.allCases.first(where: { $0.short == r.1 && $0.colour == col }) { seal(sig, px, y + 2.5, 1.8) }
                else { rect(px + 2, y + 4.5, 5, 5, col, 1, r: 2.5) }
            }
            if !r.1.isEmpty { text(fit(r.1, Card.nameW, UI.small, bold: true), px + 14, y, Card.nameW, 14, size: UI.small, weight: 800) }
            for (i, line) in r.2.enumerated() {
                text(line, r.1.isEmpty ? px : px + Card.textX, y + Double(i) * 14, r.1.isEmpty ? pw : pw - Card.textX, 14, size: UI.small, color: r.1.isEmpty ? Ink.amber : Ink.body)
            }
            y += Double(max(1, r.2.count)) * 14 + 4
        }
        if let aim = c.aim, let st = c.landmark {
            button("Aims at the \(aim) erasure · tap to change", px, y + 2, pw, 28, sub: nil, size: UI.small, tap: "Aim") { [unowned self] in st.aim = (st.aim + 1) % 3; self.buzz(0); self.keepRun() }
        }
    }

    /// Feedback and refusals: a short message at the top of the map that fades by itself. It takes the room between the
    /// island's slip and the card, breaking onto more lines rather than covering either.
    /// `card` is the play screen's card of this frame (drawPlay), which the message moves aside for.
    private func toastLayout(_ card: Card?) -> (x: Double, y: Double, w: Double, h: Double, ls: [String])? {
        let age = clock - toastAt
        if toast.isEmpty || age >= toastFor { return nil }
        var lo = L, hi = R, y = 6.0
        if let g = game {
            let h = hudRect(g); lo = h.0 + h.2 + UI.s2
            if let c = card, c.y < 60 { if c.x > SCREEN_W / 2 { hi = c.x - UI.s2 } else { lo = max(lo, c.x + c.w + UI.s2) } }
            if g.phase == .night, g.erasures.contains(where: { $0.kind == 3 }) { y = 32 }       // under the Deletion's health
        }
        let ls = lines(toast, max(120, min(440, hi - lo) - 28), UI.small, bold: true)
        let w = ((ls.map { tw($0, UI.small, bold: true) }.max() ?? 0) + 28).rounded(.up)
        let x = max(lo, min(hi - w, (SCREEN_W - w) / 2)).rounded()
        return (x, y, w, 10 + Double(ls.count) * 14, ls)
    }
    private func toastRect(_ card: Card?) -> (Double, Double, Double, Double)? {
        return toastLayout(card).map { ($0.x, $0.y, $0.w, $0.h) }
    }
    private func drawToast(_ card: Card?) {
        guard let t = toastLayout(card) else { return }
        let age = clock - toastAt
        let a = age > toastFor - 0.5 ? max(0, (toastFor - age) / 0.5) : 1
        let r = t.ls.count == 1 ? t.h / 2 : 10.0
        shadow(t.x, t.y, t.w, t.h, r: r, 0.3 * a)
        rect(t.x, t.y, t.w, t.h, toastBad ? 0x5a1f1a : Ink.panel, 0.95 * a, r: r)
        stroke(t.x, t.y, t.w, t.h, toastBad ? 0xe58a7a : Ink.brass, (toastBad ? 0.8 : 0.6) * a, r: r)
        for (i, l) in t.ls.enumerated() { text(l, t.x + 14, t.y + 5 + Double(i) * 14, t.w - 28, 14, size: UI.small, weight: 800, color: toastBad ? 0xffd2c8 : Ink.cream, align: 1, alpha: a) }
    }

    /// First island only: one prompt at a time, at the step the player is on.
    private func coachLine(_ g: Game) -> (Int, String)? {
        if coached || g.night != 1 || g.phase != .day || dragging || showMenu || showHelp { return nil }
        let carried = armedFree ?? word
        if !g.landmarks.isEmpty { return (3, "Spell another if you can. Then begin the night.") }
        if !g.freeLandmarks.isEmpty && carried.isEmpty { return (1, "Drag a free landmark onto the island, or tap letters to spell a noun.") }
        if carried.isEmpty { return (1, "Tap your letters to spell a noun. Stuck? Tap Hint.") }
        if lex.isLandmark(carried) { return (2, "Drag the word up onto open ground near a dotted route.") }
        if carried.count >= MIN_WORD && lex.isWord(carried) { return (1, "\(carried.uppercased()) is a modifier: it goes onto a landmark. Spell a noun first.") }
        return (1, "Keep going until it is a noun of 3 letters or more.")
    }
    private func coachRect(_ g: Game) -> (Double, Double, Double, Double)? {
        guard let c = coachLine(g) else { return nil }
        let w = (tw(c.1, UI.small, bold: true) + 70).rounded(.up)
        return (L, (freePanelRect(g).map { $0.1 - 30 }) ?? BAR_Y - 30, w, 24)
    }
    /// Parts of the map that the interface draws over, which labels on the map must keep clear of.
    private func reserved(_ g: Game, _ card: Card?) -> [(Double, Double, Double, Double)] {
        var out = [hudRect(g), storesRect()]
        if let c = card { out.append((c.x, c.y, c.w, c.h)) }
        out.append((SCREEN_W / 2 - 220, 4, 440, 30))                  // where messages appear
        if let r = freePanelRect(g) { out.append(r) }
        if let r = coachRect(g) { out.append(r) }
        return out
    }
    /// First island only: one prompt at a time, at the step the player is on.
    private func drawCoach(_ g: Game) {
        guard let c = coachLine(g), let r = coachRect(g) else { return }
        // the card of something the player chose to look at outranks the prompt: where they would meet, the prompt waits
        if let k = cardNow, k.x < r.0 + r.2 && k.x + k.w > r.0 && k.y + k.h > r.1 - 4 { return }
        // a note on chart paper, like every other tag on the map; brass is kept for the one main action
        shadow(r.0, r.1, r.2, r.3, 0.28)
        rect(r.0, r.1, r.2, r.3, Ink.paper, 0.98, r: UI.radius); rect(r.0 + 2, r.1 + r.3 - 1.5, r.2 - 4, 1.5, Ink.paperD)
        rect(r.0 + 3, r.1 + 3, 46, 18, Ink.dark, 1, r: 3)
        text("\(c.0) of 3", r.0 + 3, r.1 + 3, 46, 18, size: UI.label, weight: 800, color: Ink.cream, align: 1)
        text(c.1, r.0 + 58, r.1, r.2 - 66, 23, size: UI.small, weight: 800, color: Ink.ink)
    }

    /// A row of a summary: a quiet name and what it came to.
    private func fact(_ name: String, _ value: String, _ x: Double, _ y: Double, _ nameW: Double, _ w: Double) {
        text(name, x, y, nameW, 16, size: UI.small, weight: 800, color: Ink.mute)
        text(fit(value, w - nameW, UI.small), x + nameW, y, w - nameW, 16, size: UI.small)
    }
    /// The night's result, in the strip under the map so the island stays in view while you read it.
    private func drawDawnBar(_ g: Game) {
        let y0 = BAR_Y
        desk()
        let rep = g.report
        let togo = NIGHTS - rep.night
        text("Night \(rep.night) survived", L, y0 + 8, 260, 28, size: UI.head, weight: 800, color: Ink.amber, serif: true)
        if !g.endless { text(togo == 0 ? "the last night" : "\(togo) \(togo == 1 ? "night" : "nights") to go", L + leftW - 160, y0 + 14, 160, 18, size: UI.small, color: Ink.mute, align: 2) }
        rule(L, y0 + 40, leftW)
        let got = ["tar", "salt", "glass"].compactMap { k -> String? in let v = rep.gained[k] ?? 0; return v > 0 ? "+\(v) \(App.resName(k))" : nil }
        fact("Erasures broken", "\(rep.kills)", L, y0 + 46, 112, leftW)
        fact("Landmarks lost", rep.lost.isEmpty ? "None" : rep.lost.map { $0.uppercased() }.joined(separator: ", "), L, y0 + 63, 112, leftW)
        fact("Gathered", got.isEmpty ? "Nothing. Landmarks gather what lies inside their range." : got.joined(separator: " · "), L, y0 + 80, 112, leftW)
        let x = blockX
        // what dawn does, centred in the room over the key, on the title's line
        let dawnNote = "Landmarks are not repaired. Unused letters stay; the rack is refilled."
        para(dawnNote, x, y0 + 4 + (40 - Double(min(2, lines(dawnNote, blockW, UI.label).count)) * 13) / 2, blockW, size: UI.label, lh: 13, align: 1, max: 2)
        button(g.endless ? "Send night \(g.night + 1)" : "Start day \(g.night + 1)", x, row2 - 4, blockW, UI.row2 + 4, style: 1, size: UI.title) { [unowned self] in
            g.nextDay(); self.inspect = nil; self.selected = nil; self.refreshDay()
        }
    }

    private func drawNightBar(_ g: Game) {
        let y0 = BAR_Y
        desk()
        text((g.endless ? "Night \(g.night)" : "Night \(g.night) of \(NIGHTS)"), L, y0 + 8, 240, 28, size: UI.head, weight: 800, serif: true)
        let left = g.erasures.count + g.erasuresToCome
        text("\(left) \(left == 1 ? "erasure" : "erasures") left · \(g.landmarks.count) \(g.landmarks.count == 1 ? "landmark" : "landmarks") standing", L + leftW - 260, y0 + 14, 260, 18, size: UI.small, color: Ink.mute, align: 2)
        // how far through the night: a groove in the desk filling with light
        let f = 1 - min(1, Double(left) / Double(nightTotal))
        rect(L, y0 + 42, leftW, 7, 0x4a392c, 1, r: 3.5); rect(L, y0 + 42, leftW, 6, Ink.well, 1, r: 3)
        rect(L, y0 + 42, max(6, leftW * f), 6, Ink.amber, 1, r: 3)
        let sel = selected.flatMap { g.landmark($0.c, $0.r) }
        if let st = sel {
            // its card is open on the map; the desk keeps the one figure worth watching as the night runs
            text(fit("\(st.word.uppercased()) · \(st.dealt) damage dealt tonight", leftW, UI.body, bold: true), L, y0 + 58, leftW, 18, size: UI.body, weight: 800)
            if !lastLine.isEmpty { text(fit(lastLine, leftW, UI.small, bold: true), L, y0 + 77, leftW, 16, size: UI.small, weight: 800, color: 0xe58a7a) }
        } else if lastLine.isEmpty {
            text("Tap a landmark to see how it is doing", L, y0 + 58, leftW, 18, size: UI.small, color: Ink.mute)
        } else {
            text(fit(lastLine, leftW, UI.body, bold: true), L, y0 + 58, leftW, 18, size: UI.body, weight: 800, color: 0xe58a7a)
        }
        let x = blockX
        button(paused ? "Resume" : "Pause", x, row1, blockW, UI.row1, style: paused ? 1 : 0) { [unowned self] in self.paused = !self.paused }
        let sw = ((blockW - UI.s1 * 2) / 3).rounded(.down)
        for (i, s) in [1.0, 2.0, 4.0].enumerated() {
            button("\(Int(s))× speed", i == 2 ? x + blockW - sw : x + Double(i) * (sw + UI.s1), row2, sw, UI.row2, style: speed == s && !paused ? 3 : 0, tap: "\(Int(s))x speed") { [unowned self] in self.speed = s; self.paused = false; self.save() }
        }
    }

    private func drawMenu() {
        guard let g = game else { showMenu = false; return }
        scrim()
        let m = modal(300, 306), x = m.x, y = m.y, w = m.w, p = 24.0
        panel(x, y, w, m.h)
        text(fit(g.word.uppercased(), w - p * 2, UI.head, bold: true, serif: true), x + p, y + 12, w - p * 2, 28, size: UI.head, weight: 800, color: Ink.amber, align: 1, serif: true)
        text("\(difficultyName(g.tier)) island · night \(g.night)\(g.endless ? "" : " of \(NIGHTS)")", x + p, y + 40, w - p * 2, 16, size: UI.small, color: Ink.mute, align: 1)
        // the nights as a row of marks: held, tonight, still to come
        for n in 1...NIGHTS {
            let done = n < g.night || g.phase == .won
            rect(x + w / 2 - 89 + Double(n - 1) * 18, y + 64, 16, 6, done ? Ink.green : n == g.night ? Ink.amber : Ink.well, 1, r: 3)
        }
        let bw = w - p * 2
        button("Back to the island", x + p, y + 84, bw, 46, style: 1) { [unowned self] in self.showMenu = false; self.paused = self.pausedBeforeMenu; self.confirmLeave = false }
        button("How to play", x + p, y + 138, bw, 44) { [unowned self] in self.showMenu = false; self.paused = self.pausedBeforeMenu; self.showHelp = true }
        let hw = (bw - UI.s2) / 2
        button("Vibration", x + p, y + 190, hw, 44, style: haptics ? 3 : 0, sub: haptics ? "on" : "off", size: UI.body) { [unowned self] in self.haptics = !self.haptics; self.save() }
        button("Sound", x + p + hw + UI.s2, y + 190, hw, 44, style: soundOn ? 3 : 0, sub: soundOn ? "on" : "off", size: UI.body) { [unowned self] in self.soundOn = !self.soundOn; self.save() }
        button(confirmLeave ? "Tap again to leave" : "Leave island", x + p, y + 242, bw, 44, style: confirmLeave ? 3 : 0, sub: confirmLeave ? "this attempt will be lost" : nil) { [unowned self] in
            if self.confirmLeave { self.leaveIsland() } else { self.confirmLeave = true }
        }
    }

    /// The end of an island, charted or lost: a panel over the map.
    private func drawDawn(_ g: Game) {
        scrim()
        let rep = g.report
        let lostText = rep.lost.isEmpty ? "None" : rep.lost.map { $0.uppercased() }.joined(separator: ", ")
        let p = 24.0, lostLines = min(2, lines(lostText, 420 - p * 2 - 112, UI.small).count)
        var title = "Night \(rep.night) survived"
        var sub = "\(NIGHTS - rep.night) \(NIGHTS - rep.night == 1 ? "night" : "nights") to go."
        if g.phase == .won { title = "\(g.word.uppercased()) is charted"; sub = "It is in your logbook. Bring it to any island as a free starting landmark." }
        if g.phase == .lost && g.endless { title = "\(g.word.uppercased()) held \(g.night - 1) nights"; sub = "It was already charted. Score \(g.score): \(g.depleted) resource tiles worked out, times nights held." }
        else if g.phase == .lost { title = "\(g.word.uppercased()) is lost"; sub = "Your last landmark fell on night \(g.night). The island went quiet." }
        let subLines = min(2, lines(sub, 420 - p * 2, UI.small).count)
        let m = modal(420, 46 + Double(subLines) * 15 + 16 + 20 + Double(lostLines) * 16 + 20 + 44 + p), x = m.x, y = m.y, w = m.w, h = m.h
        panel(x, y, w, h)
        text(fit(title, w - p * 2, UI.head, bold: true, serif: true), x + p, y + 14, w - p * 2, 28, size: UI.head, weight: 800, color: g.phase == .lost ? Ink.cream : Ink.amber, serif: true)
        var ry = para(sub, x + p, y + 46, w - p * 2, max: 2) + 8
        rule(x + p, ry, w - p * 2); ry += 8
        fact("Erasures broken", "\(g.kills) over \(g.night) \(g.night == 1 ? "night" : "nights")", x + p, ry, 112, w - p * 2); ry += 20
        text("Landmarks lost", x + p, ry, 112, 16, size: UI.small, weight: 800, color: Ink.mute)
        para(lostText, x + p + 112, ry, w - p * 2 - 112, lh: 16, color: Ink.cream, max: 2)
        let by = y + h - p - 44, bw = (w - p * 2 - UI.s2) / 2
        // the way on is the brass plate, on the right; the other way stands beside it
        if g.phase == .lost {
            let w0 = g.word
            button("Back to the logbook", x + p, by, bw, 44) { [unowned self] in self.leaveIsland() }
            button("Try again", x + p + bw + UI.s2, by, bw, 44, style: 1) { [unowned self] in self.runSnap = nil; self.start(w0) }
        } else if g.phase == .won {
            button("Stay for more nights", x + p, by, bw, 44, sub: "no more building · score \(g.score)") { [unowned self] in g.stayOn(); self.saved = true; self.keepRun() }
            button("Back to the logbook", x + p + bw + UI.s2, by, bw, 44, style: 1) { [unowned self] in self.leaveIsland() }
        } else {
            button("Back to the logbook", x + p, by, w - p * 2, 44, style: 1) { [unowned self] in self.leaveIsland() }
        }
    }

    private func drawHelp() {
        scrim()
        let m = modal(680, 374), x = m.x, y = m.y, w = m.w, h = m.h, p = UI.s4
        panel(x, y, w, h)
        text(["How to play", "Kinds of landmark", "What words do", "Combos", "Erasures"][min(4, max(0, helpPage))], x + p, y + 8, 220, 30, size: UI.head, weight: 800, color: Ink.amber, serif: true)
        button("Close", x + w - p - 64, y + 8, 64, 32, size: UI.body) { [unowned self] in
            self.showHelp = false; self.helpPage = 0
            if !self.seenHelp { self.seenHelp = true; self.save() }
        }
        // the pages: the one being read is the key held down
        let tabsX = x + w - p - 64 - UI.s3 - 5 * 66
        for (i, name) in ["Basics", "Kinds", "Powers", "Combos", "Erasures"].enumerated() {
            button(name, tabsX + Double(i) * 66, y + 8, 63, 32, style: helpPage == i ? 3 : 0, size: UI.body) { [unowned self] in self.helpPage = i }
        }
        let cx = x + p, cw = w - p * 2, top = y + 52
        if helpPage == 1 {
            para("A noun's kind comes from what it names. It sets the landmark's build; the word's own power is added to it.", cx, top, cw)
            let cols: [(String, Double, Double)] = [("Kind", 18, 90), ("Health", 112, 56), ("Attack", 172, 56), ("Range", 232, 48), ("What it does", 284, cw - 284)]
            for c in cols { caps(c.0, cx + c.1, top + 24, c.2) }
            for (i, kc) in Array("HBWNSKTRDX").enumerated() {
                guard let k = kinds[kc] else { continue }
                let ly = top + 42 + Double(i) * 25
                if i % 2 == 0 { rect(cx - 6, ly, cw + 12, 24, Ink.cream, 0.035, r: 3) }
                text(k.name, cx + 18, ly, 90, 24, size: UI.body, weight: 800)
                func level(_ v: Double, _ lo: Double, _ hi: Double) -> String { return v <= 0 ? "none" : v < lo ? "low" : v > hi ? "high" : "middling" }
                text(level(k.health, 0.95, 1.3), cx + 112, ly, 56, 24, size: UI.small)
                text(level(k.attack, 0.6, 0.95), cx + 172, ly, 56, 24, size: UI.small)
                text(k.reach > 0 ? "\(Int(k.reach))" : "none", cx + 232, ly, 48, 24, size: UI.small)
                let tl = lines(k.trait.prefix(1).uppercased() + k.trait.dropFirst(), cw - 284, UI.small)
                if tl.count == 1 { text(tl[0], cx + 284, ly, cw - 284, 24, size: UI.small, color: Ink.body) }
                else { for (j, l) in lines(k.trait.prefix(1).uppercased() + k.trait.dropFirst(), cw - 284, UI.label).prefix(2).enumerated() { text(l, cx + 284, ly + Double(j) * 12, cw - 284, 12, size: UI.label, color: Ink.body) } }
            }
        } else if helpPage == 4 {
            para("They come from the Margin for the nearest landmark. Every island is troubled by one of three kinds; its card says which.", cx, top, cw)
            let colW = (cw - UI.s4 * 2) / 3
            for f in 0..<3 {
                let fx = cx + Double(f) * (colW + UI.s4)
                text(factionNames[f], fx, top + 22, colW, 22, size: UI.title, weight: 800, serif: true)
                let fk = factionKinds[f]
                for (i, kd) in [0, fk.0, fk.1, fk.2].enumerated() where i == 0 || kd != 0 {
                    let ly = top + 50 + Double(i) * 46
                    let key = "er-\(kd)"
                    if images[key] == nil { images[key] = (renderErasure(kd), 1) }
                    rect(fx, ly, 36, 36, 0x8b9163, 1, r: UI.radius); image(key, fx + 4, ly + 4, 28, 28)
                    text(erasureNames[kd], fx + 44, ly - 1, colW - 44, 16, size: UI.body, weight: 800)
                    para(erasureTexts[kd].prefix(1).uppercased() + erasureTexts[kd].dropFirst(), fx + 44, ly + 14, colW - 44, size: UI.label, lh: 12, color: Ink.body, max: 2)
                }
            }
            let dy = top + 50 + 4 * 46
            rule(cx, dy - 6, cw)
            if images["er-3"] == nil { images["er-3"] = (renderErasure(3), 1) }
            rect(cx, dy + 2, 44, 44, 0x8b9163, 1, r: UI.radius); image("er-3", cx + 4, dy + 6, 36, 36)
            text("Deletion", cx + 54, dy + 2, 200, 16, size: UI.body, weight: 800)
            para(erasureTexts[3].prefix(1).uppercased() + erasureTexts[3].dropFirst(), cx + 54, dy + 19, cw - 54, color: Ink.body, max: 2)
        } else if helpPage == 3 {
            let all = Synergy.allCases
            para("Two powers on one landmark can do more together. Drop modifiers on landmarks to find them. Found \(foundCombos.count) of \(all.count).", cx, top, cw)
            let half = (all.count + 1) / 2, colW = (cw - UI.s4) / 2
            for (i, c) in all.enumerated() {
                let fx = cx + Double(i / half) * (colW + UI.s4), ly = top + 22 + Double(i % half) * 26
                let known = foundCombos.contains(c.rawValue)
                if (i % half) % 2 == 0 { rect(fx - 6, ly, colW + 12, 26, Ink.cream, 0.035, r: 3) }
                seal(c.pair.0, fx, ly + 8, 1.8); seal(c.pair.1, fx + 12, ly + 8, 1.8)
                if known {
                    text(c.name, fx + 28, ly, 86, 26, size: UI.small, weight: 800)
                    let ls = lines(c.text.prefix(1).uppercased() + c.text.dropFirst(), colW - 116, UI.label)
                    for (k, l) in ls.prefix(2).enumerated() { text(l, fx + 116, ly + (ls.count > 1 ? 1 + Double(k) * 12 : 7), colW - 116, 12, size: UI.label, color: Ink.body) }
                } else {
                    // not found yet: the two powers are the clue, and nothing else is given away
                    text("\(c.pair.0.short) with \(c.pair.1.short)", fx + 28, ly, colW - 110, 26, size: UI.small, color: Ink.mute)
                    text("not yet found", fx + colW - 80, ly, 80, 26, size: UI.label, color: Ink.mute, align: 2, alpha: 0.7)
                }
            }
        } else if helpPage == 2 {
            // too many to read at once, so two leaves: what a landmark's hits do, and what it does by standing
            let all = Power.allCases, cut = (all.count + 1) / 2
            let shown = Array(helpLeaf == 0 ? all.prefix(cut) : all.dropFirst(cut))
            para("A word does what it means. Nouns have these as landmarks; verbs and adjectives lend them to one.", cx, top + 6, cw - 216)
            for (i, name) in ["Striking", "Standing"].enumerated() {
                button(name, cx + cw - 204 + Double(i) * 104, top, 100, 28, style: helpLeaf == i ? 3 : 0, size: UI.body) { [unowned self] in self.helpLeaf = i }
            }
            var ly = top + 38
            for (i, s) in shown.enumerated() {
                let ls = lines(s.text.prefix(1).uppercased() + s.text.dropFirst(), cw - 236, UI.small)
                let rh = ls.count > 1 ? 32.0 : 19.0
                if i % 2 == 0 { rect(cx - 6, ly, cw + 12, rh, Ink.cream, 0.035, r: 3) }
                seal(s, cx, ly + 4.5, 1.8)
                text(s.short, cx + 18, ly, 76, 19, size: UI.body, weight: 800)
                text(s.examples, cx + 96, ly, 136, 19, size: UI.label, weight: 800, color: Ink.mute)
                for (k, l) in ls.prefix(2).enumerated() { text(l, cx + 236, ly + (ls.count > 1 ? 2 : 0) + Double(k) * 14, cw - 236, ls.count > 1 ? 14 : 19, size: UI.small, color: Ink.body) }
                ly += rh
            }
        } else {
            let steps = [
                "Tap your letters to spell a noun of 3 or more letters.",
                "Drag it onto open ground. It becomes a landmark, shown by its first letter.",
                "Begin the night. Erasures drift in from the Margin. Landmarks strike any inside their range circle.",
                "Erasures wear down the nearest landmark. Keep one standing for \(NIGHTS) nights and the island is charted.",
            ]
            for (i, s) in steps.enumerated() {
                let ly = top + 2 + Double(i) * 29
                rect(cx, ly, 20, 20, Ink.panel2, 1, r: 10); stroke(cx, ly, 20, 20, Ink.amber, 0.9, r: 10)
                text("\(i + 1)", cx, ly, 20, 20, size: UI.small, weight: 800, color: Ink.amber, align: 1)
                text(fit(s, cw - 32, UI.body), cx + 32, ly, cw - 32, 20, size: UI.body)
            }
            rule(cx, top + 126, cw)
            caps("Good to know", cx, top + 138, 200)
            let tips: [(String, String)] = [
                ("Meaning", "Words do what they mean: FIRE burns, a WOLF reaps, a WALL is armoured. See Kinds and Powers."),
                ("Stores", "Harvesters gather all night. Timber: a longer rack, better harvests. Ink: better letters, hints. Shells: curios."),
                ("Lines", "Landmarks side by side whose first letters spell a word of 3 or more letters each gain that word's power."),
                ("Modifiers", "Verbs and adjectives go onto a landmark and do what they say: HEAL heals, BURN burns, SHARP pierces."),
                ("Days", "Letters you do not use stay for tomorrow. Tap anything to see what it is. Today's landmarks can be moved."),
            ]
            var ly = top + 160
            for t in tips {
                text(t.0, cx, ly, 80, 16, size: UI.body, weight: 800)
                ly = para(t.1, cx + 84, ly, cw - 84, size: UI.body, lh: 16, color: Ink.body) + 9
            }
        }
    }
}

func grouped(_ n: Int) -> String {
    var s = String(n), out = ""
    while s.count > 3 { out = "," + s.suffix(3) + out; s = String(s.dropLast(3)) }
    return s + out
}

func difficultyName(_ tier: Int) -> String { return tier <= 2 ? "Easy" : tier <= 4 ? "Medium" : tier <= 6 ? "Hard" : "Brutal" }

/// renderThumb (MapArt.swift) from a picture of the island that is already painted: the same sampling and the same lane marks.
/// `full` must be renderIsland(isl), which is MAP_W x MAP_H.
func thumbOfPicture(_ full: Canvas, _ isl: Island, _ s: Int) -> Canvas {
    precondition(full.w == MAP_W && full.h == MAP_H && s > 0)
    let w = COLS * s, h = ROWS * s
    let cv = Canvas(w, h, fill: Pal.sea)
    // each pixel is the middle one of the patch it stands for. Both source coordinates lie inside the picture
    // (0 <= x, y and the min), so this is renderThumb's cv.set(x, y, full.get(...)) with the range tests taken out.
    full.px.withUnsafeBufferPointer { src in cv.px.withUnsafeMutableBufferPointer { dst in
        var o = 0
        for y in 0..<h {
            let row = min(MAP_H - 1, (y * TILE + TILE / 2) / s) * MAP_W
            for x in 0..<w {
                let i = (row + min(MAP_W - 1, MAP_X0 + (x * TILE + TILE / 2) / s)) * 4
                dst[o] = src[i]; dst[o + 1] = src[i + 1]; dst[o + 2] = src[i + 2]; dst[o + 3] = 255
                o += 4
            }
        }
    } }
    for l in isl.lanes { cv.rect(l.c * s, l.r * s, s, s, Pal.red) }
    return cv
}

/// True when two islands are equal in every stored property (Island has exactly these five), so anything computed from one holds for the other.
func sameIsland(_ a: Island, _ b: Island) -> Bool {
    return a.attempt == b.attempt && a.tier == b.tier && a.g == b.g && a.paths == b.paths
        && a.lanes.elementsEqual(b.lanes) { $0.c == $1.c && $0.r == $1.r && $0.side == $1.side && $0.count == $1.count }
}
