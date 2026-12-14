import Foundation

let COLS = 35
let ROWS = 12

struct Cell: Hashable {
    var c: Int
    var r: Int
    init(_ c: Int, _ r: Int) { self.c = c; self.r = r }
    var key: Int { return r * 64 + c }
}

let fourWays: [(Int, Int)] = [(1, 0), (-1, 0), (0, 1), (0, -1)]

struct Lane {
    var c: Int
    var r: Int
    var side: Character     // E W N S: the edge the blank comes from
    var count: Int
}

/// Tiles: "." open ground, "~" sea, "X" the blank (where gaps come from), "#" rock, "T" pines,
/// "w" inland water, "=" bridge, "o" tar, "s" salt, "g" sea glass.
struct Island {
    var g: [[Character]]
    var lanes: [Lane]
    var paths: [[Cell]]
    var attempt: Int
    var tier: Int

    func at(_ c: Int, _ r: Int) -> Character {
        if c < 0 || r < 0 || c >= COLS || r >= ROWS { return "~" }
        return g[r][c]
    }
}

private func smooth(_ t: Double) -> Double { return t * t * (3 - 2 * t) }

/// A soft random field over the grid, from a coarse lattice of random values.
private func noiseField(_ rng: inout RNG, _ gw: Int, _ gh: Int) -> [[Double]] {
    var lat = [[Double]](repeating: [Double](repeating: 0, count: gw), count: gh)
    for j in 0..<gh { for i in 0..<gw { lat[j][i] = rng.unit() } }
    var out = [[Double]](repeating: [Double](repeating: 0, count: COLS), count: ROWS)
    for r in 0..<ROWS {
        for c in 0..<COLS {
            let fx = (Double(c) + 0.5) / Double(COLS) * Double(gw) - 0.5
            let fy = (Double(r) + 0.5) / Double(ROWS) * Double(gh) - 0.5
            let x0 = Int(floor(fx)), y0 = Int(floor(fy))
            let tx = smooth(fx - Double(x0)), ty = smooth(fy - Double(y0))
            func v(_ i: Int, _ j: Int) -> Double { return lat[min(gh - 1, max(0, j))][min(gw - 1, max(0, i))] }
            let a = v(x0, y0) * (1 - tx) + v(x0 + 1, y0) * tx
            let b = v(x0, y0 + 1) * (1 - tx) + v(x0 + 1, y0 + 1) * tx
            // stretch the contrast a little: plain interpolation is flatter than the lattice
            out[r][c] = min(1, max(0, 0.5 + (a * (1 - ty) + b * ty - 0.5) * 1.35))
        }
    }
    return out
}

private func wobble(_ rng: inout RNG, _ knots: Int, _ n: Int) -> [Int] {
    var k = [Double]()
    for _ in 0..<knots { k.append(rng.unit()) }
    var out = [Int]()
    for i in 0..<n {
        let f = (Double(i) + 0.5) / Double(n) * Double(knots) - 0.5
        let i0 = Int(floor(f))
        let t = smooth(f - Double(i0))
        let a = k[min(knots - 1, max(0, i0))], b = k[min(knots - 1, max(0, i0 + 1))]
        out.append(a * (1 - t) + b * t > 0.5 ? 1 : 0)
    }
    return out
}

/// Word -> seeded island built from barriers with gates, so lanes and chokepoints are deliberate.
func generateIsland(_ rawWord: String) -> Island {
    let word = rawWord.lowercased()
    let tier = wordTier(word)
    var attempt = 0
    while true {
        if let isl = tryIsland(word, tier, attempt) { return isl }
        attempt += 1
        if attempt > 400 { return fallbackIsland(tier) }
    }
}

private func fallbackIsland(_ tier: Int) -> Island {
    var g = [[Character]](repeating: [Character](repeating: ".", count: COLS), count: ROWS)
    for r in 0..<ROWS { g[r][COLS - 1] = "X"; g[r][COLS - 2] = "X" }
    for r in 0..<ROWS where r != 3 && r != 8 { g[r][22] = "#" }
    g[5][8] = "o"; g[5][9] = "o"; g[2][14] = "s"; g[9][14] = "g"
    let lanes = [Lane(c: COLS - 3, r: 3, side: "E", count: 10 + 4 * tier), Lane(c: COLS - 3, r: 8, side: "E", count: 10 + 4 * tier)]
    return Island(g: g, lanes: lanes, paths: [[Cell(COLS - 3, 3), Cell(17, 5)], [Cell(COLS - 3, 8), Cell(17, 6)]], attempt: -1, tier: tier)
}

private func tryIsland(_ word: String, _ tier: Int, _ attempt: Int) -> Island? {
    var rng = RNG(UInt64(fnv(word)) &+ UInt64(attempt) &* 7919)
    var g = [[Character]](repeating: [Character](repeating: ".", count: COLS), count: ROWS)
    let main: Character = rng.unit() < 0.5 ? "E" : "W"
    var sides: [Character] = [main]
    if tier >= 4 { sides.append(rng.unit() < 0.5 ? "N" : "S") }
    if tier >= 8 { sides.append(main == "E" ? "W" : "E") }
    let low = noiseField(&rng, 6, 4), mid = noiseField(&rng, 11, 6)
    for r in 0..<ROWS {
        for c in 0..<COLS {
            var nx = (Double(c) + 0.5 - Double(COLS) / 2) / (Double(COLS) / 2)
            var ny = (Double(r) + 0.5 - Double(ROWS) / 2) / (Double(ROWS) / 2)
            if (nx > 0 && sides.contains("E")) || (nx < 0 && sides.contains("W")) { nx *= 0.25 }
            if (ny > 0 && sides.contains("S")) || (ny < 0 && sides.contains("N")) { ny *= 0.25 }
            let v = nx * nx * 0.9 + ny * ny * 0.9 + (low[r][c] - 0.5) * 0.6 + (mid[r][c] - 0.5) * 0.22
            if v > 0.8 { g[r][c] = "~" }
        }
    }
    let wobR = wobble(&rng, 4, ROWS), wobC = wobble(&rng, 7, COLS)
    for r in 0..<ROWS {
        for c in 0..<COLS {
            if (sides.contains("E") && c >= COLS - 2 - wobR[r]) || (sides.contains("W") && c <= 1 + wobR[r])
                || (sides.contains("N") && r <= wobC[c]) || (sides.contains("S") && r >= ROWS - 1 - wobC[c]) { g[r][c] = "X" }
        }
    }
    func A(_ c: Int, _ r: Int) -> Character {
        if c < 0 || r < 0 || c >= COLS || r >= ROWS { return "~" }
        return g[r][c]
    }
    func free(_ c: Int, _ r: Int) -> Bool { return A(c, r) == "." }
    var reserved = Set<Cell>()
    let ngap = 1 + (tier + 1) / 3
    var usedRiver = false

    func barrier(_ vertical: Bool, _ pos: Int) {
        let n = vertical ? ROWS : COLS
        var line: [Cell] = []
        var p = pos
        for k in 0..<n {
            if k % 3 == 2 && rng.unit() < 0.6 {
                let p2 = min(pos + 2, max(pos - 2, p + (rng.unit() < 0.5 ? -1 : 1)))
                if p2 != p { line.append(vertical ? Cell(p, k) : Cell(k, p)); p = p2 }
            }
            line.append(vertical ? Cell(p, k) : Cell(k, p))
        }
        let idx = line.indices.filter { free(line[$0].c, line[$0].r) }
        if idx.count < 6 { return }
        let river = !usedRiver && rng.unit() < 0.55
        if river { usedRiver = true }
        // split the barrier into stretches, one gate in each
        var chunks: [[Int]] = []
        let q = idx.count / ngap, rem = idx.count % ngap
        var start = 0
        for i in 0..<ngap {
            let len = q + (i < rem ? 1 : 0)
            chunks.append(Array(idx[start..<(start + len)]))
            start += len
        }
        var gates = Set<Int>()
        for ch in chunks where !ch.isEmpty {
            let lo = ch.count / 4, hi = max(ch.count / 4 + 1, 3 * ch.count / 4)
            let gi = ch[rng.int(lo, hi)]
            gates.insert(gi)
            if !river && tier >= 5 && rng.unit() < 0.5 && idx.contains(gi + 1) { gates.insert(gi + 1) }
        }
        var mats: [Character] = []
        for _ in chunks { mats.append(rng.unit() < 0.6 ? "#" : "T") }
        for (ci, ch) in chunks.enumerated() {
            for i in ch {
                let cell = line[i]
                if gates.contains(i) {
                    if river { g[cell.r][cell.c] = "=" }
                    for a in -1...1 { for b in -1...1 { reserved.insert(Cell(cell.c + a, cell.r + b)) } }
                } else {
                    g[cell.r][cell.c] = river ? "w" : mats[ci]
                }
            }
        }
        if river {      // a bridge needs open ground at both ends
            for i in gates {
                let cell = line[i]
                let ends: [(Int, Int)] = vertical ? [(-1, 0), (1, 0)] : [(0, -1), (0, 1)]
                for (a, b) in ends {
                    let ch = A(cell.c + a, cell.r + b)
                    if ch == "#" || ch == "T" || ch == "w" { g[cell.r + b][cell.c + a] = "." }
                }
            }
        }
    }
    if main == "E" {
        barrier(true, Int(Double(COLS) * 0.68))
        if tier >= 2 { barrier(true, Int(Double(COLS) * 0.36)) }
    } else {
        barrier(true, Int(Double(COLS) * 0.32))
        if tier >= 2 { barrier(true, Int(Double(COLS) * 0.64)) }
    }
    if sides.contains("N") { barrier(false, Int(Double(ROWS) * 0.36)) }
    if sides.contains("S") { barrier(false, Int(Double(ROWS) * 0.62)) }

    func cells() -> [Cell] {
        var out: [Cell] = []
        for r in 0..<ROWS { for c in 0..<COLS where g[r][c] == "." && !reserved.contains(Cell(c, r)) { out.append(Cell(c, r)) } }
        return out
    }
    func coastal(_ c: Int, _ r: Int) -> Bool {
        for (a, b) in fourWays where A(c + a, r + b) == "~" { return true }
        return false
    }
    // loose rocks and copses for cover and variety
    for _ in 0..<(4 + tier / 2) {
        let cs = cells()
        if cs.isEmpty { break }
        let o = cs[rng.int(cs.count)]
        let m: Character = rng.unit() < 0.55 ? "#" : "T"
        let shape: [(Int, Int)] = [(0, 0), (1, 0), (0, 1), (1, 1), (-1, 0)]
        let n = rng.int(1, m == "#" ? 4 : 5)
        for (a, b) in shape.prefix(n) where free(o.c + a, o.r + b) && !reserved.contains(Cell(o.c + a, o.r + b)) {
            g[o.r + b][o.c + a] = m
        }
    }
    func grow(_ ch: Character, _ startCell: Cell, _ n: Int) {
        var todo = [startCell]
        var placed = 0
        while !todo.isEmpty && placed < n {
            let p = todo.remove(at: rng.int(todo.count))
            if free(p.c, p.r) && !reserved.contains(p) {
                g[p.r][p.c] = ch
                placed += 1
                todo += [Cell(p.c + 1, p.r), Cell(p.c - 1, p.r), Cell(p.c, p.r + 1), Cell(p.c, p.r - 1)]
            }
        }
    }
    let size = max(2, 6 - tier / 2)
    let inland = cells().filter { p in
        if coastal(p.c, p.r) { return false }
        for a in [-2, 0, 2] { for b in [-2, 0, 2] { let ch = A(p.c + a, p.r + b); if ch == "~" || ch == "X" { return false } } }
        return true
    }
    if !inland.isEmpty { grow("o", inland[rng.int(inland.count)], size) }
    var shore = cells().filter { coastal($0.c, $0.r) }
    if !shore.isEmpty { grow("s", shore[rng.int(shore.count)], size) }
    shore = cells().filter { coastal($0.c, $0.r) }
    if !shore.isEmpty { grow("g", shore[rng.int(shore.count)], max(2, size - 1)) }

    // check it plays: one connected island, and every lane opens onto it
    func walk(_ c: Int, _ r: Int) -> Bool { let ch = A(c, r); return ch == "." || ch == "=" }
    var ground: [Cell] = []
    for r in 0..<ROWS { for c in 0..<COLS where walk(c, r) { ground.append(Cell(c, r)) } }
    var visited = Set<Cell>()
    var best: [Cell] = []
    for p in ground where !visited.contains(p) {
        var stack = [p]
        var cur = [p]
        visited.insert(p)
        while let q = stack.popLast() {
            for (a, b) in fourWays {
                let n = Cell(q.c + a, q.r + b)
                if walk(n.c, n.r) && !visited.contains(n) { visited.insert(n); stack.append(n); cur.append(n) }
            }
        }
        if cur.count > best.count { best = cur }
    }
    let seen = Set(best)
    let spawn = best.filter { p in
        if g[p.r][p.c] != "." { return false }
        for (a, b) in fourWays where A(p.c + a, p.r + b) == "X" { return true }
        return false
    }
    if spawn.count < 4 || ground.count < 150 || Double(seen.count) < 0.88 * Double(ground.count) { return nil }
    // need some room to build, and all three resources reachable
    var haveO = false, haveS = false, haveG = false
    for p in best {
        for (a, b) in fourWays {
            let ch = A(p.c + a, p.r + b)
            if ch == "o" { haveO = true } else if ch == "s" { haveS = true } else if ch == "g" { haveG = true }
        }
    }
    if !(haveO && haveS && haveG) { return nil }

    // lanes: runs of open tiles along the blank edge
    var runs: [[Cell]] = []
    var left = Set(spawn)
    let order = spawn.sorted { ($0.c, $0.r) < ($1.c, $1.r) }
    for s in order where left.contains(s) {
        left.remove(s)
        var stack = [s]
        var run = [s]
        while let q = stack.popLast() {
            for a in -1...1 { for b in -1...1 {
                let n = Cell(q.c + a, q.r + b)
                if left.contains(n) { left.remove(n); stack.append(n); run.append(n) }
            } }
        }
        runs.append(run.sorted { ($0.c, $0.r) < ($1.c, $1.r) })
    }
    func sortRuns() { runs = runs.enumerated().sorted { $0.element.count != $1.element.count ? $0.element.count > $1.element.count : $0.offset < $1.offset }.map { $0.element } }
    sortRuns()
    let want = (tier + 1) / 2
    while runs.count < want && runs[0].count >= 6 {
        let big = runs.removeFirst()
        runs.append(Array(big[0..<(big.count / 2 - 1)]))
        runs.append(Array(big[(big.count / 2 + 1)...]))
        sortRuns()
    }
    let nl = min(runs.count, want)
    let total = 14 + 5 * tier
    var totLen = 0
    for run in runs.prefix(nl) { totLen += run.count }
    var sx = 0.0, sy = 0.0
    for p in best { sx += Double(p.c); sy += Double(p.r) }
    let cx = sx / Double(best.count), cy = sy / Double(best.count)
    var target = best[0]
    var bd = Double.infinity
    for p in best.sorted(by: { ($0.r, $0.c) < ($1.r, $1.c) }) {
        let d = (Double(p.c) - cx) * (Double(p.c) - cx) + (Double(p.r) - cy) * (Double(p.r) - cy)
        if d < bd { bd = d; target = p }
    }
    var par: [Cell: Cell] = [:]
    var known: Set<Cell> = [target]
    var queue = [target]
    var head = 0
    while head < queue.count {
        let cur = queue[head]; head += 1
        for (a, b) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let n = Cell(cur.c + a, cur.r + b)
            if walk(n.c, n.r) && !known.contains(n) { known.insert(n); par[n] = cur; queue.append(n) }
        }
    }
    var lanes: [Lane] = []
    var paths: [[Cell]] = []
    for run in runs.prefix(nl) {
        if run.isEmpty { return nil }
        let m = run[run.count / 2]
        var side = sides[0]
        var sd = Int.max
        for s in sides {
            let d: Int
            switch s { case "E": d = COLS - 1 - m.c; case "W": d = m.c; case "N": d = m.r; default: d = ROWS - 1 - m.r }
            if d < sd { sd = d; side = s }
        }
        let share = (Double(total) * Double(run.count) / Double(totLen)).rounded(.toNearestOrEven)
        lanes.append(Lane(c: m.c, r: m.r, side: side, count: max(3, Int(share))))
        var path: [Cell] = []
        var cur: Cell? = m
        while let c0 = cur, known.contains(c0) { path.append(c0); cur = par[c0] }
        paths.append(path)
    }
    if lanes.count < want { return nil }
    for p in paths where p.count < 6 { return nil }
    return Island(g: g, lanes: lanes, paths: paths, attempt: attempt, tier: tier)
}
