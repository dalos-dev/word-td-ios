import Foundation

/// Deterministic generator (SplitMix64). Same seed, same island, on every device.
struct RNG {
    var s: UInt64
    init(_ seed: UInt64) { s = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        s = s &+ 0x9E3779B97F4A7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    /// 0 ..< 1
    mutating func unit() -> Double { return Double(next() >> 11) / 9007199254740992.0 }
    /// lo ..< hi
    mutating func int(_ lo: Int, _ hi: Int) -> Int {
        if hi <= lo { return lo }
        return lo + Int(next() % UInt64(hi - lo))
    }
    mutating func int(_ n: Int) -> Int { return int(0, n) }
}

func fnv(_ s: String) -> UInt32 {
    var h: UInt32 = 2166136261
    for u in s.utf8 { h = (h ^ UInt32(u)) &* 16777619 }
    return h
}

let letterValues: [Int] = {
    var v = [Int](repeating: 1, count: 26)
    let groups: [(String, Int)] = [("eaiotnrs", 1), ("lud", 2), ("gmhc", 3), ("bpyf", 4), ("wvk", 5), ("jx", 7), ("qz", 8)]
    for (letters, value) in groups { for u in letters.utf8 { v[Int(u) - 97] = value } }
    return v
}()

func letterSum(_ w: String) -> Int {
    var s = 0
    for u in w.utf8 where u >= 97 && u <= 122 { s += letterValues[Int(u) - 97] }
    return s
}

/// Strength of a word: its letter values, plus two for every letter past the second. Length pays, but not so much
/// that one long word always beats two short ones.
func wordPower(_ w: String) -> Int {
    return letterSum(w) + 2 * (w.utf8.count - 2)
}

/// Difficulty tier of a word's island, 1...8 (eighths of the stone-word list by score).
func wordTier(_ w: String) -> Int {
    let score = letterSum(w) + 2 * w.utf8.count
    var t = 1
    for cut in [20, 24, 26, 28, 30, 32, 34] where score > cut { t += 1 }
    return t
}

let romans = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII"]

/// Kind letters: B plant, H animal, W made thing, N substance, S weather or event, K person, T body or shape,
/// R place or object, D idea, X unknown. "-" marks a word that can only be a telling.
struct KindInfo {
    let name: String
    let trait: String
    let health: Double
    let attack: Double
    /// Range in tiles, measured in a straight line from the stone.
    let reach: Double
}

let kinds: [Character: KindInfo] = [
    "B": KindInfo(name: "Plant", trait: "grows stronger each dawn", health: 1.0, attack: 1.1, reach: 3.0),
    "H": KindInfo(name: "Animal", trait: "attacks twice", health: 1.0, attack: 0.45, reach: 3.0),
    "W": KindInfo(name: "Object", trait: "very tough, draws attacks to itself", health: 2.5, attack: 0.8, reach: 2.0),
    "N": KindInfo(name: "Material", trait: "a harvester: gathers from timber, ink and shells in its range all night, no attack", health: 1.5, attack: 0.0, reach: 3.0),
    "S": KindInfo(name: "Force", trait: "splash damage", health: 1.0, attack: 0.55, reach: 3.0),
    "K": KindInfo(name: "Person", trait: "heals landmarks beside it", health: 1.2, attack: 0.8, reach: 2.0),
    "T": KindInfo(name: "Form", trait: "thorns hurt attackers", health: 1.6, attack: 0.6, reach: 2.0),
    "R": KindInfo(name: "Place", trait: "long range, slow", health: 0.9, attack: 1.4, reach: 5.0),
    "D": KindInfo(name: "Idea", trait: "stuns what it hits", health: 1.0, attack: 0.7, reach: 3.0),
    "X": KindInfo(name: "Other", trait: "no special trait", health: 1.0, attack: 0.8, reach: 3.0),
]

/// Shortest word the game accepts, as in the game this one is inspired by.
let MIN_WORD = 3

final class Lexicon {
    /// word -> (kind letter, flags: 1 verb, 2 adjective, 4 adverb)
    private(set) var entries: [String: (Character, Int)] = [:]
    private(set) var stoneWords: [String] = []
    private var counts: [[UInt8]] = []       // letter counts of every stone word, for "what can this rack make"
    private var fighter: [Bool] = []         // stone words that can attack (everything but Materials)

    init(words: String, overrides: String) {
        entries.reserveCapacity(110_000)
        for line in words.split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count > 1, let code = parts.first, let k = code.first else { continue }
            // a code is kind + flags, then ".power" when the word's meaning gives it one
            let bits = code.dropFirst().split(separator: ".")
            let flags = Int(bits.first ?? "0") ?? 0
            let pw = bits.count > 1 ? Signature(rawValue: String(bits[1])) : nil
            for w in parts.dropFirst() where w.utf8.count >= MIN_WORD {
                entries[String(w)] = (k, flags)
                if let pw = pw { lexPowers[String(w)] = pw }
            }
        }
        for line in overrides.split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count == 2, parts[1].count == 1, let k = parts[1].first else { continue }
            let w = String(parts[0])
            if let e = entries[w] { entries[w] = (k, e.1) }
        }
        for w in curseWords { if let e = entries[w], e.0 != "-" { lexPowers[w] = .curse } }
        stoneWords = entries.filter { $0.value.0 != "-" && $0.key.utf8.count <= 9 }.map { $0.key }.sorted()
        counts.reserveCapacity(stoneWords.count)
        for w in stoneWords {
            var c = [UInt8](repeating: 0, count: 26)
            for u in w.utf8 { c[Int(u) - 97] += 1 }
            counts.append(c)
            fighter.append(entries[w]!.0 != "N")
        }
    }

    func kind(_ w: String) -> Character? { return entries[w]?.0 }
    func flags(_ w: String) -> Int { return entries[w]?.1 ?? 0 }
    func isWord(_ w: String) -> Bool { return entries[w] != nil }
    func isStone(_ w: String) -> Bool { if let k = entries[w]?.0 { return k != "-" }; return false }
    func isTelling(_ w: String) -> Bool { return flags(w) > 0 }

    /// What a rack offers: how many stone words it can spell, and how many of those can attack.
    func rackQuality(_ rack: [Character]) -> (words: Int, fighters: Int, harvesters: Int) {
        var rc = [UInt8](repeating: 0, count: 26)
        for ch in rack { if let a = ch.asciiValue, a >= 97, a <= 122 { rc[Int(a) - 97] += 1 } }
        var n = 0, f = 0
        for (i, c) in counts.enumerated() {
            var ok = true
            for j in 0..<26 where c[j] > rc[j] { ok = false; break }
            if ok { n += 1; if fighter[i] { f += 1 } }
        }
        return (n, f, n - f)
    }

    /// A modest, ordinary word the rack can spell, for a player who is stuck: short, common letters, able to attack.
    func hint(_ rack: [Character], prefer: Set<String>) -> String? {
        var rc = [UInt8](repeating: 0, count: 26)
        for ch in rack { if let a = ch.asciiValue, a >= 97, a <= 122 { rc[Int(a) - 97] += 1 } }
        var best: String? = nil
        var bestScore = Int.max
        for (i, c) in counts.enumerated() where fighter[i] {
            var ok = true
            for j in 0..<26 where c[j] > rc[j] { ok = false; break }
            if !ok { continue }
            let w = stoneWords[i], n = w.utf8.count
            // plain letters and four or five of them read as everyday words; rare letters and long words do not
            var score = letterSum(w) * 3 + abs(n - 4) * 5
            if prefer.contains(w) { score -= 40 }
            if entries[w]?.0 == "X" { score += 30 }          // plain words make weak stones: a poor suggestion
            if score < bestScore { bestScore = score; best = w }
        }
        return best
    }

    /// How many stone words the letters can spell, and the strongest of them.
    func spellable(_ rack: [Character]) -> (count: Int, best: String?) {
        var rc = [UInt8](repeating: 0, count: 26)
        for ch in rack { if let a = ch.asciiValue, a >= 97, a <= 122 { rc[Int(a) - 97] += 1 } }
        var n = 0
        var best: String? = nil
        var bestP = -1
        for (i, c) in counts.enumerated() {
            var ok = true
            for j in 0..<26 where c[j] > rc[j] { ok = false; break }
            if ok {
                n += 1
                let p = wordPower(stoneWords[i])
                if p > bestP { bestP = p; best = stoneWords[i] }
            }
        }
        return (n, best)
    }
}
