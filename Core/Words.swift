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
    // One entry per stone word, for "what can this rack make":
    private var sigs: [UInt64] = []          // which letters it has (bits 0-25), which it has twice (26-51), and flags
    private var letterSets: [UInt64] = []    // bits 0-25 of `sigs` again, two words to an entry, four words to a step
    private var powers: [UInt8] = []         // wordPower
    private var hintScores: [Int16] = []     // how poor a suggestion it is, before the bonus for a preferred word

    /// Flags of a signature: a letter comes three times or more (the masks cannot settle it); able to attack (everything
    /// but Materials); not a word at all (`sigs` and `letterSets` are filled out with these to a multiple of four words,
    /// and every rack counts as lacking this bit).
    private static let tripled: UInt64 = 1 << 52, fighter: UInt64 = 1 << 53, noWord: UInt64 = 1 << 54
    /// The same "not a word" in both halves of a `letterSets` entry.
    private static let noWords: UInt64 = 1 << 62 | 1 << 30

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
        sigs.reserveCapacity(stoneWords.count + 3)
        let values = letterValues
        for w in stoneWords {
            var c = [UInt8](repeating: 0, count: 26)
            for u in w.utf8 { c[Int(u) - 97] += 1 }
            let kind = entries[w]!.0
            var sig = kind != "N" ? Lexicon.fighter : 0
            var sum = 0                                  // letterSum(w)
            for j in 0..<26 where c[j] >= 1 {
                sig |= 1 << UInt64(j)
                if c[j] >= 2 { sig |= 1 << UInt64(26 + j) }
                if c[j] >= 3 { sig |= Lexicon.tripled }
                sum += Int(c[j]) * values[j]
            }
            sigs.append(sig)
            // the same sums as wordPower, and as the suggestion score: plain letters and four or five of them read as
            // everyday words; rare letters and long words do not; plain words make weak stones
            let n = w.utf8.count, plain = kind == "X" ? 30 : 0
            powers.append(UInt8(sum + 2 * (n - 2)))
            hintScores.append(Int16(sum * 3 + abs(n - 4) * 5 + plain))
        }
        // the letters of words 2k and 2k+1 in the low and high halves of entry k
        while sigs.count % 4 != 0 { sigs.append(Lexicon.noWord) }
        letterSets = [UInt64](repeating: Lexicon.noWords, count: sigs.count / 2)
        for i in 0..<stoneWords.count {
            let shift = UInt64(i % 2 * 32)
            letterSets[i / 2] = letterSets[i / 2] & ~(0xffffffff << shift) | (sigs[i] & 0x3ffffff) << shift
        }
    }


    func kind(_ w: String) -> Character? { return entries[w]?.0 }
    func flags(_ w: String) -> Int { return entries[w]?.1 ?? 0 }
    func isWord(_ w: String) -> Bool { return entries[w] != nil }
    func isStone(_ w: String) -> Bool { if let k = entries[w]?.0 { return k != "-" }; return false }
    func isTelling(_ w: String) -> Bool { return flags(w) > 0 }

    /// How many of each letter a to z the rack holds.
    private static func letterCounts(_ rack: [Character]) -> [UInt8] {
        var rc = [UInt8](repeating: 0, count: 26)
        for ch in rack { if let a = ch.asciiValue, a >= 97, a <= 122 { rc[Int(a) - 97] += 1 } }
        return rc
    }

    /// The signature bits a rack cannot meet: letters it lacks, and letters it does not have twice. A word whose
    /// signature shares none of them is spelled by the rack if no letter of the word comes three times or more
    /// (having each letter once where the word has it once, and twice where the word has it twice, is all the word asks).
    private static func lacks(_ rc: [UInt8]) -> UInt64 {
        var lacks: UInt64 = 0
        for j in 0..<26 {
            if rc[j] < 1 { lacks |= 1 << UInt64(j) }
            if rc[j] < 2 { lacks |= 1 << UInt64(26 + j) }
        }
        return lacks
    }

    /// The whole test, for the words `tripled` marks: every letter of stone word `i` taken from the rack's counts.
    private func spells(_ i: Int, _ rc: [UInt8]) -> Bool {
        var left = rc
        for u in stoneWords[i].utf8 {
            let j = Int(u) - 97
            if left[j] == 0 { return false }
            left[j] -= 1
        }
        return true
    }

    /// Calls `found` with the place and signature of every stone word the rack spells, in alphabetical order.
    /// Four words to a step: a half of `letterSets` that shares no bit with the letters the rack lacks is a word made
    /// only of the rack's letters, and adding 2^31 - 1 to each half sets its top bit unless the half is zero, so one
    /// comparison says whether any of the four is such a word. Only those steps look at the words one by one.
    @inline(__always)
    private func eachSpelled(by rack: [Character], _ found: (Int, UInt64) -> Void) {
        let rc = Lexicon.letterCounts(rack), lacks = Lexicon.lacks(rc) | Lexicon.noWord
        let lacksLetters = (lacks & 0x3ffffff) * 0x100000001 | Lexicon.noWords
        let carry: UInt64 = 0x7fffffff7fffffff, tops: UInt64 = 0x8000000080000000
        sigs.withUnsafeBufferPointer { sigs in letterSets.withUnsafeBufferPointer { sets in
            var k = 0
            while true {
                while k < sets.count && ((sets[k] & lacksLetters) &+ carry) & ((sets[k + 1] & lacksLetters) &+ carry) & tops == tops { k += 2 }
                if k == sets.count { break }
                for i in (2 * k)..<(2 * k + 4) where sigs[i] & lacks == 0 {
                    if sigs[i] & Lexicon.tripled == 0 || spells(i, rc) { found(i, sigs[i]) }
                }
                k += 2
            }
        } }
    }

    /// What a rack offers: how many stone words it can spell, and how many of those can attack.
    func rackQuality(_ rack: [Character]) -> (words: Int, fighters: Int, harvesters: Int) {
        var n = 0, f = 0
        eachSpelled(by: rack) { _, sig in
            n += 1
            if sig & Lexicon.fighter != 0 { f += 1 }
        }
        return (n, f, n - f)
    }

    /// A modest, ordinary word the rack can spell, for a player who is stuck: short, common letters, able to attack.
    func hint(_ rack: [Character], prefer: Set<String>) -> String? {
        var best = -1
        var bestScore = Int.max
        eachSpelled(by: rack) { i, sig in
            var score = Int(hintScores[i])
            // not one that cannot attack, nor one that even preferred would not be the better suggestion
            if sig & Lexicon.fighter == 0 || score - 40 >= bestScore { return }
            if prefer.contains(stoneWords[i]) { score -= 40 }
            if score < bestScore { bestScore = score; best = i }
        }
        return best < 0 ? nil : stoneWords[best]
    }

    /// How many stone words the letters can spell, and the strongest of them.
    func spellable(_ rack: [Character]) -> (count: Int, best: String?) {
        var n = 0
        var best = -1
        var bestP = -1
        eachSpelled(by: rack) { i, _ in
            n += 1
            if Int(powers[i]) > bestP { bestP = Int(powers[i]); best = i }
        }
        return (n, best < 0 ? nil : stoneWords[best])
    }
}
