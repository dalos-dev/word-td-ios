import Foundation

/// What comes out of the Margin. Each kind has its own shape, so a glance at a lane says what is in it.
/// They are marks made on paper, not creatures: a smudge, a blot, a scratch, a seep, a tear, a crease, a burr,
/// and the Deletion, a hole in the chart with nothing behind it.
func erasureSize(_ kind: Int) -> Int { return kind == 3 ? 36 : 28 }

func renderErasure(_ kind: Int) -> Canvas {
    let n = erasureSize(kind)
    let cv = Canvas(clear: n, n)
    let c = Double(n) / 2
    let ci = n / 2
    let ink = RGB(0x16202e), paper = RGB(0xf4eedc), shade = RGB(0xcfc7ad)
    func blob(_ r: Double, _ wob: Double, _ lobes: Double, _ ph: Double, _ fill: RGB, ox: Double = 0, oy: Double = 0) {
        for y in 0..<n { for x in 0..<n {
            let dx = Double(x) + 0.5 - c - ox, dy = Double(y) + 0.5 - c - oy
            let a = atan2(dy, dx), d = (dx * dx + dy * dy).squareRoot()
            let rr = r + wob * sin(a * lobes + ph) + wob * 0.5 * cos(a * (lobes + 2) - ph)
            if d <= rr { cv.set(x, y, fill) }
        } }
    }
    switch kind {
    case 1:     // blot: a spreading pool of ink with a bare eye in it
        blob(11.5, 1.7, 5, 1.0, ink)
        blob(9.5, 1.7, 5, 1.0, RGB(0x232d44))
        for (x, y) in [(-5, -6), (-6, -4), (-4, -7), (-7, -2)] { cv.set(ci + x, ci + y, RGB(0x4a5c86)) }
        for (x, y) in [(10, -9), (-11, 7), (9, 10)] { cv.rect(ci + x, ci + y, 2, 2, ink) }
        blob(3.4, 0.5, 3, 0, paper); cv.rect(ci - 1, ci - 1, 2, 2, ink)
    case 2:     // scratch: one quick stroke
        for t in 0..<16 { cv.rect(5 + t - 2, 22 - t - 2, 5, 5, ink) }
        for t in 1..<15 { cv.rect(5 + t - 1, 22 - t - 1, 3, 3, paper) }
        for t in 3..<13 { cv.set(5 + t, 22 - t, shade) }
    case 3:     // the Deletion: a ragged hole with nothing behind it
        blob(16.5, 2.0, 9, 0.7, ink)
        blob(13.5, 2.0, 9, 0.7, paper)
        blob(12.0, 1.4, 7, 0.2, shade)
        blob(9.5, 1.2, 5, 0.2, ink)
        blob(7.5, 1.0, 5, 0.2, RGB(0x070a10))
        blob(2.6, 0, 1, 0, paper); cv.rect(ci - 1, ci - 1, 2, 2, ink)
        for (x, y) in [(-10, -11), (11, -9), (-12, 8), (9, 11)] { cv.rect(ci + x, ci + y, 2, 2, paper) }
    case 4:     // seep: damp that spreads back as fast as it dries
        cv.rect(ci - 6, ci + 5, 4, 7, ink); cv.rect(ci + 3, ci + 6, 4, 5, ink)
        blob(9.0, 1.0, 4, 2.0, ink)
        blob(7.0, 1.0, 4, 2.0, RGB(0x9fc4d2))
        cv.rect(ci - 5, ci + 5, 2, 5, RGB(0x9fc4d2)); cv.rect(ci + 4, ci + 6, 2, 3, RGB(0x9fc4d2))
        blob(3.8, 0.6, 3, 1.0, RGB(0xdff0f5)); cv.rect(ci - 1, ci - 1, 2, 2, ink)
    case 5:     // tear: already coming apart down the middle
        blob(9.0, 1.4, 4, 0.3, ink)
        blob(7.0, 1.4, 4, 0.3, paper)
        for y in -8...8 { let x = [0, 1, 2, 1, 0, -1, -2, -1][(y + 8) % 8]; cv.rect(ci + x - 1, ci + y, 2, 1, ink) }
        for (x, y) in [(-4, -2), (4, 3)] { cv.rect(ci + x, ci + y, 2, 1, shade) }
    case 6:     // crease: paper folded thick
        cv.rect(ci - 9, ci - 9, 18, 18, ink)
        cv.rect(ci - 7, ci - 7, 14, 14, paper)
        for y in -7..<7 { for x in -7..<7 where x + y > 0 { cv.set(ci + x, ci + y, shade) } }
        for i in -7..<7 { cv.set(ci + i, ci - i, ink); cv.set(ci + i, ci - i - 1, RGB(0xfffaf0)) }
        cv.rect(ci + 3, ci + 3, 4, 4, ink); cv.rect(ci + 4, ci + 4, 2, 2, RGB(0xb0a88e))
    case 7:     // burr: nothing gets a grip on it
        for k in 0..<8 {
            let a = Double(k) * Double.pi / 4 + 0.39
            for r in 5...11 { cv.rect(ci + Int((cos(a) * Double(r)).rounded()) - 1, ci + Int((sin(a) * Double(r)).rounded()) - 1, 2, 2, ink) }
            cv.set(ci + Int((cos(a) * 10).rounded()), ci + Int((sin(a) * 10).rounded()), paper)
        }
        blob(7.0, 0.5, 4, 0, ink)
        blob(5.0, 0.5, 4, 0, paper); cv.rect(ci - 1, ci - 1, 2, 2, ink)
    default:    // smudge: the plain kind, a thumb dragged across the page
        blob(8.0, 1.2, 3, 0.4, ink)
        blob(6.0, 1.2, 3, 0.4, paper)
        cv.rect(ci - 4, ci - 3, 7, 1, shade); cv.rect(ci - 2, ci + 2, 6, 1, shade)
        cv.rect(ci - 1, ci - 1, 2, 2, ink)
    }
    return cv
}
