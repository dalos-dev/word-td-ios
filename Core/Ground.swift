// The ground of an island, painted pixel by pixel from distance fields: sea depth, shore, sand, turf, river, rock and ink
// masses, then one light from the north-west with its cast shadows. Used by `renderIsland` in MapArt.swift.

import Foundation

/// Hash noise in 0..<1, steady for a given pixel.
@inline(__always) func hash2(_ x: Int, _ y: Int, _ s: Int = 0) -> Double {
    var h = UInt32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ s &* 2147483647)
    h = (h ^ (h >> 13)) &* 1274126177
    h ^= h >> 16
    return Double(h & 0xffff) / 65536.0
}
/// Smooth value noise in 0...1 with features about `scale` pixels across.
func smoothNoise(_ x: Int, _ y: Int, _ scale: Int, _ s: Int = 0) -> Double {
    let gx = x / scale, gy = y / scale
    let fx = Double(x % scale) / Double(scale), fy = Double(y % scale) / Double(scale)
    let ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy)
    let a = hash2(gx, gy, s), b = hash2(gx + 1, gy, s), c = hash2(gx, gy + 1, s), d = hash2(gx + 1, gy + 1, s)
    return (a * (1 - ux) + b * ux) * (1 - uy) + (c * (1 - ux) + d * ux) * uy
}
private let bayer4: [Double] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map { (Double($0) + 0.5) / 16 }

/// Distance in pixels from every pixel to the nearest inside pixel, by two chamfer passes over the box x0..<x1, y0..<y1 of a
/// w x h field `d` that already holds its starting values (0 inside, 9999 elsewhere). Over the whole field this is the plain
/// distance field of the old painter (Linux/equiv/equiv_pictures.swift compares the two).
/// Every pixel takes the least of its own value
/// and each neighbour's value plus 1 (beside) or 1.4142 (diagonal): first the neighbours left and above, top row first, then the
/// neighbours right and below, bottom row first. The least of a set of Floats (none NaN, none below 0) does not depend on the
/// order they are tried in, and each sum has the same two operands as in the plain loop, so the values are the same bit for bit.
///
/// Passes over a box. Write D for the result over the whole field and D' for the result when only a box B is visited, in the same
/// order, pixels outside B keeping their starting values.
///   (1) D' >= D everywhere: by induction over the order of the stores, every value D' is built from is >= the value D is built
///       from (a pixel outside B never falls below its start, sums and least-of are monotone).
///   (2) If B holds every pixel within K king's-move steps of an inside pixel, then D'(p) = D(p) wherever D(p) < K + 1.
///       A value below 9999 was built by a chain of sums from an inside pixel's 0, one neighbour step a sum. After j steps the
///       value is >= j (each step adds at least 1; rounding is monotone and j is a Float), and values only grow along the chain.
///       So the chain of a value below K + 1 has at most K steps, every pixel on it lies within K steps of its inside pixel and
///       so in B, and by induction along the chain B's pass finds the same candidates there; with (1) the values are equal.
///   (3) Outside such a B, D >= K + 1 (more than K steps from every inside pixel) and D' is the starting 9999.
/// So a reader that only asks "is the distance below t" for t <= K + 1, or uses the value only when it is, sees no difference.
/// When every pixel outside B starts at 0, D' = D everywhere. (1) gives only D' >= D; equality holds because the
/// unvisited pixels are 0 in both runs and stay 0, so every visited pixel is computed from identical operands in
/// both, by induction over the stores in pass order. (Corrected at review: the first wording claimed (1) alone sufficed.)
func chamferPasses(_ d: UnsafeMutablePointer<Float>, _ w: Int, _ h: Int, x0: Int, x1: Int, y0: Int, y1: Int) {
    if x0 >= x1 || y0 >= y1 { return }
    for y in y0..<y1 { chamferRowDown(d, w, y, x0, x1) }
    for y in stride(from: y1 - 1, through: y0, by: -1) { chamferRowUp(d, w, h, y, x0, x1) }
}
/// The same over a region that is not a box: `spans[y / rowHeight]` lists the column spans (x0, x1), left to right and apart, that
/// are visited in rows y. (1) to (3) above hold for any set B of pixels visited in the order of the passes.
func chamferPasses(_ d: UnsafeMutablePointer<Float>, _ w: Int, _ h: Int, spans: [[(Int, Int)]], rowHeight: Int) {
    for y in 0..<h { for s in spans[y / rowHeight] { chamferRowDown(d, w, y, s.0, s.1) } }
    for y in stride(from: h - 1, through: 0, by: -1) { for s in spans[y / rowHeight].reversed() { chamferRowUp(d, w, h, y, s.0, s.1) } }
}
/// First pass, columns x0..<x1 of row y, left to right: the neighbours to the left and above.
@inline(__always) private func chamferRowDown(_ d: UnsafeMutablePointer<Float>, _ w: Int, _ y: Int, _ x0: Int, _ x1: Int) {
    let o: Float = 1, g: Float = 1.4142
    let p = d + y * w
    if y == 0 {
        var x = max(x0, 1)
        while x < x1 { p[x] = min(p[x], p[x - 1] + o); x += 1 }
        return
    }
    let u = p - w
    var x = x0
    if x == 0 {                 // the first column: nothing to the left
        var v = min(p[0], u[0] + o)
        if w > 1 { v = min(v, u[1] + g) }
        p[0] = v; x = 1
    }
    let xe = min(x1, w - 1)
    if x < xe {
        // the value just stored and the three values above move along with x, so each step loads two values
        var left = p[x &- 1], ul = u[x &- 1], uc = u[x]
        while x < xe {
            let ur = u[x &+ 1]
            var v = min(p[x], left + o)
            v = min(v, uc + o); v = min(v, ul + g); v = min(v, ur + g)
            p[x] = v; left = v; ul = uc; uc = ur; x &+= 1
        }
    }
    if x < x1 {                 // the last column: nothing above and to the right
        var v = min(p[x], p[x - 1] + o)
        v = min(v, u[x] + o); v = min(v, u[x - 1] + g)
        p[x] = v
    }
}
/// Second pass, columns x0..<x1 of row y, right to left: the neighbours to the right and below.
@inline(__always) private func chamferRowUp(_ d: UnsafeMutablePointer<Float>, _ w: Int, _ h: Int, _ y: Int, _ x0: Int, _ x1: Int) {
    let o: Float = 1, g: Float = 1.4142
    let p = d + y * w
    if y == h - 1 {
        var x = min(x1 - 1, w - 2)
        while x >= x0 { p[x] = min(p[x], p[x + 1] + o); x -= 1 }
        return
    }
    let b = p + w
    var x = x1 - 1
    if x == w - 1 {             // the last column: nothing to the right
        var v = min(p[x], b[x] + o)
        if x > 0 { v = min(v, b[x - 1] + g) }
        p[x] = v; x -= 1
    }
    let xs = max(x0, 1)
    if x >= xs {
        var right = p[x &+ 1], br = b[x &+ 1], bc = b[x]
        while x >= xs {
            let bl = b[x &- 1]
            var v = min(p[x], right + o)
            v = min(v, bc + o); v = min(v, br + g); v = min(v, bl + g)
            p[x] = v; right = v; br = bc; bc = bl; x &-= 1
        }
    }
    if x >= x0 {                // the first column: nothing below and to the left
        var v = min(p[0], p[1] + o)
        v = min(v, b[0] + o); v = min(v, b[1] + g)
        p[0] = v
    }
}

/// `smoothNoise(x, y, scale, seed)` for the pixels of one picture row after another, from values kept per lattice row.
/// smoothNoise is (a * (1 - ux) + b * ux) * (1 - uy) + (c * (1 - ux) + d * ux) * uy with a, b, c, d the hash of the four lattice
/// points round the pixel. `top[x]` holds a * (1 - ux) + b * ux and `bot[x]` holds c * (1 - ux) + d * ux for the lattice row the
/// picture row lies in: they do not depend on y inside that lattice row, and `bot` of one lattice row is `top` of the next (the
/// same hashes in the same expression). `value` then does the two products and the sum that are left. Every operation has the
/// operands it has in smoothNoise, in the same order, so the result is the same bit for bit (x and y must not be negative:
/// smoothNoise's / and % round toward zero).
struct NoiseRows {
    let scale: Int, seed: Int
    /// The columns the rows are kept for.
    let xa: Int, xb: Int
    private var top: UnsafeMutablePointer<Double>, bot: UnsafeMutablePointer<Double>
    /// u[r] = f * f * (3 - 2 * f) for f = r / scale, and 1 - u[r]: smoothNoise's ux and uy by remainder.
    private let u: UnsafeMutablePointer<Double>, omu: UnsafeMutablePointer<Double>
    private let lattice: UnsafeMutablePointer<Double>
    private var gy = Int.min
    private var uy = 0.0, omuy = 1.0

    /// Call `free()` when done.
    init(_ scale: Int, _ seed: Int, _ xa: Int, _ xb: Int) {
        precondition(scale > 0 && xa >= 0 && xa <= xb)
        self.scale = scale; self.seed = seed; self.xa = xa; self.xb = xb
        top = .allocate(capacity: xb + scale); bot = .allocate(capacity: xb + scale)
        u = .allocate(capacity: scale); omu = .allocate(capacity: scale)
        lattice = .allocate(capacity: xb / scale + 2)
        for r in 0..<scale {
            let f = Double(r) / Double(scale)
            let v = f * f * (3 - 2 * f)
            u[r] = v; omu[r] = 1 - v
        }
    }
    func free() { top.deallocate(); bot.deallocate(); u.deallocate(); omu.deallocate(); lattice.deallocate() }

    /// row[x] = a * (1 - ux) + b * ux for lattice row g. Whole lattice cells are filled (so a little outside xa..<xb), one
    /// remainder at a time: for a fixed remainder the two factors are fixed and the loop only walks the lattice values.
    private func fill(_ row: UnsafeMutablePointer<Double>, _ g: Int) {
        if xa >= xb { return }
        let g0 = xa / scale, g1 = (xb - 1) / scale
        for gx in g0...(g1 + 1) { lattice[gx] = hash2(gx, g, seed) }
        for r in 0..<scale {
            let keep = omu[r], take = u[r]
            var x = g0 * scale + r, a = lattice[g0]
            for gx in g0...g1 {
                let b = lattice[gx &+ 1]
                row[x] = a * keep + b * take
                a = b; x &+= scale
            }
        }
    }
    /// Move to the picture row whose smoothNoise y is `y`.
    mutating func setRow(_ y: Int) {
        let g = y / scale, r = y % scale
        uy = u[r]; omuy = omu[r]
        if g == gy { return }
        if g == gy + 1 { swap(&top, &bot); fill(bot, g + 1) } else { fill(top, g); fill(bot, g + 1) }
        gy = g
    }
    /// smoothNoise(x, y, scale, seed) for the row set last, xa <= x < xb.
    @inline(__always) func value(_ x: Int) -> Double { return top[x] * omuy + bot[x] * uy }
}

/// The island's tile letters as small numbers, so that the painters compare bytes and not Characters.
enum TileCode {
    static let land: UInt8 = 0, sea: UInt8 = 1, water: UInt8 = 2, bridge: UInt8 = 3, glass: UInt8 = 4, salt: UInt8 = 5
    static let rock: UInt8 = 6, tar: UInt8 = 7, blank: UInt8 = 8, pine: UInt8 = 9
}
struct TileCodes {
    /// One code a tile, ROWS x COLS.
    let grid: [UInt8]
    /// One code a picture column for every tile row, ROWS x MAP_W: the tile under pixel (x, y) is rows[(y / TILE) * MAP_W + x],
    /// sea where the picture is wider than the tiles (isl.at gives "~" there).
    let rows: [UInt8]
    init(_ isl: Island) {
        var grid = [UInt8](repeating: TileCode.land, count: ROWS * COLS), rows = [UInt8](repeating: TileCode.sea, count: ROWS * MAP_W)
        for r in 0..<ROWS { for c in 0..<COLS {
            let ch = isl.at(c, r)
            // the same == the painters used to make; the letters are distinct, so the order of the tests does not matter
            let code: UInt8 = ch == "~" ? TileCode.sea : ch == "w" ? TileCode.water : ch == "=" ? TileCode.bridge : ch == "g" ? TileCode.glass
                : ch == "s" ? TileCode.salt : ch == "#" ? TileCode.rock : ch == "o" ? TileCode.tar : ch == "X" ? TileCode.blank : ch == "T" ? TileCode.pine : TileCode.land
            grid[r * COLS + c] = code
            let x0 = MAP_X0 + c * TILE
            for x in max(0, x0)..<min(MAP_W, x0 + TILE) { rows[r * MAP_W + x] = code }
        } }
        self.grid = grid; self.rows = rows
    }
    /// The code of isl.at(c, r): sea outside the island.
    func at(_ c: Int, _ r: Int) -> UInt8 { return c < 0 || r < 0 || c >= COLS || r >= ROWS ? TileCode.sea : grid[r * COLS + c] }
}

/// For every tile row, the spans of picture columns (x0, x1) whose tile satisfies `wanted`, left to right, touching spans joined.
/// The margins beside the tiles count as sea, as in `TileCodes.rows`.
func tileSpans(_ tiles: TileCodes, _ wanted: (UInt8) -> Bool) -> [[(Int, Int)]] {
    var spans = [[(Int, Int)]](repeating: [], count: ROWS)
    let seaWanted = wanted(TileCode.sea)
    for r in 0..<ROWS {
        var open = seaWanted && MAP_X0 > 0 ? 0 : -1          // where the span being built starts, -1 for none
        for c in 0..<COLS {
            let x = MAP_X0 + c * TILE
            if wanted(tiles.grid[r * COLS + c]) { if open < 0 { open = x } } else if open >= 0 { spans[r].append((open, x)); open = -1 }
        }
        let xEnd = MAP_X0 + COLS * TILE
        if seaWanted && xEnd < MAP_W { spans[r].append((open < 0 ? xEnd : open, MAP_W)) } else if open >= 0 { spans[r].append((open, xEnd)) }
    }
    return spans
}

/// Starting values of a distance field for passes over `spans`, set on the spans and one pixel round them, which is as far as
/// the passes read: 0 on the inside pixels, 9999 elsewhere. Inside are the pixels on a `code` tile, or with `complement` the
/// pixels not on one; with `leftMargin` also the margin left of a first-column tile that is inside.
func startDistances(_ d: UnsafeMutablePointer<Float>, _ tiles: TileCodes, _ spans: [[(Int, Int)]], inside code: UInt8, complement: Bool = false, leftMargin: Bool = false) {
    let W = MAP_W, H = MAP_H, T = TILE, X0 = MAP_X0
    let onCode: Float = complement ? 9999 : 0, offCode: Float = complement ? 0 : 9999
    tiles.rows.withUnsafeBufferPointer { codes in
        for y in 0..<H {
            // `!`: tiles.rows has ROWS * MAP_W > 0 codes (TileCodes.init)
            let r = y / T, row = codes.baseAddress! + r * W
            let marginInside = leftMargin && (tiles.grid[r * COLS] == code) != complement
            for rr in max(0, (y - 1) / T)...min(ROWS - 1, (y + 1) / T) { for s in spans[rr] {
                let x0 = max(0, s.0 - 1), x1 = min(W, s.1 + 1)
                for x in x0..<x1 { d[y * W + x] = row[x] == code ? onCode : offCode }
                if marginInside && x0 < X0 { for x in x0..<min(x1, X0) { d[y * W + x] = 0 } }
            } }
        }
    }
}

/// A colour as the four bytes of a pixel, read as one little-endian number: red lowest, then green, blue, and alpha 255.
@inline(__always) func pixelWord(_ c: RGB) -> UInt32 { return UInt32(c.r) | (UInt32(c.g) << 8) | (UInt32(c.b) << 16) | 0xff00_0000 }
/// Store a pixel word as pixel `i` of a picture's bytes.
@inline(__always) func storePixel(_ pix: UnsafeMutableRawPointer, _ i: Int, _ word: UInt32) { pix.storeBytes(of: word.littleEndian, toByteOffset: i * 4, as: UInt32.self) }
/// `shade` of a pixel word's colour, as a pixel word.
func shadeWord(_ p: UInt32, _ k: Double) -> UInt32 { return pixelWord(RGB(Int(p & 255), Int((p >> 8) & 255), Int((p >> 16) & 255)).shade(k)) }

/// Sea, shore, sand, grass and river, painted pixel by pixel from how far each pixel lies from the water:
/// a coast that wanders instead of following the grid, depth bands in the sea, a low cliff where land faces south.
/// `cv` must be MAP_W x MAP_H.
///
/// One pass over the picture. For every pixel in turn, left to right and top row first: what it is (land, sea or river, after the
/// coast has been worn back), its ground colour, the rock face if land stands just above it, and the turf detail. The plain
/// painter did these as four passes; a pixel's result in each pass depends only on values of its own pixel and on `kind` of
/// pixels above it, and the one write to another pixel (a tuft's tip, one row up) lands on a land pixel that is already finished,
/// so the single pass stores the same bytes.
@discardableResult func paintGround(_ cv: Canvas, _ tiles: TileCodes) -> [UInt8] {
    let W = MAP_W, H = MAP_H, T = TILE, N = W * H
    precondition(cv.w == W && cv.h == H && cv.px.count == N * 4, "paintGround paints a MAP_W x MAP_H picture")
    let dSea = UnsafeMutablePointer<Float>.allocate(capacity: N), dRiver = UnsafeMutablePointer<Float>.allocate(capacity: N)
    let dLand = UnsafeMutablePointer<Float>.allocate(capacity: N)
    let depth = UnsafeMutablePointer<Float>.allocate(capacity: N)          // how far into the water; set where kind is not 0
    let kind = UnsafeMutablePointer<UInt8>.allocate(capacity: N)           // 0 land, 1 sea, 2 river, after the coast has been worn back
    let run = UnsafeMutablePointer<Int>.allocate(capacity: W)              // per column: pixels of water since the last land above
    let bayer = UnsafeMutablePointer<Double>.allocate(capacity: 16)
    defer { dSea.deallocate(); dRiver.deallocate(); dLand.deallocate(); depth.deallocate(); kind.deallocate(); run.deallocate(); bayer.deallocate() }
    run.initialize(repeating: 0, count: W)
    for i in 0..<16 { bayer[i] = bayer4[i] }

    // the three distance fields: to the sea, to the river, to the land
    var anyLand = false, anySea = false
    var rx0 = W, rx1 = 0, ry0 = H, ry1 = 0                                 // the box round the river's pixels
    tiles.rows.withUnsafeBufferPointer { code in
        for r in 0..<ROWS {
            let base = r * T * W
            for x in 0..<W {
                let c = code[r * W + x]
                let isSea = c == TileCode.sea, isRiver = c == TileCode.water || c == TileCode.bridge
                dSea[base + x] = isSea ? 0 : 9999; dRiver[base + x] = isRiver ? 0 : 9999; dLand[base + x] = isSea || isRiver ? 9999 : 0
                if isRiver { rx0 = min(rx0, x); rx1 = max(rx1, x + 1); ry0 = min(ry0, r * T); ry1 = max(ry1, (r + 1) * T) }
                else if isSea { anySea = true } else { anyLand = true }
            }
            for j in 1..<T {
                memcpy(dSea + base + j * W, dSea + base, W * 4); memcpy(dRiver + base + j * W, dRiver + base, W * 4); memcpy(dLand + base + j * W, dLand + base, W * 4)
            }
        }
    }
    // A field with no inside pixel stays 9999 everywhere (9999 + 1 is never the lesser), so its passes are left out.
    // An inside pixel starts at 0 and stays 0, so the passes visit only the other pixels: the distance to the sea is worked
    // out on the tiles that are not sea, the distance to the land on the sea and river tiles (chamferPasses, last line).
    if anySea { chamferPasses(dSea, W, H, spans: tileSpans(tiles) { $0 != TileCode.sea }, rowHeight: T) }
    if anyLand { chamferPasses(dLand, W, H, spans: tileSpans(tiles) { $0 == TileCode.sea || $0 == TileCode.water || $0 == TileCode.bridge }, rowHeight: T) }
    // The river's distance is only ever asked "is it below 1.6 + a noise value" (below 2.7) and "is it below 4.5": passes over the
    // box of pixels within 4 steps of the river answer both as the whole field does (chamferPasses, (2) and (3), K = 4).
    let riverReach = 4, anyRiver = rx0 < rx1, X0 = MAP_X0
    if anyRiver { chamferPasses(dRiver, W, H, x0: max(0, rx0 - riverReach), x1: min(W, rx1 + riverReach), y0: max(0, ry0 - riverReach), y1: min(H, ry1 + riverReach)) }

    let deep = pixelWord(RGB(0x3d626d)), mid = pixelWord(RGB(0x4c747b)), shallow = pixelWord(RGB(0x66918f)), pale = pixelWord(RGB(0x86ada3)), foam = pixelWord(RGB(0xe9e4d0))
    let wet = pixelWord(RGB(0xa3976f)), sand = pixelWord(RGB(0xcbb988)), sandL = pixelWord(RGB(0xd9c998)), sandD = pixelWord(RGB(0xb9a777))
    let grD = RGB(0x7b8358), grM = RGB(0x878f60), grL = RGB(0x92996a), mud = pixelWord(RGB(0x66704e))
    let cliffT = pixelWord(RGB(0x4a4f52)), cliffM = pixelWord(RGB(0x3a4049)), cliffD = pixelWord(RGB(0x272d39))
    let rivM = pixelWord(RGB(0x5b8789)), rivL = pixelWord(RGB(0x78a4a0)), rivD = pixelWord(RGB(0x4a7279))
    // the colours the turf detail can give: grM, grL, grD and sand (in that order), plain, on a grid line, on a grid corner
    let ground = [grM, grL, grD, RGB(0xcbb988)]
    let groundWord = ground.map { pixelWord($0) }, lineWord = ground.map { pixelWord($0.shade(0.95)) }, cornerWord = ground.map { pixelWord($0.shade(0.84)) }
    let pinkLeaf = pixelWord(RGB(0x5f6a48)), pinkA = pixelWord(RGB(0xe6dfc8)), pinkB = pixelWord(RGB(0xc9a0a8))
    let tuftFoot = pixelWord(grD.shade(0.88)), tuftTip = pixelWord(grL.shade(1.06))
    let face = 6

    var n11 = NoiseRows(11, 3, 0, W), n5 = NoiseRows(5, 4, 0, W), n7 = NoiseRows(7, 5, 0, W), n17 = NoiseRows(17, 7, 0, W), n6 = NoiseRows(6, 8, 0, W)
    var n31 = NoiseRows(31, 11, 0, W), n13 = NoiseRows(13, 12, 0, W), n9 = NoiseRows(9, 21, 0, W), n4 = NoiseRows(4, 22, 0, W)
    var nRiver = NoiseRows(9, 31, 0, W), n23 = NoiseRows(23, 91, 0, W)
    defer { n11.free(); n5.free(); n7.free(); n17.free(); n6.free(); n31.free(); n13.free(); n9.free(); n4.free(); nRiver.free(); n23.free() }

    tiles.rows.withUnsafeBufferPointer { codes in
        cv.px.withUnsafeMutableBytes { raw in
            // `!`: the precondition above gives cv.px N * 4 > 0 bytes, and a buffer that is not empty has an address
            let pix = raw.baseAddress!
            for y in 0..<H {
                n11.setRow(y); n5.setRow(y); n17.setRow(y); n6.setRow(y); n31.setRow(y); n13.setRow(y); n9.setRow(y); n4.setRow(y); n23.setRow(y)
                // without a river tile the river's distance is 9999 everywhere and no pixel is river: its two noises are never read
                if anyRiver { n7.setRow(y); nRiver.setRow(y * 3) }
                // `!`: tiles.rows has ROWS * MAP_W > 0 codes (TileCodes.init)
                let code = codes.baseAddress! + (y / T) * W
                let ly = y % T, brow = bayer + (y & 3) * 4
                var i = y * W
                for x in 0..<W {
                    let c = code[x]
                    // what the pixel is
                    var k: UInt8 = 0
                    if c == TileCode.sea {
                        let wear = Float(1.5 + 3.0 * n11.value(x) + 1.0 * n5.value(x))
                        k = 1; depth[i] = dLand[i] + wear
                    } else if c == TileCode.water || c == TileCode.bridge {
                        k = 2; depth[i] = dLand[i] + 1.5
                    } else {
                        let wear = Float(1.5 + 3.0 * n11.value(x) + 1.0 * n5.value(x))
                        if dSea[i] < wear { k = 1; depth[i] = wear - dSea[i] }
                        else if anyRiver && dRiver[i] < 1.6 + Float(n7.value(x)) { k = 2; depth[i] = 1 }
                    }
                    kind[i] = k
                    let b = brow[x & 3]
                    var col: UInt32
                    if k == 0 {
                        run[x] = 0
                        var g = -1          // which of `ground` the pixel is, -1 for none of them
                        let ds = Double(dSea[i])
                        if ds < 4.2 + n6.value(x) { col = wet }
                        else {
                            let reach = 9.0 + 7.0 * n17.value(x) + (c == TileCode.glass || c == TileCode.salt ? 40 : 0)
                            if ds < reach + 3 * b {
                                col = sand; g = 3
                                let grain = hash2(x, y, 9)
                                if grain > 0.965 { col = sandL; g = -1 } else if grain < 0.03 { col = sandD; g = -1 }
                            } else {
                                // broad patches of lighter and darker turf, edges broken up by the dither
                                let n = 0.65 * n31.value(x) + 0.35 * n13.value(x) + (b - 0.5) * 0.14
                                g = n > 0.66 ? 1 : n < 0.31 ? 2 : 0
                                col = groundWord[g]
                                if Double(dRiver[i]) < 4.5 { col = mud; g = -1 }
                            }
                        }
                        // turf detail: sparse tufts, and a grid faint enough to read without ruling the land into squares
                        if y >= 2 && g >= 0 {
                            var pink = false
                            if g < 3 && kind[i - W] == 0 {
                                if n23.value(x) > 0.78 && hash2(x, y, 92) > 0.993 {
                                    // sea-pinks where the ground suits them
                                    col = pinkLeaf; pink = true
                                    storePixel(pix, i - W, hash2(x, y, 93) > 0.5 ? pinkA : pinkB)
                                } else if hash2(x, y, 51) > 0.992 {
                                    col = tuftFoot
                                    storePixel(pix, i - W, tuftTip)
                                }
                            }
                            if !pink && x >= X0 {
                                let lx = (x - X0) % T
                                if lx == 0 || ly == 0 { col = (lx < 3 && ly == 0) || (ly < 3 && lx == 0) ? cornerWord[g] : lineWord[g] }
                            }
                        }
                    } else {
                        if k == 1 {
                            let d = Double(depth[i]) + 2.5 * n9.value(x)
                            if d < 2.4 { col = n4.value(x) > 0.3 ? foam : pale }
                            else if d < 7 + 3 * b { col = pale }
                            else if d < 17 + 6 * b { col = shallow }
                            else if d < 38 + 14 * b { col = mid }
                            else { col = deep }
                        } else {
                            let d = Double(depth[i])
                            col = d < 3 ? rivD : (d > 8 && nRiver.value(x) > 0.72 ? rivL : rivM)
                        }
                        // the land stands a little above the water: a low rock face wherever it looks south
                        let r = run[x] + 1
                        run[x] = r
                        if r <= face + 4 && r <= y {            // r > y: water from the top edge down, no land above
                            let h = k == 1 ? face : 3
                            if r <= h {
                                let streak = hash2(x / 2, 0, 41) > 0.7
                                col = r == 1 ? cliffT : r == h ? cliffD : (streak ? cliffD : cliffM)
                            } else if r == h + 1 && k == 1 && smoothNoise(x, y, 5, 42) > 0.25 { col = foam }
                            else if r <= h + 4 && k == 1 { col = shadeWord(col, 0.86) }
                        }
                    }
                    storePixel(pix, i, col)
                    i += 1
                }
            }
        }
    }
    // light catching the swell, away from shore
    for n in 0..<140 {
        let x = Int(hash2(n, 1, 61) * Double(W - 12)), y = Int(hash2(n, 2, 62) * Double(H - 2)), len = 3 + Int(hash2(n, 3, 63) * 6)
        var ok = true
        for j in -2..<(len + 2) where x + j < 0 || x + j >= W || kind[y * W + x + j] != 1 || depth[y * W + x + j] < 14 { ok = false }
        if !ok { continue }
        let c = hash2(n, 4, 64) > 0.6 ? RGB(0x86ada3) : RGB(0x66918f)
        for j in 0..<len { cv.set(x + j, y, c) }
        if len > 5 { cv.set(x + 1, y + 1, RGB(0x4c747b)); cv.set(x + 2, y + 1, RGB(0x4c747b)) }
    }
    return Array(UnsafeBufferPointer(start: kind, count: N))
}

/// Rock outcrops and ink seeps, shaped from how deep each pixel sits inside its patch so they read as masses, not tiles.
/// `cv` must be MAP_W x MAP_H.
///
/// Both masses are painted only on their own tiles. A pixel's depth in its patch is its distance to the nearest pixel outside
/// the patch: a pixel on another tile is outside the patch (distance 0, nothing painted, not rock), and passes over the patch's
/// tiles alone give the distances there exactly (chamferPasses: every pixel that is not visited starts at 0).
@discardableResult func paintMasses(_ cv: Canvas, _ tiles: TileCodes) -> [Bool] {
    let W = MAP_W, H = MAP_H, T = TILE, N = W * H
    precondition(cv.w == W && cv.h == H && cv.px.count == N * 4, "paintMasses paints a MAP_W x MAP_H picture")
    /// The spans of the tiles of one kind and the pixel box round them, or nil when there are none.
    func patch(_ code: UInt8) -> (spans: [[(Int, Int)]], x0: Int, x1: Int, y0: Int, y1: Int)? {
        let spans = tileSpans(tiles) { $0 == code }
        var x0 = W, x1 = 0, y0 = H, y1 = 0
        for r in 0..<ROWS { for s in spans[r] { x0 = min(x0, s.0); x1 = max(x1, s.1); y0 = min(y0, r * T); y1 = max(y1, (r + 1) * T) } }
        return x0 < x1 ? (spans, x0, x1, y0, y1) : nil
    }
    /// The distance from every pixel on the spans to the nearest pixel not on a `code` tile.
    func depthInPatch(_ code: UInt8, _ spans: [[(Int, Int)]], _ d: UnsafeMutablePointer<Float>) {
        startDistances(d, tiles, spans, inside: code, complement: true)
        chamferPasses(d, W, H, spans: spans, rowHeight: T)
    }
    let d = UnsafeMutablePointer<Float>.allocate(capacity: N)
    defer { d.deallocate() }

    if let b = patch(TileCode.tar) {
        depthInPatch(TileCode.tar, b.spans, d)
        let ink = pixelWord(RGB(0x171b27)), rim = pixelWord(RGB(0x262d3f)), sheen = pixelWord(RGB(0x3a4763)), glint = pixelWord(RGB(0x5d6f8f)), stain = pixelWord(RGB(0x4f5a45))
        // the oily bands read the noise up to 3 pixels to the right of the pixel
        let bandW = b.x1 + 4
        var n9 = NoiseRows(9, 71, b.x0, b.x1), n13 = NoiseRows(13, 72, b.x0, b.x1), n10 = NoiseRows(10, 73, b.x0, bandW)
        defer { n9.free(); n13.free(); n10.free() }
        cv.px.withUnsafeMutableBytes { raw in
            // `!`: the precondition above gives cv.px N * 4 > 0 bytes, and a buffer that is not empty has an address
            let pix = raw.baseAddress!
            for y in b.y0..<b.y1 where !b.spans[y / T].isEmpty {
                n9.setRow(y); n13.setRow(y); n10.setRow(y * 2)
                for s in b.spans[y / T] { for x in s.0..<s.1 {
                    let i = y * W + x, dd = Double(d[i])
                    if dd <= 0 { continue }
                    let wear = 2.0 + 3.0 * n9.value(x)
                    if dd < wear { if dd > wear - 2.2 { storePixel(pix, i, stain) }; continue }
                    let inn = dd - wear
                    var c = inn < 1.6 ? rim : ink
                    // slow oily bands across the surface
                    let bx = x + Int(4 * n13.value(x))
                    let band = bx < bandW ? n10.value(bx) : smoothNoise(bx, y * 2, 10, 73)
                    if inn > 3 && band > 0.7 { c = sheen }
                    if inn > 4 && band > 0.83 && hash2(x / 3, y, 74) > 0.55 { c = glint }
                    storePixel(pix, i, c)
                } }
            }
        }
    }
    var rockMask = [Bool](repeating: false, count: N)
    guard let b = patch(TileCode.rock) else { return rockMask }
    depthInPatch(TileCode.rock, b.spans, d)
    let hi = pixelWord(RGB(0xa9b3b1)), lt = pixelWord(RGB(0x8793a0)), md = pixelWord(RGB(0x6a7888)), dk = pixelWord(RGB(0x4b596c)), dd = pixelWord(RGB(0x333f52)), out = pixelWord(RGB(0x1f2937))
    let faceH = 8
    // The top is broken into plates, one seed in every 14 x 12 cell: a pixel belongs to the nearest seed of the nine cells round
    // it. The seeds of the cells the box can reach are worked out once, and a pixel's plate once (it is asked for by the pixel
    // itself, by the pixel to its left and by the pixel above).
    let cx0 = b.x0 / 14 - 1, cxn = b.x1 / 14 + 1 - cx0 + 1, cy0 = b.y0 / 12 - 1, cyn = b.y1 / 12 + 1 - cy0 + 1
    let seedX = UnsafeMutablePointer<Double>.allocate(capacity: cxn * cyn), seedY = UnsafeMutablePointer<Double>.allocate(capacity: cxn * cyn)
    let bw = b.x1 - b.x0 + 1, bh = b.y1 - b.y0 + 1
    let plates = UnsafeMutablePointer<Int32>.allocate(capacity: bw * bh)     // Int32.min: not worked out yet
    // per column: the row of the lowest-numbered rock pixel met so far (rows are met bottom first) and how many rock pixels
    // lie in an unbroken run from it downward
    let runTop = UnsafeMutablePointer<Int>.allocate(capacity: W), runLength = UnsafeMutablePointer<Int>.allocate(capacity: W)
    defer { seedX.deallocate(); seedY.deallocate(); plates.deallocate(); runTop.deallocate(); runLength.deallocate() }
    for cy in 0..<cyn { for cx in 0..<cxn {
        let gx = cx0 + cx, gy = cy0 + cy
        seedX[cy * cxn + cx] = Double(gx * 14) + hash2(gx, gy, 85) * 14; seedY[cy * cxn + cx] = Double(gy * 12) + hash2(gx, gy, 86) * 12
    } }
    plates.initialize(repeating: Int32.min, count: bw * bh)
    runTop.initialize(repeating: -2, count: W)
    func plate(_ px: Int, _ py: Int) -> Int {
        let slot = (py - b.y0) * bw + (px - b.x0)
        if plates[slot] != Int32.min { return Int(plates[slot]) }
        var best = 1e9, id = 0
        let gx = px / 14, gy = py / 12
        for da in -1...1 { for db in -1...1 {
            let cell = (gy + db - cy0) * cxn + (gx + da - cx0)
            let sx = seedX[cell], sy = seedY[cell]
            let dq = (sx - Double(px)) * (sx - Double(px)) + (sy - Double(py)) * (sy - Double(py))
            if dq < best { best = dq; id = (gx + da) * 131 + (gy + db) * 17 }
        } }
        plates[slot] = Int32(id)
        return id
    }
    var n8 = NoiseRows(8, 81, b.x0, b.x1)
    defer { n8.free() }
    rockMask.withUnsafeMutableBufferPointer { rock in
        for y in b.y0..<b.y1 where !b.spans[y / T].isEmpty {
            n8.setRow(y)
            for s in b.spans[y / T] { for x in s.0..<s.1 where d[y * W + x] > Float(1.0 + 3.2 * n8.value(x)) { rock[y * W + x] = true } }
        }
        cv.px.withUnsafeMutableBytes { raw in
            // `!`: the precondition above gives cv.px N * 4 > 0 bytes, and a buffer that is not empty has an address
            let pix = raw.baseAddress!
            // bottom row first, so that each column knows how much rock lies just below (a pixel's colour depends on the mask
            // and on where it is, not on the order the pixels are painted in)
            for y in stride(from: b.y1 - 1, through: b.y0, by: -1) {
                for s in b.spans[y / T] { for x in s.0..<s.1 {
                    let i = y * W + x
                    if !rock[i] { continue }
                    // rock pixels in an unbroken run just below this one
                    let under = runTop[x] == y + 1 ? runLength[x] : 0
                    runTop[x] = y; runLength[x] = under + 1
                    let edge = (x > 0 && !rock[i - 1]) || (x < W - 1 && !rock[i + 1]) || (y > 0 && !rock[i - W]) || (y < H - 1 && !rock[i + W])
                    var c: UInt32
                    if edge { c = out }
                    else if under < faceH {
                        // the south face: dark, with a few lighter seams
                        c = under < 2 ? dd : (hash2(x / 3, 0, 82) > 0.72 ? md : dk)
                    } else {
                        // the top: each plate has one tone, and the cracks between them are dark on the side away from the
                        // light and bright on the side toward it
                        let me = plate(x, y)
                        let tone = hash2(me, 0, 87)
                        c = tone > 0.7 ? md : tone < 0.25 ? hi : lt
                        if plate(x + 1, y) != me || plate(x, y + 1) != me { c = c == md ? dk : md }
                        if (x > 1 && !rock[i - 2]) || (y > 1 && !rock[i - 2 * W]) { c = hi }                 // toward the light
                        else if x < W - 2 && !rock[i + 2] { c = dk }                                          // away from it
                        // the lip catches the light: exactly faceH rock pixels below, then one inside the picture that is not rock
                        if under == faceH && y + faceH + 1 < H { c = hi }
                    }
                    storePixel(pix, i, c)
                } }
            }
        }
    }
    return rockMask
}

/// One light for the whole island: low, from the north-west. Whatever stands higher throws its shadow to the south-east,
/// in one shadow colour, and the ground warms toward the light and cools away from it.
let SHADOW_K = (0.72, 0.77, 0.90)

/// A pixel of height h below 11 is in shadow when, for some k in 1...11, the pixel k to the left and (k + 1) / 2 up is inside the
/// picture and stands at least k higher. Heights are 0 (water), 3 (land), 11 (rock) and 13 (pine crowns), so:
///   - a pixel of height 3 or 0 can be shadowed by a rock or a crown: those are few, and each marks the pixels it shadows;
///   - a water pixel is also shadowed by land (3 higher) at k = 1, 2, 3: three pixels to look at.
/// That is the same set of pixels the plain search over all eleven k for every pixel finds. Then every pixel is darkened if in
/// shadow and warmed or cooled, in that order, as the two passes of the plain painter did.
func lightIsland(_ cv: Canvas, _ tiles: TileCodes, kind: [UInt8], rock: [Bool]) {
    let W = MAP_W, H = MAP_H, T = TILE, N = W * H
    precondition(cv.w == W && cv.h == H && cv.px.count == N * 4 && kind.count == N && rock.count == N, "lightIsland lights a MAP_W x MAP_H picture")
    let hgt = UnsafeMutablePointer<Int8>.allocate(capacity: N), dark = UnsafeMutablePointer<Bool>.allocate(capacity: N)
    let xw = UnsafeMutablePointer<Double>.allocate(capacity: W)
    let shadow = UnsafeMutablePointer<UInt8>.allocate(capacity: 768)        // a darkened channel value, by channel and value
    defer { hgt.deallocate(); dark.deallocate(); xw.deallocate(); shadow.deallocate() }
    kind.withUnsafeBufferPointer { kind in rock.withUnsafeBufferPointer { rock in
        for i in 0..<N { hgt[i] = kind[i] == 0 ? (rock[i] ? 11 : 3) : 0 }
    } }
    // pines: their crowns stand tallest
    for r in 0..<ROWS { for c in 0..<COLS where tiles.grid[r * COLS + c] == TileCode.pine {
        let x0 = MAP_X0 + c * T, y0 = r * T
        for (cx, cy, rad) in [(x0 + 8, y0 + 4, 5), (x0 + 19, y0 + 11, 6)] {
            for dy in -rad...rad { for dx in -rad...rad where dx * dx + dy * dy <= rad * rad {
                let x = cx + dx, y = cy + dy
                if x >= 0 && y >= 0 && x < W && y < H { hgt[y * W + x] = 13 }
            } }
        }
    } }
    dark.initialize(repeating: false, count: N)
    for i in 0..<N where hgt[i] >= 11 {
        let y = i / W, x = i - y * W, tall = Int(hgt[i])
        for k in 1...11 {
            let px = x + k, py = y + (k + 1) / 2
            if px >= W || py >= H { break }
            let h = Int(hgt[py * W + px])
            if h < 11 && tall - h >= k { dark[py * W + px] = true }
        }
    }
    for v in 0..<256 {
        shadow[v] = UInt8(Double(v) * SHADOW_K.0); shadow[256 + v] = UInt8(Double(v) * SHADOW_K.1); shadow[512 + v] = UInt8(Double(v) * SHADOW_K.2)
    }
    for x in 0..<W { xw[x] = Double(x) / Double(W) }
    cv.px.withUnsafeMutableBufferPointer { px in
        // `!`: the precondition above gives cv.px N * 4 > 0 bytes, and a buffer that is not empty has an address
        var p = px.baseAddress!, i = 0
        for y in 0..<H {
            let yh = Double(y) / Double(H)
            for x in 0..<W {
                var r = p[0], g = p[1], b = p[2]
                var inShadow = dark[i]
                if !inShadow && hgt[i] == 0 {
                    // water: land one, two or three steps toward the light is high enough
                    inShadow = (x >= 1 && y >= 1 && hgt[i &- W &- 1] != 0) || (x >= 2 && y >= 1 && hgt[i &- W &- 2] != 0) || (x >= 3 && y >= 2 && hgt[i &- 2 &* W &- 3] != 0)
                }
                if inShadow { r = shadow[Int(r)]; g = shadow[256 + Int(g)]; b = shadow[512 + Int(b)] }
                // warm toward the light, cool away from it
                let u = (xw[x] + yh) / 2
                p[0] = UInt8(Double(r) * min(1.0, 1.06 - 0.16 * u)); p[1] = UInt8(Double(g) * min(1.0, 1.05 - 0.13 * u)); p[2] = UInt8(Double(b) * min(1.0, 1.0 - 0.04 * u))
                p += 4; i &+= 1
            }
        }
    }
}
