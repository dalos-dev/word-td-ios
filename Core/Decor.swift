// Backdrops that are painted once and reused: the chart-table desk under the map and the sea chart behind the logbook.

import Foundation

/// Hand-rolled backdrops for the interface: the keeper's desk the letters sit on, and the sea chart behind the logbook.
/// Drawn once into pixel buffers, like the islands, so the interface belongs to the same world as the map.

private struct Dice {
    var s: UInt64
    mutating func next() -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) & 0x7fffffff) }
    mutating func upTo(_ n: Int) -> Int { return next() % max(1, n) }
}

/// The desk under the map.
func renderDesk(_ w: Int, _ h: Int) -> Canvas {
    // a chart table: dark baize the colour of deep water, lighter toward the rail, with the weave just visible
    let baize = RGB(0x17242a)
    let cv = Canvas(w, h, fill: baize)
    // The weave is a product of three factors with two values each, so it has eight values, the same in every row; `fall`
    // is one value a row. So a row has eight colours: they are worked out once a row, by the expressions the plain loop
    // used for every pixel, and a pixel picks one by its three tests.
    var weave = [Double](repeating: 0, count: 8)
    for j in 0..<8 { weave[j] = (j & 1 == 0 ? 1.0 : 0.965) * (j & 2 != 0 ? 1.07 : 1) * (j & 4 != 0 ? 0.9 : 1) }
    var rowColour = [UInt32](repeating: 0, count: 8)
    cv.px.withUnsafeMutableBytes { raw in
        guard let pix = raw.baseAddress else { return }
        for y in 0..<h {
            let fall = 1.08 - 0.16 * Double(y) / Double(max(1, h))
            for j in 0..<8 { rowColour[j] = pixelWord(baize.shade(fall * weave[j])) }
            var i = y * w, fleck = 0
            for x in 0..<w {
                if x % 3 == 0 { fleck = hash2(x / 3, y, 6) < 0.04 ? 4 : 0 }
                storePixel(pix, i, rowColour[((x + y) & 1) | (hash2(x, y, 5) > 0.93 ? 2 : 0) | fleck])
                i += 1
            }
        }
    }
    cv.mult(0, 3, w, 2, (0.6, 0.6, 0.6)); cv.mult(0, 5, w, 3, (0.82, 0.82, 0.82))
    cv.rect(0, 0, w, 1, RGB(0xe9cf8c)); cv.rect(0, 1, w, 1, RGB(0xb8924a)); cv.rect(0, 2, w, 1, RGB(0x6e5524))
    return cv
}

/// The sea chart behind the logbook: soundings, depth lines and bearings, all faint.
func renderChart(_ w: Int, _ h: Int) -> Canvas {
    let sea = RGB(0x44686f)
    let cv = Canvas(w, h, fill: sea)
    var d = Dice(s: 1234)
    // depth: bands that darken away from three shoals
    let shoals: [(Double, Double, Double)] = [(140, 90, 1.0), (640, 300, 1.3), (760, 40, 0.8)]
    // What depends on the column alone is kept per column (dx * dx for each shoal, the sine term, the x part of the cosine's
    // argument), what depends on the row alone per row, and the colour per band: each is the value the plain loop worked out
    // for every pixel, by the same expression. A pixel is left with the three square roots, one cosine and the band.
    let n = shoals.count, cols = max(0, w), bands = 64
    let dxx = UnsafeMutablePointer<Double>.allocate(capacity: n * cols + 1), dyy = UnsafeMutablePointer<Double>.allocate(capacity: n)
    let sinX = UnsafeMutablePointer<Double>.allocate(capacity: cols + 1), cosX = UnsafeMutablePointer<Double>.allocate(capacity: cols + 1)
    let plain = UnsafeMutablePointer<UInt32>.allocate(capacity: bands), edged = UnsafeMutablePointer<UInt32>.allocate(capacity: bands)
    defer { dxx.deallocate(); dyy.deallocate(); sinX.deallocate(); cosX.deallocate(); plain.deallocate(); edged.deallocate() }
    for x in 0..<cols {
        for (j, s) in shoals.enumerated() { let dx = (Double(x) - s.0) / s.2; dxx[x * n + j] = dx * dx }
        sinX[x] = sin(Double(x) * 0.021) * 9; cosX[x] = Double(x) * 0.008
    }
    for band in 0..<bands {
        let k = max(0.8, 1.06 - Double(band) * 0.035)
        plain[band] = pixelWord(sea.shade(k)); edged[band] = pixelWord(sea.shade(k * 1.1))
    }
    cv.px.withUnsafeMutableBytes { raw in
        guard let pix = raw.baseAddress else { return }
        var i = 0
        for y in 0..<h {
            for (j, s) in shoals.enumerated() { let dy = (Double(y) - s.1) * 1.5 / s.2; dyy[j] = dy * dy }
            let cosY = Double(y) * 0.034
            for x in 0..<cols {
                var m = 1e9
                for j in 0..<n { m = min(m, (dxx[x &* n &+ j] + dyy[j]).squareRoot()) }
                let wob = sinX[x] + cos(cosY + cosX[x]) * 7
                let band = Int((m + wob) / 46)
                let edge = Int((m + wob)) % 46 == 0
                if band >= 0 && band < bands { storePixel(pix, i, edge ? edged[band] : plain[band]) }
                else {
                    let k = max(0.8, 1.06 - Double(band) * 0.035)
                    storePixel(pix, i, pixelWord(edge ? sea.shade(k * 1.1) : sea.shade(k)))
                }
                i &+= 1
            }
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
