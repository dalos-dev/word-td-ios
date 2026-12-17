// Equivalence check for the painters: frozen copies of the painters as they were before optimisation, compared byte for
// byte with the current ones over many islands.

import Foundation

// Equivalence check for package A (pictures): `build/core_test equiv_pictures [...]`.
//
// The first half of this file is the picture code of commit 185c34a (Core/Canvas.swift, Core/Ground.swift, Core/MapArt.swift,
// Core/Decor.swift), copied by sed before Core was changed, with every name given a Ref prefix so that nothing in it
// reaches the code under test: RefRGB, RefCanvas, RefPal, refHash2, refSmoothNoise, refDistanceField, refPaintGround,
// refPaintMasses, refLightIsland, refRenderIsland, refRenderThumb, refRenderDesk, refRenderChart. It shares with Core only the
// island itself (Island, generateIsland) and the constants TILE, MAP_X0, MAP_W, MAP_H, COLS, ROWS.
// The second half paints islands with both and compares the pictures byte for byte.
// Changed since the copy (quality package Q3), each only because the same thing was deleted from Core and listed here:
//   - Core's `distanceField` had no caller left in Core and is gone; the check runs Core's box passes over the whole field
//     itself and compares that with refDistanceField. The parts are painted through TileCodes(isl): the Island-taking forms are gone.
//   - RefCanvas.polygon has no `outline` parameter (Canvas.polygon's was never passed in Core or iOS; only this check passed it).
//   - RefCanvas.ring is gone, with the one line here that compared it (Canvas.ring had no caller in Core or iOS).
//   - refRenderIsland has no `night` parameter and no night branch (no caller in Core ever passed it; the night comparison went too).

// ---------------------------------------------------------------------------------------------------------------------------
// Reference: Core/Canvas.swift at 185c34a
// ---------------------------------------------------------------------------------------------------------------------------

struct RefRGB: Equatable {
    var r: UInt8, g: UInt8, b: UInt8
    init(_ r: Int, _ g: Int, _ b: Int) { self.r = UInt8(max(0, min(255, r))); self.g = UInt8(max(0, min(255, g))); self.b = UInt8(max(0, min(255, b))) }
    init(_ hex: UInt32) { r = UInt8((hex >> 16) & 255); g = UInt8((hex >> 8) & 255); b = UInt8(hex & 255) }
    func shade(_ k: Double) -> RefRGB { return RefRGB(Int(Double(r) * k), Int(Double(g) * k), Int(Double(b) * k)) }
    var hex: UInt32 { return (UInt32(r) << 16) | (UInt32(g) << 8) | UInt32(b) }
}

/// A plain RGBA pixel buffer with the few drawing calls the map art needs.
final class RefCanvas {
    let w: Int
    let h: Int
    var px: [UInt8]
    /// True for pictures with see-through parts.
    var alpha = false
    /// A picture that starts wholly transparent.
    init(clear w: Int, _ h: Int) {
        self.w = w; self.h = h; alpha = true
        px = [UInt8](repeating: 0, count: w * h * 4)
    }
    init(_ w: Int, _ h: Int, fill: RefRGB) {
        self.w = w; self.h = h
        px = [UInt8](repeating: 255, count: w * h * 4)
        rect(0, 0, w, h, fill)
    }
    @inline(__always) func set(_ x: Int, _ y: Int, _ c: RefRGB) {
        if x < 0 || y < 0 || x >= w || y >= h { return }
        let i = (y * w + x) * 4
        px[i] = c.r; px[i + 1] = c.g; px[i + 2] = c.b; px[i + 3] = 255
    }
    func get(_ x: Int, _ y: Int) -> RefRGB {
        if x < 0 || y < 0 || x >= w || y >= h { return RefRGB(0, 0, 0) }
        let i = (y * w + x) * 4
        return RefRGB(Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
    }
    func rect(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ c: RefRGB) {
        let x0 = max(0, x), y0 = max(0, y), x1 = min(w, x + rw), y1 = min(h, y + rh)
        if x1 <= x0 || y1 <= y0 { return }
        for j in y0..<y1 {
            var i = (j * w + x0) * 4
            for _ in x0..<x1 { px[i] = c.r; px[i + 1] = c.g; px[i + 2] = c.b; px[i + 3] = 255; i += 4 }
        }
    }
    /// Darken a block (shadows).
    func mult(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ k: (Double, Double, Double) = (0.78, 0.82, 0.88)) {
        let x0 = max(0, x), y0 = max(0, y), x1 = min(w, x + rw), y1 = min(h, y + rh)
        if x1 <= x0 || y1 <= y0 { return }
        for j in y0..<y1 {
            for i0 in x0..<x1 {
                let i = (j * w + i0) * 4
                px[i] = UInt8(Double(px[i]) * k.0); px[i + 1] = UInt8(Double(px[i + 1]) * k.1); px[i + 2] = UInt8(Double(px[i + 2]) * k.2)
            }
        }
    }
    func line(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: RefRGB) {
        var x = x0, y = y0
        let dx = abs(x1 - x0), dy = -abs(y1 - y0)
        let sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1
        var err = dx + dy
        while true {
            set(x, y, c)
            if x == x1 && y == y1 { break }
            let e2 = 2 * err
            if e2 >= dy { err += dy; x += sx }
            if e2 <= dx { err += dx; y += sy }
        }
    }
    func polygon(_ pts: [(Int, Int)], fill: RefRGB) {
        guard pts.count >= 3 else { return }
        var minY = Int.max, maxY = Int.min
        for p in pts { minY = min(minY, p.1); maxY = max(maxY, p.1) }
        let yLo = max(0, minY), yHi = min(h - 1, maxY)
        if yLo > yHi { return }
        for y in yLo...yHi {
            var xs: [Double] = []
            let fy = Double(y)
            for i in 0..<pts.count {
                let a = pts[i], b = pts[(i + 1) % pts.count]
                if a.1 == b.1 { continue }
                let lo = min(a.1, b.1), hi = max(a.1, b.1)
                if y < lo || y >= hi { continue }
                xs.append(Double(a.0) + (fy - Double(a.1)) * Double(b.0 - a.0) / Double(b.1 - a.1))
            }
            xs.sort()
            var i = 0
            while i + 1 < xs.count {
                let xa = Int(xs[i].rounded()), xb = Int(xs[i + 1].rounded())
                if xb >= xa { rect(xa, y, xb - xa + 1, 1, fill) }
                i += 2
            }
        }
        for i in 0..<pts.count { let a = pts[i], b = pts[(i + 1) % pts.count]; line(a.0, a.1, b.0, b.1, fill) }
    }
}

// ---- Reference: Core/Ground.swift at 185c34a ----

/// Hash noise in 0..<1, steady for a given pixel.
@inline(__always) func refHash2(_ x: Int, _ y: Int, _ s: Int = 0) -> Double {
    var h = UInt32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ s &* 2147483647)
    h = (h ^ (h >> 13)) &* 1274126177
    h ^= h >> 16
    return Double(h & 0xffff) / 65536.0
}
/// Smooth value noise in 0...1 with features about `scale` pixels across.
func refSmoothNoise(_ x: Int, _ y: Int, _ scale: Int, _ s: Int = 0) -> Double {
    let gx = x / scale, gy = y / scale
    let fx = Double(x % scale) / Double(scale), fy = Double(y % scale) / Double(scale)
    let ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy)
    let a = refHash2(gx, gy, s), b = refHash2(gx + 1, gy, s), c = refHash2(gx, gy + 1, s), d = refHash2(gx + 1, gy + 1, s)
    return (a * (1 - ux) + b * ux) * (1 - uy) + (c * (1 - ux) + d * ux) * uy
}
private let refBayer4: [Double] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map { (Double($0) + 0.5) / 16 }

/// Distance in pixels from every pixel to the nearest pixel where `inside` is true (two-pass chamfer).
func refDistanceField(_ w: Int, _ h: Int, _ inside: [Bool]) -> [Float] {
    var d = [Float](repeating: 9999, count: w * h)
    for i in 0..<(w * h) where inside[i] { d[i] = 0 }
    let o: Float = 1, g: Float = 1.4142
    for y in 0..<h { for x in 0..<w {
        let i = y * w + x; var v = d[i]
        if x > 0 { v = min(v, d[i - 1] + o) }
        if y > 0 { v = min(v, d[i - w] + o); if x > 0 { v = min(v, d[i - w - 1] + g) }; if x < w - 1 { v = min(v, d[i - w + 1] + g) } }
        d[i] = v
    } }
    for y in stride(from: h - 1, through: 0, by: -1) { for x in stride(from: w - 1, through: 0, by: -1) {
        let i = y * w + x; var v = d[i]
        if x < w - 1 { v = min(v, d[i + 1] + o) }
        if y < h - 1 { v = min(v, d[i + w] + o); if x < w - 1 { v = min(v, d[i + w + 1] + g) }; if x > 0 { v = min(v, d[i + w - 1] + g) } }
        d[i] = v
    } }
    return d
}

/// Sea, shore, sand, grass and river, painted pixel by pixel from how far each pixel lies from the water:
/// a coast that wanders instead of following the grid, depth bands in the sea, a low cliff where land faces south.
@discardableResult func refPaintGround(_ cv: RefCanvas, _ isl: Island) -> [UInt8] {
    let W = MAP_W, H = MAP_H, T = TILE
    func tile(_ x: Int, _ y: Int) -> Character {
        let c = (x - MAP_X0) >= 0 ? (x - MAP_X0) / T : -1, r = y / T
        return isl.at(c, r)
    }
    var sea = [Bool](repeating: false, count: W * H), river = sea, land = sea
    for y in 0..<H { for x in 0..<W {
        let ch = tile(x, y), i = y * W + x
        if ch == "~" { sea[i] = true } else if ch == "w" || ch == "=" { river[i] = true } else { land[i] = true }
    } }
    let dSea = refDistanceField(W, H, sea), dRiver = refDistanceField(W, H, river), dLand = refDistanceField(W, H, land)
    // 0 land, 1 sea, 2 river, after the coast has been worn back
    var kind = [UInt8](repeating: 0, count: W * H)
    var depth = [Float](repeating: 0, count: W * H)          // how far into the water
    for y in 0..<H { for x in 0..<W {
        let i = y * W + x
        let wear = Float(1.5 + 3.0 * refSmoothNoise(x, y, 11, 3) + 1.0 * refSmoothNoise(x, y, 5, 4))
        if sea[i] { kind[i] = 1; depth[i] = dLand[i] + wear }
        else if river[i] { kind[i] = 2; depth[i] = dLand[i] + 1.5 }
        else if dSea[i] < wear { kind[i] = 1; depth[i] = wear - dSea[i] }
        else if dRiver[i] < 1.6 + Float(refSmoothNoise(x, y, 7, 5)) { kind[i] = 2; depth[i] = 1 }
    } }
    let deep = RefRGB(0x3d626d), mid = RefRGB(0x4c747b), shallow = RefRGB(0x66918f), pale = RefRGB(0x86ada3), foam = RefRGB(0xe9e4d0)
    let wet = RefRGB(0xa3976f), sand = RefRGB(0xcbb988), sandL = RefRGB(0xd9c998), sandD = RefRGB(0xb9a777)
    let grD = RefRGB(0x7b8358), grM = RefRGB(0x878f60), grL = RefRGB(0x92996a), mud = RefRGB(0x66704e)
    let cliffT = RefRGB(0x4a4f52), cliffM = RefRGB(0x3a4049), cliffD = RefRGB(0x272d39)
    let rivM = RefRGB(0x5b8789), rivL = RefRGB(0x78a4a0), rivD = RefRGB(0x4a7279)
    for y in 0..<H { for x in 0..<W {
        let i = y * W + x, k = kind[i], b = refBayer4[(y & 3) * 4 + (x & 3)]
        var col: RefRGB
        if k == 0 {
            let ds = Double(dSea[i]), ch = tile(x, y)
            let reach = 9.0 + 7.0 * refSmoothNoise(x, y, 17, 7) + (ch == "g" || ch == "s" ? 40 : 0)
            if ds < 4.2 + refSmoothNoise(x, y, 6, 8) { col = wet }
            else if ds < reach + 3 * b {
                col = sand
                let g = refHash2(x, y, 9)
                if g > 0.965 { col = sandL } else if g < 0.03 { col = sandD }
            } else {
                // broad patches of lighter and darker turf, edges broken up by the dither
                let n = 0.65 * refSmoothNoise(x, y, 31, 11) + 0.35 * refSmoothNoise(x, y, 13, 12) + (b - 0.5) * 0.14
                col = n > 0.66 ? grL : n < 0.31 ? grD : grM
                if Double(dRiver[i]) < 4.5 { col = mud }
            }
        } else if k == 1 {
            let d = Double(depth[i]) + 2.5 * refSmoothNoise(x, y, 9, 21)
            if d < 2.4 { col = refSmoothNoise(x, y, 4, 22) > 0.3 ? foam : pale }
            else if d < 7 + 3 * b { col = pale }
            else if d < 17 + 6 * b { col = shallow }
            else if d < 38 + 14 * b { col = mid }
            else { col = deep }
        } else {
            let d = Double(depth[i])
            col = d < 3 ? rivD : (d > 8 && refSmoothNoise(x, y * 3, 9, 31) > 0.72 ? rivL : rivM)
        }
        cv.set(x, y, col)
    } }
    // the land stands a little above the water: a low rock face wherever it looks south
    let face = 6
    for x in 0..<W {
        var run = 0          // pixels of water since the last land above
        for y in 0..<H {
            let i = y * W + x
            if kind[i] == 0 { run = 0; continue }
            run += 1
            if y - run < 0 { continue }                // water from the top edge down: no land above
            let h = kind[i] == 1 ? face : 3
            if run <= h {
                let streak = refHash2(x / 2, 0, 41) > 0.7
                cv.set(x, y, run == 1 ? cliffT : run == h ? cliffD : (streak ? cliffD : cliffM))
            } else if run == h + 1 && kind[i] == 1 && refSmoothNoise(x, y, 5, 42) > 0.25 { cv.set(x, y, foam) }
            else if run <= h + 4 && kind[i] == 1 { cv.set(x, y, cv.get(x, y).shade(0.86)) }
        }
    }
    // turf detail: sparse tufts, and a grid faint enough to read without ruling the land into squares
    for y in 2..<H { for x in 0..<W {
        let i = y * W + x
        if kind[i] != 0 { continue }
        let c = cv.get(x, y)
        let turf = c == grM || c == grL || c == grD
        if turf && refSmoothNoise(x, y, 23, 91) > 0.78 && refHash2(x, y, 92) > 0.993 && kind[i - W] == 0 {
            // sea-pinks where the ground suits them
            cv.set(x, y, RefRGB(0x5f6a48)); cv.set(x, y - 1, refHash2(x, y, 93) > 0.5 ? RefRGB(0xe6dfc8) : RefRGB(0xc9a0a8)); continue
        }
        if turf && refHash2(x, y, 51) > 0.992 && kind[i - W] == 0 {
            cv.set(x, y, grD.shade(0.88)); cv.set(x, y - 1, grL.shade(1.06))
        }
        let lx = (x - MAP_X0) % T, ly = y % T
        if (x - MAP_X0) >= 0 && (lx == 0 || ly == 0) && (turf || c == sand) {
            let corner = (lx < 3 && ly == 0) || (ly < 3 && lx == 0)
            cv.set(x, y, c.shade(corner ? 0.84 : 0.95))
        }
    } }
    // light catching the swell, away from shore
    for n in 0..<140 {
        let x = Int(refHash2(n, 1, 61) * Double(W - 12)), y = Int(refHash2(n, 2, 62) * Double(H - 2)), len = 3 + Int(refHash2(n, 3, 63) * 6)
        var ok = true
        for j in -2..<(len + 2) where x + j < 0 || x + j >= W || kind[y * W + x + j] != 1 || depth[y * W + x + j] < 14 { ok = false }
        if !ok { continue }
        let c = refHash2(n, 4, 64) > 0.6 ? pale : shallow
        for j in 0..<len { cv.set(x + j, y, c) }
        if len > 5 { cv.set(x + 1, y + 1, mid); cv.set(x + 2, y + 1, mid) }
    }
    return kind
}

/// Rock outcrops and ink seeps, shaped from how deep each pixel sits inside its patch so they read as masses, not tiles.
@discardableResult func refPaintMasses(_ cv: RefCanvas, _ isl: Island) -> [Bool] {
    let W = MAP_W, H = MAP_H, T = TILE
    func tile(_ x: Int, _ y: Int) -> Character { return isl.at((x - MAP_X0) >= 0 ? (x - MAP_X0) / T : -1, y / T) }
    var notRock = [Bool](repeating: true, count: W * H), notInk = notRock
    var anyRock = false, anyInk = false
    for y in 0..<H { for x in 0..<W {
        let ch = tile(x, y)
        if ch == "#" { notRock[y * W + x] = false; anyRock = true }
        if ch == "o" { notInk[y * W + x] = false; anyInk = true }
    } }
    if anyInk {
        let d = refDistanceField(W, H, notInk)
        let ink = RefRGB(0x171b27), rim = RefRGB(0x262d3f), sheen = RefRGB(0x3a4763), glint = RefRGB(0x5d6f8f), stain = RefRGB(0x4f5a45)
        for y in 0..<H { for x in 0..<W {
            let i = y * W + x, wear = 2.0 + 3.0 * refSmoothNoise(x, y, 9, 71)
            let dd = Double(d[i])
            if dd <= 0 { continue }
            if dd < wear { if dd > wear - 2.2 { cv.set(x, y, stain) }; continue }
            let inn = dd - wear
            var c = inn < 1.6 ? rim : ink
            // slow oily bands across the surface
            let band = refSmoothNoise(x + Int(4 * refSmoothNoise(x, y, 13, 72)), y * 2, 10, 73)
            if inn > 3 && band > 0.7 { c = sheen }
            if inn > 4 && band > 0.83 && refHash2(x / 3, y, 74) > 0.55 { c = glint }
            cv.set(x, y, c)
        } }
    }
    var rock = [Bool](repeating: false, count: W * H)
    if anyRock {
        let d = refDistanceField(W, H, notRock)
        for y in 0..<H { for x in 0..<W {
            let i = y * W + x
            if d[i] > Float(1.0 + 3.2 * refSmoothNoise(x, y, 8, 81)) { rock[i] = true }
        } }
        let hi = RefRGB(0xa9b3b1), lt = RefRGB(0x8793a0), md = RefRGB(0x6a7888), dk = RefRGB(0x4b596c), dd = RefRGB(0x333f52), out = RefRGB(0x1f2937)
        let faceH = 8
        for x in 0..<W {
            for y in 0..<H where rock[y * W + x] {
                let i = y * W + x
                var below = 0
                while below < faceH && y + below + 1 < H && rock[i + (below + 1) * W] { below += 1 }
                let edge = (x > 0 && !rock[i - 1]) || (x < W - 1 && !rock[i + 1]) || (y > 0 && !rock[i - W]) || (y < H - 1 && !rock[i + W])
                var c: RefRGB
                if edge { c = out }
                else if below < faceH {
                    // the south face: dark, with a few lighter seams
                    c = below < 2 ? dd : (refHash2(x / 3, 0, 82) > 0.72 ? md : dk)
                } else {
                    // the top: broad facets, lightest toward the north-west
                    // the top is broken into plates: each has one tone, and the cracks between them are dark on the
                    // side away from the light and bright on the side toward it
                    func plate(_ px: Int, _ py: Int) -> Int {
                        var best = 1e9, id = 0
                        let gx = px / 14, gy = py / 12
                        for a in -1...1 { for b in -1...1 {
                            let sx = Double((gx + a) * 14) + refHash2(gx + a, gy + b, 85) * 14, sy = Double((gy + b) * 12) + refHash2(gx + a, gy + b, 86) * 12
                            let dq = (sx - Double(px)) * (sx - Double(px)) + (sy - Double(py)) * (sy - Double(py))
                            if dq < best { best = dq; id = (gx + a) * 131 + (gy + b) * 17 }
                        } }
                        return id
                    }
                    let me = plate(x, y)
                    let tone = refHash2(me, 0, 87)
                    c = tone > 0.7 ? md : tone < 0.25 ? hi : lt
                    if plate(x + 1, y) != me || plate(x, y + 1) != me { c = c == md ? dk : md }
                    if (x > 1 && !rock[i - 2]) || (y > 1 && !rock[i - 2 * W]) { c = hi }                 // toward the light
                    else if x < W - 2 && !rock[i + 2] { c = dk }                                          // away from it
                    if below == faceH && y + faceH + 1 < H && !rock[i + (faceH + 1) * W] { c = hi }     // the lip catches the light
                }
                cv.set(x, y, c)
            }
        }
    }
    return rock
}

/// One light for the whole island: low, from the north-west. Whatever stands higher throws its shadow to the south-east,
/// in one shadow colour, and the ground warms toward the light and cools away from it.
let REF_SHADOW_K = (0.72, 0.77, 0.90)
func refLightIsland(_ cv: RefCanvas, _ isl: Island, kind: [UInt8], rock: [Bool]) {
    let W = MAP_W, H = MAP_H, T = TILE
    var hgt = [Int8](repeating: 0, count: W * H)
    for i in 0..<(W * H) { hgt[i] = kind[i] == 0 ? (rock[i] ? 11 : 3) : 0 }
    // pines: their crowns stand tallest
    for r in 0..<ROWS { for c in 0..<COLS where isl.at(c, r) == "T" {
        let x0 = MAP_X0 + c * T, y0 = r * T
        for (cx, cy, rad) in [(x0 + 8, y0 + 4, 5), (x0 + 19, y0 + 11, 6)] {
            for dy in -rad...rad { for dx in -rad...rad where dx * dx + dy * dy <= rad * rad {
                let x = cx + dx, y = cy + dy
                if x >= 0 && y >= 0 && x < W && y < H { hgt[y * W + x] = 13 }
            } }
        }
    } }
    for y in 0..<H { for x in 0..<W {
        let i = y * W + x, h = Int(hgt[i])
        if h >= 11 { continue }
        var dark = false
        var k = 1
        while k <= 11 && !dark {
            let qx = x - k, qy = y - (k + 1) / 2
            if qx < 0 || qy < 0 { break }
            if Int(hgt[qy * W + qx]) - h >= k { dark = true }
            k += 1
        }
        if dark { cv.mult(x, y, 1, 1, REF_SHADOW_K) }
    } }
    // warm toward the light, cool away from it
    for y in 0..<H { for x in 0..<W {
        let u = (Double(x) / Double(W) + Double(y) / Double(H)) / 2
        cv.mult(x, y, 1, 1, (min(1.0, 1.06 - 0.16 * u) , min(1.0, 1.05 - 0.13 * u), min(1.0, 1.0 - 0.04 * u)))
    } }
}

// ---- Reference: Core/MapArt.swift at 185c34a (the four constants are Core's) ----


// muted, overcast palette: teal sea, ochre-olive land, slate rock, rust iron, cream fog
enum RefPal {
    static let out = RefRGB(0x1d2836)
    static let sea = RefRGB(0x55797d), seaL = RefRGB(0x6a8f90), seaD = RefRGB(0x496b72), foam = RefRGB(0xe6dfc8)
    static let grA = RefRGB(0x8b9163), grB = RefRGB(0x858b5e), grD = RefRGB(0x6c7450), sand = RefRGB(0xc7b584)
    static let rkHi = RefRGB(0x93a0a4), rkL = RefRGB(0x74828c), rkM = RefRGB(0x596777), rkD = RefRGB(0x3f4c5e), rkDD = RefRGB(0x2c3748)
    static let pineL = RefRGB(0x567565), pineM = RefRGB(0x3e5c55), pineD = RefRGB(0x2b4447), floor = RefRGB(0x5d6a4e)
    static let water = RefRGB(0x5f8a8c), waterL = RefRGB(0x7fa6a2)
    static let irL = RefRGB(0xb06a4c), irD = RefRGB(0x5c2e2d), wdL = RefRGB(0xa8855e), wdM = RefRGB(0x7f6046), wdD = RefRGB(0x574131)
    static let tar = RefRGB(0x1c212e), tarL = RefRGB(0x3c4660), salt = RefRGB(0xe4e0d0), saltD = RefRGB(0xbfc4c0), saltL = RefRGB(0xf6f3e8)
    static let paper = RefRGB(0xece6d4), ghost = RefRGB(0xd6cfba), cream = RefRGB(0xefe6cc), red = RefRGB(0xb8402f), amber = RefRGB(0xe2a94a), teal = RefRGB(0x7fc4bb)
}

/// Draws the island terrain as pixel art into a MAP_W x MAP_H buffer. Stones and gaps are drawn over it by the UI.
func refRenderIsland(_ isl: Island) -> RefCanvas {
    let T = TILE
    let cv = RefCanvas(MAP_W, MAP_H, fill: RefPal.sea)
    func at(_ c: Int, _ r: Int) -> Character { return isl.at(c, r) }
    func land(_ c: Int, _ r: Int) -> Bool { return at(c, r) != "~" }
    func xy(_ c: Int, _ r: Int) -> (Int, Int) { return (MAP_X0 + c * T, r * T) }
    func isIn(_ ch: Character, _ set: String) -> Bool { return set.contains(ch) }

    let groundKind = refPaintGround(cv, isl)
    for r in 0..<ROWS {
        for c in 0..<COLS where at(c, r) == "=" {
            let (x, y) = xy(c, r)
            if isIn(at(c, r - 1), "w~") || isIn(at(c, r + 1), "w~") {
                cv.rect(x - 3, y + 3, T + 6, T - 6, RefPal.out); cv.rect(x - 2, y + 4, T + 4, T - 8, RefPal.wdM)
                var k = x - 2
                while k < x + T + 2 { cv.rect(k, y + 4, 1, T - 8, RefPal.wdD); cv.rect(k + 1, y + 4, 3, 1, RefPal.wdL); k += 5 }
                cv.mult(x - 1, y + T - 3, T + 6, 3, REF_SHADOW_K)
                cv.rect(x - 3, y + 2, T + 6, 2, RefPal.wdM); cv.rect(x - 3, y + 2, T + 6, 1, RefPal.wdL); cv.rect(x - 3, y + T - 4, T + 6, 2, RefPal.wdD); cv.rect(x - 3, y + T - 4, T + 6, 1, RefPal.wdM)
            } else {
                cv.rect(x + 3, y - 3, T - 6, T + 6, RefPal.out); cv.rect(x + 4, y - 2, T - 8, T + 4, RefPal.wdM)
                var k = y - 2
                while k < y + T + 2 { cv.rect(x + 4, k, T - 8, 1, RefPal.wdD); cv.rect(x + 4, k + 1, 1, 3, RefPal.wdL); k += 5 }
                cv.mult(x + T - 3, y - 1, 3, T + 6, REF_SHADOW_K)
                cv.rect(x + 2, y - 3, 2, T + 6, RefPal.wdM); cv.rect(x + 2, y - 3, 1, T + 6, RefPal.wdL); cv.rect(x + T - 4, y - 3, 2, T + 6, RefPal.wdD); cv.rect(x + T - 4, y - 3, 1, T + 6, RefPal.wdM)
            }
        }
    }
    // resources: tar seeps, salt pans, sea glass
    for r in 0..<ROWS {
        for c in 0..<COLS {
            let (x, y) = xy(c, r)
            let ch = at(c, r)
            if ch == "g" {
                // shells left by the tide: pale, each with its shadow to the south-east
                let cols = [RefRGB(0xf2ead8), RefRGB(0xe6c4bc), RefRGB(0xd2b294)]
                for i in 0..<6 {
                    let px = x + 2 + Int(refHash2(c * 7 + i, r, 111) * 18), py = y + 2 + Int(refHash2(c, r * 5 + i, 112) * 18)
                    let col = cols[(i + c + r) % 3]
                    cv.rect(px + 1, py + 1, 3, 3, RefRGB(0x9a8c66))
                    cv.rect(px, py, 3, 3, col); cv.set(px, py, RefRGB(0xfffaf0)); cv.set(px + 2, py + 2, col.shade(0.8)); cv.set(px + 1, py + 1, col.shade(0.88))
                }
            }
        }
    }
    let rockMask = refPaintMasses(cv, isl)
    refLightIsland(cv, isl, kind: groundKind, rock: rockMask)
    // pines: three tiers each, lit down the north-west side, dark under every skirt
    func pine(_ x: Int, _ y: Int, _ s: Double) {
        let lt = RefRGB(0x6f9079), md = RefRGB(0x486a5e), dk = RefRGB(0x2d4a4a), ol = RefRGB(0x1c2f35)
        cv.rect(x, y - 2, 2, 4, RefPal.wdD); cv.set(x, y - 2, RefPal.wdM)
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
        for c in 0..<COLS where at(c, r) == "T" {
            let (x, y) = xy(c, r)
            pine(x + 6, y + 13, 0.9); pine(x + 17, y + 22, 1.05)
        }
    }
    // timber lies as driftwood on the sand
    for r in 0..<ROWS { for c in 0..<COLS where isl.at(c, r) == "s" {
        let (x, y) = xy(c, r)
        for (i, ly) in [4, 11, 17].enumerated() {
            let lx = x + [3, 6, 2][i], ln = [17, 15, 19][i]
            cv.mult(lx + 1, y + ly + 4, ln, 2); cv.rect(lx, y + ly, ln, 4, RefPal.wdM); cv.rect(lx, y + ly, ln, 1, RefPal.wdL); cv.rect(lx, y + ly + 3, ln, 1, RefPal.wdD)
            cv.rect(lx + ln - 2, y + ly + 1, 2, 2, RefPal.cream); cv.set(lx + 5 + i * 2, y + ly + 2, RefPal.wdD)
        }
    } }
    let paperC = RefPal.paper, paperFar = RefRGB(0xe2dac4), ghostC = RefPal.ghost
    // the blank on whichever sides this island has it
    for r in 0..<ROWS {
        for c in 0..<COLS where at(c, r) == "X" {
            let (x, y) = xy(c, r)
            cv.rect(x - (c == 0 ? MAP_X0 : 0), y, T + (c == COLS - 1 ? 8 : 0), T, paperC)
            var k = 0
            while k < T { cv.set(max(0, x + k), y, ghostC); cv.set(x, y + k, ghostC); k += 4 }
        }
    }
    // the unwritten edge does not end at a line: the island thins into it, pixel by pixel
    do {
        var blank = [Bool](repeating: false, count: MAP_W * MAP_H)
        var any = false
        for y in 0..<MAP_H { for x in 0..<MAP_W where at((x - MAP_X0) >= 0 ? (x - MAP_X0) / T : -1, y / T) == "X" || (x < MAP_X0 && at(0, y / T) == "X") { blank[y * MAP_W + x] = true; any = true } }
        if any {
            let d = refDistanceField(MAP_W, MAP_H, blank)
            let b8: [Int] = [0, 32, 8, 40, 2, 34, 10, 42, 48, 16, 56, 24, 50, 18, 58, 26, 12, 44, 4, 36, 14, 46, 6, 38, 60, 28, 52, 20, 62, 30, 54, 22, 3, 35, 11, 43, 1, 33, 9, 41, 51, 19, 59, 27, 49, 17, 57, 25, 15, 47, 7, 39, 13, 45, 5, 37, 63, 31, 55, 23, 61, 29, 53, 21]
            let reach = 46.0
            for y in 0..<MAP_H { for x in 0..<MAP_W {
                let dd = Double(d[y * MAP_W + x])
                if dd <= 0 || dd > reach { continue }
                // coarse cells, so it goes in flecks and not in a haze
                let cx = x / 2, cy = y / 2
                let t = 1 - dd / reach + (refSmoothNoise(x, y, 14, 97) - 0.5) * 0.5
                if t * t > (Double(b8[(cy & 7) * 8 + (cx & 7)]) + 0.5) / 64 { cv.set(x, y, dd < 10 ? paperC : paperFar) }
            } }
        }
    }
    return cv
}

/// A small flat chart of an island for the logbook: one block per tile.
func refRenderThumb(_ isl: Island, _ s: Int) -> RefCanvas {
    // the island itself, seen small: each pixel is the middle one of the patch it stands for
    let full = refRenderIsland(isl)
    let cv = RefCanvas(COLS * s, ROWS * s, fill: RefPal.sea)
    for y in 0..<(ROWS * s) { for x in 0..<(COLS * s) {
        cv.set(x, y, full.get(min(MAP_W - 1, MAP_X0 + (x * TILE + TILE / 2) / s), min(MAP_H - 1, (y * TILE + TILE / 2) / s)))
    } }
    for l in isl.lanes { cv.rect(l.c * s, l.r * s, s, s, RefPal.red) }
    return cv
}

// ---- Reference: Core/Decor.swift at 185c34a ----

/// Hand-rolled backdrops for the interface: the keeper's desk the letters sit on, and the sea chart behind the logbook.
/// Drawn once into pixel buffers, like the islands, so the interface belongs to the same world as the map.

private struct RefDice {
    var s: UInt64
    mutating func next() -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) & 0x7fffffff) }
    mutating func upTo(_ n: Int) -> Int { return next() % max(1, n) }
}

/// The desk under the map.
func refRenderDesk(_ w: Int, _ h: Int) -> RefCanvas {
    // a chart table: dark baize the colour of deep water, lighter toward the rail, with the weave just visible
    let cv = RefCanvas(w, h, fill: RefRGB(0x17242a))
    for y in 0..<h { for x in 0..<w {
        let fall = 1.08 - 0.16 * Double(y) / Double(max(1, h))
        let weave = ((x + y) & 1 == 0 ? 1.0 : 0.965) * (refHash2(x, y, 5) > 0.93 ? 1.07 : 1) * (refHash2(x / 3, y, 6) < 0.04 ? 0.9 : 1)
        cv.set(x, y, RefRGB(0x17242a).shade(fall * weave))
    } }
    cv.mult(0, 3, w, 2, (0.6, 0.6, 0.6)); cv.mult(0, 5, w, 3, (0.82, 0.82, 0.82))
    cv.rect(0, 0, w, 1, RefRGB(0xe9cf8c)); cv.rect(0, 1, w, 1, RefRGB(0xb8924a)); cv.rect(0, 2, w, 1, RefRGB(0x6e5524))
    return cv
}

/// The sea chart behind the logbook: soundings, depth lines and bearings, all faint.
func refRenderChart(_ w: Int, _ h: Int) -> RefCanvas {
    let sea = RefRGB(0x44686f)
    let cv = RefCanvas(w, h, fill: sea)
    var d = RefDice(s: 1234)
    // depth: bands that darken away from three shoals
    let shoals: [(Double, Double, Double)] = [(140, 90, 1.0), (640, 300, 1.3), (760, 40, 0.8)]
    for y in 0..<h {
        for x in 0..<w {
            var m = 1e9
            for s in shoals { let dx = (Double(x) - s.0) / s.2, dy = (Double(y) - s.1) * 1.5 / s.2; m = min(m, (dx * dx + dy * dy).squareRoot()) }
            let wob = sin(Double(x) * 0.021) * 9 + cos(Double(y) * 0.034 + Double(x) * 0.008) * 7
            let band = Int((m + wob) / 46)
            let k = max(0.8, 1.06 - Double(band) * 0.035)
            let edge = Int((m + wob)) % 46 == 0
            cv.set(x, y, edge ? sea.shade(k * 1.1) : sea.shade(k))
        }
    }
    // graticule
    var gx = 52
    while gx < w { var yy = 0; while yy < h { cv.set(gx, yy, cv.get(gx, yy).shade(1.1)); yy += 2 }; gx += 104 }
    var gy = 39
    while gy < h { var xx = 0; while xx < w { cv.set(xx, gy, cv.get(xx, gy).shade(1.1)); xx += 2 }; gy += 104 }
    // bearings from a compass point
    let cx = 610, cy = 22
    for i in 0..<16 {
        let a = Double(i) * Double.pi / 8
        let x1 = cx + Int(cos(a) * 900), y1 = cy + Int(sin(a) * 900)
        var t = 0.03
        while t < 1 {
            let x = cx + Int(Double(x1 - cx) * t), y = cy + Int(Double(y1 - cy) * t)
            if x >= 0 && y >= 0 && x < w && y < h { cv.set(x, y, cv.get(x, y).shade(i % 4 == 0 ? 1.16 : 1.08)) }
            t += 0.0016
        }
    }
    // soundings: small marks where a number would be
    for _ in 0..<110 {
        let x = d.upTo(w), y = d.upTo(h)
        let c = cv.get(x, y).shade(1.2)
        cv.rect(x, y, 2, 1, c); if d.upTo(2) == 0 { cv.rect(x + 3, y, 1, 1, c) }
    }
    // the edges fall away
    for i in 0..<10 {
        let k = 0.9 + Double(i) * 0.01
        cv.mult(i, i, w - 2 * i, 1, (k, k, k)); cv.mult(i, h - 1 - i, w - 2 * i, 1, (k, k, k))
        cv.mult(i, i + 1, 1, h - 2 * i - 2, (k, k, k)); cv.mult(w - 1 - i, i + 1, 1, h - 2 * i - 2, (k, k, k))
    }
    return cv
}

// ---------------------------------------------------------------------------------------------------------------------------
// The check
// ---------------------------------------------------------------------------------------------------------------------------

private struct PicTally {
    var pictures = 0, bytes = 0, different = 0
    var firstDifference = ""
    mutating func add(_ what: @autoclosure () -> String, _ a: RefCanvas, _ b: Canvas) {
        pictures += 1; bytes += a.px.count
        if a.w != b.w || a.h != b.h || a.alpha != b.alpha || a.px != b.px {
            different += 1
            if firstDifference.isEmpty {
                var at = -1
                if a.px.count == b.px.count { for i in 0..<a.px.count where a.px[i] != b.px[i] { at = i; break } }
                firstDifference = what() + (at >= 0 ? " first differing byte \(at) (x \((at / 4) % max(1, a.w)), y \((at / 4) / max(1, a.w)), channel \(at % 4)): reference \(a.px[at]), new \(b.px[at])" : " sizes or flags differ")
            }
        }
    }
}

/// The grid of Island.swift's private fallbackIsland, built by hand: generateIsland returns it only after 400 failed attempts.
private func picFallbackIsland(_ tier: Int) -> Island {
    var g = [[Character]](repeating: [Character](repeating: ".", count: COLS), count: ROWS)
    for r in 0..<ROWS { g[r][COLS - 1] = "X"; g[r][COLS - 2] = "X" }
    for r in 0..<ROWS where r != 3 && r != 8 { g[r][22] = "#" }
    g[5][8] = "o"; g[5][9] = "o"; g[2][14] = "s"; g[9][14] = "g"
    let lanes = [Lane(c: COLS - 3, r: 3, side: "E", count: 10 + 4 * tier), Lane(c: COLS - 3, r: 8, side: "E", count: 10 + 4 * tier)]
    return Island(g: g, lanes: lanes, paths: [[Cell(COLS - 3, 3), Cell(17, 5)], [Cell(COLS - 3, 8), Cell(17, 6)]], attempt: -1, tier: tier)
}

/// Islands no word gives: one tile kind everywhere, tiles at random, blocks at random, an unknown tile letter.
/// They reach branches the generator's islands may never reach (rock at the picture's edge, the blank in the middle, ...).
private func picMadeUpIslands() -> [(String, Island)] {
    var out: [(String, Island)] = []
    let tiles = Array(".~X#Twos=g")
    func island(_ g: [[Character]]) -> Island { return Island(g: g, lanes: [Lane(c: 3, r: 2, side: "E", count: 5), Lane(c: COLS - 1, r: ROWS - 1, side: "S", count: 5)], paths: [], attempt: 0, tier: 1) }
    for t in tiles + ["?"] { out.append(("all-\(t)", island([[Character]](repeating: [Character](repeating: t, count: COLS), count: ROWS)))) }
    var s: UInt64 = 0x9e3779b97f4a7c15
    func next(_ n: Int) -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) % UInt64(n)) }
    for n in 0..<24 {
        var g = [[Character]](repeating: [Character](repeating: ".", count: COLS), count: ROWS)
        for r in 0..<ROWS { for c in 0..<COLS { g[r][c] = tiles[next(tiles.count)] } }
        out.append(("random-tiles-\(n)", island(g)))
    }
    for n in 0..<40 {
        // blocks of one kind on a ground of another: large masses, long coasts, wide blanks
        var g = [[Character]](repeating: [Character](repeating: tiles[next(tiles.count)], count: COLS), count: ROWS)
        for _ in 0..<(2 + next(10)) {
            let t = tiles[next(tiles.count)], c0 = next(COLS), r0 = next(ROWS), cw = 1 + next(14), rh = 1 + next(8)
            for r in r0..<min(ROWS, r0 + rh) { for c in c0..<min(COLS, c0 + cw) { g[r][c] = t } }
        }
        out.append(("random-blocks-\(n)", island(g)))
    }
    return out
}

private func picHash(_ px: [UInt8]) -> (UInt64, UInt64) {
    // two different 64-bit mixes of every byte (only the exhaustive `dump` mode uses hashes; the other modes compare bytes)
    var a: UInt64 = 0xcbf29ce484222325, b: UInt64 = 0x243f6a8885a308d3
    for v in px {
        a = (a ^ UInt64(v)) &* 0x100000001b3
        b = ((b << 7) | (b >> 57)) &+ UInt64(v) &* 0x9e3779b97f4a7c15 &+ 1
    }
    return (a, b)
}

/// Every exported function of the four files against its reference.
///   build/core_test equiv_pictures              the chosen islands (PICS_PER_TIER=40 a tier, the named ones, the made-up ones)
///   build/core_test equiv_pictures all [from]   every word of the lexicon, both painters in one process, bytes compared
///   build/core_test equiv_pictures dump ref|new FILE [FROM [TO]]    one line a word: word, tier, attempt, two hashes of the
///       picture, for words FROM..<TO of the sorted list; run again, it goes on after the lines the file already has
///       (the `ref` file can be written once by any build of this file: the reference half never changes)
///   build/core_test equiv_pictures tiles        420 islands that differ from all-land in one tile: every one must change the picture
/// What the clipping lines that `Canvas.rect` and `Canvas.mult` each carried (and RefCanvas.rect and RefCanvas.mult still
/// carry) work out, written one axis at a time: the columns and rows of a block that lie in a w x h picture, nil when none do.
private func refClip(_ w: Int, _ h: Int, _ x: Int, _ y: Int, _ rw: Int, _ rh: Int) -> (Int, Int, Int, Int)? {
    func span(_ size: Int, _ at: Int, _ length: Int) -> (Int, Int)? { let lo = max(0, at), hi = min(size, at + length); return hi <= lo ? nil : (lo, hi) }
    guard let xs = span(w, x, rw), let ys = span(h, y, rh) else { return nil }
    return (xs.0, ys.0, xs.1, ys.1)
}

/// `build/core_test equiv_pictures clip [FILE]`: the merged clipping against the plain lines.
///   1. Every block on small pictures: `Canvas.clip` against refClip, and what `rect` and `mult` store against RefCanvas
///      (whose rect and mult still carry the plain lines), byte for byte after every call.
///   2. Blocks of 1024 pixels and more on a larger picture, where `mult` takes its tabled path.
///   3. With FILE: one block a line, `w h x y rw rh`, `Canvas.clip` against refClip. The file is the list of distinct blocks the
///      identity and equivalence checks ask for. It is recorded by a scratch build, never by Core as committed:
///        cp -r Core Linux tools golden Resources build.sh /tmp/rec/ ; cd /tmp/rec
///        in Core/Canvas.swift, first line of clip's body:   clipRecord(w, h, x, y, rw, rh)
///        new file Linux/cliprec.swift:
///          import Foundation
///          private struct Block: Hashable { var a: Int32, b: Int32, c: Int32, d: Int32, e: Int32, f: Int32 }
///          private var seen = Set<Block>(), armed = false
///          func clipRecord(_ w: Int, _ h: Int, _ x: Int, _ y: Int, _ rw: Int, _ rh: Int) {
///              if !armed { armed = true; atexit {
///                  let dir = ProcessInfo.processInfo.environment["CLIP_DIR"] ?? "/tmp"
///                  let text = seen.map { "\($0.a) \($0.b) \($0.c) \($0.d) \($0.e) \($0.f)\n" }.joined()
///                  try? text.write(toFile: "\(dir)/clip.\(getpid())", atomically: true, encoding: .utf8) } }
///              seen.insert(Block(a: Int32(w), b: Int32(h), c: Int32(x), d: Int32(y), e: Int32(rw), f: Int32(rh)))
///          }
///        tools/build-linux.sh build/rec, then with CLIP_DIR set: BIN=build/rec tools/golden.sh check, and build/rec with
///        equiv_pictures (PICS_PER_TIER=6), equiv_strand, equiv_words, equiv_engine; sort -u the clip.* files into FILE.
private func equivClip(_ file: String?) {
    let blocks = clipBlocks()
    let recorded = file.map { clipRecorded($0) } ?? (cases: 0, different: 0)
    // control: a clip that is one column short must be seen
    var control = 0, controlSeen = 0
    for x in -3...10 { for rw in -2...12 {
        control += 1
        var r = refClip(7, 7, x, 0, rw, 3)
        if let c = r { r = c.2 - 1 <= c.0 ? nil : (c.0, c.1, c.2 - 1, c.3) }
        if !sameClip(Canvas(clear: 7, 7).clip(x, 0, rw, 3), r) { controlSeen += 1 }
    } }
    print("control (reference one column short, must differ wherever the block is in the picture): cases \(control), seen to differ \(controlSeen)")
    let different = blocks.different + recorded.different
    print("equiv_pictures clip: cases \(blocks.cases + recorded.cases), different \(different)")
    if different != 0 || controlSeen == 0 { exit(1) }
}
private func sameClip(_ a: (x0: Int, y0: Int, x1: Int, y1: Int)?, _ b: (Int, Int, Int, Int)?) -> Bool {
    guard let a = a, let b = b else { return a == nil && b == nil }
    return a.x0 == b.0 && a.y0 == b.1 && a.x1 == b.2 && a.y1 == b.3
}
/// Parts 1 and 2: every block near small pictures, then large blocks on a 40 x 31 picture.
private func clipBlocks() -> (cases: Int, different: Int) {
    /// One block on both pictures: the clip itself, then rect, the usual shadow and another darkening, the bytes compared after each.
    func block(_ a: RefCanvas, _ b: Canvas, _ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ n: Int) -> Int {
        var d = 0
        let hex = UInt32(truncatingIfNeeded: n &* 2654435761) & 0xffffff
        if !sameClip(b.clip(x, y, rw, rh), refClip(b.w, b.h, x, y, rw, rh)) { d += 1 }
        a.rect(x, y, rw, rh, RefRGB(hex)); b.rect(x, y, rw, rh, RGB(hex))
        if a.px != b.px { d += 1 }
        a.mult(x, y, rw, rh); b.mult(x, y, rw, rh)
        if a.px != b.px { d += 1 }
        let k = (Double(n % 11) / 10, Double(n % 7) / 6, Double(n % 5) / 4)
        a.mult(x, y, rw, rh, k); b.mult(x, y, rw, rh, k)
        if a.px != b.px { d += 1 }
        return d
    }
    // 1. every block that starts up to 3 outside a small picture and reaches up to 5 past it, empty and negative sizes included
    var small = 0, smallDifferent = 0
    for (w, h) in [(1, 1), (2, 3), (5, 4), (7, 7)] {
        let a = RefCanvas(w, h, fill: RefRGB(0x55797d)), b = Canvas(w, h, fill: RGB(0x55797d))
        var n = 0
        for x in -3...(w + 3) { for y in -3...(h + 3) { for rw in -2...(w + 5) { for rh in -2...(h + 5) {
            n += 1; small += 4; smallDifferent += block(a, b, x, y, rw, rh, n)
        } } } }
    }
    print("clip, rect, mult on small pictures, every block: cases \(small), different \(smallDifferent)")
    // 2. large blocks (the tabled path of mult needs 1024 pixels and factors in 0...1)
    var large = 0, largeDifferent = 0, tabled = 0, n = 0
    let a = RefCanvas(40, 31, fill: RefRGB(0xc7b584)), b = Canvas(40, 31, fill: RGB(0xc7b584))
    for x in -2...3 { for y in -2...3 { for rw in 30...44 { for rh in 26...35 {
        n += 1; large += 4; largeDifferent += block(a, b, x, y, rw, rh, n)
        if let c = refClip(40, 31, x, y, rw, rh), (c.2 - c.0) * (c.3 - c.1) >= 1024 { tabled += 1 }
    } } } }
    print("clip, rect, mult on a 40 x 31 picture, large blocks: cases \(large), different \(largeDifferent) (\(tabled) of 1024 pixels or more)")
    return (small + large, smallDifferent + largeDifferent)
}
/// Part 3: `Canvas.clip` against refClip for every recorded block, one `w h x y rw rh` a line.
/// A line that cannot be read counts as different.
private func clipRecorded(_ file: String) -> (cases: Int, different: Int) {
    guard let text = try? String(contentsOfFile: file, encoding: .utf8) else { print("cannot read \(file)"); exit(1) }
    var recorded = 0, different = 0, bad = 0, outside = 0
    var canvases: [String: Canvas] = [:]
    for line in text.split(separator: "\n") {
        let v = line.split(separator: " ").compactMap { Int($0) }
        if v.count != 6 || v[0] < 0 || v[1] < 0 { bad += 1; continue }
        let key = "\(v[0]) x \(v[1])"
        let cv = canvases[key] ?? Canvas(clear: v[0], v[1])
        canvases[key] = cv
        recorded += 1
        let r = refClip(v[0], v[1], v[2], v[3], v[4], v[5])
        if r == nil { outside += 1 }
        if !sameClip(cv.clip(v[2], v[3], v[4], v[5]), r) { different += 1 }
    }
    print("clip on the recorded blocks of \(file): cases \(recorded), different \(different)",
          "(\(canvases.count) picture sizes, \(outside) blocks wholly outside, \(bad) lines not read)")
    return (recorded, different + bad)
}

func equivPictures(_ rest: [String]) {
    let lex = loadLex()
    let words = lex.entries.keys.sorted()
    setvbuf(stdout, nil, _IOLBF, 0)
    if rest.first == "dump", rest.count >= 3 {
        let ref = rest[1] == "ref"
        let from = rest.count > 3 ? Int(rest[3]) ?? 0 : 0, to = rest.count > 4 ? Int(rest[4]) ?? words.count : words.count
        var done = from
        if let old = try? String(contentsOfFile: rest[2], encoding: .utf8) { done += old.split(separator: "\n").count }
        guard let fh = FileHandle(forWritingAtPath: rest[2]) ?? { FileManager.default.createFile(atPath: rest[2], contents: nil); return FileHandle(forWritingAtPath: rest[2]) }() else { print("cannot write", rest[2]); exit(1) }
        fh.seekToEndOfFile()
        var buf = ""
        for (n, w) in words.enumerated() where n >= done && n < to {
            let isl = generateIsland(w)
            let h = ref ? picHash(refRenderIsland(isl).px) : picHash(renderIsland(isl).px)
            buf += "\(w) \(isl.tier) \(isl.attempt) \(h.0) \(h.1)\n"
            if n % 50 == 49 || n == to - 1 { fh.write(buf.data(using: .utf8)!); buf = "" }
        }
        fh.closeFile()
        print("equiv_pictures dump \(rest[1]): words \(from)..<\(to) of \(words.count) in \(rest[2])")
        return
    }
    if rest.first == "clip" { equivClip(rest.count > 1 ? rest[1] : nil); return }
    if rest.first == "tiles" {
        // A count for the lower bound: on the all-land island, changing any one tile to sea changes the picture. So a painter
        // that leaves a tile unread paints two different islands alike: every one of the ROWS x COLS tiles has to be read.
        func island(_ g: [[Character]]) -> Island { return Island(g: g, lanes: [], paths: [], attempt: 0, tier: 1) }
        let land = [[Character]](repeating: [Character](repeating: ".", count: COLS), count: ROWS)
        let base = renderIsland(island(land)).px
        var changed = 0
        for r in 0..<ROWS { for c in 0..<COLS {
            var g = land
            g[r][c] = "~"
            if renderIsland(island(g)).px != base { changed += 1 }
        } }
        print("equiv_pictures tiles: single-tile changes \(ROWS * COLS), pictures changed \(changed)")
        check(changed == ROWS * COLS, "equiv_pictures tiles")
        return
    }
    if rest.first == "all" {
        var t = PicTally(), fallbacks = 0, tiers = [Int](repeating: 0, count: 10)
        let from = rest.count > 1 ? Int(rest[1]) ?? 0 : 0
        for (n, w) in words.enumerated() where n >= from {
            let isl = generateIsland(w)
            if isl.attempt < 0 { fallbacks += 1 }
            tiers[min(9, isl.tier)] += 1
            t.add("island \(w)", refRenderIsland(isl), renderIsland(isl))
            if n % 5000 == 4999 { print("  ... \(n + 1) words, different \(t.different)") }
        }
        print("equiv_pictures all: renderIsland for every word from \(from): pictures \(t.pictures), bytes \(t.bytes), different \(t.different) (islands by tier 1...8: \(tiers[1...8].map { String($0) }.joined(separator: " ")); fallback islands \(fallbacks))")
        if t.different > 0 { print("  first:", t.firstDifference) }
        check(t.different == 0, "equiv_pictures all")
        return
    }

    // ---- the chosen islands ----
    let perTier = Int(ProcessInfo.processInfo.environment["PICS_PER_TIER"] ?? "") ?? 40
    var chosen: [(String, Island)] = []
    var seen = Set<String>()
    for w in ["oak", "salt", "silver", "feather", "puffin", "cobweb", "zephyr"] { chosen.append((w, generateIsland(w))); seen.insert(w) }
    var byTier = [[String]](repeating: [], count: 9)
    for w in words { byTier[wordTier(w)].append(w) }
    for tier in 1...8 {
        let list = byTier[tier]
        check(!list.isEmpty, "equiv_pictures: tier \(tier) has words")
        // evenly spread through the tier's words in alphabetical order
        for k in 0..<min(perTier, list.count) {
            let w = list[k * list.count / min(perTier, list.count)]
            if seen.insert(w).inserted { chosen.append((w, generateIsland(w))) }
        }
    }
    let fromWords = chosen.count
    var tierCount = [Int](repeating: 0, count: 9), wordFallbacks = 0
    for (_, isl) in chosen { tierCount[isl.tier] += 1; if isl.attempt < 0 { wordFallbacks += 1 } }
    for tier in 1...8 { chosen.append(("fallback-tier-\(tier)", picFallbackIsland(tier))) }
    let madeUp = picMadeUpIslands()
    chosen += madeUp

    var day = PicTally(), thumbs = PicTally(), decor = PicTally()
    var parts = 0, partsDifferent = 0
    for (n, (name, isl)) in chosen.enumerated() {
        day.add("renderIsland \(name)", refRenderIsland(isl), renderIsland(isl))
        thumbs.add("renderThumb 5 \(name)", refRenderThumb(isl, 5), renderThumb(isl, 5))
        if n % 4 == 0 || n >= fromWords { thumbs.add("renderThumb 3 \(name)", refRenderThumb(isl, 3), renderThumb(isl, 3)) }
        // the parts on their own, as exported: what they paint and what they return
        if n % 4 == 0 || n >= fromWords {
            let a = RefCanvas(MAP_W, MAP_H, fill: RefPal.sea), b = Canvas(MAP_W, MAP_H, fill: Pal.sea)
            let ka = refPaintGround(a, isl), kb = paintGround(b, TileCodes(isl))
            parts += 2; if ka != kb { partsDifferent += 1 }; if a.px != b.px { partsDifferent += 1 }
            let ra = refPaintMasses(a, isl), rb = paintMasses(b, TileCodes(isl))
            parts += 2; if ra != rb { partsDifferent += 1 }; if a.px != b.px { partsDifferent += 1 }
            refLightIsland(a, isl, kind: ka, rock: ra); lightIsland(b, TileCodes(isl), kind: kb, rock: rb)
            parts += 1; if a.px != b.px { partsDifferent += 1 }
        }
    }
    // the backdrops, at the sizes the game asks for (UI.swift:443-444) and at some it does not
    let deskSizes = [(Int(SCREEN_W), Int(SCREEN_H - BAR_Y)), (1, 1), (7, 3), (844, 390), (300, 500), (1000, 97)]
    let chartSizes = [(Int(SCREEN_W), Int(SCREEN_H)), (1, 1), (30, 25), (844, 102), (300, 500), (1000, 97)]
    for (w, h) in deskSizes { decor.add("renderDesk \(w) x \(h)", refRenderDesk(w, h), renderDesk(w, h)) }
    for (w, h) in chartSizes { decor.add("renderChart \(w) x \(h)", refRenderChart(w, h), renderChart(w, h)) }

    // the small exported pieces
    var small = 0, smallDifferent = 0
    for s in [0, 3, 21, 97] { for y in stride(from: -40, to: 700, by: 7) { for x in stride(from: -40, to: 900, by: 3) {
        small += 1; if refHash2(x, y, s).bitPattern != hash2(x, y, s).bitPattern { smallDifferent += 1 }
        for scale in [4, 5, 9, 14, 31] { small += 1; if refSmoothNoise(x, y, scale, s).bitPattern != smoothNoise(x, y, scale, s).bitPattern { smallDifferent += 1 } }
    } } }
    do {
        var s: UInt64 = 77
        func next(_ n: Int) -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) % UInt64(n)) }
        for (w, h, one) in [(1, 1, 2), (1, 9, 3), (9, 1, 3), (37, 23, 2), (37, 23, 40), (120, 77, 500), (120, 77, 1), (64, 64, 100000)] {
            var inside = [Bool](repeating: false, count: w * h)
            for i in 0..<(w * h) { inside[i] = next(one) == 0 }
            // Core's box passes over the whole field (what Core's `distanceField` did before it lost its last caller there)
            let a = refDistanceField(w, h, inside)
            var b = [Float](repeating: 9999, count: w * h)
            for i in 0..<(w * h) where inside[i] { b[i] = 0 }
            b.withUnsafeMutableBufferPointer { p in if let base = p.baseAddress { chamferPasses(base, w, h, x0: 0, x1: w, y0: 0, y1: h) } }
            small += a.count
            if a.count != b.count { smallDifferent += 1 } else { for i in 0..<a.count where a[i].bitPattern != b[i].bitPattern { smallDifferent += 1 } }
        }
    }
    // Canvas and RGB calls the painters and the screens use, on a small picture, against the reference Canvas
    do {
        var s: UInt64 = 5
        func next(_ n: Int) -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) % UInt64(n)) }
        for (w, h) in [(1, 1), (13, 7), (40, 31)] {
            let a = RefCanvas(w, h, fill: RefRGB(0x55797d)), b = Canvas(w, h, fill: RGB(0x55797d))
            let ac = RefCanvas(clear: w, h), bc = Canvas(clear: w, h)
            for _ in 0..<400 {
                let x = next(w + 12) - 6, y = next(h + 12) - 6, rw = next(w + 8) - 2, rh = next(h + 8) - 2, hex = UInt32(next(1 << 24))
                let k = (Double(next(130)) / 100, Double(next(130)) / 100, Double(next(100)) / 100)
                switch next(6) {
                case 0: a.set(x, y, RefRGB(hex)); b.set(x, y, RGB(hex)); ac.set(x, y, RefRGB(hex)); bc.set(x, y, RGB(hex))
                case 1: a.rect(x, y, rw, rh, RefRGB(hex)); b.rect(x, y, rw, rh, RGB(hex)); ac.rect(x, y, rw, rh, RefRGB(hex)); bc.rect(x, y, rw, rh, RGB(hex))
                case 2: a.mult(x, y, rw, rh, (k.0 * 0.7, k.1 * 0.7, k.2)); b.mult(x, y, rw, rh, (k.0 * 0.7, k.1 * 0.7, k.2))
                case 3: a.mult(x, y, rw, rh); b.mult(x, y, rw, rh)
                case 4: a.line(x, y, x + rw, y + rh, RefRGB(hex)); b.line(x, y, x + rw, y + rh, RGB(hex))
                default:
                    let pts = [(x, y), (x + rw, y + 1), (x + next(9), y + rh), (x - 3, y + next(9))]
                    a.polygon(pts, fill: RefRGB(hex)); b.polygon(pts, fill: RGB(hex))
                }
                let gx = next(w + 4) - 2, gy = next(h + 4) - 2
                small += 4
                if a.get(gx, gy).hex != b.get(gx, gy).hex { smallDifferent += 1 }
                if a.px != b.px || a.alpha != b.alpha { smallDifferent += 1 }
                if ac.px != bc.px || ac.alpha != bc.alpha { smallDifferent += 1 }
                if RefRGB(hex).shade(k.0).hex != RGB(hex).shade(k.0).hex || RefRGB(x * 40, y * 40, rw * 40).hex != RGB(x * 40, y * 40, rw * 40).hex { smallDifferent += 1 }
            }
        }
    }

    // a control: the comparison must be able to see one changed byte
    var control = PicTally()
    do {
        let isl = chosen[0].1
        let a = refRenderIsland(isl), b = renderIsland(isl)
        b.px[b.px.count / 2] ^= 1
        control.add("control", a, b)
    }

    let hashing = ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil ? "fixed (SWIFT_DETERMINISTIC_HASHING)" : "per-process"
    print("equiv_pictures: hash seed \(hashing); islands \(chosen.count): \(fromWords) from words (tiers 1...8: \(tierCount[1...8].map { String($0) }.joined(separator: " ")); fallbacks among them \(wordFallbacks)), 8 fallback grids, \(madeUp.count) made up")
    print("renderIsland day:   pictures \(day.pictures), bytes \(day.bytes), different \(day.different)")
    print("renderThumb (5, 3): pictures \(thumbs.pictures), bytes \(thumbs.bytes), different \(thumbs.different)")
    print("renderDesk, renderChart: pictures \(decor.pictures), bytes \(decor.bytes), different \(decor.different)")
    print("paintGround, paintMasses, lightIsland on their own (pictures and returned arrays): cases \(parts), different \(partsDifferent)")
    print("hash2, smoothNoise, distanceField, Canvas and RGB calls: cases \(small), different \(smallDifferent)")
    print("control (one bit changed, must differ): pictures \(control.pictures), different \(control.different)")
    for t in [day, thumbs, decor] where t.different > 0 { print("  first:", t.firstDifference) }
    let total = day.pictures + thumbs.pictures + decor.pictures, totalBytes = day.bytes + thumbs.bytes + decor.bytes
    let totalDifferent = day.different + thumbs.different + decor.different
    print("equiv_pictures: pictures \(total), bytes \(totalBytes), pictures differing \(totalDifferent); other cases \(parts + small), different \(partsDifferent + smallDifferent)")
    check(totalDifferent == 0 && partsDifferent == 0 && smallDifferent == 0 && control.different == 1, "equiv_pictures")
}
