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
func renderIsland(_ isl: Island) -> Canvas {
    let T = TILE
    let cv = Canvas(MAP_W, MAP_H, fill: Pal.sea)
    func at(_ c: Int, _ r: Int) -> Character { return isl.at(c, r) }
    func land(_ c: Int, _ r: Int) -> Bool { return at(c, r) != "~" }
    func xy(_ c: Int, _ r: Int) -> (Int, Int) { return (MAP_X0 + c * T, r * T) }
    func isIn(_ ch: Character, _ set: String) -> Bool { return set.contains(ch) }

    // sea: flat, with sparse long level marks; a paler band hugging the land
    for r in -1...ROWS {
        for c in -1...COLS where !land(c, r) {
            var near = false
            for a in -1...1 { for b in -1...1 where land(c + a, r + b) && !(c + a < 0 || r + b < 0 || c + a >= COLS || r + b >= ROWS) { near = true } }
            if near { let (x, y) = xy(c, r); cv.rect(x, y, T, T, Pal.seaL) }
        }
    }
    let marks: [(Int, Int, Int)] = [(14, 22, 26), (58, 64, 18), (10, 120, 22), (30, 250, 34), (90, 272, 26), (230, 280, 30), (420, 276, 22), (560, 282, 34), (700, 268, 26), (300, 262, 18), (20, 216, 16), (40, 188, 24), (780, 20, 22), (640, 8, 18)]
    for (i, m) in marks.enumerated() where at((m.0 - MAP_X0) / T, m.1 / T) == "~" && at((m.0 + m.2 - MAP_X0) / T, m.1 / T) == "~" {
        cv.rect(m.0, m.1, m.2, 1, i % 3 != 0 ? Pal.seaD : Pal.foam)
    }
    // land tiles
    for r in 0..<ROWS {
        for c in 0..<COLS {
            let ch = at(c, r)
            if ch == "~" { continue }
            let (x, y) = xy(c, r)
            var coastal = false
            for (a, b) in fourWays where !land(c + a, r + b) { coastal = true }
            let isSand = coastal || ch == "g"
            let base = isSand ? Pal.sand : ((c + r) % 2 == 0 ? Pal.grA : Pal.grB)
            cv.rect(x, y, T, T, base)
            let k = isSand ? 0.95 : 0.94
            cv.rect(x, y, T, 1, base.shade(k)); cv.rect(x, y, 1, T, base.shade(k))
        }
    }
    // shoreline: cliff where land faces south, foam line elsewhere
    for r in 0..<ROWS {
        for c in 0..<COLS where at(c, r) == "~" {
            let (x, y) = xy(c, r)
            if r > 0 && land(c, r - 1) {
                cv.rect(x, y, T, 7, Pal.rkDD); cv.rect(x, y, T, 1, Pal.out); cv.rect(x, y + 7, T, 2, Pal.foam)
                for k in [5, 14, 21] { cv.rect(x + k, y + 2, 1, 4, Pal.rkD) }
            }
            if r < ROWS - 1 && land(c, r + 1) { cv.rect(x, y + T - 2, T, 2, Pal.foam) }
            if c > 0 && land(c - 1, r) { cv.rect(x, y, 2, T, Pal.foam) }
            if c < COLS - 1 && land(c + 1, r) { cv.rect(x + T - 2, y, 2, T, Pal.foam) }
        }
    }
    // inland water and bridges
    for r in 0..<ROWS {
        for c in 0..<COLS where isIn(at(c, r), "w=") {
            let (x, y) = xy(c, r)
            cv.rect(x, y, T, T, Pal.water)
            let banks: [(Int, Int, Int, Int, Int, Int)] = [(-1, 0, 0, 0, 3, T), (1, 0, T - 3, 0, 3, T), (0, -1, 0, 0, T, 3), (0, 1, 0, T - 3, T, 3)]
            for (a, b, rx, ry, rw, rh) in banks where !isIn(at(c + a, r + b), "w=~") {
                cv.rect(x + rx, y + ry, rw, rh, Pal.grD)
                cv.rect(x + rx + (a == -1 ? 2 : 0), y + ry + (b == -1 ? 2 : 0), a != 0 ? 1 : rw, b != 0 ? 1 : rh, Pal.out)
            }
            if at(c, r) == "w" { cv.rect(x + 8, y + 7, 8, 1, Pal.waterL); cv.rect(x + 12, y + 17, 7, 1, Pal.waterL) }
        }
    }
    for r in 0..<ROWS {
        for c in 0..<COLS where at(c, r) == "=" {
            let (x, y) = xy(c, r)
            if isIn(at(c, r - 1), "w~") || isIn(at(c, r + 1), "w~") {
                cv.rect(x - 3, y + 3, T + 6, T - 6, Pal.out); cv.rect(x - 2, y + 4, T + 4, T - 8, Pal.wdM)
                var k = x - 2
                while k < x + T + 2 { cv.rect(k, y + 4, 1, T - 8, Pal.wdD); cv.rect(k + 1, y + 4, 3, 1, Pal.wdL); k += 5 }
                cv.rect(x - 3, y + 2, T + 6, 2, Pal.wdD); cv.rect(x - 3, y + T - 4, T + 6, 2, Pal.wdD)
            } else {
                cv.rect(x + 3, y - 3, T - 6, T + 6, Pal.out); cv.rect(x + 4, y - 2, T - 8, T + 4, Pal.wdM)
                var k = y - 2
                while k < y + T + 2 { cv.rect(x + 4, k, T - 8, 1, Pal.wdD); cv.rect(x + 4, k + 1, 1, 3, Pal.wdL); k += 5 }
                cv.rect(x + 2, y - 3, 2, T + 6, Pal.wdD); cv.rect(x + T - 4, y - 3, 2, T + 6, Pal.wdD)
            }
        }
    }
    // resources: tar seeps, salt pans, sea glass
    for r in 0..<ROWS {
        for c in 0..<COLS {
            let (x, y) = xy(c, r)
            let ch = at(c, r)
            if ch == "o" {
                let l = at(c - 1, r) == "o" ? 0 : 4, rr = at(c + 1, r) == "o" ? 0 : 4, u = at(c, r - 1) == "o" ? 0 : 4, dn = at(c, r + 1) == "o" ? 0 : 4
                let el = l > 0 ? 2 : 0, er = rr > 0 ? 2 : 0, eu = u > 0 ? 2 : 0, ed = dn > 0 ? 2 : 0
                cv.rect(x + l - el, y + u - eu, T - l - rr + el + er, T - u - dn + eu + ed, RGB(0x56604a))
                cv.rect(x + l, y + u, T - l - rr, T - u - dn, Pal.tar)
                if (c + r) % 2 == 0 { cv.rect(x + 8, y + 8, 9, 1, Pal.tarL); cv.rect(x + 7, y + 9, 2, 1, Pal.tarL) }
                else { cv.ring(x + 13, y + 13, x + 17, y + 17, Pal.tarL) }
            }
            if ch == "s" {
                cv.rect(x, y, T, T, Pal.salt); cv.rect(x, y, T, 1, Pal.saltD); cv.rect(x, y, 1, T, Pal.saltD); cv.rect(x + 1, y + 1, T - 1, 1, Pal.saltL)
                cv.rect(x + (r % 2 != 0 ? 9 : 15), y + 1, 1, 12, Pal.saltD); cv.rect(x + 1, y + 13, T - 1, 1, Pal.saltD); cv.rect(x + (r % 2 != 0 ? 17 : 7), y + 14, 1, 10, Pal.saltD)
                if (c * 3 + r) % 4 == 0 {
                    let pile: [(Int, Int)] = [(11, 3), (10, 5), (9, 7), (8, 9)]
                    for (j, p) in pile.enumerated() { cv.rect(x + p.0, y + 4 + j, p.1, 1, Pal.saltL) }
                    cv.rect(x + 8, y + 8, 9, 1, Pal.saltD)
                }
            }
            if ch == "g" {
                let bits: [(Int, Int)] = [(5, 6), (15, 4), (10, 14), (18, 16), (4, 18)]
                let cols = [RGB(0x6fb5a0), RGB(0xc9974f), RGB(0x6f8fc0)]
                for (i, p) in bits.enumerated() {
                    let col = cols[(i + c + r) % 3]
                    cv.rect(x + p.0 + 1, y + p.1, 2, 1, col); cv.rect(x + p.0, y + p.1 + 1, 4, 1, col); cv.rect(x + p.0 + 1, y + p.1 + 2, 2, 1, col.shade(0.7))
                    cv.set(x + p.0 + 1, y + p.1, Pal.saltL)
                }
            }
        }
    }
    // long shadows to the south-east for everything that stands up (low sun, overcast)
    func tall(_ ch: Character) -> Int { return ch == "#" ? 10 : ch == "T" ? 9 : 0 }
    for r in 0..<ROWS {
        for c in 0..<COLS where tall(at(c, r)) > 0 {
            let (x, y) = xy(c, r)
            if tall(at(c + 1, r)) == 0 && land(c + 1, r) { cv.mult(x + T, y + 6, tall(at(c, r)), T - 4) }
            if tall(at(c, r + 1)) == 0 && land(c, r + 1) { cv.mult(x + 4, y + T, T, 5) }
        }
    }
    // rock: faceted slate blocks
    for r in 0..<ROWS {
        for c in 0..<COLS where at(c, r) == "#" {
            let (x, y) = xy(c, r)
            let v = (c * 7 + r * 3) % 3
            let up = at(c, r - 1) == "#"
            let top = y - (up ? 0 : 5)
            cv.rect(x, top, T, y + T - 8 - top, Pal.rkM)
            if v == 0 {
                cv.polygon([(x, top), (x + 15, top), (x + 6, top + 13), (x, top + 9)], fill: Pal.rkL)
                cv.polygon([(x + 15, top), (x + T - 1, top), (x + T - 1, top + 12), (x + 19, top + 16)], fill: Pal.rkD)
                cv.polygon([(x + 2, top + 1), (x + 9, top + 1), (x + 4, top + 6)], fill: Pal.rkHi)
            } else if v == 1 {
                cv.polygon([(x, top), (x + 9, top), (x + 14, top + 10), (x + 4, top + 16), (x, top + 12)], fill: Pal.rkL)
                cv.polygon([(x + 14, top + 10), (x + T - 1, top + 4), (x + T - 1, y + T - 9), (x + 10, y + T - 9)], fill: Pal.rkD)
                cv.polygon([(x + 1, top + 1), (x + 6, top + 1), (x + 8, top + 6), (x + 2, top + 8)], fill: Pal.rkHi)
            } else {
                cv.polygon([(x + 4, top), (x + T - 1, top), (x + T - 1, top + 6), (x + 12, top + 12)], fill: Pal.rkL)
                cv.polygon([(x, top + 8), (x + 12, top + 12), (x + 16, y + T - 9), (x, y + T - 9)], fill: Pal.rkD)
                cv.polygon([(x + 12, top + 1), (x + 22, top + 1), (x + 16, top + 5)], fill: Pal.rkHi)
            }
            cv.rect(x, y + T - 8, T, 8, Pal.rkDD)
            cv.rect(x, y + T - 8, T, 1, at(c, r + 1) != "#" ? Pal.rkD : Pal.rkDD)
            if !up { cv.rect(x, top, T, 1, Pal.out) }
            if at(c - 1, r) != "#" { cv.rect(x, top, 1, y + T - top, Pal.out) }
            if at(c + 1, r) != "#" { cv.rect(x + T - 1, top, 1, y + T - top, Pal.out) }
            if at(c, r + 1) != "#" { cv.rect(x, y + T - 1, T, 1, Pal.out) }
        }
    }
    // wind-bent pines: angular, leaning east
    func pine(_ x: Int, _ y: Int, _ s: Double) {
        let h = Int(20 * s)
        cv.rect(x + 1, y - 3, 2, 4, Pal.wdD)
        let tiers: [(Int, Int)] = [(5, h), (8, Int(Double(h) * 0.68)), (10, Int(Double(h) * 0.36))]
        for (i, t) in tiers.enumerated() {
            let lean = 2 - i, w = t.0, yy = t.1
            cv.polygon([(x + lean + 2, y - yy - 5), (x - w + 1, y - yy + 5), (x + w + 3, y - yy + 5)], fill: Pal.pineM, outline: Pal.out)
            cv.polygon([(x + lean + 2, y - yy - 4), (x - w + 2, y - yy + 4), (x + 1, y - yy + 4)], fill: Pal.pineL)
            cv.line(x - w + 2, y - yy + 4, x + w + 2, y - yy + 4, Pal.pineD)
        }
    }
    for r in 0..<ROWS {
        for c in 0..<COLS where at(c, r) == "T" {
            let (x, y) = xy(c, r)
            cv.rect(x, y, T, T, Pal.floor); cv.rect(x, y, T, 1, Pal.floor.shade(0.9)); cv.rect(x, y, 1, T, Pal.floor.shade(0.9))
        }
    }
    for r in 0..<ROWS {
        for c in 0..<COLS where at(c, r) == "T" {
            let (x, y) = xy(c, r)
            pine(x + 7, y + 14, 0.9); pine(x + 18, y + 22, 1.05)
        }
    }
    // the blank on whichever sides this island has it
    for r in 0..<ROWS {
        for c in 0..<COLS where at(c, r) == "X" {
            let (x, y) = xy(c, r)
            cv.rect(x - (c == 0 ? MAP_X0 : 0), y, T + (c == COLS - 1 ? 8 : 0), T, Pal.paper)
            var k = 0
            while k < T { cv.set(max(0, x + k), y, Pal.ghost); cv.set(x, y + k, Pal.ghost); k += 4 }
        }
    }
    for r in 0..<ROWS {
        for c in 0..<COLS where at(c, r) == "X" {
            let (x, y) = xy(c, r)
            for (a, b) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                if c + a < 0 || c + a >= COLS || r + b < 0 || r + b >= ROWS || at(c + a, r + b) == "X" { continue }
                var er = RNG(UInt64(c * 101 + r * 37 + (a + 2) * 5 + (b + 2) * 11 + 50))
                for _ in 0..<er.int(3, 6) {
                    let s = [4, 4, 6, 8][er.int(4)], depth = er.int(0, 15) / 2 * 2, along = er.int(0, T - s) / 2 * 2
                    if a != 0 { cv.rect(x + (a > 0 ? T + depth : -depth - s), y + along, s, s, Pal.paper) }
                    else { cv.rect(x + along, y + (b > 0 ? T + depth : -depth - s), s, s, Pal.paper) }
                }
                for _ in 0..<2 {
                    let s = [4, 6][er.int(2)], depth = er.int(0, 8) / 2 * 2, along = er.int(0, T - s) / 2 * 2
                    let col = cv.get(x + a * T + T / 2, y + b * T + T / 2)
                    if a != 0 { cv.rect(x + (a > 0 ? T - depth - s : depth), y + along, s, s, col) }
                    else { cv.rect(x + along, y + (b > 0 ? T - depth - s : depth), s, s, col) }
                }
            }
        }
    }
    // timber lies as driftwood on the sand
    for r in 0..<ROWS { for c in 0..<COLS where isl.at(c, r) == "s" {
        let (x, y) = xy(c, r)
        cv.rect(x, y, T, T, Pal.sand)
        for (i, ly) in [4, 11, 17].enumerated() {
            let lx = x + [3, 6, 2][i], ln = [17, 15, 19][i]
            cv.rect(lx, y + ly, ln, 4, Pal.wdM); cv.rect(lx, y + ly, ln, 1, Pal.wdL); cv.rect(lx, y + ly + 3, ln, 1, Pal.wdD)
            cv.rect(lx + ln - 2, y + ly + 1, 2, 2, Pal.cream); cv.set(lx + 5 + i * 2, y + ly + 2, Pal.wdD)
        }
        cv.rect(x, y + T - 1, T, 1, Pal.sand.shade(0.9))
    } }
    return cv
}

/// A small flat chart of an island for the logbook: one block per tile.
func renderThumb(_ isl: Island, _ s: Int) -> Canvas {
    let cv = Canvas(COLS * s, ROWS * s, fill: Pal.sea)
    for r in 0..<ROWS {
        for c in 0..<COLS {
            let col: RGB
            switch isl.at(c, r) {
            case "~": continue
            case "X": col = Pal.paper
            case "#": col = Pal.rkM
            case "T": col = Pal.pineM
            case "w": col = Pal.water
            case "=": col = Pal.wdM
            case "o": col = Pal.tar
            case "s": col = Pal.wdM
            case "g": col = RGB(0x6fb5a0)
            default: col = (c + r) % 2 == 0 ? Pal.grA : Pal.grB
            }
            cv.rect(c * s, r * s, s, s, col)
        }
    }
    for l in isl.lanes { cv.rect(l.c * s, l.r * s, s, s, Pal.red) }
    return cv
}
