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

/// Distance in pixels from every pixel to the nearest pixel where `inside` is true (two-pass chamfer).
func distanceField(_ w: Int, _ h: Int, _ inside: [Bool]) -> [Float] {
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
@discardableResult func paintGround(_ cv: Canvas, _ isl: Island) -> [UInt8] {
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
    let dSea = distanceField(W, H, sea), dRiver = distanceField(W, H, river), dLand = distanceField(W, H, land)
    // 0 land, 1 sea, 2 river, after the coast has been worn back
    var kind = [UInt8](repeating: 0, count: W * H)
    var depth = [Float](repeating: 0, count: W * H)          // how far into the water
    for y in 0..<H { for x in 0..<W {
        let i = y * W + x
        let wear = Float(1.5 + 3.0 * smoothNoise(x, y, 11, 3) + 1.0 * smoothNoise(x, y, 5, 4))
        if sea[i] { kind[i] = 1; depth[i] = dLand[i] + wear }
        else if river[i] { kind[i] = 2; depth[i] = dLand[i] + 1.5 }
        else if dSea[i] < wear { kind[i] = 1; depth[i] = wear - dSea[i] }
        else if dRiver[i] < 1.6 + Float(smoothNoise(x, y, 7, 5)) { kind[i] = 2; depth[i] = 1 }
    } }
    let deep = RGB(0x3d626d), mid = RGB(0x4c747b), shallow = RGB(0x66918f), pale = RGB(0x86ada3), foam = RGB(0xe9e4d0)
    let wet = RGB(0xa3976f), sand = RGB(0xcbb988), sandL = RGB(0xd9c998), sandD = RGB(0xb9a777)
    let grD = RGB(0x7b8358), grM = RGB(0x878f60), grL = RGB(0x92996a), mud = RGB(0x66704e)
    let cliffT = RGB(0x4a4f52), cliffM = RGB(0x3a4049), cliffD = RGB(0x272d39)
    let rivM = RGB(0x5b8789), rivL = RGB(0x78a4a0), rivD = RGB(0x4a7279)
    for y in 0..<H { for x in 0..<W {
        let i = y * W + x, k = kind[i], b = bayer4[(y & 3) * 4 + (x & 3)]
        var col: RGB
        if k == 0 {
            let ds = Double(dSea[i]), ch = tile(x, y)
            let reach = 9.0 + 7.0 * smoothNoise(x, y, 17, 7) + (ch == "g" || ch == "s" ? 40 : 0)
            if ds < 4.2 + smoothNoise(x, y, 6, 8) { col = wet }
            else if ds < reach + 3 * b {
                col = sand
                let g = hash2(x, y, 9)
                if g > 0.965 { col = sandL } else if g < 0.03 { col = sandD }
            } else {
                // broad patches of lighter and darker turf, edges broken up by the dither
                let n = 0.65 * smoothNoise(x, y, 31, 11) + 0.35 * smoothNoise(x, y, 13, 12) + (b - 0.5) * 0.14
                col = n > 0.66 ? grL : n < 0.31 ? grD : grM
                if Double(dRiver[i]) < 4.5 { col = mud }
            }
        } else if k == 1 {
            let d = Double(depth[i]) + 2.5 * smoothNoise(x, y, 9, 21)
            if d < 2.4 { col = smoothNoise(x, y, 4, 22) > 0.3 ? foam : pale }
            else if d < 7 + 3 * b { col = pale }
            else if d < 17 + 6 * b { col = shallow }
            else if d < 38 + 14 * b { col = mid }
            else { col = deep }
        } else {
            let d = Double(depth[i])
            col = d < 3 ? rivD : (d > 8 && smoothNoise(x, y * 3, 9, 31) > 0.72 ? rivL : rivM)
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
                let streak = hash2(x / 2, 0, 41) > 0.7
                cv.set(x, y, run == 1 ? cliffT : run == h ? cliffD : (streak ? cliffD : cliffM))
            } else if run == h + 1 && kind[i] == 1 && smoothNoise(x, y, 5, 42) > 0.25 { cv.set(x, y, foam) }
            else if run <= h + 4 && kind[i] == 1 { cv.set(x, y, cv.get(x, y).shade(0.86)) }
        }
    }
    // turf detail: sparse tufts, and a grid faint enough to read without ruling the land into squares
    for y in 2..<H { for x in 0..<W {
        let i = y * W + x
        if kind[i] != 0 { continue }
        let c = cv.get(x, y)
        let turf = c == grM || c == grL || c == grD
        if turf && smoothNoise(x, y, 23, 91) > 0.78 && hash2(x, y, 92) > 0.993 && kind[i - W] == 0 {
            // sea-pinks where the ground suits them
            cv.set(x, y, RGB(0x5f6a48)); cv.set(x, y - 1, hash2(x, y, 93) > 0.5 ? RGB(0xe6dfc8) : RGB(0xc9a0a8)); continue
        }
        if turf && hash2(x, y, 51) > 0.992 && kind[i - W] == 0 {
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
        let x = Int(hash2(n, 1, 61) * Double(W - 12)), y = Int(hash2(n, 2, 62) * Double(H - 2)), len = 3 + Int(hash2(n, 3, 63) * 6)
        var ok = true
        for j in -2..<(len + 2) where x + j < 0 || x + j >= W || kind[y * W + x + j] != 1 || depth[y * W + x + j] < 14 { ok = false }
        if !ok { continue }
        let c = hash2(n, 4, 64) > 0.6 ? pale : shallow
        for j in 0..<len { cv.set(x + j, y, c) }
        if len > 5 { cv.set(x + 1, y + 1, mid); cv.set(x + 2, y + 1, mid) }
    }
    return kind
}

/// Rock outcrops and ink seeps, shaped from how deep each pixel sits inside its patch so they read as masses, not tiles.
@discardableResult func paintMasses(_ cv: Canvas, _ isl: Island) -> [Bool] {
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
        let d = distanceField(W, H, notInk)
        let ink = RGB(0x171b27), rim = RGB(0x262d3f), sheen = RGB(0x3a4763), glint = RGB(0x5d6f8f), stain = RGB(0x4f5a45)
        for y in 0..<H { for x in 0..<W {
            let i = y * W + x, wear = 2.0 + 3.0 * smoothNoise(x, y, 9, 71)
            let dd = Double(d[i])
            if dd <= 0 { continue }
            if dd < wear { if dd > wear - 2.2 { cv.set(x, y, stain) }; continue }
            let inn = dd - wear
            var c = inn < 1.6 ? rim : ink
            // slow oily bands across the surface
            let band = smoothNoise(x + Int(4 * smoothNoise(x, y, 13, 72)), y * 2, 10, 73)
            if inn > 3 && band > 0.7 { c = sheen }
            if inn > 4 && band > 0.83 && hash2(x / 3, y, 74) > 0.55 { c = glint }
            cv.set(x, y, c)
        } }
    }
    var rock = [Bool](repeating: false, count: W * H)
    if anyRock {
        let d = distanceField(W, H, notRock)
        for y in 0..<H { for x in 0..<W {
            let i = y * W + x
            if d[i] > Float(1.0 + 3.2 * smoothNoise(x, y, 8, 81)) { rock[i] = true }
        } }
        let hi = RGB(0xa9b3b1), lt = RGB(0x8793a0), md = RGB(0x6a7888), dk = RGB(0x4b596c), dd = RGB(0x333f52), out = RGB(0x1f2937)
        let faceH = 8
        for x in 0..<W {
            for y in 0..<H where rock[y * W + x] {
                let i = y * W + x
                var below = 0
                while below < faceH && y + below + 1 < H && rock[i + (below + 1) * W] { below += 1 }
                let edge = (x > 0 && !rock[i - 1]) || (x < W - 1 && !rock[i + 1]) || (y > 0 && !rock[i - W]) || (y < H - 1 && !rock[i + W])
                var c: RGB
                if edge { c = out }
                else if below < faceH {
                    // the south face: dark, with a few lighter seams
                    c = below < 2 ? dd : (hash2(x / 3, 0, 82) > 0.72 ? md : dk)
                } else {
                    // the top: broad facets, lightest toward the north-west
                    // the top is broken into plates: each has one tone, and the cracks between them are dark on the
                    // side away from the light and bright on the side toward it
                    func plate(_ px: Int, _ py: Int) -> Int {
                        var best = 1e9, id = 0
                        let gx = px / 14, gy = py / 12
                        for a in -1...1 { for b in -1...1 {
                            let sx = Double((gx + a) * 14) + hash2(gx + a, gy + b, 85) * 14, sy = Double((gy + b) * 12) + hash2(gx + a, gy + b, 86) * 12
                            let dq = (sx - Double(px)) * (sx - Double(px)) + (sy - Double(py)) * (sy - Double(py))
                            if dq < best { best = dq; id = (gx + a) * 131 + (gy + b) * 17 }
                        } }
                        return id
                    }
                    let me = plate(x, y)
                    let tone = hash2(me, 0, 87)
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
let SHADOW_K = (0.72, 0.77, 0.90)
func lightIsland(_ cv: Canvas, _ isl: Island, kind: [UInt8], rock: [Bool]) {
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
        if dark { cv.mult(x, y, 1, 1, SHADOW_K) }
    } }
    // warm toward the light, cool away from it
    for y in 0..<H { for x in 0..<W {
        let u = (Double(x) / Double(W) + Double(y) / Double(H)) / 2
        cv.mult(x, y, 1, 1, (min(1.0, 1.06 - 0.16 * u) , min(1.0, 1.05 - 0.13 * u), min(1.0, 1.0 - 0.04 * u)))
    } }
}
