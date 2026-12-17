// Island generation: a word becomes a deterministic grid of tiles (land, sea, river, rock, pines, resources, the blank edge)
// with the lanes erasures arrive by. Also the `Cell` and `Island` value types.

import Foundation

let COLS = 35
let ROWS = 12

struct Cell: Hashable {
    var c: Int
    var r: Int
    init(_ c: Int, _ r: Int) { self.c = c; self.r = r }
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
    /// The tiles, one row of characters for each row of the map. `tiles` and `codes` follow every change made to it.
    var g: [[Character]] { didSet { follow() } }
    var lanes: [Lane]
    var paths: [[Cell]]
    var attempt: Int
    var tier: Int
    /// The tiles of `g` once more, row after row in one list: as they stand, and as ASCII codes (`asciiCode`: 0 for a
    /// tile that is not ASCII). A place `g` does not have (a short row) reads as sea.
    private(set) var tiles: [Character]
    private(set) var codes: [UInt8]

    init(g: [[Character]], lanes: [Lane], paths: [[Cell]], attempt: Int, tier: Int) {
        self.g = g; self.lanes = lanes; self.paths = paths; self.attempt = attempt; self.tier = tier
        tiles = []; codes = []
        follow()
    }
    /// An island from tiles already at hand as ASCII codes, row after row.
    fileprivate init(codes: [UInt8], lanes: [Lane], paths: [[Cell]], attempt: Int, tier: Int) {
        let chars = codes.map { Character(UnicodeScalar($0)) }
        var rows: [[Character]] = []
        for r in 0..<ROWS { rows.append(Array(chars[(r * COLS)..<((r + 1) * COLS)])) }
        g = rows; tiles = chars; self.codes = codes
        self.lanes = lanes; self.paths = paths; self.attempt = attempt; self.tier = tier
    }
    private mutating func follow() {
        var chars = [Character](repeating: "~", count: COLS * ROWS)
        var bytes = [UInt8](repeating: UInt8(ascii: "~"), count: COLS * ROWS)
        for r in 0..<min(ROWS, g.count) {
            let row = g[r]
            for c in 0..<min(COLS, row.count) { chars[r * COLS + c] = row[c]; bytes[r * COLS + c] = asciiCode(row[c]) }
        }
        tiles = chars; codes = bytes
    }

    func at(_ c: Int, _ r: Int) -> Character {
        if c < 0 || r < 0 || c >= COLS || r >= ROWS { return "~" }
        return tiles[r * COLS + c]
    }
}

/// The ASCII code of a character that is a single ASCII letter or sign, and 0 for every other. None of the ten tile
/// letters equals any other character (Linux/equiv/equiv_engine.swift tries every Unicode scalar), so for tiles the code
/// answers what comparing the characters answered.
func asciiCode(_ ch: Character) -> UInt8 {
    let u = ch.utf8
    if u.count == 1, let byte = u.first { return byte }      // one byte, so there is a first
    return 0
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

/// An island being drawn up: its tiles as ASCII codes row after row, the tiles kept clear around gates, and the dice.
private struct Draft {
    var g = [UInt8](repeating: UInt8(ascii: "."), count: COLS * ROWS)
    var reserved = [Bool](repeating: false, count: COLS * ROWS)
    var rng: RNG
    let tier: Int
    var usedRiver = false

    func at(_ c: Int, _ r: Int) -> UInt8 {
        if c < 0 || r < 0 || c >= COLS || r >= ROWS { return UInt8(ascii: "~") }
        return g[r * COLS + c]
    }
    func free(_ c: Int, _ r: Int) -> Bool { return at(c, r) == UInt8(ascii: ".") }
    func kept(_ c: Int, _ r: Int) -> Bool { return c >= 0 && r >= 0 && c < COLS && r < ROWS && reserved[r * COLS + c] }
    func walk(_ c: Int, _ r: Int) -> Bool { let ch = at(c, r); return ch == UInt8(ascii: ".") || ch == UInt8(ascii: "=") }
    func coastal(_ c: Int, _ r: Int) -> Bool {
        return at(c + 1, r) == UInt8(ascii: "~") || at(c - 1, r) == UInt8(ascii: "~") || at(c, r + 1) == UInt8(ascii: "~") || at(c, r - 1) == UInt8(ascii: "~")
    }
    /// Open tiles not kept clear, row after row.
    func cells() -> [Cell] {
        var out: [Cell] = []
        for r in 0..<ROWS { for c in 0..<COLS where g[r * COLS + c] == UInt8(ascii: ".") && !reserved[r * COLS + c] { out.append(Cell(c, r)) } }
        return out
    }
    /// Of those, the ones away from sea and blank: not on the coast, and no sea or blank two steps off in any direction.
    func inland() -> [Cell] {
        return cells().filter { p in
            if coastal(p.c, p.r) { return false }
            for a in [-2, 0, 2] { for b in [-2, 0, 2] { let ch = at(p.c + a, p.r + b); if ch == UInt8(ascii: "~") || ch == UInt8(ascii: "X") { return false } } }
            return true
        }
    }
    /// And the ones on the coast.
    func shore() -> [Cell] { return cells().filter { coastal($0.c, $0.r) } }

    mutating func barrier(_ vertical: Bool, _ pos: Int) {
        let nerasure = 1 + (tier + 1) / 3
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
        let q = idx.count / nerasure, rem = idx.count % nerasure
        var start = 0
        for i in 0..<nerasure {
            let len = q + (i < rem ? 1 : 0)
            chunks.append(Array(idx[start..<(start + len)]))
            start += len
        }
        var gate = [Bool](repeating: false, count: line.count + 1)
        for ch in chunks where !ch.isEmpty {
            let lo = ch.count / 4, hi = max(ch.count / 4 + 1, 3 * ch.count / 4)
            let gi = ch[rng.int(lo, hi)]
            gate[gi] = true
            if !river && tier >= 5 && rng.unit() < 0.5 && idx.contains(gi + 1) { gate[gi + 1] = true }
        }
        var mats: [UInt8] = []
        for _ in chunks { mats.append(rng.unit() < 0.6 ? UInt8(ascii: "#") : UInt8(ascii: "T")) }
        for (ci, ch) in chunks.enumerated() {
            for i in ch {
                let cell = line[i]
                if gate[i] {
                    if river { g[cell.r * COLS + cell.c] = UInt8(ascii: "=") }
                    for a in -1...1 { for b in -1...1 {
                        let c = cell.c + a, r = cell.r + b
                        if c >= 0 && r >= 0 && c < COLS && r < ROWS { reserved[r * COLS + c] = true }
                    } }
                } else {
                    g[cell.r * COLS + cell.c] = river ? UInt8(ascii: "w") : mats[ci]
                }
            }
        }
        if river {      // a bridge needs open ground at both ends
            // (the gates in any order: an end is only ever opened, and an opened end is left alone)
            for i in line.indices where gate[i] {
                let cell = line[i]
                let ends: [(Int, Int)] = vertical ? [(-1, 0), (1, 0)] : [(0, -1), (0, 1)]
                for (a, b) in ends {
                    let ch = at(cell.c + a, cell.r + b)
                    if ch == UInt8(ascii: "#") || ch == UInt8(ascii: "T") || ch == UInt8(ascii: "w") { g[(cell.r + b) * COLS + cell.c + a] = UInt8(ascii: ".") }
                }
            }
        }
    }

    /// A patch of one resource, spreading from a tile to its neighbours as the dice choose.
    mutating func grow(_ ch: UInt8, _ startCell: Cell, _ n: Int) {
        var todo = [startCell]
        var placed = 0
        while !todo.isEmpty && placed < n {
            let p = todo.remove(at: rng.int(todo.count))
            if free(p.c, p.r) && !kept(p.c, p.r) {
                g[p.r * COLS + p.c] = ch
                placed += 1
                todo += [Cell(p.c + 1, p.r), Cell(p.c - 1, p.r), Cell(p.c, p.r + 1), Cell(p.c, p.r - 1)]
            }
        }
    }
}

private func tryIsland(_ word: String, _ tier: Int, _ attempt: Int) -> Island? {
    var d = Draft(rng: RNG(UInt64(fnv(word)) &+ UInt64(attempt) &* 7919), tier: tier)
    let main: Character = d.rng.unit() < 0.5 ? "E" : "W"
    var sides: [Character] = [main]
    if tier >= 4 { sides.append(d.rng.unit() < 0.5 ? "N" : "S") }
    if tier >= 8 { sides.append(main == "E" ? "W" : "E") }
    let east = sides.contains("E"), west = sides.contains("W"), north = sides.contains("N"), south = sides.contains("S")
    let low = noiseField(&d.rng, 6, 4), mid = noiseField(&d.rng, 11, 6)
    for r in 0..<ROWS {
        for c in 0..<COLS {
            var nx = (Double(c) + 0.5 - Double(COLS) / 2) / (Double(COLS) / 2)
            var ny = (Double(r) + 0.5 - Double(ROWS) / 2) / (Double(ROWS) / 2)
            if (nx > 0 && east) || (nx < 0 && west) { nx *= 0.25 }
            if (ny > 0 && south) || (ny < 0 && north) { ny *= 0.25 }
            let v = nx * nx * 0.9 + ny * ny * 0.9 + (low[r][c] - 0.5) * 0.6 + (mid[r][c] - 0.5) * 0.22
            if v > 0.8 { d.g[r * COLS + c] = UInt8(ascii: "~") }
        }
    }
    let wobR = wobble(&d.rng, 4, ROWS), wobC = wobble(&d.rng, 7, COLS)
    for r in 0..<ROWS {
        for c in 0..<COLS {
            if (east && c >= COLS - 2 - wobR[r]) || (west && c <= 1 + wobR[r])
                || (north && r <= wobC[c]) || (south && r >= ROWS - 1 - wobC[c]) { d.g[r * COLS + c] = UInt8(ascii: "X") }
        }
    }
    if main == "E" {
        d.barrier(true, Int(Double(COLS) * 0.68))
        if tier >= 2 { d.barrier(true, Int(Double(COLS) * 0.36)) }
    } else {
        d.barrier(true, Int(Double(COLS) * 0.32))
        if tier >= 2 { d.barrier(true, Int(Double(COLS) * 0.64)) }
    }
    if north { d.barrier(false, Int(Double(ROWS) * 0.36)) }
    if south { d.barrier(false, Int(Double(ROWS) * 0.62)) }

    // loose rocks and copses for cover and variety
    for _ in 0..<(4 + tier / 2) {
        let cs = d.cells()
        if cs.isEmpty { break }
        let o = cs[d.rng.int(cs.count)]
        let rock = d.rng.unit() < 0.55
        let shape: [(Int, Int)] = [(0, 0), (1, 0), (0, 1), (1, 1), (-1, 0)]
        let n = d.rng.int(1, rock ? 4 : 5)
        for (a, b) in shape.prefix(n) where d.free(o.c + a, o.r + b) && !d.kept(o.c + a, o.r + b) {
            d.g[(o.r + b) * COLS + o.c + a] = rock ? UInt8(ascii: "#") : UInt8(ascii: "T")
        }
    }
    let size = max(2, 6 - tier / 2)
    let inland = d.inland()
    if !inland.isEmpty { let at = inland[d.rng.int(inland.count)]; d.grow(UInt8(ascii: "o"), at, size) }
    var shore = d.shore()
    if !shore.isEmpty { let at = shore[d.rng.int(shore.count)]; d.grow(UInt8(ascii: "s"), at, size) }
    shore = d.shore()
    if !shore.isEmpty { let at = shore[d.rng.int(shore.count)]; d.grow(UInt8(ascii: "g"), at, max(2, size - 1)) }

    // check it plays: one connected island, and every lane opens onto it
    let t = d       // the tiles are settled; from here they are only read
    var ground: [Cell] = []
    for r in 0..<ROWS { for c in 0..<COLS where t.walk(c, r) { ground.append(Cell(c, r)) } }
    var visited = [Bool](repeating: false, count: COLS * ROWS)
    var best: [Cell] = []
    for p in ground where !visited[p.r * COLS + p.c] {
        var stack = [p]
        var cur = [p]
        visited[p.r * COLS + p.c] = true
        while let q = stack.popLast() {
            for (a, b) in fourWays {
                let n = Cell(q.c + a, q.r + b)
                if t.walk(n.c, n.r) && !visited[n.r * COLS + n.c] { visited[n.r * COLS + n.c] = true; stack.append(n); cur.append(n) }
            }
        }
        if cur.count > best.count { best = cur }
    }
    let spawn = best.filter { p in
        if t.g[p.r * COLS + p.c] != UInt8(ascii: ".") { return false }
        return t.at(p.c + 1, p.r) == UInt8(ascii: "X") || t.at(p.c - 1, p.r) == UInt8(ascii: "X") || t.at(p.c, p.r + 1) == UInt8(ascii: "X") || t.at(p.c, p.r - 1) == UInt8(ascii: "X")
    }
    // (no tile is in `best` twice, so it counts the tiles of the largest piece)
    if spawn.count < 4 || ground.count < 150 || Double(best.count) < 0.88 * Double(ground.count) { return nil }
    // need some room to build, and all three resources reachable
    var haveO = false, haveS = false, haveG = false
    for p in best {
        for (a, b) in fourWays {
            let ch = t.at(p.c + a, p.r + b)
            if ch == UInt8(ascii: "o") { haveO = true } else if ch == UInt8(ascii: "s") { haveS = true } else if ch == UInt8(ascii: "g") { haveG = true }
        }
    }
    if !(haveO && haveS && haveG) { return nil }

    // lanes: runs of open tiles along the blank edge
    var runs: [[Cell]] = []
    var left = [Bool](repeating: false, count: COLS * ROWS)
    for p in spawn { left[p.r * COLS + p.c] = true }
    let order = spawn.sorted { ($0.c, $0.r) < ($1.c, $1.r) }
    for s in order where left[s.r * COLS + s.c] {
        left[s.r * COLS + s.c] = false
        var stack = [s]
        var run = [s]
        while let q = stack.popLast() {
            for a in -1...1 { for b in -1...1 {
                let n = Cell(q.c + a, q.r + b)
                if n.c >= 0 && n.r >= 0 && n.c < COLS && n.r < ROWS && left[n.r * COLS + n.c] { left[n.r * COLS + n.c] = false; stack.append(n); run.append(n) }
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
    // from every walkable tile, the next tile on a shortest way to the middle (-1: the middle itself, or no way)
    var par = [Int](repeating: -1, count: COLS * ROWS)
    var known = [Bool](repeating: false, count: COLS * ROWS)
    known[target.r * COLS + target.c] = true
    var queue = [target]
    var head = 0
    while head < queue.count {
        let cur = queue[head]; head += 1
        for (a, b) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let n = Cell(cur.c + a, cur.r + b)
            if t.walk(n.c, n.r) && !known[n.r * COLS + n.c] { known[n.r * COLS + n.c] = true; par[n.r * COLS + n.c] = cur.r * COLS + cur.c; queue.append(n) }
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
        var cur = m.r * COLS + m.c
        while cur >= 0 && known[cur] { path.append(Cell(cur % COLS, cur / COLS)); cur = par[cur] }
        paths.append(path)
    }
    if lanes.count < want { return nil }
    for p in paths where p.count < 6 { return nil }
    return Island(codes: t.g, lanes: lanes, paths: paths, attempt: attempt, tier: tier)
}
