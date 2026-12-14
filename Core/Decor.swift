import Foundation

/// Hand-rolled backdrops for the interface: the keeper's desk the letters sit on, and the sea chart behind the logbook.
/// Drawn once into pixel buffers, like the islands, so the interface belongs to the same world as the map.

private struct Dice {
    var s: UInt64
    mutating func next() -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) & 0x7fffffff) }
    mutating func upTo(_ n: Int) -> Int { return next() % max(1, n) }
}

/// The desk under the map: dark boards with a brass rail along the top edge.
func renderDesk(_ w: Int, _ h: Int) -> Canvas {
    let base = RGB(0x2c221a)
    let cv = Canvas(w, h, fill: base)
    var d = Dice(s: 77)
    let railH = 3
    let boardH = 33
    var y = railH
    var row = 0
    while y < h {
        // each row is a run of boards with butt joints at different places
        var x = -d.upTo(120)
        while x < w {
            let len = 150 + d.upTo(170)
            let tone = 0.92 + Double(d.upTo(17)) / 100
            let board = base.shade(tone)
            cv.rect(x, y, len, boardH, board)
            // grain: a few long faint streaks, some lighter, some darker
            for _ in 0..<(7 + d.upTo(5)) {
                let gy = y + 3 + d.upTo(boardH - 6)
                let gx = x + d.upTo(len)
                let gl = 18 + d.upTo(90)
                let c = board.shade(d.upTo(2) == 0 ? 0.86 : 1.13)
                for i in 0..<gl where gx + i < x + len - 1 { cv.set(gx + i, gy + (i > gl / 2 && d.upTo(9) == 0 ? 1 : 0), c) }
            }
            if d.upTo(4) == 0 {
                // a knot
                let kx = x + 20 + d.upTo(max(1, len - 40)), ky = y + 8 + d.upTo(boardH - 16)
                cv.rect(kx, ky, 5, 3, board.shade(0.7)); cv.rect(kx + 1, ky + 1, 3, 1, board.shade(0.5))
                cv.ring(kx - 2, ky - 1, kx + 6, ky + 3, board.shade(0.86))
            }
            cv.rect(x + len - 1, y, 1, boardH, RGB(0x17110c))
            cv.rect(x + len, y, 1, boardH, board.shade(1.12))
            x += len
        }
        cv.rect(0, y, w, 1, RGB(0x15100b))
        cv.rect(0, y + 1, w, 1, base.shade(1.22))
        y += boardH; row += 1
    }
    // the shadow the rail throws on the boards
    cv.mult(0, railH, w, 2, (0.55, 0.55, 0.55)); cv.mult(0, railH + 2, w, 2, (0.8, 0.8, 0.8))
    // brass rail
    cv.rect(0, 0, w, 1, RGB(0xf0d48a))
    cv.rect(0, 1, w, 1, RGB(0xc19a48))
    cv.rect(0, 2, w, 1, RGB(0x7d5f24))
    var rx = 14
    while rx < w { cv.set(rx, 1, RGB(0x6e5524)); cv.set(rx + 1, 1, RGB(0x6e5524)); rx += 46 }
    return cv
}

/// The sea chart behind the logbook: soundings, depth lines and bearings, all faint.
func renderChart(_ w: Int, _ h: Int) -> Canvas {
    let sea = RGB(0x44686f)
    let cv = Canvas(w, h, fill: sea)
    var d = Dice(s: 1234)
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
