// The landmark sprite: an ivory letter-stone with the word's first letter carved in, tinted by its powers, with one seal per
// power set into its front face. ("Stone" is the earlier name for a landmark.)

import Foundation

/// A stone's picture is built, not chosen. Its kind gives the silhouette; every power it has, its own or lent by a
/// modifier, adds one mark in its own place, so any set of powers makes a stone that looks like nothing but itself.
/// A combo adds its own trim. Drawn once per distinct stone and kept.
let STONE_W = 30, STONE_H = 36, STONE_OX = 5, STONE_OY = 9      // the 20x25 body sits here in the picture

func stoneKey(kind: Character, powers: [Signature], combos: [Synergy], bearing: Bool, kin: Bool = false, letter: Character = "a") -> String {
    return (kin ? "st-kin-" : "st-") + "\(kind)\(letter)-" + powers.map { $0.rawValue }.sorted().joined(separator: ".") + "-" + combos.map { $0.rawValue }.sorted().joined(separator: ".") + (bearing ? "-b" : "")
}

func renderStone(kind: Character, powers: [Signature], combos: [Synergy], bearing: Bool, kin: Bool = false, letter: Character = "a") -> Canvas {
    let cv = Canvas(clear: STONE_W, STONE_H)
    let has = Set(powers)
    func p(_ x: Int, _ y: Int, _ c: UInt32) { cv.set(STONE_OX + x, STONE_OY + y, RGB(c)) }
    let harvest = kind == "N"
    // an ivory letter-stone, kin to the tiles on the rack; a harvester is built of timber instead
    let hi: UInt32 = harvest ? 0xc9a476 : 0xf3ecd6, top: UInt32 = harvest ? 0xa98660 : 0xe2d8ba
    let shade: UInt32 = harvest ? 0x8a6a4a : 0xc4b894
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
            if y <= 14 {
                // the top face: lit from the north-west, a bright rim there and a shaded one opposite
                let rimT = y == 1 || inset(y - 1) >= x || inset(y - 1) >= 19 - x, rimL = x == i + 1
                let rimR = x == 18 - i, rimB = y == 14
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
                c = y == 15 ? mix(front, top, 0.35) : y >= 23 ? frontD : front
                if y > 15 && hash2(x / 2, 0, seed + 3) > 0.74 { c = frontD }
                if harvest && (x == 6 || x == 13) { c = frontD }
            }
            p(x, y, c)
        }
    }
    // the letter, cut into the top face: dark in the cut, a bright edge below and to the right of it
    if let rows = stoneFont[Character(String(letter).uppercased())] {
        let gw = rows[0].count, gh = min(rows.count, 12)
        let ox = (20 - gw) / 2, oy = 3
        var on = Set<Int>()
        for (gy, row) in rows.prefix(gh).enumerated() { for (gx, ch) in row.enumerated() where ch == "#" { on.insert((oy + gy) * 64 + ox + gx) } }
        for k in on { let x = k % 64, y = k / 64; if y < 14 && !on.contains((y + 1) * 64 + x + 1) && x + 1 < 18 && y + 1 < 14 { p(x + 1, y + 1, hi) } }
        for k in on { let x = k % 64, y = k / 64; if y < 15 && x > 0 && x < 19 { p(x, y, ink) } }
        if bearing { for k in on { let x = k % 64, y = k / 64; if y < 15 && on.contains((y - 1) * 64 + x) && on.contains((y + 1) * 64 + x) && on.contains(k - 1) && on.contains(k + 1) { p(x, y, 0xd8962a) } } }
    }
    // turf closing over the foot, so it stands in the ground and not on it
    for (x, h) in [(0, 2), (1, 1), (4, 1), (9, 1), (15, 1), (18, 2), (19, 1)] { for j in 0..<h { p(x, 24 - j, j == h - 1 ? 0x979e69 : 0x727a52) } }
    // every power the landmark has is a seal set into its front face: one shape and one colour each, always in the same
    // place, so a glance along a row of landmarks reads what each can do
    let order = Signature.allCases.filter { has.contains($0) }
    let shown = Array((powers.prefix(1).filter { has.contains($0) } + order.filter { $0 != powers.first }).prefix(3))
    let x0 = shown.count == 1 ? 7 : shown.count == 2 ? 4 : 1
    for (n, pw) in shown.enumerated() {
        guard let g = sealGlyph[pw] else { continue }
        let sx = x0 + n * 6, sy = 17
        for (gy, row) in g.enumerated() { for (gx, ch) in row.enumerated() where ch == "#" { p(sx + gx + 1, sy + gy + 1, frontD) } }
        // dark colours are lifted so every seal reads on the shaded face
        let raw = RGB(pw.colour), lum = (Int(raw.r) * 3 + Int(raw.g) * 6 + Int(raw.b)) / 10
        let col = lum < 150 ? mix(pw.colour, 0xffffff, lum < 90 ? 0.55 : 0.3) : pw.colour
        for (gy, row) in g.enumerated() { for (gx, ch) in row.enumerated() where ch == "#" { p(sx + gx, sy + gy, col) } }
    }
    if order.count > 3 { p(18, 22, 0xfff6dc) }
    // kin: a modifier that means what the word means brightens the rim of the top face
    if kin { for x in 3..<17 where x % 2 == 0 { p(x, 1, 0xffffff) } }
    // a combo runs a band of its colour round the foot
    if let c = combos.first { for x in 1..<19 { p(x, 23, c.colour) } }
    return cv
}

/// One small shape per power, five pixels square.
let sealGlyph: [Signature: [String]] = [
    .burn: ["..#..", ".#...", ".##.#", "#####", ".###."], .poison: ["..#..", ".###.", "#####", "#####", ".###."],
    .slow: ["#.#.#", ".###.", "#####", ".###.", "#.#.#"], .toll: [".###.", ".###.", ".###.", "#####", "..#.."],
    .pierce: ["..#..", ".###.", "#.#.#", "..#..", "..#.."], .blast: [".#.#.", "#####", ".###.", "#####", ".#.#."],
    .chain: ["...##", "..##.", ".###.", ".##..", "##..."], .push: ["#.#..", ".#.#.", "..#.#", ".#.#.", "#.#.."],
    .haste: ["..#..", ".#.#.", "#.#.#", ".#.#.", "#...#"], .far: [".###.", "#...#", "#.#.#", "#...#", ".###."],
    .volley: ["#.#.#", ".....", "#.#.#", ".....", "#.#.#"], .reap: ["###..", "...#.", "...#.", "..#..", ".#..."],
    .rage: ["#.#.#", "#.#.#", "#####", "#####", "....."], .leech: ["##.##", "#####", "#####", ".###.", "..#.."],
    .armour: ["#####", "#####", "#####", ".###.", "..#.."], .thorns: ["#...#", ".#.#.", "..#..", ".#.#.", "#...#"],
    .regen: ["...##", "..###", ".###.", "###..", "#...."], .lure: ["..#..", ".#.#.", "#...#", ".#.#.", "..#.."],
    .healer: ["..#..", "..#..", "#####", "..#..", "..#.."], .feed: ["#...#", "#...#", "#####", ".###.", "....."],
    .inspire: ["####.", "####.", "#....", "#....", "#...."], .light: [".###.", "#####", "#####", "#####", ".###."],
    .weaken: ["..#..", "..#..", "#.#.#", ".###.", "..#.."], .tool: ["#####", "#.#.#", "..#..", "..#..", "..#.."],
    .wealth: [".###.", "#.#.#", "#.#.#", "#.#.#", ".###."], .grow: ["#...#", ".#.#.", "..#..", "..#..", "..#.."],
    .curse: [".###.", "##...", "#....", "##...", ".###."],
]
