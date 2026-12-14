#!/bin/sh
# Equivalence check for the three duplicated blocks of Core/UI.swift that were merged into one function each:
#   landmarkNear     was two copies of the nearest-landmark search in tapMap (by night, and by day with nothing held)
#   tileSlot(start:) was the nearest-rack-place loop written out in dropTile and again in tileSlot
#   landmarkPicture  was the "key, and paint it if new" pair in drawStoneAt and in drawCard
# The plain version is the code as it stood before the merge: Core/UI.swift of commit $OLD, taken from git, never
# retyped. Both trees are copied to a scratch directory and given log lines (and nothing else): the old tree after each
# original copy, this tree inside each merged function. A line holds the inputs of one call and its result. Each tree
# then plays everything the identity check plays (tools/golden.sh, all 26 lines), and the two logs are compared call
# by call. Then three controls: each merged function in turn is given a deliberate fault (switched on by an environment
# variable that only the scratch copy reads), and its lines must then differ.
# The identity check's own taps seldom land beside a landmark, so the search is also asked about every third point of
# the map, by day and by night, in a state staged by Linux/shots.swift (the same sweep in both trees).
#   tools/equiv_ui.sh            10 to 20 minutes on this box: two -O builds, five runs of the identity check, three of `shots`
# Prints, for each of the three:  <name>: cases N, different D     D must be 0, and N must not be 0.
# Nothing in the working tree is edited. The patches assert that each anchor occurs exactly once, so a source that
# has drifted stops the script instead of logging the wrong thing.
set -e
cd "$(dirname "$0")/.."
OLD=${OLD:-102c672}        # the commit before the merge
S=${SCRATCH:-$(mktemp -d)}
mkdir -p "$S/old" "$S/new"
git archive "$OLD" | tar -x -C "$S/old"
git ls-files -z | tar -c --null -T - | tar -x -C "$S/new"          # this tree as it stands, uncommitted edits included

cat > "$S/log.swift" <<'EOF'
import Foundation
// Scratch only (written by tools/equiv_ui.sh): one line per call of a function under comparison.
let equivUIFile: UnsafeMutablePointer<FILE>? = ProcessInfo.processInfo.environment["EQUIV_UI_LOG"].flatMap { fopen($0, "a") }
let equivUIControl = ProcessInfo.processInfo.environment["EQUIV_UI_CONTROL"] ?? ""
func equivUILine(_ s: String) { if let f = equivUIFile { fputs(s + "\n", f); fflush(f) } }
func equivNear(_ x: Double, _ y: Double, _ stones: [Stone], _ got: Cell?) {
    equivUILine("near x=\(x.bitPattern) y=\(y.bitPattern) at=\(stones.map { "\($0.c),\($0.r)" }.joined(separator: ";")) -> \(got.map { "\($0.c),\($0.r)" } ?? "none")")
}
func equivSlot(_ x: Double, _ start: Int, _ n: Int, _ got: Int) { equivUILine("slot x=\(x.bitPattern) start=\(start) n=\(n) -> \(got)") }
func equivPic(_ key: String, _ s: Stone, _ bearing: Bool, _ was: Bool, _ image: (canvas: Canvas, version: Int)?) {
    var h: UInt64 = 0xcbf29ce484222325
    if let i = image { for b in i.canvas.px { h = (h ^ UInt64(b)) &* 0x100000001b3 } }
    equivUILine("pic \(s.word) kind=\(s.kind) powers=\(s.powers.map { "\($0.rawValue)" }.joined(separator: ".")) kin=\(s.kin) bearing=\(bearing) -> key=\(key) painted=\(!was) pixels=\(h) version=\(image?.version ?? -1)")
}
/// Taps every third point of the map (keys that lie over it are left alone), so the search is asked about points at
/// every distance from the landmarks standing there.
func equivUISweep(_ a: App) {
    var y = MAP_Y
    while y < MAP_Y + Double(ROWS * TILE) {
        var x = Double(MAP_X0)
        while x < Double(MAP_X0 + COLS * TILE) {
            if !a.hitBoxes.contains(where: { !$0.label.isEmpty && x >= $0.x && y >= $0.y && x < $0.x + $0.w && y < $0.y + $0.h }) { a.tap(x, y); a.build() }
            x += 3
        }
        y += 3
    }
}
EOF
cp "$S/log.swift" "$S/old/Linux/equiv_ui_log.swift"; cp "$S/log.swift" "$S/new/Linux/equiv_ui_log.swift"

python3 - "$S" <<'EOF'
import sys
S = sys.argv[1]
def patch(path, edits):
    s = open(path, encoding='utf-8').read()
    for old, new in edits:
        assert s.count(old) == 1, ('anchor must occur exactly once', path, old[:60], s.count(old))
        s = s.replace(old, new)
    open(path, 'w', encoding='utf-8').write(s)
D = '(Double(st.c) + 0.5 - fx0) * (Double(st.c) + 0.5 - fx0) + (Double(st.r) + 0.4 - fy0) * (Double(st.r) + 0.4 - fy0)'
SLOT = 'for k in 0..<n { let f = rackFrame(k, n); let d = abs(f.x + f.w / 2 - x); if d < bd { bd = d; j = k } }\n'
RENDER = 'if images[key] == nil { images[key] = (renderStone(kind: s.kind, powers: s.powers, combos: %s, bearing: %s, kin: s.kin, letter: s.initial), 1) }\n'
# the old tree: a log line after each of the six original copies
patch(S + '/old/Core/UI.swift', [
    ('                        if d < nd { nd = d; pick = st.cell }\n                    }\n',
     '                        if d < nd { nd = d; pick = st.cell }\n                    }\n                    equivNear(x, y, g.stones, pick)\n'),
    ('                if d < nd { nd = d; near = st }\n            }\n',
     '                if d < nd { nd = d; near = st }\n            }\n            equivNear(x, y, g.stones, near?.cell)\n'),
    ('        var j = i, bd = Double.infinity\n        ' + SLOT, '        var j = i, bd = Double.infinity\n        ' + SLOT + '        equivSlot(x, i, n, j)\n'),
    ('        var j = 0, bd = Double.infinity\n        ' + SLOT, '        var j = 0, bd = Double.infinity\n        ' + SLOT + '        equivSlot(x, 0, n, j)\n'),
    ('combos: combos, bearing: bearing, kin: s.kin, letter: s.initial)\n        ' + RENDER % ('combos', 'bearing'),
     'combos: combos, bearing: bearing, kin: s.kin, letter: s.initial)\n        let equivWas = images[key] != nil\n        ' + RENDER % ('combos', 'bearing')
     + '        equivPic(key, s, bearing, equivWas, images[key])\n'),
    ('combos: s.combos, bearing: false, kin: s.kin, letter: s.initial)\n            ' + RENDER % ('s.combos', 'false'),
     'combos: s.combos, bearing: false, kin: s.kin, letter: s.initial)\n            let equivWas = images[key] != nil\n            ' + RENDER % ('s.combos', 'false')
     + '            equivPic(key, s, false, equivWas, images[key])\n'),
])
# both trees: a sweep of taps over the map in two of the states Linux/shots.swift stages: by day with three landmarks
# standing and nothing held (the second original copy), and by night (the first)
for t in ('old', 'new'):
    patch(S + '/' + t + '/Linux/shots.swift', [
        ('    g.res = ["tar": 64, "salt": 128, "glass": 250]; a.build(); shots.snap(a, "stores-rich")\n',
         '    equivUISweep(a)\n    g.res = ["tar": 64, "salt": 128, "glass": 250]; a.build(); shots.snap(a, "stores-rich")\n'),
        ('    shots.snap(a, "night")\n', '    shots.snap(a, "night")\n    equivUISweep(a)\n'),
    ])
# this tree: the same log line inside each merged function, and the control's deliberate faults (off unless
# EQUIV_UI_CONTROL names one): a search that finds nothing, the mirrored place on the rack, the other picture
patch(S + '/new/Core/UI.swift', [
    ('        var nd = 0.85 * 0.85\n', '        var nd = equivUIControl == "near" ? 0 : 0.85 * 0.85\n'),
    ('            if d < nd { nd = d; near = st }\n        }\n        return near\n',
     '            if d < nd { nd = d; near = st }\n        }\n        equivNear(x, y, g.stones, near?.cell)\n        return near\n'),
    ('        var j = start, bd = Double.infinity\n        ' + SLOT + '        return j\n',
     '        var j = start, bd = Double.infinity\n        ' + SLOT + '        if equivUIControl == "slot" { j = n - 1 - j }\n        equivSlot(x, start, n, j)\n        return j\n'),
    ('    private func landmarkPicture(_ s: Stone, bearing: Bool) -> String {\n        let combos = s.combos\n',
     '    private func landmarkPicture(_ s: Stone, bearing given: Bool) -> String {\n        let bearing = equivUIControl == "pic" ? !given : given\n        let combos = s.combos\n'),
    ('combos: combos, bearing: bearing, kin: s.kin, letter: s.initial)\n        ' + RENDER % ('combos', 'bearing') + '        return key\n',
     'combos: combos, bearing: bearing, kin: s.kin, letter: s.initial)\n        let equivWas = images[key] != nil\n        ' + RENDER % ('combos', 'bearing')
     + '        equivPic(key, s, given, equivWas, images[key])\n        return key\n'),
])
EOF

for t in old new; do ( cd "$S/$t" && tools/build-linux.sh build/core_test > build.log 2>&1 ) || { echo "the $t tree did not build: $S/$t/build.log"; exit 1; }; done
export SWIFT_DETERMINISTIC_HASHING=1
for t in old new; do
  ( cd "$S/$t" && EQUIV_UI_LOG="$S/$t.log" tools/golden.sh check ) > "$S/$t.identity" 2>&1 || true
  echo "identity check, $t tree with its log lines: $(tail -1 "$S/$t.identity")"
  ( cd "$S/$t" && EQUIV_UI_LOG="$S/sweep-$t.log" build/core_test shots "$S/shots-$t" 38 ) > /dev/null 2>&1 || true
done
( cd "$S/new" && EQUIV_UI_CONTROL=near EQUIV_UI_LOG="$S/sweep-control.log" build/core_test shots "$S/shots-control" 38 ) > /dev/null 2>&1 || true
# the controls, one fault at a time. A faulty game need not finish and need not print IDENTICAL, so nothing is asked of
# these runs but their logs.
for k in near slot pic; do
  ( cd "$S/new" && EQUIV_UI_CONTROL=$k EQUIV_UI_LOG="$S/control-$k.log" timeout 1500 tools/golden.sh show > /dev/null 2>&1 ) || true
done

# Call by call: the k-th line of a kind in one log against the k-th line of that kind in the other. A call that only
# one log has counts as different.
python3 - "$S" <<'EOF'
import sys
S = sys.argv[1]
read = lambda n: open('%s/%s.log' % (S, n), encoding='utf-8').read().split('\n')[:-1]
names = {'near': 'landmarkNear', 'slot': 'tileSlot', 'pic': 'landmarkPicture'}
def differ(a, b, k):
    x, y = [l for l in a if l.startswith(k + ' ')], [l for l in b if l.startswith(k + ' ')]
    return max(len(x), len(y)), sum(1 for p, q in zip(x, y) if p != q) + abs(len(x) - len(y))
old, new = read('old'), read('new')
ok = all('IDENTICAL' in open('%s/%s.identity' % (S, t)).read() for t in ('old', 'new'))
for k in names:
    n, d = differ(old, new, k)
    print('%s: cases %d, different %d' % (names[k], n, d)); ok = ok and n > 0 and d == 0
print('the two logs as whole files (so the order of calls as well): %s' % ('identical' if old == new else 'DIFFERENT'))
found = lambda log: sum(1 for l in log if l.startswith('near ') and not l.endswith('-> none'))
print('  of the landmarkNear cases, %d found a landmark; the rest found none in reach' % found(old))
so, sn = read('sweep-old'), read('sweep-new')
n, d = differ(so, sn, 'near')
print('tap sweep over two staged states, landmarkNear: cases %d (%d found a landmark), different %d' % (n, found(so), d))
ok = ok and n > 0 and d == 0 and found(so) > 0 and so == sn
print('control, the sweep with the fault in landmarkNear: different %d (must not be 0)' % differ(so, read('sweep-control'), 'near')[1])
ok = ok and differ(so, read('sweep-control'), 'near')[1] > 0
for k in names:
    n, d = differ(old, read('control-' + k), k)
    print('control, %s with a deliberate fault: different %d (must not be 0)' % (names[k], d)); ok = ok and d > 0
print('EQUIVALENT' if ok and old == new else 'NOT SHOWN EQUIVALENT')
sys.exit(0 if ok and old == new else 1)
EOF
[ -n "$SCRATCH" ] || rm -rf "$S"
