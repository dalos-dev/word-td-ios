// Entry point of the host-side test binary `core_test`: dispatches the command named on the command line.

import Foundation
let args = CommandLine.arguments
if args.contains("test") { runTests() }
if args.contains("stress") { stress() }
if let i = args.firstIndex(of: "bench"), args.count > i + 1 { bench(args[i + 1]); exit(0) }
if args.contains("bots") { playtests() }
if args.contains("analyze") { analyze() }
if let i = args.firstIndex(of: "erasures"), args.count > i + 1 { erasureSheet(args[i + 1]) }
if let i = args.firstIndex(of: "trace"), args.count > i + 1 { if args.count > i + 2, let v = Double(args[i + 2]) { HP_G = v }; trace(args[i + 1]) }
if let i = args.firstIndex(of: "fuzz"), args.count > i + 1 { fuzz(Int(args[i + 1]) ?? 1000) }
if let i = args.firstIndex(of: "ui"), args.count > i + 2 { uiRun(args[i + 1], word: args[i + 2]) }
if let i = args.firstIndex(of: "tour"), args.count > i + 1 { tour(Array(args[(i + 1)...])) }
if let i = args.firstIndex(of: "balance") {
    let rest = Array(args[(i + 1)...])
    if rest.count > 1, let v = Double(rest[1]) { ERASURE_HP = v }
    if rest.count > 2, let v = Double(rest[2]) { HP_T = v }
    if rest.count > 3, let v = Double(rest[3]) { HP_G = v }
    if rest.count > 4, let v = Double(rest[4]) { ATK_G = v }
    if rest.count > 5, let v = Double(rest[5]) { HP_GT = v }
    print("GAP_HP", ERASURE_HP, "HP_T", HP_T, "HP_G", HP_G, "ATK_G", ATK_G, "HP_GT", HP_GT)
    balance(rest)
}
if let i = args.firstIndex(of: "art"), args.count > i + 1 {
    // a sheet of stones to look at: every kind, every power, then some stacks and combos
    let cols = 13, cw = LANDMARK_W + 2, ch = LANDMARK_H + 2
    var cells: [(Character, [Power], [Synergy])] = []
    for k in "HBWNSKTRDX" { cells.append((k, [], [])) }
    while cells.count % cols != 0 { cells.append(("-", [], [])) }
    for p in Power.allCases { cells.append(("W", [p], [])) }
    let stacks: [[Power]] = [[.burn, .poison], [.slow, .pierce], [.armour, .thorns], [.light, .far], [.healer, .regen], [.chain, .volley], [.burn, .blast, .haste], [.grow, .regen, .inspire], [.rage, .reap, .leech], [.tool, .wealth, .light], [.burn, .poison, .slow, .pierce, .far], [.thorns, .armour, .lure, .regen, .grow, .inspire], Power.allCases]
    for (n, st) in stacks.enumerated() { cells.append((Array("HBWKSRTDWNHBK")[n], st, Synergy.allCases.filter { st.contains($0.pair.0) && st.contains($0.pair.1) })) }
    let rows = (cells.count + cols - 1) / cols
    let sheet = Canvas(cols * cw, rows * ch, fill: RGB(0x878f60))
    for (n, c) in cells.enumerated() where c.0 != "-" {
        let art = renderLandmark(kind: c.0, powers: c.1, combos: c.2, bearing: n % 11 == 5, letter: Array("abcdefghijklmnopqrstuvwxyz")[n % 26])
        let ox = (n % cols) * cw + 1, oy = (n / cols) * ch + 1
        for y in 0..<art.h { for x in 0..<art.w where art.px[(y * art.w + x) * 4 + 3] > 0 { sheet.set(ox + x, oy + y, art.get(x, y)) } }
    }
    FileManager.default.createFile(atPath: args[i + 1], contents: Data(sheet.px))
    print("sheet", sheet.w, sheet.h)
}
if args.contains("equiv_strand") { equivArchipelago() }
if args.contains("equiv_words") { equivWords() }
if let i = args.firstIndex(of: "shots"), args.count > i + 1 { uiShots(args[i + 1], safe: args.count > i + 2 ? Double(args[i + 2]) ?? 38 : 38); exit(0) }
if let i = args.firstIndex(of: "equiv_pictures") { equivPictures(Array(args[(i + 1)...])) }
if args.contains("equiv_engine") { equivEngine() }
if args.contains("equiv_night") { equivNight() }
