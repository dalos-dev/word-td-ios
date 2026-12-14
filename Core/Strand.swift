import Foundation

/// The Archipelago (the class keeps its first name): every stone word in the game is one islet around the home island.
/// A grain's bearing from the island is its first letter (A at north, clockwise, each letter's slice sized by its
/// word count); its distance is its difficulty. Uncharted islets are open water that darkens with depth. Charting a
/// word turns its islet to sand: dry near the shore, under more and more water further out.
final class Strand {
    static let W = 540, H = 390, CX = 268, CY = 195
    static let R0 = 22.0
    let words: [String]
    private(set) var pixelOf: [Int32]          // word index -> pixel index
    private(set) var wordAt: [Int32]           // pixel index -> word index, or -1
    private(set) var labels: [(String, Double, Double)] = []     // letter, x, y
    private(set) var rmax = 0.0
    private var indexOf: [String: Int] = [:]
    private var tiers: [UInt8]

    convenience init(lex: Lexicon) { self.init(words: lex.stoneWords) }

    /// `ws` in ascending order, as `Lexicon.stoneWords` is.
    init(words ws: [String]) {
        let W = Strand.W, H = Strand.H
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
                let dx = Double(x - Strand.CX) + 0.5, dy = Double(y - Strand.CY) + 0.5
                let rad = (dx * dx + dy * dy).squareRoot()
                if rad < Strand.R0 { continue }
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
                labels.append((String(UnicodeScalar(UInt8(65 + l))), Double(Strand.CX) + sin(a) * (rmax + 10), Double(Strand.CY) - cos(a) * (rmax + 10)))
            }
            start += ws.count
        }
        for (i, w) in words.enumerated() { indexOf[w] = i }
    }

    func tier(_ i: Int) -> Int { return Int(tiers[i]) }
    func index(of word: String) -> Int? { return indexOf[word] }
    func position(_ i: Int) -> (Int, Int) { let p = Int(pixelOf[i]); return (p % Strand.W, p / Strand.W) }

    /// The grain at, or nearest to, a point on the strand.
    func grain(nearX x: Int, y: Int) -> Int? {
        var best: Int? = nil
        var bd = 9 * 9 + 1
        for dy in -9...9 {
            for dx in -9...9 {
                let px = x + dx, py = y + dy
                if px < 0 || py < 0 || px >= Strand.W || py >= Strand.H { continue }
                let wi = wordAt[py * Strand.W + px]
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
        let t = Int(tiers[i]), base = Strand.water[t]
        if !kept { return base }
        let k = Strand.sunk[t], s = Strand.sand
        return RGB(Int(Double(s.r) * (1 - k) + Double(base.r) * k), Int(Double(s.g) * (1 - k) + Double(base.g) * k), Int(Double(s.b) * (1 - k) + Double(base.b) * k))
    }

    /// The whole strand as an image.
    func render(kept: Set<String>) -> Canvas {
        let W = Strand.W, H = Strand.H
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
        let cx = Strand.CX, cy = Strand.CY, r0 = Int(Strand.R0)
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
