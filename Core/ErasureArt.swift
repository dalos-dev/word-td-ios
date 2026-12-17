// Sprites for the eight kinds of erasure (the enemies): pale wear on the chart, lit from the north-west like everything else.

import Foundation

/// What comes out of the Margin. Each kind has its own shape, so a glance at a lane says what is in it.
/// They are marks made on paper, not creatures: a smudge, a blot, a scratch, a seep, a tear, a crease, a burr,
/// and the Deletion, a hole in the chart with nothing behind it.
func erasureSize(_ kind: Int) -> Int { return kind == 3 ? 36 : 28 }

func renderErasure(_ kind: Int) -> Canvas {
    // Each is a place where the chart has been worn back to bare paper: pale, lit from the north-west like everything
    // else, with a thin shadow under its south-east edge so it sits on the island and does not float over it.
    let n = erasureSize(kind)
    let cv = Canvas(clear: n, n)
    let c = Double(n) / 2
    let paper = RGB(0xf2ecda), lit = RGB(0xfffaf0), shade = RGB(0xcfc6ad), deep = RGB(0xa99f86), rim = RGB(0x4a4638), drop = RGB(0x2a3140)
    var m = [Bool](repeating: false, count: n * n)
    func on(_ x: Int, _ y: Int) -> Bool { return x >= 0 && y >= 0 && x < n && y < n && m[y * n + x] }
    func mark(_ x: Int, _ y: Int) { if x >= 0 && y >= 0 && x < n && y < n { m[y * n + x] = true } }
    func blob(_ r: Double, _ wob: Double, _ lobes: Double, _ ph: Double, ox: Double = 0, oy: Double = 0, sx: Double = 1, sy: Double = 1) {
        for y in 0..<n { for x in 0..<n {
            let dx = (Double(x) + 0.5 - c - ox) / sx, dy = (Double(y) + 0.5 - c - oy) / sy
            let a = atan2(dy, dx), d = (dx * dx + dy * dy).squareRoot()
            if d <= r + wob * sin(a * lobes + ph) + wob * 0.5 * cos(a * (lobes + 2) - ph) { mark(x, y) }
        } }
    }
    func bar(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ w: Int) {
        let steps = max(abs(x1 - x0), abs(y1 - y0))
        for i in 0...steps { let x = x0 + (x1 - x0) * i / max(1, steps), y = y0 + (y1 - y0) * i / max(1, steps); for a in 0..<w { for b in 0..<w { mark(x + a, y + b) } } }
    }
    var marks: [(Int, Int, RGB)] = []          // what is drawn inside the shape, over the shading
    switch kind {
    case 1:     // blot: heavy and round, ringed like a dried stain
        blob(10.5, 1.2, 5, 1.0)
        for y in 0..<n { for x in 0..<n { let d = ((Double(x) - c + 0.5) * (Double(x) - c + 0.5) + (Double(y) - c + 0.5) * (Double(y) - c + 0.5)).squareRoot(); if abs(d - 6.5) < 0.6 || abs(d - 3) < 0.55 { marks.append((x, y, shade)) } } }
    case 2:     // scratch: three quick cuts
        bar(6, 18, 15, 5, 2); bar(10, 21, 19, 8, 2); bar(15, 22, 22, 12, 2)
    case 3:     // the Deletion: a struck-out block, far larger than the rest
        for y in 7..<29 { for x in 4..<32 where !((x < 6 || x > 29) && (y < 9 || y > 26)) && hash2(x, y, 7) > (x < 6 || x > 29 || y < 9 || y > 26 ? 0.3 : 0) { mark(x, y) } }
        for x in 2..<34 { for t in 0..<3 { marks.append((x, 16 + t, rim)) }; mark(x, 16); mark(x, 17); mark(x, 18) }
        for x in 8..<28 where x % 5 != 0 { marks.append((x, 11, shade)); marks.append((x, 23, shade)) }
    case 4:     // seep: a pool that runs downhill
        blob(7.0, 0.8, 4, 0.3, oy: -3, sx: 1.35, sy: 0.8)
        for (x, len, w) in [(7, 4, 2), (11, 7, 1), (15, 9, 2), (19, 5, 1), (22, 3, 1)] { for j in 0..<len { for a in 0..<w { mark(x + a, 14 + j) } } }
    case 5:     // tear: a rip with a ragged side
        for y in 4..<25 { let w = 3 + (y - 4) * 9 / 20; let jag = [0, 2, 1, 3, 0, 2][y % 6]; for x in (14 - w / 2 - jag)..<(14 + w / 2 + 2) { mark(x, y) } }
        for y in 6..<24 { marks.append((14 + (y % 4 < 2 ? 0 : 1), y, shade)) }
    case 6:     // crease: a long fold
        for x in 3..<25 { let y = 20 - (x - 3) * 12 / 22; for t in 0..<5 { mark(x, y + t) } ; marks.append((x, y + 2, deep)); marks.append((x, y + 1, lit)) }
    case 7:     // burr: rough all round
        blob(7.5, 3.4, 9, 0.7)
        marks.append((13, 13, shade)); marks.append((14, 14, shade)); marks.append((15, 13, shade))
    default:    // smudge: a soft thumbed patch, thin at the edges
        blob(9.0, 1.5, 3, 2.1, sx: 1.15, sy: 0.85)
        for y in 0..<n { for x in 0..<n where on(x, y) { let e = !on(x - 2, y) || !on(x + 2, y) || !on(x, y - 2) || !on(x, y + 2); if e && hash2(x, y, 3) > 0.55 { m[y * n + x] = false } } }
    }
    // the shadow first, then the paper, shaded by the one light
    for y in 0..<n { for x in 0..<n where !on(x, y) && (on(x - 1, y - 1) || on(x - 2, y - 1)) { cv.set(x, y, drop) } }
    // a thin warm line all round, so it still reads where it leaves the pale edge
    for y in 0..<n { for x in 0..<n where !on(x, y) && cv.px[(y * n + x) * 4 + 3] == 0 && (on(x + 1, y) || on(x, y + 1) || on(x - 1, y) || on(x, y - 1)) { cv.set(x, y, RGB(0x8a7f66)) } }
    for y in 0..<n { for x in 0..<n where on(x, y) {
        let nw = !on(x - 1, y) || !on(x, y - 1), se = !on(x + 1, y) || !on(x, y + 1)
        cv.set(x, y, nw && !se ? lit : se ? shade : paper)
    } }
    for (x, y, col) in marks where on(x, y) { cv.set(x, y, col) }
    return cv
}
