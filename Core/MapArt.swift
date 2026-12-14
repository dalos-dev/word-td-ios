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

    paintGround(cv, isl)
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
    func tall(_ ch: Character) -> Int { return ch == "T" ? 9 : 0 }
    for r in 0..<ROWS {
        for c in 0..<COLS where tall(at(c, r)) > 0 {
            let (x, y) = xy(c, r)
            if tall(at(c + 1, r)) == 0 && land(c + 1, r) { cv.mult(x + T, y + 6, tall(at(c, r)), T - 4) }
            if tall(at(c, r + 1)) == 0 && land(c, r + 1) { cv.mult(x + 4, y + T, T, 5) }
        }
    }
    paintMasses(cv, isl)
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
    // the unwritten edge does not end at a line: the island thins into it, pixel by pixel
    do {
        var blank = [Bool](repeating: false, count: MAP_W * MAP_H)
        var any = false
        for y in 0..<MAP_H { for x in 0..<MAP_W where at((x - MAP_X0) >= 0 ? (x - MAP_X0) / T : -1, y / T) == "X" || (x < MAP_X0 && at(0, y / T) == "X") { blank[y * MAP_W + x] = true; any = true } }
        if any {
            let d = distanceField(MAP_W, MAP_H, blank)
            let b8: [Int] = [0, 32, 8, 40, 2, 34, 10, 42, 48, 16, 56, 24, 50, 18, 58, 26, 12, 44, 4, 36, 14, 46, 6, 38, 60, 28, 52, 20, 62, 30, 54, 22, 3, 35, 11, 43, 1, 33, 9, 41, 51, 19, 59, 27, 49, 17, 57, 25, 15, 47, 7, 39, 13, 45, 5, 37, 63, 31, 55, 23, 61, 29, 53, 21]
            let reach = 46.0
            for y in 0..<MAP_H { for x in 0..<MAP_W {
                let dd = Double(d[y * MAP_W + x])
                if dd <= 0 || dd > reach { continue }
                // coarse cells, so it goes in flecks and not in a haze
                let cx = x / 2, cy = y / 2
                let t = 1 - dd / reach + (smoothNoise(x, y, 14, 97) - 0.5) * 0.5
                if t * t > (Double(b8[(cy & 7) * 8 + (cx & 7)]) + 0.5) / 64 { cv.set(x, y, dd < 10 ? Pal.paper : RGB(0xe2dac4)) }
            } }
        }
    }
    // timber lies as driftwood on the sand
    for r in 0..<ROWS { for c in 0..<COLS where isl.at(c, r) == "s" {
        let (x, y) = xy(c, r)
        for (i, ly) in [4, 11, 17].enumerated() {
            let lx = x + [3, 6, 2][i], ln = [17, 15, 19][i]
            cv.mult(lx + 1, y + ly + 4, ln, 2); cv.rect(lx, y + ly, ln, 4, Pal.wdM); cv.rect(lx, y + ly, ln, 1, Pal.wdL); cv.rect(lx, y + ly + 3, ln, 1, Pal.wdD)
            cv.rect(lx + ln - 2, y + ly + 1, 2, 2, Pal.cream); cv.set(lx + 5 + i * 2, y + ly + 2, Pal.wdD)
        }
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
