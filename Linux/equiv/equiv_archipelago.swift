// Equivalence check for the Archipelago chart: the first, sort-based builder kept as a reference and compared with the current one.

import Foundation

// Equivalence check for Core/Archipelago.swift (performance package C).
//   core_test equiv_strand
// RefStrand below is the Strand of commit 8436011 (Core/Archipelago.swift before package C touched it), copied line for
// line. The only edits: the class name, `Strand.water/sunk/sand` -> `RefStrand.…` (they are private to each class),
// and the initialiser takes the word list itself (`init(words:)`; it was `init(lex:)` with `words = lex.stoneWords`
// as its first statement) so that made-up word lists can be checked as well as the real one.
// The check builds both for the real lexicon and for made-up lists and compares every stored field and every picture.

final class RefArchipelago {
    static let W = 540, H = 390, CX = 268, CY = 195
    static let R0 = 22.0
    let words: [String]
    private(set) var pixelOf: [Int32]          // word index -> pixel index
    private(set) var wordAt: [Int32]           // pixel index -> word index, or -1
    private(set) var labels: [(String, Double, Double)] = []     // letter, x, y
    private(set) var rmax = 0.0
    private var indexOf: [String: Int] = [:]
    private var tiers: [UInt8]

    init(words ws: [String]) {
        let W = Archipelago.W, H = Archipelago.H
        words = ws
        let n = words.count
        tiers = words.map { UInt8(wordTier($0)) }
        pixelOf = [Int32](repeating: -1, count: n)
        wordAt = [Int32](repeating: -1, count: W * H)
        // the n pixels nearest the island, outside its shore
        var cand: [(Double, Double, Int32)] = []          // radius, angle, pixel
        cand.reserveCapacity(W * H)
        for y in 0..<H {
            for x in 0..<W {
                let dx = Double(x - Archipelago.CX) + 0.5, dy = Double(y - Archipelago.CY) + 0.5
                let rad = (dx * dx + dy * dy).squareRoot()
                if rad < Archipelago.R0 { continue }
                var ang = atan2(dy, dx) * 180 / Double.pi + 90
                if ang < 0 { ang += 360 }
                if ang >= 360 { ang -= 360 }
                cand.append((rad, ang, Int32(y * W + x)))
            }
        }
        cand.sort { $0.0 != $1.0 ? $0.0 < $1.0 : $0.2 < $1.2 }
        var ring = Array(cand.prefix(n))
        rmax = ring.last?.0 ?? 100
        ring.sort { $0.1 != $1.1 ? $0.1 < $1.1 : ($0.0 != $1.0 ? $0.0 < $1.0 : $0.2 < $1.2) }
        // one slice per letter, hardest words furthest out
        var byLetter = [[Int]](repeating: [], count: 26)
        for (i, w) in words.enumerated() { if let a = w.utf8.first, a >= 97, a <= 122 { byLetter[Int(a) - 97].append(i) } }
        var start = 0
        for l in 0..<26 {
            let ws = byLetter[l].sorted { a, b in
                let sa = letterSum(words[a]) + 2 * words[a].utf8.count, sb = letterSum(words[b]) + 2 * words[b].utf8.count
                return sa != sb ? sa < sb : words[a] < words[b]
            }
            if ws.isEmpty || start + ws.count > ring.count { continue }
            var chunk = Array(ring[start..<(start + ws.count)])
            let mid = (chunk.first!.1 + chunk.last!.1) / 2
            chunk.sort { $0.0 != $1.0 ? $0.0 < $1.0 : $0.2 < $1.2 }
            for (j, wi) in ws.enumerated() { pixelOf[wi] = chunk[j].2; wordAt[Int(chunk[j].2)] = Int32(wi) }
            if ws.count > 900 {
                let a = mid * Double.pi / 180
                labels.append((String(UnicodeScalar(UInt8(65 + l))), Double(Archipelago.CX) + sin(a) * (rmax + 10), Double(Archipelago.CY) - cos(a) * (rmax + 10)))
            }
            start += ws.count
        }
        for (i, w) in words.enumerated() { indexOf[w] = i }
    }

    func tier(_ i: Int) -> Int { return Int(tiers[i]) }
    func index(of word: String) -> Int? { return indexOf[word] }
    func position(_ i: Int) -> (Int, Int) { let p = Int(pixelOf[i]); return (p % Archipelago.W, p / Archipelago.W) }

    /// The grain at, or nearest to, a point on the strand.
    func grain(nearX x: Int, y: Int) -> Int? {
        var best: Int? = nil
        var bd = 9 * 9 + 1
        for dy in -9...9 {
            for dx in -9...9 {
                let px = x + dx, py = y + dy
                if px < 0 || py < 0 || px >= Archipelago.W || py >= Archipelago.H { continue }
                let wi = wordAt[py * Archipelago.W + px]
                if wi < 0 { continue }
                let d = dx * dx + dy * dy
                if d < bd { bd = d; best = Int(wi) }
            }
        }
        return best
    }

    private static let water: [RGB] = [RGB(0x3a5967), RGB(0x8fb4ae), RGB(0x84aba7), RGB(0x79a09f), RGB(0x6b9296), RGB(0x5f868d), RGB(0x537982), RGB(0x486c77), RGB(0x3e5f6c)]
    private static let sunk: [Double] = [0, 0, 0, 0, 0.30, 0.42, 0.55, 0.64, 0.72]      // how much water lies over a kept grain, by tier
    private static let sand = RGB(0xead9a6)

    private func colour(_ i: Int, kept: Bool) -> RGB {
        let t = Int(tiers[i]), base = RefArchipelago.water[t]
        if !kept { return base }
        let k = RefArchipelago.sunk[t], s = RefArchipelago.sand
        return RGB(Int(Double(s.r) * (1 - k) + Double(base.r) * k), Int(Double(s.g) * (1 - k) + Double(base.g) * k), Int(Double(s.b) * (1 - k) + Double(base.b) * k))
    }

    /// The whole strand as an image.
    func render(kept: Set<String>) -> Canvas {
        let W = Archipelago.W, H = Archipelago.H
        let cv = Canvas(W, H, fill: RGB(0x3a5967))
        for i in 0..<words.count where pixelOf[i] >= 0 {
            let p = Int(pixelOf[i])
            cv.set(p % W, p / W, colour(i, kept: false))
        }
        // kept grains, each with a faint spill onto its neighbours so a single grain can be found
        for w in kept {
            guard let i = indexOf[w], pixelOf[i] >= 0 else { continue }
            let p = Int(pixelOf[i]), x = p % W, y = p / W
            let c = colour(i, kept: true)
            for (a, b) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let o = cv.get(x + a, y + b)
                cv.set(x + a, y + b, RGB((Int(o.r) * 3 + Int(c.r) * 2) / 5, (Int(o.g) * 3 + Int(c.g) * 2) / 5, (Int(o.b) * 3 + Int(c.b) * 2) / 5))
            }
        }
        for w in kept {
            guard let i = indexOf[w], pixelOf[i] >= 0 else { continue }
            let p = Int(pixelOf[i])
            cv.set(p % W, p / W, colour(i, kept: true))
        }
        // the home island and its light
        let cx = Archipelago.CX, cy = Archipelago.CY, r0 = Int(Archipelago.R0)
        func disc(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: RGB) {
            let mx = Double(x0 + x1) / 2, my = Double(y0 + y1) / 2, rx = Double(x1 - x0) / 2 + 0.5, ry = Double(y1 - y0) / 2 + 0.5
            for y in y0...y1 { for x in x0...x1 {
                let dx = (Double(x) - mx) / rx, dy = (Double(y) - my) / ry
                if dx * dx + dy * dy <= 1 { cv.set(x, y, c) }
            } }
        }
        disc(cx - r0 - 1, cy - r0 - 1, cx + r0, cy + r0, RGB(236, 219, 166))
        disc(cx - r0 + 3, cy - r0 + 3, cx + r0 - 4, cy + r0 - 4, RGB(139, 145, 99))
        disc(cx - r0 + 6, cy - r0 + 5, cx + r0 - 9, cy + r0 - 10, RGB(151, 158, 108))
        disc(cx - 8, cy + 3, cx + 9, cy + 10, RGB(89, 103, 119))
        for j in 0..<20 {
            let hw = 4 - j / 8
            let col = (j / 5) % 2 == 1 ? RGB(184, 64, 47) : RGB(239, 230, 204)
            cv.rect(cx - hw, cy + 5 - j, hw * 2, 1, col)
            cv.set(cx + hw - 1, cy + 5 - j, col.shade(0.75))
        }
        cv.rect(cx - 4, cy - 16, 8, 2, RGB(29, 40, 54))
        cv.rect(cx - 2, cy - 21, 4, 5, RGB(255, 234, 171))
        cv.polygon([(cx - 3, cy - 21), (cx + 2, cy - 21), (cx, cy - 25)], fill: RGB(75, 82, 96))
        return cv
    }

    /// Part of the chart, magnified: `zoom` screen pixels to each word, centred on (cx, cy). Past 6x each word's cell is ruled off.
    func view(from cv: Canvas, cx: Double, cy: Double, zoom: Double, w: Int, h: Int) -> Canvas {
        let out = Canvas(w, h, fill: RGB(0x3a5967))
        let x0 = cx - Double(w) / 2 / zoom, y0 = cy - Double(h) / 2 / zoom
        let ruled = zoom >= 6
        var sxs = [Int](repeating: -1, count: w)
        var edge = [Bool](repeating: false, count: w)
        for x in 0..<w {
            let fx = x0 + Double(x) / zoom
            let ix = Int(fx.rounded(.down))
            sxs[x] = ix >= 0 && ix < cv.w ? ix : -1
            edge[x] = ruled && (fx - fx.rounded(.down)) * zoom < 1
        }
        for y in 0..<h {
            let fy = y0 + Double(y) / zoom
            let iy = Int(fy.rounded(.down))
            if iy < 0 || iy >= cv.h { continue }
            let rowEdge = ruled && (fy - fy.rounded(.down)) * zoom < 1
            var o = y * w * 4
            for x in 0..<w {
                let ix = sxs[x]
                if ix >= 0 {
                    let i = (iy * cv.w + ix) * 4
                    if rowEdge || edge[x] {
                        out.px[o] = UInt8(Int(cv.px[i]) * 9 / 10); out.px[o + 1] = UInt8(Int(cv.px[i + 1]) * 9 / 10); out.px[o + 2] = UInt8(Int(cv.px[i + 2]) * 9 / 10)
                    } else { out.px[o] = cv.px[i]; out.px[o + 1] = cv.px[i + 1]; out.px[o + 2] = cv.px[i + 2] }
                }
                o += 4
            }
        }
        return out
    }

    /// A close look at the grains around one of them.
    func glass(around i: Int, from cv: Canvas, w: Int, h: Int) -> Canvas {
        let (sx, sy) = position(i)
        let out = Canvas(w, h, fill: RGB(0x3a5967))
        for y in 0..<h { for x in 0..<w { out.set(x, y, cv.get(sx - w / 2 + x, sy - h / 2 + y)) } }
        return out
    }
}

// ---- the check ----

private struct EquivTally { var cases = 0, different = 0
    mutating func add(_ same: Bool) { cases += 1; if !same { different += 1 } }
}

/// Every stored field of the two charts, one comparison per stored entry. `probes` are extra strings looked up by name.
private func equivFields(_ old: RefArchipelago, _ new: Archipelago, probes: [String]) -> EquivTally {
    var t = EquivTally()
    t.add(old.words.count == new.words.count)
    let n = min(old.words.count, new.words.count)
    for i in 0..<n {
        t.add(old.words[i] == new.words[i])                                   // the word list, in order
        t.add(old.pixelOf[i] == new.pixelOf[i])                               // word -> pixel
        t.add(old.tier(i) == new.tier(i))                                     // word -> tier
        t.add(old.index(of: old.words[i]) == new.index(of: old.words[i]))     // name -> word
    }
    t.add(old.wordAt.count == new.wordAt.count)
    for p in 0..<min(old.wordAt.count, new.wordAt.count) { t.add(old.wordAt[p] == new.wordAt[p]) }      // pixel -> word
    t.add(old.labels.count == new.labels.count)
    for k in 0..<min(old.labels.count, new.labels.count) {
        let a = old.labels[k], b = new.labels[k]
        t.add(a.0 == b.0 && a.1.bitPattern == b.1.bitPattern && a.2.bitPattern == b.2.bitPattern)
    }
    t.add(old.rmax.bitPattern == new.rmax.bitPattern)
    for s in probes { t.add(old.index(of: s) == new.index(of: s)) }
    return t
}

private func equivSame(_ a: Canvas, _ b: Canvas) -> Bool { return a.w == b.w && a.h == b.h && a.alpha == b.alpha && a.px == b.px }

private struct EquivRng { var s: UInt64
    mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s >> 33 }
    mutating func int(_ n: Int) -> Int { return Int(next() % UInt64(n)) }
    mutating func unit() -> Double { return Double(next() % 1_000_000) / 1_000_000 }
}

/// ceil(log2(g!)): the fewest comparisons with which any comparison sort can tell apart the g! orders of g items.
private func equivSortBound(_ g: Int) -> Int {
    if g < 2 { return 0 }
    var s = 0.0
    for k in 2...g { s += log2(Double(k)) }
    return Int(s.rounded(.up))
}

func equivArchipelago() {
    let lex = loadLex()
    let real = lex.landmarkWords
    var ascending = true
    for i in 1..<real.count where !(real[i - 1] < real[i]) { ascending = false }
    print("stone words", real.count, "strictly ascending:", ascending ? "yes" : "NO")
    let old = RefArchipelago(words: real), new = Archipelago(lex: lex)

    // 1. every stored field, real lexicon
    var probes = ["", "a", "zzzzzzzzzz", "Oak", "oak ", "o", "aa", "zyzzyvas", "é"] + real.prefix(2000).map { $0 + "q" } + real.suffix(2000).map { String($0.dropLast()) }
    // names that are not ASCII, composed and decomposed: the list is ASCII (Strand.init stops otherwise), so the old
    // dictionary finds none of them and the search must find none either. Expected: every one nil on both sides.
    probes += ["e\u{301}", "\u{e9}", "oa\u{301}k", "o\u{e1}k", "oak\u{301}", "\u{301}oak", "oak\u{0}", "\u{0}", "o\u{308}", "\u{f6}", "\u{1F1E9}\u{1F1EA}", "n\u{303}u", "\u{f1}u", "zz\u{fffd}"]
    for k in 0..<1500 {
        let w = real[(k * 4999) % real.count], cut = w.index(w.startIndex, offsetBy: k % w.count)
        probes.append(w + "\u{301}"); probes.append(String(w[..<cut]) + "\u{301}" + String(w[cut...])); probes.append(String(w[..<cut]) + "\u{e9}" + String(w[cut...]))
        probes.append(w.replacingOccurrences(of: "e", with: "e\u{301}")); probes.append(w.replacingOccurrences(of: "e", with: "\u{e9}")); probes.append(w.uppercased())
    }
    let f = equivFields(old, new, probes: probes)
    print("real lexicon fields: cases \(f.cases), different \(f.different)")

    // 2. pictures, real lexicon: the whole chart for several sets of kept words, then zoomed and panned views
    var rng = EquivRng(s: 20261214)
    var keptSets: [Set<String>] = [[], ["oak", "zephyr"], ["oak", "zephyr", "not a word", ""]]
    for size in [1, 7, 60, 500, 4000] { var s = Set<String>(); while s.count < size { s.insert(real[rng.int(real.count)]) }; keptSets.append(s) }
    var run = Set<String>(); let at = real.count / 3; for i in at..<(at + 300) { run.insert(real[i]) }      // neighbours in the list
    keptSets.append(run)
    var near = Set<String>()                                                                              // neighbours on the chart
    for dy in -6...6 { for dx in -6...6 { let w = old.wordAt[(120 + dy) * Archipelago.W + 200 + dx]; if w >= 0 && (dx + dy) % 2 == 0 { near.insert(real[Int(w)]) } } }
    for dy in -3...3 { for dx in -3...3 { let w = old.wordAt[(Archipelago.CY + 22 + dy) * Archipelago.W + Archipelago.CX + dx]; if w >= 0 { near.insert(real[Int(w)]) } } }   // on the shore
    keptSets.append(near)
    keptSets.append(Set(real))
    var charts = EquivTally(), views = EquivTally(), glasses = EquivTally()
    var pairs: [(Canvas, Canvas)] = []
    for k in keptSets { let a = old.render(kept: k), b = new.render(kept: k); charts.add(equivSame(a, b)); pairs.append((a, b)) }
    func view(_ p: (Canvas, Canvas), _ cx: Double, _ cy: Double, _ zoom: Double, _ w: Int, _ h: Int) {
        views.add(equivSame(old.view(from: p.0, cx: cx, cy: cy, zoom: zoom, w: w, h: h), new.view(from: p.1, cx: cx, cy: cy, zoom: zoom, w: w, h: h)))
    }
    let W = Archipelago.W, H = Archipelago.H
    // the views the screen can ask for: zoom doubling from 2 to 32, centre kept inside the chart
    for z in [2.0, 4, 8, 16, 32] { for _ in 0..<40 {
        let hw = Double(W) / 2 / z, hh = Double(H) / 2 / z
        view(pairs[rng.int(pairs.count)], hw + rng.unit() * (Double(W) - 2 * hw), hh + rng.unit() * (Double(H) - 2 * hh), z, W, H)
    } }
    // pinch zooms: any factor, centre anywhere including off the chart, other picture sizes
    for _ in 0..<600 {
        let z = [0.3, 0.5, 0.75, 1, 1.001, 1.5, 2.5, 3.999, 5.9999, 6, 6.0001, 7.3, 11, 13.37, 40, 100][rng.int(16)] * (rng.int(3) == 0 ? 1 + rng.unit() : 1)
        let w = [W, W, W, 1, 37, 200, 700][rng.int(7)], h = [H, H, H, 1, 15, 111, 500][rng.int(7)]
        view(pairs[rng.int(pairs.count)], -60 + rng.unit() * Double(W + 120), -60 + rng.unit() * Double(H + 120), z, w, h)
    }
    // whole-number centres and zooms, where cell edges fall exactly on pixels
    for z in [1.0, 2, 6, 8] { for c in [(0.0, 0.0), (270, 195), (540, 390), (268, 195), (-10, 400), (33, 7)] { view(pairs[1], c.0, c.1, z, W, H) } }
    for _ in 0..<200 { let i = rng.int(real.count); let p = pairs[rng.int(pairs.count)]; glasses.add(equivSame(old.glass(around: i, from: p.0, w: 35, h: 15), new.glass(around: i, from: p.1, w: 35, h: 15))) }
    print("whole-chart pictures: cases \(charts.cases), different \(charts.different)")
    print("zoomed and panned views: cases \(views.cases), different \(views.different)")
    print("glass pictures: cases \(glasses.cases), different \(glasses.different)")

    // 3. made-up word lists (ascending, as Lexicon makes them): sizes around every branch of the chart builder
    var lists: [(String, [String])] = []
    lists.append(("empty", []))
    lists.append(("one word", ["oak"]))
    for k in [2, 3, 10, 500] { lists.append(("first \(k)", Array(real.prefix(k)))) }
    let aWords = real.filter { $0.utf8.first == 97 }
    for k in [899, 900, 901, 902] { lists.append(("\(k) a-words", Array(aWords.prefix(k)))) }        // a letter is labelled past 900 words
    lists.append(("every 7th", real.enumerated().filter { $0.offset % 7 == 3 }.map { $0.element }))
    lists.append(("x to z only", real.filter { ($0.utf8.first ?? 0) >= 120 }))
    lists.append(("no vowel-initial", real.filter { !"aeiou".utf8.contains($0.utf8.first ?? 0) }))
    lists.append(("with odd first letters", (Array(real.prefix(3000)) + ["", "1abc", "Apple", "Zed", "_x", "{", "~tilde"]).sorted()))
    var big: [String] = []                                                                               // more words than the chart has pixels
    let abc = Array("abcdefghijklmnopqrstuvwxyz")
    for i in 0..<215_000 { big.append(String([abc[i / 17576 % 26], abc[i / 676 % 26], abc[i / 26 % 26], abc[i % 26]])) }
    lists.append(("215,000 words (chart has fewer pixels)", big))
    var skew: [String] = []                                                                              // a letter too big for what is left, then small ones that fit
    for i in 0..<120_000 { skew.append("a" + String([abc[i / 17576 % 26], abc[i / 676 % 26], abc[i / 26 % 26], abc[i % 26]])) }
    for i in 0..<120_000 { skew.append("b" + String([abc[i / 17576 % 26], abc[i / 676 % 26], abc[i / 26 % 26], abc[i % 26]])) }
    for i in 0..<1000 { skew.append("c" + String([abc[i / 676 % 26], abc[i / 26 % 26], abc[i % 26]])) }
    lists.append(("a and b too big together, c fits", skew))
    var made = EquivTally(), madePics = EquivTally()
    for (name, ws) in lists {
        for i in ws.indices.dropFirst() where ws[i - 1] >= ws[i] { print("  list not strictly ascending (Strand.init would stop):", name); exit(1) }
        let o = RefArchipelago(words: ws), s = Archipelago(words: ws)
        let t = equivFields(o, s, probes: ["", "oak", "zzzz", "aaaa", "a"])
        var kept = Set<String>(); for _ in 0..<min(50, ws.count) { kept.insert(ws[rng.int(ws.count)]) }
        let same = equivSame(o.render(kept: kept), s.render(kept: kept))
        madePics.add(same)
        made.cases += t.cases; made.different += t.different
        if t.different > 0 || !same { print("  DIFFERENT in list:", name, "fields", t.different, "picture", same ? "same" : "different") }
    }
    print("made-up lists (\(lists.count)) fields: cases \(made.cases), different \(made.different)")
    print("made-up lists pictures: cases \(madePics.cases), different \(madePics.different)")

    // 4. control: the comparison must be able to fail. One word fewer, and a different set of kept words.
    let other = Archipelago(words: Array(real.dropFirst()))
    let c = equivFields(old, other, probes: [])
    let cp = equivSame(old.render(kept: ["oak"]), new.render(kept: ["elm"])), cv = equivSame(old.view(from: pairs[1].0, cx: 300, cy: 150, zoom: 8, w: W, h: H), new.view(from: pairs[1].1, cx: 301, cy: 150, zoom: 8, w: W, h: H))
    print("control (must differ): fields different \(c.different) of \(c.cases), picture \(cp ? "SAME" : "different"), view \(cv ? "SAME" : "different")")

    // 5. the counts behind the bounds (docs/NOTES.md, package C)
    var letters = 0; for w in real { letters += w.utf8.count }
    var groups = [Int](repeating: 0, count: 26)
    for w in real { if let a = w.utf8.first, a >= 97, a <= 122 { groups[Int(a) - 97] += 1 } }
    var wordBound = 0; for g in groups { wordBound += equivSortBound(g) }
    var asked = 0
    for l in 0..<26 {
        let idx = real.indices.filter { real[$0].utf8.first == UInt8(97 + l) }
        _ = idx.sorted { a, b in
            asked += 1
            let sa = letterSum(real[a]) + 2 * real[a].utf8.count, sb = letterSum(real[b]) + 2 * real[b].utf8.count
            return sa != sb ? sa < sb : real[a] < real[b]
        }
    }
    var cand = 0, scores = Set<Int>()
    for y in 0..<H { for x in 0..<W { let dx = Double(x - Archipelago.CX) + 0.5, dy = Double(y - Archipelago.CY) + 0.5; if (dx * dx + dy * dy).squareRoot() >= Archipelago.R0 { cand += 1 } } }
    for w in real { scores.insert(letterSum(w) + 2 * w.utf8.count) }
    print("counts: words \(real.count), letters \(letters), pixels \(W * H), pixels outside the island \(cand)")
    print("counts: words per first letter \(groups)")
    print("counts: distinct scores \(scores.count), from \(scores.min() ?? 0) to \(scores.max() ?? 0)")
    print("comparison-sort bound, words by letter: sum of ceil(log2(g!)) = \(wordBound); the old comparator was asked \(asked) times (2 letterSum each)")
    print("comparison-sort bound, pixels by distance: ceil(log2(\(cand)!)) = \(equivSortBound(cand)); ring by bearing: ceil(log2(\(real.count)!)) = \(equivSortBound(real.count)); slices by distance: \(wordBound)")
    let bad = f.different + charts.different + views.different + glasses.different + made.different + madePics.different
    let controlOK = c.different > 0 && !cp && !cv
    print(bad == 0 && controlOK && ascending ? "EQUIVALENT: 0 different" : "NOT EQUIVALENT")
    if bad != 0 || !controlOK || !ascending { exit(1) }
}
