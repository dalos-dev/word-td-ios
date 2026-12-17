// A pixel buffer (RGBA bytes) and the few drawing operations every painter uses: set, get, rect, mult (shade), line, polygon.
// Nothing here knows about the game.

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
        // every pixel is `fill` with alpha 255: written once, as whole pixels, into storage that is not zeroed first
        let word = (UInt32(fill.r) | (UInt32(fill.g) << 8) | (UInt32(fill.b) << 16) | 0xff00_0000).littleEndian
        let n = w * h
        px = [UInt8](unsafeUninitializedCapacity: n * 4) { buf, count in
            // a buffer of n * 4 > 0 bytes has an address, so the second test never fails when the first holds
            if n > 0, let base = buf.baseAddress { UnsafeMutableRawPointer(base).initializeMemory(as: UInt32.self, repeating: word, count: n) }
            count = n * 4
        }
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
    /// The part of the block rw x rh at (x, y) that lies in the picture, as columns x0..<x1 and rows y0..<y1; nil when none does.
    @inline(__always) func clip(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int) -> (x0: Int, y0: Int, x1: Int, y1: Int)? {
        let x0 = max(0, x), y0 = max(0, y), x1 = min(w, x + rw), y1 = min(h, y + rh)
        if x1 <= x0 || y1 <= y0 { return nil }
        return (x0, y0, x1, y1)
    }
    func rect(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ c: RGB) {
        guard let (x0, y0, x1, y1) = clip(x, y, rw, rh) else { return }
        let word = (UInt32(c.r) | (UInt32(c.g) << 8) | (UInt32(c.b) << 16) | 0xff00_0000).littleEndian
        let w = self.w
        px.withUnsafeMutableBytes { raw in
            for j in y0..<y1 {
                var i = (j * w + x0) * 4
                for _ in x0..<x1 { raw.storeBytes(of: word, toByteOffset: i, as: UInt32.self); i += 4 }
            }
        }
    }
    /// Darken a block (shadows).
    func mult(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ k: (Double, Double, Double) = (0.78, 0.82, 0.88)) {
        guard let (x0, y0, x1, y1) = clip(x, y, rw, rh) else { return }
        let w = self.w
        // A channel has 256 values. For a large block the product is worked out once for each value and looked up after that.
        // Only when every factor is in 0...1: then no value can leave 0...255, so working out all 256 cannot stop on a value
        // the block does not hold (UInt8(_:) stops the program on a number outside its range).
        let tabled = (x1 - x0) * (y1 - y0) >= 1024 && k.0 >= 0 && k.0 <= 1 && k.1 >= 0 && k.1 <= 1 && k.2 >= 0 && k.2 <= 1
        px.withUnsafeMutableBufferPointer { p in
            if tabled {
                withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 768) { t in
                    for v in 0..<256 { t[v] = UInt8(Double(v) * k.0); t[256 + v] = UInt8(Double(v) * k.1); t[512 + v] = UInt8(Double(v) * k.2) }
                    for j in y0..<y1 {
                        var i = (j * w + x0) * 4
                        for _ in x0..<x1 { p[i] = t[Int(p[i])]; p[i + 1] = t[256 + Int(p[i + 1])]; p[i + 2] = t[512 + Int(p[i + 2])]; i += 4 }
                    }
                }
            } else {
                for j in y0..<y1 {
                    var i = (j * w + x0) * 4
                    for _ in x0..<x1 { p[i] = UInt8(Double(p[i]) * k.0); p[i + 1] = UInt8(Double(p[i + 1]) * k.1); p[i + 2] = UInt8(Double(p[i + 2]) * k.2); i += 4 }
                }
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
    func polygon(_ pts: [(Int, Int)], fill: RGB) {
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
        for i in 0..<pts.count { let a = pts[i], b = pts[(i + 1) % pts.count]; line(a.0, a.1, b.0, b.1, fill) }
    }
}
