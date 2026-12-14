import Foundation

let TILE = 24
let MAP_X0 = 2
let MAP_W = 844
let MAP_H = ROWS * TILE

// muted, overcast palette: teal sea, ochre-olive land, slate rock, rust iron, cream fog
enum Pal {
    static let out = RGB(0x1d2836)
    static let sea = RGB(0x55797d), seaL = RGB(0x6a8f90), seaD = RGB(0x496b72), foam = RGB(0xe6dfc8)
    static let grA = RGB(0x8b9163), grB = RGB(0x858b5e), grD = RGB(0x6c7450), sand = RGB(0xc7b584)
    static let rkHi = RGB(0x93a0a4), rkL = RGB(0x74828c), rkM = RGB(0x596777), rkD = RGB(0x3f4c5e), rkDD = RGB(0x2c3748)
    static let pineL = RGB(0x567565), pineM = RGB(0x3e5c55), pineD = RGB(0x2b4447), floor = RGB(0x5d6a4e)
    static let water = RGB(0x5f8a8c), waterL = RGB(0x7fa6a2)
    static let irL = RGB(0xb06a4c), irD = RGB(0x5c2e2d), wdL = RGB(0xa8855e), wdM = RGB(0x7f6046), wdD = RGB(0x574131)
    static let tar = RGB(0x1c212e), tarL = RGB(0x3c4660), salt = RGB(0xe4e0d0), saltD = RGB(0xbfc4c0), saltL = RGB(0xf6f3e8)
    static let paper = RGB(0xece6d4), ghost = RGB(0xd6cfba), cream = RGB(0xefe6cc), red = RGB(0xb8402f), amber = RGB(0xe2a94a), teal = RGB(0x7fc4bb)
}

/// Draws the island terrain as pixel art into a MAP_W x MAP_H buffer. Stones and gaps are drawn over it by the UI.
func renderIsland(_ isl: Island, night: Bool = false) -> Canvas {
    let T = TILE
    let cv = Canvas(MAP_W, MAP_H, fill: Pal.sea)
    // the tile letters as bytes: each letter is compared once here, with the same ==, and not again for every use
    let tiles = TileCodes(isl)
    func at(_ c: Int, _ r: Int) -> UInt8 { return tiles.at(c, r) }
    func xy(_ c: Int, _ r: Int) -> (Int, Int) { return (MAP_X0 + c * T, r * T) }
    func wet(_ code: UInt8) -> Bool { return code == TileCode.water || code == TileCode.sea }

    let groundKind = paintGround(cv, tiles)
    for r in 0..<ROWS {
        for c in 0..<COLS where at(c, r) == TileCode.bridge {
            let (x, y) = xy(c, r)
            if wet(at(c, r - 1)) || wet(at(c, r + 1)) {
                cv.rect(x - 3, y + 3, T + 6, T - 6, Pal.out); cv.rect(x - 2, y + 4, T + 4, T - 8, Pal.wdM)
                var k = x - 2
                while k < x + T + 2 { cv.rect(k, y + 4, 1, T - 8, Pal.wdD); cv.rect(k + 1, y + 4, 3, 1, Pal.wdL); k += 5 }
                cv.mult(x - 1, y + T - 3, T + 6, 3, SHADOW_K)
                cv.rect(x - 3, y + 2, T + 6, 2, Pal.wdM); cv.rect(x - 3, y + 2, T + 6, 1, Pal.wdL); cv.rect(x - 3, y + T - 4, T + 6, 2, Pal.wdD); cv.rect(x - 3, y + T - 4, T + 6, 1, Pal.wdM)
            } else {
                cv.rect(x + 3, y - 3, T - 6, T + 6, Pal.out); cv.rect(x + 4, y - 2, T - 8, T + 4, Pal.wdM)
                var k = y - 2
                while k < y + T + 2 { cv.rect(x + 4, k, T - 8, 1, Pal.wdD); cv.rect(x + 4, k + 1, 1, 3, Pal.wdL); k += 5 }
                cv.mult(x + T - 3, y - 1, 3, T + 6, SHADOW_K)
                cv.rect(x + 2, y - 3, 2, T + 6, Pal.wdM); cv.rect(x + 2, y - 3, 1, T + 6, Pal.wdL); cv.rect(x + T - 4, y - 3, 2, T + 6, Pal.wdD); cv.rect(x + T - 4, y - 3, 1, T + 6, Pal.wdM)
            }
        }
    }
    // resources: tar seeps, salt pans, sea glass
    for r in 0..<ROWS {
        for c in 0..<COLS {
            let (x, y) = xy(c, r)
            let ch = at(c, r)
            if ch == TileCode.glass {
                // shells left by the tide: pale, each with its shadow to the south-east
                let cols = [RGB(0xf2ead8), RGB(0xe6c4bc), RGB(0xd2b294)]
                for i in 0..<6 {
                    let px = x + 2 + Int(hash2(c * 7 + i, r, 111) * 18), py = y + 2 + Int(hash2(c, r * 5 + i, 112) * 18)
                    let col = cols[(i + c + r) % 3]
                    cv.rect(px + 1, py + 1, 3, 3, RGB(0x9a8c66))
                    cv.rect(px, py, 3, 3, col); cv.set(px, py, RGB(0xfffaf0)); cv.set(px + 2, py + 2, col.shade(0.8)); cv.set(px + 1, py + 1, col.shade(0.88))
                }
            }
        }
    }
    let rockMask = paintMasses(cv, tiles)
    lightIsland(cv, tiles, kind: groundKind, rock: rockMask)
    // pines: three tiers each, lit down the north-west side, dark under every skirt
    func pine(_ x: Int, _ y: Int, _ s: Double) {
        let lt = RGB(0x6f9079), md = RGB(0x486a5e), dk = RGB(0x2d4a4a), ol = RGB(0x1c2f35)
        cv.rect(x, y - 2, 2, 4, Pal.wdD); cv.set(x, y - 2, Pal.wdM)
        let h = Int(18 * s)
        let tiers: [(Int, Int, Int)] = [(y - h, 4, 6), (y - h + 5, 6, 7), (y - h + 10, 8, 7)]         // top row, half-width at the skirt, rows
        for (ty, hw, rows) in tiers {
            for j in 0..<rows {
                let w = max(0, (hw * (j + 1)) / rows)
                for dx in -w...w {
                    let px = x + dx + 1, py = ty + j
                    let edge = dx == -w || dx == w || j == rows - 1
                    var c = dx < -w / 3 ? lt : dx > w / 3 ? dk : md
                    if j == rows - 1 { c = dk }
                    if edge && (dx >= 0 || j == rows - 1) { c = ol }
                    if edge && dx < 0 && j < rows - 1 { c = lt.shade(1.1) }
                    cv.set(px, py, c)
                }
            }
        }
        cv.set(x + 1, y - h - 1, lt)
    }
    for r in 0..<ROWS {
        for c in 0..<COLS where at(c, r) == TileCode.pine {
            let (x, y) = xy(c, r)
            pine(x + 6, y + 13, 0.9); pine(x + 17, y + 22, 1.05)
        }
    }
    // timber lies as driftwood on the sand
    for r in 0..<ROWS { for c in 0..<COLS where at(c, r) == TileCode.salt {
        let (x, y) = xy(c, r)
        for (i, ly) in [4, 11, 17].enumerated() {
            let lx = x + [3, 6, 2][i], ln = [17, 15, 19][i]
            cv.mult(lx + 1, y + ly + 4, ln, 2); cv.rect(lx, y + ly, ln, 4, Pal.wdM); cv.rect(lx, y + ly, ln, 1, Pal.wdL); cv.rect(lx, y + ly + 3, ln, 1, Pal.wdD)
            cv.rect(lx + ln - 2, y + ly + 1, 2, 2, Pal.cream); cv.set(lx + 5 + i * 2, y + ly + 2, Pal.wdD)
        }
    } }
    // by night the same island under a thin moon: everything keeps its place and loses its warmth
    if night { cv.mult(0, 0, MAP_W, MAP_H, (0.40, 0.50, 0.76)) }
    let paperC = night ? RGB(0xb9c6cc) : Pal.paper, paperFar = night ? RGB(0xa9b8c0) : RGB(0xe2dac4), ghostC = night ? RGB(0xa3b2ba) : Pal.ghost
    // the blank on whichever sides this island has it
    for r in 0..<ROWS {
        for c in 0..<COLS where at(c, r) == TileCode.blank {
            let (x, y) = xy(c, r)
            cv.rect(x - (c == 0 ? MAP_X0 : 0), y, T + (c == COLS - 1 ? 8 : 0), T, paperC)
            var k = 0
            while k < T { cv.set(max(0, x + k), y, ghostC); cv.set(x, y + k, ghostC); k += 4 }
        }
    }
    // the unwritten edge does not end at a line: the island thins into it, pixel by pixel
    thinIntoBlank(cv, tiles, paperC, paperFar)
    return cv
}

/// The flecks of paper that carry the blank a little way into the island: denser the nearer the blank.
/// A pixel is touched only when it lies within `reach` (46) of a blank pixel, so the distance to the blank is worked out, and the
/// pixels are visited, only on tiles within two tiles of a blank one: every pixel within 46 steps of a blank pixel is on such a
/// tile (or in the margin beside it), and there the passes give the distances up to 46 exactly (chamferPasses (2), (3), K = 46).
private func thinIntoBlank(_ cv: Canvas, _ tiles: TileCodes, _ paperC: RGB, _ paperFar: RGB) {
    let W = MAP_W, H = MAP_H, T = TILE
    // per tile row, the pixel columns to visit: the tiles within two of a blank tile, joined into spans
    var spans = [[(Int, Int)]](repeating: [], count: ROWS)
    var any = false
    for r in 0..<ROWS {
        var c = 0
        while c < COLS {
            var near = false
            for rr in max(0, r - 2)...min(ROWS - 1, r + 2) { for cc in max(0, c - 2)...min(COLS - 1, c + 2) where tiles.grid[rr * COLS + cc] == TileCode.blank { near = true } }
            if !near { c += 1; continue }
            // the margins left of the first tile and right of the last belong to those tiles' spans
            let x0 = c == 0 ? 0 : MAP_X0 + c * T, x1 = c == COLS - 1 ? W : MAP_X0 + (c + 1) * T
            if let last = spans[r].last, last.1 == x0 { spans[r][spans[r].count - 1].1 = x1 } else { spans[r].append((x0, x1)) }
            any = true; c += 1
        }
    }
    if !any { return }
    let d = UnsafeMutablePointer<Float>.allocate(capacity: W * H)
    defer { d.deallocate() }
    // starting values, on the spans and one pixel round them (the passes read that far): 0 on the blank, 9999 elsewhere.
    // The blank is the X tiles, and the margin left of an X tile in the first column.
    tiles.rows.withUnsafeBufferPointer { codes in
        for y in 0..<H {
            let row = codes.baseAddress! + (y / T) * W
            let marginBlank = tiles.grid[(y / T) * COLS] == TileCode.blank
            for rr in max(0, (y - 1) / T)...min(ROWS - 1, (y + 1) / T) { for s in spans[rr] {
                for x in max(0, s.0 - 1)..<min(W, s.1 + 1) { d[y * W + x] = row[x] == TileCode.blank || (x < MAP_X0 && marginBlank) ? 0 : 9999 }
            } }
        }
    }
    chamferPasses(d, W, H, spans: spans, rowHeight: T)
    let b8: [Int] = [0, 32, 8, 40, 2, 34, 10, 42, 48, 16, 56, 24, 50, 18, 58, 26, 12, 44, 4, 36, 14, 46, 6, 38, 60, 28, 52, 20, 62, 30, 54, 22, 3, 35, 11, 43, 1, 33, 9, 41, 51, 19, 59, 27, 49, 17, 57, 25, 15, 47, 7, 39, 13, 45, 5, 37, 63, 31, 55, 23, 61, 29, 53, 21]
    let reach = 46.0
    let near = pixelWord(paperC), far = pixelWord(paperFar)
    var n14 = NoiseRows(14, 97, 0, W)
    defer { n14.free() }
    cv.px.withUnsafeMutableBytes { raw in
        let pix = raw.baseAddress!
        for y in 0..<H {
            if spans[y / T].isEmpty { continue }
            n14.setRow(y)
            for s in spans[y / T] { for x in s.0..<s.1 {
                let dd = Double(d[y * W + x])
                if dd <= 0 || dd > reach { continue }
                // coarse cells, so it goes in flecks and not in a haze
                let cx = x / 2, cy = y / 2
                let t = 1 - dd / reach + (n14.value(x) - 0.5) * 0.5
                if t * t > (Double(b8[(cy & 7) * 8 + (cx & 7)]) + 0.5) / 64 { storePixel(pix, y * W + x, dd < 10 ? near : far) }
            } }
        }
    }
}

/// A small flat chart of an island for the logbook: one block per tile.
func renderThumb(_ isl: Island, _ s: Int) -> Canvas {
    // the island itself, seen small: each pixel is the middle one of the patch it stands for
    let full = renderIsland(isl)
    let cv = Canvas(COLS * s, ROWS * s, fill: Pal.sea)
    for y in 0..<(ROWS * s) { for x in 0..<(COLS * s) {
        cv.set(x, y, full.get(min(MAP_W - 1, MAP_X0 + (x * TILE + TILE / 2) / s), min(MAP_H - 1, (y * TILE + TILE / 2) / s)))
    } }
    for l in isl.lanes { cv.rect(l.c * s, l.r * s, s, s, Pal.red) }
    return cv
}
