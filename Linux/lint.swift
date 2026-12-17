// Layout lint used by the fuzz: finds drawing commands that overlap when they should not.

import Foundation

/// Looks at a frame's drawing list the way an eye would: text that collides with other text, and text that a later
/// opaque box cuts through. A box that hides text completely is fine (a panel opened over it); a box that covers
/// part of it is a layout collision.
struct LayoutLint {
    struct Box { var x: Double, y: Double, w: Double, h: Double, s: String }
    static func textBox(_ c: Cmd) -> Box {
        // an estimate of the inked area: the platform shrinks text to its box, so never wider than the box
        let est = min(c.w, Double(c.s.count) * c.size * (c.weight >= 800 ? 0.60 : 0.54))
        let x = c.align == 0 ? c.x : c.align == 1 ? c.x + (c.w - est) / 2 : c.x + c.w - est
        let h = c.size * 1.1
        return Box(x: x, y: c.y + (c.h - h) / 2, w: est, h: h, s: c.s)
    }
    static func overlap(_ a: Box, _ bx: Double, _ by: Double, _ bw: Double, _ bh: Double) -> Double {
        let w = min(a.x + a.w, bx + bw) - max(a.x, bx), h = min(a.y + a.h, by + bh) - max(a.y, by)
        return w > 0 && h > 0 ? w * h : 0
    }
    /// Problems in one frame, as short descriptions.
    static func check(_ cmds: [Cmd]) -> [String] {
        var seen: [Box] = []
        var out: [String] = []
        for c in cmds {
            switch c.k {
            case .rect:
                if c.alpha < 0.5 { continue }
                if c.w >= 800 && c.h >= 380 { seen = []; continue }              // a full-screen dim: what is under it is meant to be
                if c.alpha < 0.85 { continue }
                var keep: [Box] = []
                for t in seen {
                    let a = overlap(t, c.x, c.y, c.w, c.h), full = t.w * t.h
                    if a <= 0.5 { keep.append(t) }
                    else if a < full * 0.9 && a > 6 { out.append("box \(Int(c.w))x\(Int(c.h)) colour \(String(c.color, radix: 16)) cuts through '\(t.s)'") }
                }
                seen = keep
            case .text:
                // letters on stones and rack tiles, and the small labels on the map, sit on things by design
                if c.s.count <= 1 || c.size < 10 || c.s.isEmpty || c.alpha < 0.5 { continue }
                let b = textBox(c)
                for t in seen where overlap(t, b.x, b.y, b.w, b.h) > 8 { out.append("'\(b.s)' collides with '\(t.s)'") }
                seen.append(b)
            default: break
            }
        }
        return out
    }
}
