import Foundation

/// A stone's picture is built, not chosen. Its kind gives the silhouette; every power it has, its own or lent by a
/// modifier, adds one mark in its own place, so any set of powers makes a stone that looks like nothing but itself.
/// A combo adds its own trim. Drawn once per distinct stone and kept.
let STONE_W = 30, STONE_H = 36, STONE_OX = 5, STONE_OY = 9      // the 20x25 body sits here in the picture

func stoneKey(kind: Character, powers: [Signature], combos: [Synergy], bearing: Bool, kin: Bool = false, letter: Character = "a") -> String {
    return (kin ? "st-kin-" : "st-") + "\(kind)\(letter)-" + powers.map { $0.rawValue }.sorted().joined(separator: ".") + "-" + combos.map { $0.rawValue }.sorted().joined(separator: ".") + (bearing ? "-b" : "")
}

func renderStone(kind: Character, kindColour: UInt32, powers: [Signature], combos: [Synergy], bearing: Bool, kin: Bool = false, letter: Character = "a") -> Canvas {
    let cv = Canvas(clear: STONE_W, STONE_H)
    let has = Set(powers)
    func p(_ x: Int, _ y: Int, _ c: UInt32) { cv.set(STONE_OX + x, STONE_OY + y, RGB(c)) }
    func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt32) { cv.rect(STONE_OX + x, STONE_OY + y, w, h, RGB(c)) }
    let harvest = kind == "N"
    // an ivory letter-stone, kin to the tiles on the rack; a harvester is built of timber instead
    var hi: UInt32 = harvest ? 0xc9a476 : 0xf3ecd6, top: UInt32 = harvest ? 0xa98660 : 0xe2d8ba, lite = hi
    var shade: UInt32 = harvest ? 0x8a6a4a : 0xc4b894
    var front: UInt32 = harvest ? 0x6a4f38 : 0x8c8166, frontD: UInt32 = harvest ? 0x4a3628 : 0x655c49
    var out: UInt32 = 0x2a2a30, outD: UInt32 = 0x17181f
    var ink: UInt32 = harvest ? 0x2e2016 : 0x2b2722
    if has.contains(.armour) { front = 0x6f7b88; frontD = 0x4a5562 }
    if has.contains(.wealth) { out = 0x8a6a14 }
    if let c = combos.first { out = c.colour; outD = RGB(c.colour).shade(0.6).hex }
    if bearing { ink = 0x7a4406; out = 0xc8922a; outD = 0x8a5f14 }
    let tintOf: [(Signature, UInt32)] = [(.burn, 0x8a4a34), (.slow, 0x5f8fae), (.poison, 0x5c7a4a), (.armour, 0x8a96a2), (.light, 0xa8923c), (.weaken, 0x3d3654),
                                         (.regen, 0x58804e), (.rage, 0x7a3a34), (.leech, 0x6a3a5a), (.chain, 0x4a5a86), (.wealth, 0x9a7e2c), (.feed, 0x8f7a4a), (.healer, 0x5a9070), (.push, 0x4f7f9a), (.curse, 0x4a2f5a)]
    let tints = tintOf.filter { has.contains($0.0) }.map { $0.1 }
    func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        let x = RGB(a), y = RGB(b)
        return RGB(Int(Double(x.r) * (1 - t) + Double(y.r) * t), Int(Double(x.g) * (1 - t) + Double(y.g) * t), Int(Double(x.b) * (1 - t) + Double(y.b) * t)).hex
    }
    // silhouette: how far each of the top rows is cut in from the sides, by what the word is
    let cut: [Int]
    switch kind {
    case "B": cut = [4, 2, 1, 0]
    case "K": cut = [6, 4, 2, 1]
    case "S": cut = [5, 3, 1, 0]
    case "T": cut = [7, 7, 3, 3]
    case "D": cut = [3, 1, 0, 0]
    case "R": cut = [2, 1, 0, 0]
    default: cut = [1, 0, 0, 0]
    }
    func inset(_ y: Int) -> Int { return y < cut.count ? cut[y] : y >= 24 ? 1 : 0 }
    let seed = Int(kind.asciiValue ?? 0) + Int(letter.asciiValue ?? 0) * 7
    for y in 0..<25 {
        let i = inset(y)
        if 20 - 2 * i <= 0 { continue }
        for x in i..<(20 - i) {
            let edgeL = x == i, edgeR = x == 19 - i, edgeT = y == 0 || inset(y - 1) > x || inset(y - 1) > 19 - x, edgeB = y == 24
            if edgeL || edgeR || edgeT || edgeB { p(x, y, edgeB || (edgeR && y > 8) ? outD : out); continue }
            var c: UInt32
            if y <= 17 {
                // the top face: lit from the north-west, a bright rim there and a shaded one opposite
                let rimT = y == 1 || inset(y - 1) >= x || inset(y - 1) >= 19 - x, rimL = x == i + 1
                let rimR = x == 18 - i, rimB = y == 17
                var base = top
                if !tints.isEmpty { base = mix(top, tints[min(tints.count - 1, (x + y) * tints.count / 36)], 0.55) }
                c = (rimT || rimL) && !rimR ? mix(base, hi, 0.75) : (rimR || rimB) ? mix(base, shade, tints.isEmpty ? 1 : 0.5) : base
                if !rimT && !rimL && !rimR && !rimB {
                    let g = hash2(x, y, seed)
                    if g > 0.94 { c = mix(base, shade, 0.6) } else if g < 0.05 { c = mix(base, hi, 0.6) }
                }
                if harvest && !rimT && (x == 6 || x == 13) { c = shade }            // boards
            } else {
                // the front face, in its own shadow
                c = y == 18 ? mix(front, top, 0.35) : y >= 23 ? frontD : front
                if y > 18 && hash2(x / 2, 0, seed + 3) > 0.74 { c = frontD }
                if harvest && (x == 6 || x == 13) { c = frontD }
            }
            p(x, y, c)
        }
    }
    _ = lite
    // the letter, cut into the top face: dark in the cut, a bright edge below and to the right of it
    if let rows = stoneFont[Character(String(letter).uppercased())] {
        let gw = rows[0].count, gh = min(rows.count, 12)
        let ox = (20 - gw) / 2, oy = 4
        var on = Set<Int>()
        for (gy, row) in rows.prefix(gh).enumerated() { for (gx, ch) in row.enumerated() where ch == "#" { on.insert((oy + gy) * 64 + ox + gx) } }
        for k in on { let x = k % 64, y = k / 64; if y < 17 && !on.contains((y + 1) * 64 + x + 1) && x + 1 < 18 && y + 1 < 17 { p(x + 1, y + 1, hi) } }
        for k in on { let x = k % 64, y = k / 64; if y < 17 && x > 0 && x < 19 { p(x, y, ink) } }
        if bearing { for k in on { let x = k % 64, y = k / 64; if y < 17 && on.contains((y - 1) * 64 + x) && on.contains((y + 1) * 64 + x) && on.contains(k - 1) && on.contains(k + 1) { p(x, y, 0xd8962a) } } }
    }
    // turf closing over the foot, so it stands in the ground and not on it
    for (x, h) in [(0, 2), (1, 1), (4, 1), (9, 1), (15, 1), (18, 2), (19, 1)] { for j in 0..<h { p(x, 24 - j, j == h - 1 ? 0x979e69 : 0x727a52) } }
    // ---- on the top face
    if has.contains(.burn) { for (x, y) in [(2, 16), (3, 15), (4, 14), (4, 13), (5, 12), (4, 11), (3, 10), (6, 13), (7, 14), (14, 3), (15, 4), (16, 5), (16, 6), (17, 7), (15, 6)] { p(x, y, 0xf08a3a) }; for (x, y) in [(4, 12), (16, 4), (3, 14)] { p(x, y, 0xffe08a) } }
    if has.contains(.rage) { for i in 0..<5 { p(12 + i, 11 + i, 0xff5a4a); p(16 - i, 11 + i, 0xff5a4a) } }
    if has.contains(.leech) { for (x, y) in [(17, 8), (16, 9), (17, 10), (16, 11), (15, 10), (14, 11), (17, 12), (16, 13), (15, 8)] { p(x, y, 0xe07ab0) } }
    if has.contains(.regen) { for (x, y) in [(2, 2), (3, 2), (4, 2), (2, 3), (2, 4), (3, 4), (2, 6), (3, 3), (5, 3), (2, 8), (16, 15), (17, 14), (17, 16), (15, 16)] { p(x, y, 0x8fdc8a) }; p(3, 3, 0x3f7a44); p(16, 16, 0x3f7a44) }
    if has.contains(.feed) { for (x, y) in [(13, 2), (15, 2), (17, 2), (14, 4), (16, 4)] { box(x, y, 1, 2, 0xf4d88a) } }
    if has.contains(.weaken) { for (x, y) in [(2, 16), (3, 16), (4, 16), (2, 15), (2, 14), (3, 15), (17, 16), (16, 16), (15, 16), (17, 15), (17, 14), (16, 15), (2, 2), (3, 2), (2, 3), (17, 2), (16, 2), (17, 3)] { p(x, y, 0x1f1a33) } }
    if has.contains(.reap) { for i in 0..<7 { p(11 + i, 10 - i, 0xe86a6a); p(12 + i, 10 - i, 0xa83a3a) }; p(18, 3, 0xffd0d0) }
    if has.contains(.push) { for x in 2..<18 { let w = [0, -1, -1, 0, 1, 1][x % 6]; p(x, 15 + w, 0x9fd4f0); p(x, 16 + w, 0x3f6f9a) } }
    if has.contains(.slow) { for (x, y) in [(1, 1), (2, 2), (3, 3), (18, 1), (17, 2), (16, 3), (1, 17), (2, 16), (18, 17), (17, 16), (4, 1), (1, 4), (15, 1), (18, 4), (9, 2), (10, 3), (11, 2)] { p(x, y, 0xf0fbff) } }
    if has.contains(.armour) { box(1, 6, 18, 1, 0x3f4a56); box(1, 12, 18, 1, 0x3f4a56); for x in [3, 9, 15] { p(x, 3, 0xf4f8fc); p(x + 1, 9, 0xf4f8fc); p(x, 15, 0xf4f8fc) } }
    if has.contains(.curse) { for (x, y) in [(6, 5), (7, 4), (8, 4), (9, 4), (10, 4), (11, 4), (12, 4), (13, 5), (6, 6), (13, 6), (6, 7), (13, 7), (7, 8), (12, 8), (8, 9), (11, 9), (8, 10), (9, 10), (10, 10), (11, 10)] { p(x, y, 0xd8a0ff) }; p(8, 6, 0x10081a); p(11, 6, 0x10081a) }
    // ---- on the front face
    if has.contains(.poison) { for (x, n) in [(3, 3), (8, 5), (14, 2)] { box(x, 18, 2, n, 0xa8e04a); box(x, 18 + n, 2, 1, 0xe0ff9a) }; p(11, 21, 0xa8e04a); p(17, 20, 0xa8e04a) }
    if has.contains(.chain) { for (x, y) in [(2, 23), (3, 22), (4, 21), (5, 22), (6, 20), (7, 21), (8, 19), (9, 20), (10, 18)] { p(x, y, 0xfff27a) }; p(6, 21, 0xffffff) }
    if has.contains(.healer) { box(11, 20, 7, 2, 0xf2fff2); box(13, 18, 3, 6, 0xf2fff2) }
    if has.contains(.volley) { for x in [2, 8, 14] { box(x, 21, 3, 3, 0xfff4d8); p(x + 1, 22, 0x1d2836) } }
    if has.contains(.tool) { for x in stride(from: 1, to: 19, by: 2) { p(x, 19, 0x2a1c0e); p(x + 1, 20, 0x2a1c0e); p(x, 21, 0x2a1c0e); p(x + 1, 22, 0x2a1c0e) } }
    if has.contains(.wealth) { box(1, 23, 18, 1, 0xffd84a); box(1, 18, 18, 1, 0xffd84a); for (x, y) in [(5, 20), (10, 21), (15, 20)] { box(x, y, 2, 2, 0xffe88a) } }
    // ---- beyond the body: what grows on it, stands on it, flies from it
    if has.contains(.thorns) { for y in [3, 10, 17] { box(-2, y, 2, 2, 0x8a6a3a); p(-3, y - 1, 0xf0dca0); p(-4, y - 2, 0xf0dca0); box(20, y, 2, 2, 0x8a6a3a); p(22, y - 1, 0xf0dca0); p(23, y - 2, 0xf0dca0) } }
    if has.contains(.haste) { for (y, n) in [(7, 5), (13, 4), (20, 3)] { box(-1 - n, y, n, 1, 0xffb0c8); p(-1 - n, y + 1, 0xd87a98) } }
    if has.contains(.lure) { box(0, -3, 3, 3, 0xffb8e0); box(4, -3, 3, 3, 0xffb8e0); box(3, -2, 1, 2, 0xc8609a); p(1, -2, 0xfff0f8); p(5, -2, 0xfff0f8) }
    if has.contains(.grow) { box(8, -5, 1, 5, 0x5a8a2a); box(6, -6, 2, 2, 0xb8f060); box(9, -5, 2, 2, 0xb8f060); p(5, -5, 0xb8f060); p(11, -4, 0x8fd040) }
    if has.contains(.inspire) { box(11, -9, 1, 9, 0x1d2836); box(12, -9, 6, 4, 0xffe070); box(12, -7, 6, 1, 0xd8a030); p(17, -9, 0x1d2836); p(17, -6, 0x1d2836) }
    if has.contains(.pierce) { box(13, -2, 3, 2, 0xcfc8b0); box(14, -5, 1, 3, 0xffffff); p(14, -6, 0xffffff); p(13, -3, 0xe9e2c8); p(15, -3, 0xe9e2c8) }
    if has.contains(.far) { box(18, -9, 1, 9, 0x1d2836); box(16, -9, 5, 2, 0xd8e4ff); box(16, -6, 5, 1, 0x1d2836); p(18, -10, 0xd8e4ff) }
    if has.contains(.blast) { p(19, -1, 0x1d2836); p(20, -2, 0x1d2836); p(21, -3, 0x1d2836); box(21, -6, 3, 3, 0xff9a2a); p(22, -5, 0xfff8c0); p(22, -7, 0xffd060); p(24, -4, 0xffd060) }
    if has.contains(.toll) { for (x, y) in [(22, 1), (23, 2), (23, 3), (23, 4), (22, 5), (24, 0), (25, 2), (25, 4), (24, 6), (-3, 1), (-4, 2), (-4, 3), (-4, 4), (-3, 5)] { p(x, y, 0xe0b8ff) } }
    if has.contains(.light) { for (x, y) in [(8, -2), (9, -3), (10, -3), (11, -2), (4, -1), (15, -1), (2, -3), (17, -3), (9, -5), (10, -5)] { p(x, y, 0xfff8b0) } }
    // kin: a modifier that means what the word means makes it shine
    if kin { for x in stride(from: 2, to: 18, by: 3) { p(x, 0, 0xffffff) }; for y in stride(from: 3, to: 17, by: 4) { p(0, y, 0xffffff); p(19, y, 0xffffff) } }
    // ---- a combo studs the corners in its own colour
    if let c = combos.first { for (x, y) in [(0, 18), (19, 18), (0, 24), (19, 24)] { p(x, y, 0xffffff) }; box(1, 24, 18, 1, c.colour) }
    return cv
}
