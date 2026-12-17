// The lexicon: loads the word list, knows each word's kind (noun, verb or adjective, and what sort of noun), and answers
// which words a rack of letters can spell.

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
    private(set) var landmarkWords: [String] = []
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
        // both tables are filled as locals (the stored ones cost an access check on every insert) and put back at the end
        var table: [String: (Character, Int)] = [:]
        table.reserveCapacity(110_000)
        var powers = lexPowers
        lexPowers = [:]
        var landmarks = LandmarkList()
        var text = words
        let read: Bool = text.withUTF8 { bytes in
            guard Lexicon.oneBytePerCharacter(bytes) else { return false }
            Lexicon.readLines(bytes, &table, &powers, &landmarks)
            return true
        }
        if !read {
            Lexicon.readLinesByCharacter(words, &table, &powers)
            landmarks.unsettled = Array(table.keys)
        }
        for line in overrides.split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count == 2, parts[1].count == 1, let k = parts[1].first else { continue }
            let w = String(parts[0])
            if let e = table[w] { table[w] = (k, e.1); landmarks.unsettled.append(w) }
        }
        for w in curseWords { if let e = table[w], e.0 != "-" { powers[w] = .curse } }
        landmarks.settle(table)
        entries = table
        lexPowers = powers
        fillLandmarkTables(landmarks)
    }

    /// True when every Character of the text is one byte, so that splitting its bytes at "\n", " " and "." is splitting
    /// its Characters there: all bytes ASCII, and no carriage return (the one ASCII byte that joins the byte after it,
    /// a line feed, into a single Character). Eight bytes at a time.
    private static func oneBytePerCharacter(_ bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        let raw = UnsafeRawBufferPointer(bytes)
        let ones: UInt64 = 0x0101010101010101, tops: UInt64 = 0x8080808080808080
        var bad: UInt64 = 0
        var i = 0
        while i + 8 <= raw.count {
            let x = raw.loadUnaligned(fromByteOffset: i, as: UInt64.self)
            let r = x ^ (ones &* 13)                      // a zero byte in r is a carriage return in x
            bad |= x | ((r &- ones) & ~r)                 // top bit of a byte set: not ASCII, or r has a zero byte
            i += 8
        }
        while i < raw.count { bad |= raw[i] >= 128 || raw[i] == 13 ? tops : 0; i += 1 }
        return bad & tops == 0
    }

    /// The word list, read as bytes. A line is a code and then the words that share it, separated by spaces.
    private static func readLines(_ bytes: UnsafeBufferPointer<UInt8>, _ table: inout [String: (Character, Int)],
                                  _ powers: inout [String: Power], _ landmarks: inout LandmarkList) {
        let end = bytes.count
        landmarks.reserve(end / (MIN_WORD + 1))        // a word and the space before it take at least that many bytes
        var i = 0
        while i < end {
            var k: Character = "-", flags = 0, pw: Power? = nil
            var haveCode = false, landmarkFlags: Int? = nil
            while i < end && bytes[i] != 10 {
                if bytes[i] == 32 { i += 1; continue }
                let start = i
                while i < end && (bytes[i] > 32 || (bytes[i] != 32 && bytes[i] != 10)) { i += 1 }
                let token = UnsafeBufferPointer(rebasing: bytes[start..<i])
                if !haveCode {
                    haveCode = true
                    (k, flags, pw) = readCode(token)
                    landmarkFlags = LandmarkList.flags(k)
                } else if token.count >= MIN_WORD {
                    let w = String(decoding: token, as: UTF8.self)
                    let before = table.count
                    table[w] = (k, flags)
                    if let pw = pw { powers[w] = pw }
                    if let f = landmarkFlags, token.count <= 9 {
                        if let key = LandmarkList.pack(token) { landmarks.add(key, f, w) } else { landmarks.unsettled.append(w) }
                    }
                    if table.count == before { landmarks.unsettled.append(w) }         // met before
                }
            }
            i += 1
        }
    }

    /// A code is kind + flags, then ".power" when the word's meaning gives it one.
    private static func readCode(_ code: UnsafeBufferPointer<UInt8>) -> (Character, Int, Power?) {
        var bits: [String] = []
        var i = 1
        while i < code.count {
            if code[i] == 46 { i += 1; continue }
            let start = i
            while i < code.count && code[i] != 46 { i += 1 }
            bits.append(String(decoding: UnsafeBufferPointer(rebasing: code[start..<i]), as: UTF8.self))
        }
        return (Character(UnicodeScalar(code[0])), Int(bits.first ?? "0") ?? 0, bits.count > 1 ? Power(rawValue: bits[1]) : nil)
    }

    /// The word list, read as Characters: for text `oneBytePerCharacter` turns away. The shipped list never comes here.
    private static func readLinesByCharacter(_ words: String, _ table: inout [String: (Character, Int)], _ powers: inout [String: Power]) {
        for line in words.split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count > 1, let code = parts.first, let k = code.first else { continue }
            let bits = code.dropFirst().split(separator: ".")
            let flags = Int(bits.first ?? "0") ?? 0
            let pw = bits.count > 1 ? Power(rawValue: String(bits[1])) : nil
            for w in parts.dropFirst() where w.utf8.count >= MIN_WORD {
                table[String(w)] = (k, flags)
                if let pw = pw { powers[String(w)] = pw }
            }
        }
    }

    /// The stone words (entries that are not telling-only and have at most nine letters) on their way to alphabetical
    /// order. Each is packed into one integer, five bits a letter with the first letter highest, so integer order is
    /// alphabetical order and the words are sorted as integers.
    private struct LandmarkList {
        /// Words as the reader met them, each on a line whose kind makes stones.
        var words: [String] = []
        /// One for each of `words`: the packed word, and its place in `words` above two flag bits (-1 once struck out).
        var items: [(key: UInt64, tag: Int)] = []
        /// Words whose place in `items` one line cannot settle: met twice, named by an override, or not spelled a to z.
        var unsettled: [String] = []

        /// The flag bits of a kind (1: able to attack, 2: a plain word), or nil for the kind that makes no stones.
        static func flags(_ kind: Character) -> Int? {
            if kind == "-" { return nil }
            return (kind != "N" ? 1 : 0) | (kind == "X" ? 2 : 0)
        }

        mutating func add(_ key: UInt64, _ flags: Int, _ word: String) {
            items.append((key, words.count << 2 | flags))
            words.append(word)
        }

        /// A word of at most nine letters a to z as an integer; nil for any other.
        static func pack<Bytes: Collection>(_ word: Bytes) -> UInt64? where Bytes.Element == UInt8 {
            let n = word.count
            if n > 9 { return nil }
            var key: UInt64 = 0, other: UInt8 = 0
            for u in word {
                other |= (u &- 97) / 26                 // 0 for a to z only
                key = key << 5 | UInt64(u & 31)
            }
            return other == 0 ? key << UInt64(5 * (9 - n)) : nil
        }

        mutating func reserve(_ n: Int) { words.reserveCapacity(n); items.reserveCapacity(n) }

        /// Sorts `items`, then gives every unsettled word the one place, or none, that the finished `table` says it has.
        mutating func settle(_ table: [String: (Character, Int)]) {
            sort()
            var late: [(UInt64, Int, String)] = []
            for w in Set(unsettled) {
                let now = w.utf8.count <= 9 ? table[w].flatMap { LandmarkList.flags($0.0) } : nil
                guard let key = LandmarkList.pack(w.utf8) else {
                    precondition(now == nil, "a stone word is spelled a to z")
                    continue
                }
                var lo = 0, hi = items.count
                while lo < hi { let mid = (lo + hi) / 2; if items[mid].key < key { lo = mid + 1 } else { hi = mid } }
                var placed = false
                while lo < items.count && items[lo].key == key {
                    if let f = now, !placed { items[lo].tag = items[lo].tag & ~3 | f; placed = true } else { items[lo].tag = -1 }
                    lo += 1
                }
                if let f = now, !placed { late.append((key, f, w)) }
            }
            if !late.isEmpty {
                for (key, f, w) in late { add(key, f, w) }
                sort()
            }
        }

        /// Rising order of `key` (45 bits): three counting passes of 15 bits, lowest first, each keeping the order of
        /// the pass before.
        private mutating func sort() {
            var sorted = items
            var next = [Int](repeating: 0, count: 3 << 15)          // per pass: where the next item with each digit goes
            items.withUnsafeMutableBufferPointer { a in sorted.withUnsafeMutableBufferPointer { b in next.withUnsafeMutableBufferPointer { next in
                for item in a {
                    next[Int(item.key) & 0x7fff] += 1
                    next[1 << 15 | Int(item.key >> 15) & 0x7fff] += 1
                    next[2 << 15 | Int(item.key >> 30) & 0x7fff] += 1
                }
                var from = a, to = b
                for pass in 0..<3 {
                    let digits = UnsafeMutableBufferPointer(rebasing: next[(pass << 15)..<((pass + 1) << 15)])
                    var sum = 0
                    for d in 0..<digits.count { let c = digits[d]; digits[d] = sum; sum += c }
                    let shift = UInt64(15 * pass)
                    for item in from {
                        let d = Int(item.key >> shift) & 0x7fff
                        to[digits[d]] = item
                        digits[d] += 1
                    }
                    swap(&from, &to)
                }
            } } }
            items = sorted          // an odd number of passes ends in the second buffer
        }
    }

    /// `stoneWords` and the tables the scans read, from the settled list.
    private func fillLandmarkTables(_ landmarks: LandmarkList) {
        let n = landmarks.items.count
        var words: [String] = [], sigs: [UInt64] = [], powers: [UInt8] = [], hintScores: [Int16] = []
        words.reserveCapacity(n); sigs.reserveCapacity(n); powers.reserveCapacity(n); hintScores.reserveCapacity(n)
        let values = letterValues
        for item in landmarks.items where item.tag >= 0 {
            var once: UInt64 = 0, twice: UInt64 = 0, thrice: UInt64 = 0
            var sum = 0, length = 0
            var rest = item.key << 19                   // the first letter in the top five bits
            while rest != 0 {
                let l = Int(rest >> 59)
                let bit: UInt64 = 1 << UInt64(l - 1)
                thrice |= twice & bit
                twice |= once & bit
                once |= bit
                sum += values[l - 1]
                length += 1
                rest <<= 5
            }
            var sig = once | twice << 26
            if thrice != 0 { sig |= Lexicon.tripled }
            if item.tag & 1 != 0 { sig |= Lexicon.fighter }
            words.append(landmarks.words[item.tag >> 2])
            sigs.append(sig)
            // the same sums as wordPower, and as the suggestion score: plain letters and four or five of them read as
            // everyday words; rare letters and long words do not; plain words (flag 2) make weak stones
            powers.append(UInt8(sum + 2 * (length - 2)))
            hintScores.append(Int16(sum * 3 + abs(length - 4) * 5 + (item.tag & 2) * 15))
        }
        // the letters of words 2k and 2k+1 in the low and high halves of entry k
        while sigs.count % 4 != 0 { sigs.append(Lexicon.noWord) }
        var sets = [UInt64](repeating: Lexicon.noWords, count: sigs.count / 2)
        for i in 0..<words.count {
            let shift = UInt64(i % 2 * 32)
            sets[i / 2] = sets[i / 2] & ~(0xffffffff << shift) | (sigs[i] & 0x3ffffff) << shift
        }
        landmarkWords = words; self.sigs = sigs; self.powers = powers; self.hintScores = hintScores; letterSets = sets
    }

    func kind(_ w: String) -> Character? { return entries[w]?.0 }
    func flags(_ w: String) -> Int { return entries[w]?.1 ?? 0 }
    func isWord(_ w: String) -> Bool { return entries[w] != nil }
    func isLandmark(_ w: String) -> Bool { if let k = entries[w]?.0 { return k != "-" }; return false }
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
        for u in landmarkWords[i].utf8 {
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
            if prefer.contains(landmarkWords[i]) { score -= 40 }
            if score < bestScore { bestScore = score; best = i }
        }
        return best < 0 ? nil : landmarkWords[best]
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
        return (n, best < 0 ? nil : landmarkWords[best])
    }
}
