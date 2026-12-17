// The Archipelago chart: every noun in the word list as one speck around a central island, placed by letter and difficulty,
// with pan and zoom views.

import Foundation

/// The Archipelago (the class keeps its first name): every stone word in the game is one islet around the home island.
/// A grain's bearing from the island is its first letter (A at north, clockwise, each letter's slice sized by its
/// word count); its distance is its difficulty. Uncharted islets are open water that darkens with depth. Charting a
/// word turns its islet to sand: dry near the shore, under more and more water further out.
final class Archipelago {
    static let W = 540, H = 390, CX = 268, CY = 195
    static let R0 = 22.0
    let words: [String]
    private(set) var pixelOf: [Int32]          // word index -> pixel index
    private(set) var wordAt: [Int32]           // pixel index -> word index, or -1
    private(set) var labels: [(String, Double, Double)] = []     // letter, x, y
    private(set) var rmax = 0.0
    private var tiers: [UInt8]

    convenience init(lex: Lexicon) { self.init(words: lex.landmarkWords) }

    /// Scratch space for the builder: `count` copies of `v`. The caller frees it.
    private static func scratch<T>(_ count: Int, _ v: T) -> UnsafeMutableBufferPointer<T> {
        let b = UnsafeMutableBufferPointer<T>.allocate(capacity: count)
        b.initialize(repeating: v)
        return b
    }
    /// Scratch space whose every entry the caller writes before reading it.
    private static func scratch<T>(_ count: Int, of _: T.Type) -> UnsafeMutableBufferPointer<T> {
        return UnsafeMutableBufferPointer<T>.allocate(capacity: count)
    }

    /// `ws` must be strictly ascending and plain ASCII, as `Lexicon.stoneWords` is (Words.swift: a to z only, the keys
    /// of a dictionary, `.sorted()`); any other list stops the program here rather than being charted wrongly.
    /// ASCII matters to `index(of:)`: only then is a word equal to nothing but itself, however the asked name is spelt.
    /// The order is used twice: ties between words of one score fall in list order, and `index(of:)` searches the list.
    /// Each step below does once what its result needs: one score per word, one distance and one bearing per pixel
    /// used, one store per table entry. Linux/equiv/equiv_archipelago.swift checks the result against the first, sort-based builder.
    init(words ws: [String]) {
        let W = Archipelago.W, H = Archipelago.H, CX = Archipelago.CX, CY = Archipelago.CY
        words = ws
        let n = ws.count

        // 1. Words. A word's score is its letter values plus two per letter: what `wordTier` cuts into tiers, and
        // what orders a letter's words outward. Scores are small whole numbers, so the tier is looked up per score
        // and the words are put in (first letter, score, list order) order by counting, without comparing words.
        let score = Archipelago.scratch(n, of: Int.self)
        let letter = Archipelago.scratch(n, of: UInt8.self)            // 0...25, or 26 for a word that starts with no letter
        let value = Archipelago.scratch(256, 2)                        // what one byte of a word adds to its score
        defer { score.deallocate(); letter.deallocate(); value.deallocate() }
        for l in 0..<26 { value[97 + l] = 2 + letterValues[l] }
        var lo = Int.max, hi = Int.min
        for i in 0..<n {
            let u8 = ws[i].utf8
            var s = 0, a: UInt8 = 0, seen: UInt8 = 0                // seen: every byte of the word, or-ed together
            let fast: (Int, UInt8, UInt8)? = u8.withContiguousStorageIfAvailable { bytes in
                var s = 0, seen: UInt8 = 0
                for u in bytes { s &+= value[Int(u)]; seen |= u }
                return (s, bytes.first ?? 0, seen)
            }
            if let f = fast { (s, a, seen) = f } else {
                for u in u8 { s &+= value[Int(u)]; seen |= u }
                a = u8.first ?? 0
            }
            precondition(seen < 128, "Strand: the word list must be plain ASCII")
            letter[i] = a >= 97 && a <= 122 ? a - 97 : 26
            score[i] = s
            if s < lo { lo = s }
            if s > hi { hi = s }
        }
        for i in 1..<max(n, 1) { precondition(ws[i - 1] < ws[i], "Strand: the word list must be strictly ascending") }
        let span = n == 0 ? 0 : hi - lo + 1
        let tierOf = Archipelago.scratch(span, UInt8(0))               // by score; 0 = not asked yet
        let slot = Archipelago.scratch(27 * span + 1, Int32(0))        // how many words per (letter, score), then where each run starts
        let tier = Archipelago.scratch(n, of: UInt8.self)
        let order = Archipelago.scratch(n, of: Int32.self)                  // word indices by (letter, score, list order)
        defer { tierOf.deallocate(); slot.deallocate(); tier.deallocate(); order.deallocate() }
        for i in 0..<n {
            let k = score[i] - lo
            if tierOf[k] == 0 { tierOf[k] = UInt8(wordTier(ws[i])) }
            tier[i] = tierOf[k]
            slot[Int(letter[i]) * span + k] += 1
        }
        tiers = Array(tier)
        var letterStart = [Int](repeating: 0, count: 28)          // where each letter's words start in `order`
        var acc: Int32 = 0
        for l in 0..<27 {
            letterStart[l] = Int(acc)
            for k in (l * span)..<((l + 1) * span) { let c = slot[k]; slot[k] = acc; acc += c }
        }
        letterStart[27] = n
        for i in 0..<n {
            let k = Int(letter[i]) * span + score[i] - lo
            order[Int(slot[k])] = Int32(i); slot[k] += 1
        }

        // 2. The pixels nearest the island, outside its shore, in (distance, pixel) order. With a = x - CX and
        // b = y - CY the centre of a pixel lies sqrt(2q + 0.5) from the island's, q = (a(a+1) + b(b+1)) / 2 a whole
        // number, so distance order is q order and the pixels are placed by counting, in pixel order within one q.
        var qMin = 0                                              // the least q outside the shore
        while (Double(2 * qMin) + 0.5).squareRoot() < Archipelago.R0 { qMin += 1 }
        // a and -a-1 give one term, as do b and -b-1, so a quarter of the picture is counted for all four
        let aTop = max(W - 1 - CX, CX - 1), bTop = max(H - 1 - CY, CY - 1)
        let qTop = max(qMin, (aTop * (aTop + 1) + bTop * (bTop + 1)) >> 1)
        let qStart = Archipelago.scratch(qTop + 1, Int32(0))           // how many pixels per q, then where each run starts
        defer { qStart.deallocate() }
        for b in 0...bTop {
            let rows: Int32 = (b <= H - 1 - CY ? 1 : 0) + (b <= CY - 1 ? 1 : 0), rb = b * (b + 1)
            for a in 0...aTop { qStart[(a * (a + 1) + rb) >> 1] += rows * ((a <= W - 1 - CX ? 1 : 0) + (a <= CX - 1 ? 1 : 0)) }
        }
        var outside = W * H
        for q in 0..<qMin { outside -= Int(qStart[q]) }
        let take = min(n, outside)                                // the old `ring.count`
        var qCut = qMin - 1                                       // the last q any taken pixel has
        acc = 0
        while Int(acc) < take { qCut += 1; let c = qStart[qCut]; qStart[qCut] = acc; acc += c }
        // Each taken pixel's bearing is worked out as it is placed, and counted into one of 16,384 bearing bands.
        // The band number never decreases as the bearing grows (a product with a positive constant, cut to a whole
        // number), so every pixel of a lower band comes before every pixel of a higher one in bearing order.
        let ring = Archipelago.scratch(take, of: Int32.self)           // pixel indices, nearest first
        let bearing = Archipelago.scratch(take, of: Double.self)       // degrees clockwise from north, 0 ..< 360
        let band = Archipelago.scratch(take, of: Int32.self)
        let bands = 1 << 14, perDegree = Double(bands) / 360
        let bandSlice = Archipelago.scratch(bands + 1, Int32(0))       // pixels per band, then the band's slice
        defer { ring.deallocate(); bearing.deallocate(); band.deallocate(); bandSlice.deallocate() }
        for y in 0..<H {
            let rb = (y - CY) * (y - CY + 1)
            if rb >> 1 > qCut { continue }
            let dy = Double(y - CY) + 0.5
            for x in 0..<W {
                let q = ((x - CX) * (x - CX + 1) + rb) >> 1
                if q < qMin || q > qCut { continue }
                let at = Int(qStart[q]); qStart[q] += 1
                if at >= take { continue }
                ring[at] = Int32(y * W + x)
                let dx = Double(x - CX) + 0.5
                var ang = atan2(dy, dx) * 180 / Double.pi + 90
                if ang < 0 { ang += 360 }
                if ang >= 360 { ang -= 360 }
                bearing[at] = ang
                let b = Int(ang * perDegree)
                band[at] = Int32(b); bandSlice[b] += 1
            }
        }
        if take > 0 {
            let p = Int(ring[take - 1]), dx = Double(p % W - CX) + 0.5, dy = Double(p / W - CY) + 0.5
            rmax = (dx * dx + dy * dy).squareRoot()
        } else { rmax = 100 }

        // 3. One slice of the ring per letter, clockwise from north. A slice is a run of the ring in bearing order,
        // so only which slice a pixel falls in is needed, not the whole order: a band that lies inside one slice
        // gives that slice to all its pixels, and only the few bands cut by a slice boundary are put in order.
        var sliceLetter: [Int] = [], sliceEnd: [Int] = []         // the letters that get a slice, and the rank each slice ends before
        var start = 0
        for l in 0..<26 {
            let c = letterStart[l + 1] - letterStart[l]
            if c == 0 || start + c > take { continue }
            start += c
            sliceLetter.append(l); sliceEnd.append(start)
        }
        let slices = sliceLetter.count                            // slice number `slices` stands for "past the last slice"
        let cut: Int32 = -1                                       // marks a band that a slice boundary passes through
        var cutFirstRank: [Int32: Int] = [:]
        var rank = 0, s = 0
        for b in 0...bands {
            let c = Int(bandSlice[b])
            if c == 0 { continue }
            while s < slices && sliceEnd[s] <= rank { s += 1 }
            if s < slices && sliceEnd[s] < rank + c { bandSlice[b] = cut; cutFirstRank[Int32(b)] = rank } else { bandSlice[b] = Int32(s) }
            rank += c
        }
        var sliceOfCut: [Int: Int32] = [:]                        // ring position -> slice, for pixels in cut bands
        if !cutFirstRank.isEmpty {
            var inCut: [Int] = []
            for i in 0..<take where bandSlice[Int(band[i])] == cut { inCut.append(i) }
            // ring position order is (distance, pixel) order, so this is the old (bearing, distance, pixel) order
            inCut.sort { bearing[$0] != bearing[$1] ? bearing[$0] < bearing[$1] : $0 < $1 }
            var k = 0
            while k < inCut.count {
                let b = band[inCut[k]]
                // `!`: inCut holds only positions whose band is marked `cut`, and a band is marked in the same statement that stores its cutFirstRank
                var r = cutFirstRank[b]!, t = 0
                while k < inCut.count && band[inCut[k]] == b {
                    while t < slices && sliceEnd[t] <= r { t += 1 }
                    sliceOfCut[inCut[k]] = Int32(t)
                    k += 1; r += 1
                }
            }
        }

        // 4. Within a slice, the hardest words furthest out: the slice's pixels, nearest first, take its words in order.
        var pixel = [Int32](repeating: -1, count: n)
        var word = [Int32](repeating: -1, count: W * H)
        let next = Archipelago.scratch(slices + 1, 0)                  // the next word of each slice, as a place in `order`
        let first = Archipelago.scratch(slices + 1, Double.infinity), last = Archipelago.scratch(slices + 1, -Double.infinity)
        defer { next.deallocate(); first.deallocate(); last.deallocate() }
        for t in 0..<slices { next[t] = letterStart[sliceLetter[t]] }
        pixel.withUnsafeMutableBufferPointer { pixel in
            word.withUnsafeMutableBufferPointer { word in
                for i in 0..<take {
                    var t = Int(bandSlice[Int(band[i])])
                    // `!`: t < 0 marks a cut band, and step 3 gave every ring position in a cut band its entry in sliceOfCut
                    if t < 0 { t = Int(sliceOfCut[i]!) }
                    if t == slices { continue }
                    let wi = order[next[t]]; next[t] += 1
                    pixel[Int(wi)] = ring[i]; word[Int(ring[i])] = wi
                    let ang = bearing[i]
                    if ang < first[t] { first[t] = ang }
                    if ang > last[t] { last[t] = ang }
                }
            }
        }
        pixelOf = pixel; wordAt = word
        for t in 0..<slices where letterStart[sliceLetter[t] + 1] - letterStart[sliceLetter[t]] > 900 {
            let mid = (first[t] + last[t]) / 2
            let a = mid * Double.pi / 180
            labels.append((String(UnicodeScalar(UInt8(65 + sliceLetter[t]))), Double(CX) + sin(a) * (rmax + 10), Double(CY) - cos(a) * (rmax + 10)))
        }
    }

    func tier(_ i: Int) -> Int { return Int(tiers[i]) }
    /// Where `word` is in the list: a search of the strictly ascending list. The list is ASCII, so the answer is the
    /// one a dictionary keyed by the words gives for any `word`, accented or not (checked in Linux/equiv/equiv_archipelago.swift).
    func index(of word: String) -> Int? {
        var lo = 0, hi = words.count                              // the first place whose word comes after `word` is in lo...hi
        while lo < hi {
            let m = (lo + hi) / 2
            if words[m] <= word { lo = m + 1 } else { hi = m }
        }
        return lo > 0 && words[lo - 1] == word ? lo - 1 : nil
    }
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
        let t = Int(tiers[i]), base = Archipelago.water[t]
        if !kept { return base }
        let k = Archipelago.sunk[t], s = Archipelago.sand
        return RGB(Int(Double(s.r) * (1 - k) + Double(base.r) * k), Int(Double(s.g) * (1 - k) + Double(base.g) * k), Int(Double(s.b) * (1 - k) + Double(base.b) * k))
    }

    /// One opaque pixel as the four bytes r, g, b, 255 of a picture, to be stored in one go.
    private static func pixelWord(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> UInt32 {
        return (UInt32(r) | UInt32(g) << 8 | UInt32(b) << 16 | 0xff00_0000).littleEndian
    }

    /// The whole strand as an image.
    func render(kept: Set<String>) -> Canvas {
        let W = Archipelago.W, H = Archipelago.H
        // `Canvas(clear:)` only allocates and zeroes; every pixel is written below, straight into the buffer
        let cv = Canvas(clear: W, H)
        cv.alpha = false
        var mine: [(Int, RGB)] = []                                // the kept words on the chart, in the set's order
        for w in kept {
            guard let i = index(of: w), pixelOf[i] >= 0 else { continue }
            mine.append((Int(pixelOf[i]), colour(i, kept: true)))
        }
        let water = Archipelago.water.map { Archipelago.pixelWord($0.r, $0.g, $0.b) }
        // the same bytes seen two ways: `raw` byte by byte, `px` a whole pixel at a time (rebound only inside the closure)
        cv.px.withUnsafeMutableBufferPointer { bytes in let raw = UnsafeMutableRawBufferPointer(bytes); bytes.withMemoryRebound(to: UInt32.self) { px in
            px.initialize(repeating: Archipelago.pixelWord(0x3a, 0x59, 0x67))
            pixelOf.withUnsafeBufferPointer { pixelOf in
                tiers.withUnsafeBufferPointer { tiers in
                    water.withUnsafeBufferPointer { water in
                        for i in 0..<pixelOf.count where pixelOf[i] >= 0 { px[Int(pixelOf[i])] = water[Int(tiers[i])] }
                    }
                }
            }
            // kept grains, each with a faint spill onto its neighbours so a single grain can be found
            for (p, c) in mine {
                let x = p % W, y = p / W
                for (a, b) in [(1, 0), (-1, 0), (0, 1), (0, -1)] where x + a >= 0 && x + a < W && y + b >= 0 && y + b < H {
                    let at = (p + b * W + a) * 4
                    raw[at] = UInt8((Int(raw[at]) * 3 + Int(c.r) * 2) / 5)
                    raw[at + 1] = UInt8((Int(raw[at + 1]) * 3 + Int(c.g) * 2) / 5)
                    raw[at + 2] = UInt8((Int(raw[at + 2]) * 3 + Int(c.b) * 2) / 5)
                }
            }
            for (p, c) in mine { px[p] = Archipelago.pixelWord(c.r, c.g, c.b) }
            // the home island
            let cx = Archipelago.CX, cy = Archipelago.CY, r0 = Int(Archipelago.R0)
            func disc(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: RGB) {
                let mx = Double(x0 + x1) / 2, my = Double(y0 + y1) / 2, rx = Double(x1 - x0) / 2 + 0.5, ry = Double(y1 - y0) / 2 + 0.5
                let word = Archipelago.pixelWord(c.r, c.g, c.b)
                for y in max(0, y0)...min(H - 1, y1) { for x in max(0, x0)...min(W - 1, x1) {
                    let dx = (Double(x) - mx) / rx, dy = (Double(y) - my) / ry
                    if dx * dx + dy * dy <= 1 { px[y * W + x] = word }
                } }
            }
            disc(cx - r0 - 1, cy - r0 - 1, cx + r0, cy + r0, RGB(236, 219, 166))
            disc(cx - r0 + 3, cy - r0 + 3, cx + r0 - 4, cy + r0 - 4, RGB(139, 145, 99))
            disc(cx - r0 + 6, cy - r0 + 5, cx + r0 - 9, cy + r0 - 10, RGB(151, 158, 108))
            disc(cx - 8, cy + 3, cx + 9, cy + 10, RGB(89, 103, 119))
        } }
        // and its light
        let cx = Archipelago.CX, cy = Archipelago.CY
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
        // `Canvas(clear:)` only allocates and zeroes; every pixel is written below, straight into the buffer
        let out = Canvas(clear: w, h)
        out.alpha = false
        let x0 = cx - Double(w) / 2 / zoom, y0 = cy - Double(h) / 2 / zoom
        let ruled = zoom >= 6
        // A column shows one source column (or none), plain or darkened, whatever the row. Neighbouring columns that
        // show the same source column form a run; a source row is read once per run into `shown`: slot 0 the sea,
        // then each run's pixel plain, then each run's pixel darkened. A row is then one lookup per pixel.
        let plainSlot = Archipelago.scratch(w, Int32(0)), ruledSlot = Archipelago.scratch(w, Int32(0))    // per column: slot on a plain row, on a ruled row
        let runSource = Archipelago.scratch(w, of: Int.self)                                         // per run: byte offset of its source column
        defer { plainSlot.deallocate(); ruledSlot.deallocate(); runSource.deallocate() }
        var runs = 0, lastIx = -1
        for x in 0..<w {
            let fx = x0 + Double(x) / zoom
            let ix = Int(fx.rounded(.down))
            if ix < 0 || ix >= cv.w { lastIx = -1; continue }
            if ix != lastIx { runSource[runs] = ix * 4; runs += 1; lastIx = ix }
            plainSlot[x] = Int32(runs); ruledSlot[x] = Int32(runs)                               // for now: the run's number, from 1
        }
        for x in 0..<w where plainSlot[x] > 0 {
            let fx = x0 + Double(x) / zoom
            ruledSlot[x] += Int32(runs)
            if ruled && (fx - fx.rounded(.down)) * zoom < 1 { plainSlot[x] += Int32(runs) }
        }
        let sea = Archipelago.pixelWord(0x3a, 0x59, 0x67)
        let shown = Archipelago.scratch(1 + 2 * runs, sea)
        defer { shown.deallocate() }
        out.px.withUnsafeMutableBufferPointer { bytes in bytes.withMemoryRebound(to: UInt32.self) { px in     // whole pixels, rebound only inside the closure
            cv.px.withUnsafeBytes { src in
                var shownRow = -1, lastRow = -1, lastRowEdge = false
                for y in 0..<h {
                    let fy = y0 + Double(y) / zoom
                    let iy = Int(fy.rounded(.down))
                    let row = UnsafeMutableBufferPointer(rebasing: px[(y * w)..<((y + 1) * w)])
                    if iy < 0 || iy >= cv.h { row.initialize(repeating: sea); lastRow = -1; continue }
                    let rowEdge = ruled && (fy - fy.rounded(.down)) * zoom < 1
                    if iy == lastRow && rowEdge == lastRowEdge {                                  // the row above is this row
                        // `!`: a row of w > 0 pixels has an address (a view of no width is not provided for)
                        row.baseAddress!.initialize(from: row.baseAddress! - w, count: w)
                        continue
                    }
                    if iy != shownRow {
                        shownRow = iy
                        let line = iy * cv.w * 4
                        for r in 0..<runs {
                            let i = line + runSource[r]
                            shown[1 + r] = Archipelago.pixelWord(src[i], src[i + 1], src[i + 2])
                            if ruled { shown[1 + runs + r] = Archipelago.pixelWord(UInt8(Int(src[i]) * 9 / 10), UInt8(Int(src[i + 1]) * 9 / 10), UInt8(Int(src[i + 2]) * 9 / 10)) }
                        }
                    }
                    let slot = rowEdge ? ruledSlot : plainSlot
                    for x in 0..<w { row[x] = shown[Int(slot[x])] }
                    lastRow = iy; lastRowEdge = rowEdge
                }
            }
        } }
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
