import Foundation

struct RGB: Equatable {
    var r: UInt8, g: UInt8, b: UInt8
    init(_ r: Int, _ g: Int, _ b: Int) { self.r = UInt8(max(0, min(255, r))); self.g = UInt8(max(0, min(255, g))); self.b = UInt8(max(0, min(255, b))) }
    init(_ hex: UInt32) { r = UInt8((hex >> 16) & 255); g = UInt8((hex >> 8) & 255); b = UInt8(hex & 255) }
    func shade(_ k: Double) -> RGB { return RGB(Int(Double(r) * k), Int(Double(g) * k), Int(Double(b) * k)) }
    var hex: UInt32 { return (UInt32(r) << 16) | (UInt32(g) << 8) | UInt32(b) }
}

/// A plain RGBA pixel buffer with the few drawing calls the map art needs.
final class Canvas {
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
    init(_ w: Int, _ h: Int, fill: RGB) {
        self.w = w; self.h = h
        px = [UInt8](repeating: 255, count: w * h * 4)
        rect(0, 0, w, h, fill)
    }
    @inline(__always) func set(_ x: Int, _ y: Int, _ c: RGB) {
        if x < 0 || y < 0 || x >= w || y >= h { return }
        let i = (y * w + x) * 4
        px[i] = c.r; px[i + 1] = c.g; px[i + 2] = c.b; px[i + 3] = 255
    }
    func get(_ x: Int, _ y: Int) -> RGB {
        if x < 0 || y < 0 || x >= w || y >= h { return RGB(0, 0, 0) }
        let i = (y * w + x) * 4
        return RGB(Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
    }
    func rect(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ c: RGB) {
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
    func line(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: RGB) {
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
    func polygon(_ pts: [(Int, Int)], fill: RGB, outline: RGB? = nil) {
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
        let edge = outline ?? fill
        for i in 0..<pts.count { let a = pts[i], b = pts[(i + 1) % pts.count]; line(a.0, a.1, b.0, b.1, edge) }
    }
    func ring(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: RGB) {
        // small ellipse outline in a box
        let cx = Double(x0 + x1) / 2, cy = Double(y0 + y1) / 2, rx = Double(x1 - x0) / 2, ry = Double(y1 - y0) / 2
        var a = 0.0
        while a < 6.2832 { set(Int((cx + rx * cos(a)).rounded()), Int((cy + ry * sin(a)).rounded()), c); a += 0.2 }
    }
}
