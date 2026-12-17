// Equivalence check for the lexicon: the first parser and word scans kept as a reference and compared with the current ones.

import Foundation

// Equivalence checks for Core/Words.swift (performance package B). Run:
//   SWIFT_DETERMINISTIC_HASHING=1 build/core_test equiv_words
// The reference below is the lexicon exactly as it stood at commit 8436011, before package B changed it: the parse through
// Characters and Substrings and the scans that compare 26 letter counts per word. It is kept here, outside Core, only to be
// compared against. Its one difference: it fills its own `powers` instead of the global `lexPowers`.

final class RefLexicon {
    private(set) var entries: [String: (Character, Int)] = [:]
    private(set) var landmarkWords: [String] = []
    private(set) var powers: [String: Power] = [:]
    private var counts: [[UInt8]] = []
    private var fighter: [Bool] = []

    init(words: String, overrides: String) {
        entries.reserveCapacity(110_000)
        for line in words.split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count > 1, let code = parts.first, let k = code.first else { continue }
            let bits = code.dropFirst().split(separator: ".")
            let flags = Int(bits.first ?? "0") ?? 0
            let pw = bits.count > 1 ? Power(rawValue: String(bits[1])) : nil
            for w in parts.dropFirst() where w.utf8.count >= MIN_WORD {
                entries[String(w)] = (k, flags)
                if let pw = pw { powers[String(w)] = pw }
            }
        }
        for line in overrides.split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count == 2, parts[1].count == 1, let k = parts[1].first else { continue }
            let w = String(parts[0])
            if let e = entries[w] { entries[w] = (k, e.1) }
        }
        for w in curseWords { if let e = entries[w], e.0 != "-" { powers[w] = .curse } }
        landmarkWords = entries.filter { $0.value.0 != "-" && $0.key.utf8.count <= 9 }.map { $0.key }.sorted()
        counts.reserveCapacity(landmarkWords.count)
        for w in landmarkWords {
            var c = [UInt8](repeating: 0, count: 26)
            for u in w.utf8 { c[Int(u) - 97] += 1 }
            counts.append(c)
            fighter.append(entries[w]!.0 != "N")
        }
    }

    func kind(_ w: String) -> Character? { return entries[w]?.0 }
    func flags(_ w: String) -> Int { return entries[w]?.1 ?? 0 }
    func isWord(_ w: String) -> Bool { return entries[w] != nil }
    func isLandmark(_ w: String) -> Bool { if let k = entries[w]?.0 { return k != "-" }; return false }
    func isTelling(_ w: String) -> Bool { return flags(w) > 0 }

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

    func hint(_ rack: [Character], prefer: Set<String>) -> String? {
        var rc = [UInt8](repeating: 0, count: 26)
        for ch in rack { if let a = ch.asciiValue, a >= 97, a <= 122 { rc[Int(a) - 97] += 1 } }
        var best: String? = nil
        var bestScore = Int.max
        for (i, c) in counts.enumerated() where fighter[i] {
            var ok = true
            for j in 0..<26 where c[j] > rc[j] { ok = false; break }
            if !ok { continue }
            let w = landmarkWords[i], n = w.utf8.count
            var score = letterSum(w) * 3 + abs(n - 4) * 5
            if prefer.contains(w) { score -= 40 }
            if entries[w]?.0 == "X" { score += 30 }
            if score < bestScore { bestScore = score; best = w }
        }
        return best
    }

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
                let p = wordPower(landmarkWords[i])
                if p > bestP { bestP = p; best = landmarkWords[i] }
            }
        }
        return (n, best)
    }
}

/// Tallies of one comparison run.
private struct Tally {
    var tables = 0, entries = 0, different = 0
    mutating func add(_ n: Int, _ d: Int) { tables += 1; entries += n; different += d }
}

/// Dictionary order is a function of the keys only when the hash seed is fixed (docs/NOTES.md), so it is compared only then.
private let fixedHashing = ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil

/// Old lexicon against new for one pair of texts: every table, key, value and order. Returns the new and old lexicons.
private func compareParse(_ words: String, _ overrides: String, _ t: inout Tally, lookups: [String]) -> (Lexicon, RefLexicon) {
    lexPowers = [:]
    let new = Lexicon(words: words, overrides: overrides)
    let newPowers = lexPowers
    let old = RefLexicon(words: words, overrides: overrides)

    // entries: every key of either side, kind and flags
    var d = 0
    for (w, e) in old.entries { if let x = new.entries[w] { if x.0 != e.0 || x.1 != e.1 { d += 1 } } else { d += 1 } }
    for (w, _) in new.entries where old.entries[w] == nil { d += 1 }
    t.add(max(old.entries.count, new.entries.count), d)
    // entries: the order a loop over the dictionary sees
    if fixedHashing {
        let a = old.entries.map { $0.key }, b = new.entries.map { $0.key }
        d = abs(a.count - b.count); for i in 0..<min(a.count, b.count) where a[i] != b[i] { d += 1 }
        t.add(max(a.count, b.count), d)
    }
    // stone words: the array, in order
    d = abs(old.landmarkWords.count - new.landmarkWords.count)
    for i in 0..<min(old.landmarkWords.count, new.landmarkWords.count) where old.landmarkWords[i] != new.landmarkWords[i] { d += 1 }
    t.add(max(old.landmarkWords.count, new.landmarkWords.count), d)
    // powers: every key of either side and its value
    d = 0
    for (w, p) in old.powers where newPowers[w] != p { d += 1 }
    for (w, _) in newPowers where old.powers[w] == nil { d += 1 }
    t.add(max(old.powers.count, newPowers.count), d)
    if fixedHashing {
        let a = old.powers.map { $0.key }, b = newPowers.map { $0.key }
        d = abs(a.count - b.count); for i in 0..<min(a.count, b.count) where a[i] != b[i] { d += 1 }
        t.add(max(a.count, b.count), d)
    }
    // the five lookups, for every key and for words that are not keys
    d = 0
    var n = 0
    func look(_ w: String) {
        n += 1
        if old.kind(w) != new.kind(w) || old.flags(w) != new.flags(w) || old.isWord(w) != new.isWord(w) || old.isLandmark(w) != new.isLandmark(w)
            || old.isTelling(w) != new.isTelling(w) || old.powers[w] != powerOf(w) { d += 1 }
    }
    for (w, _) in old.entries { look(w) }
    for w in lookups { look(w) }
    t.add(n, d)
    return (new, old)
}

/// Old scans against new for one rack: every exported scan, whole return values. Returns true when anything differs.
private func scansDiffer(_ new: Lexicon, _ old: RefLexicon, _ rack: [Character], _ prefers: [Set<String>]) -> Bool {
    let a = old.rackQuality(rack), b = new.rackQuality(rack)
    if a.words != b.words || a.fighters != b.fighters || a.harvesters != b.harvesters { return true }
    let c = old.spellable(rack), e = new.spellable(rack)
    if c.count != e.count || c.best != e.best { return true }
    for p in prefers where old.hint(rack, prefer: p) != new.hint(rack, prefer: p) { return true }
    return false
}

/// A made-up word list that leans on the corners of the format: blank lines, runs of spaces, odd codes, repeated words,
/// words of every length from 1 to 12 with many repeated letters. With `plain` false it also carries line ends and letters
/// outside one-byte text (only in lines whose words cannot be stones, as a stone word outside a-z stopped the old code too).
private func fuzzText(_ rng: inout RNG, plain: Bool) -> (String, String, [String]) {
    let letters = Array("aabest"), kindsHere = Array("BHWNSKTRDX-N-X")
    let flagTexts = ["", "0", "1", "2", "3", "7", "+2", "-1", "x", "12", "007", "99999999999999999999", "1x"]
    let tails = ["", "", "", ".burn", ".curse", ".tool", ".nope", "..slow", ".", ".1.burn", ".far.light", ".Burn"]
    var pool: [String] = []
    for _ in 0..<60 { var w = ""; for _ in 0..<rng.int(1, 13) { w.append(letters[rng.int(letters.count)]) }; pool.append(w) }
    pool += ["ass", "tit", "bum", "asses"]
    var text = ""
    func erasure() -> String { return String(repeating: " ", count: rng.int(6) == 0 ? rng.int(2, 4) : 1) }
    for _ in 0..<rng.int(1, 30) {
        switch rng.int(12) {
        case 0: text += "\n"; continue
        case 1: text += "   \n"; continue
        case 2: text += String(kindsHere[rng.int(kindsHere.count)]) + "1\n"; continue          // a code with no words
        default: break
        }
        let odd = !plain && rng.int(4) == 0
        var line = rng.int(8) == 0 ? " " : ""
        line += (odd ? "-" : String(kindsHere[rng.int(kindsHere.count)])) + flagTexts[rng.int(flagTexts.count)] + tails[rng.int(tails.count)]
        for _ in 0..<rng.int(0, 12) {
            line += erasure() + pool[rng.int(pool.count)]
            if odd && rng.int(3) == 0 { line += ["é", "e\u{301}", "\u{301}", "日本"][rng.int(4)] }
        }
        if rng.int(8) == 0 { line += " " }
        text += line + (odd && rng.int(2) == 0 ? "\r\n" : "\n")
    }
    if rng.int(3) == 0 { text.removeLast() }
    var over = "_note a line that is not an override\n"
    for _ in 0..<rng.int(0, 6) {
        let w = pool[rng.int(pool.count)]
        switch rng.int(5) {
        case 0: over += w + " " + String(kindsHere[rng.int(kindsHere.count)]) + " extra\n"
        case 1: over += w + " HH\n"
        case 2: over += w + "  " + String(kindsHere[rng.int(kindsHere.count)]) + "\n"
        default: over += w + " " + String(kindsHere[rng.int(kindsHere.count)]) + "\n"
        }
    }
    return (text, over, pool)
}

func equivWords() {
    let dir = "/home/claude/ios/app/Resources/"
    let words = try! String(contentsOfFile: dir + "words.txt", encoding: .utf8), overrides = try! String(contentsOfFile: dir + "overrides.txt", encoding: .utf8)
    if !fixedHashing { print("equiv_words: SWIFT_DETERMINISTIC_HASHING is not set, so the order of the two dictionaries is not compared") }

    // ---- parse: the shipped word list ----
    var t = Tally()
    let (new, old) = compareParse(words, overrides, &t, lookups: ["", "a", "zz", "Oak", "oak ", "notaword", "é", "lantern\n"] + shoreWords)
    print("equiv parse (shipped word list): tables \(t.tables), entries compared \(t.entries), entries differing \(t.different)")
    var failed = t.different != 0

    // ---- scans: the shipped word list ----
    var racks: [[Character]] = []
    var rng = RNG(20261214)
    for size in 3...16 { for _ in 0..<1500 { var r: [Character] = []; for _ in 0..<size { r.append(BAG[rng.int(BAG.count)]) }; racks.append(r) } }
    let drawn = racks.count
    let alphabet = Array("abcdefghijklmnopqrstuvwxyz")
    racks.append([])
    for ch in alphabet { for n in 1...16 { racks.append([Character](repeating: ch, count: n)) } }
    racks.append(alphabet); racks.append(alphabet + alphabet); racks.append(alphabet + alphabet + alphabet); racks.append(alphabet + alphabet + alphabet + alphabet)
    racks.append(Array("LANTERN")); racks.append(Array("l a-n.t3ern é")); racks.append(Array("ÉÉ日本"))
    // every stone word with a letter three times or more, as a rack, and again with one of that letter taken away
    var triples = 0
    for w in old.landmarkWords {
        var c = [Int](repeating: 0, count: 26); for u in w.utf8 { c[Int(u) - 97] += 1 }
        guard let j = c.firstIndex(where: { $0 >= 3 }) else { continue }
        triples += 1
        var r = Array(w); racks.append(r)
        r.remove(at: r.firstIndex(of: alphabet[j])!); racks.append(r)
    }
    var prng = RNG(7)
    var manyPrefer = Set<String>(); for _ in 0..<20000 { manyPrefer.insert(old.landmarkWords[prng.int(old.landmarkWords.count)]) }
    let prefers: [Set<String>] = [Set(shoreWords), [], manyPrefer]
    var differing = 0
    // `equiv_words quick` runs one rack in fifty of these (to find a fault sooner); the result that counts is the whole run
    let quick = CommandLine.arguments.contains("quick")
    if quick { racks = racks.enumerated().filter { $0.offset % 50 == 0 }.map { $0.element } }
    for r in racks where scansDiffer(new, old, r, prefers) { differing += 1 }
    let which = quick ? "QUICK RUN, one rack in fifty: racks \(racks.count)" : "racks \(racks.count) (\(drawn) drawn from the bag at sizes 3 to 16, \(racks.count - drawn - 2 * triples) edge racks, \(2 * triples) from the \(triples) stone words with a tripled letter)"
    print("equiv scans (shipped word list): \(which), each against all \(old.landmarkWords.count) stone words by rackQuality, spellable and hint with \(prefers.count) preference sets; racks differing \(differing)")
    failed = failed || differing != 0

    // ---- parse and scans: made-up word lists ----
    var ft = Tally(), lists = 0, fuzzRacks = 0, fuzzDiffering = 0
    var frng = RNG(99)
    for n in 0..<3000 {
        let (w, o, pool) = fuzzText(&frng, plain: n % 3 != 0)
        let before = ft.different
        let (fnew, fold) = compareParse(w, o, &ft, lookups: pool)
        if ft.different != before && before == 0 {
            print("equiv parse: first made-up list that differs (number \(n)):\n\(w.debugDescription)\noverrides:\n\(o.debugDescription)")
            print("old stone words:", fold.landmarkWords, "\nnew stone words:", fnew.landmarkWords)
        }
        lists += 1
        for _ in 0..<12 {
            var r: [Character] = []; for _ in 0..<frng.int(0, 14) { r.append(Array("aabest")[frng.int(6)]) }
            fuzzRacks += 1
            if scansDiffer(fnew, fold, r, [[], Set(pool.prefix(20))]) { fuzzDiffering += 1 }
        }
    }
    print("equiv parse (made-up word lists): lists \(lists), tables \(ft.tables), entries compared \(ft.entries), entries differing \(ft.different)")
    print("equiv scans (made-up word lists): racks \(fuzzRacks), racks differing \(fuzzDiffering)")
    failed = failed || ft.different != 0 || fuzzDiffering != 0
    print(failed ? "equiv_words: DIFFERENT" : "equiv_words\(quick ? " (QUICK RUN)" : ""): cases \(t.entries + ft.entries + racks.count + fuzzRacks), different 0")
    if failed { exit(1) }
}
