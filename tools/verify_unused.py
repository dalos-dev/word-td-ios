#!/usr/bin/env python3
"""Proof that the dead-code candidates in docs/QUALITY_AUDIT.md really are dead. It never edits the working tree.

    tools/verify_unused.py            each candidate alone, then all together
    tools/verify_unused.py together   only the all-together run (about 3 minutes)

Each candidate is a set of exact text replacements. Every replacement asserts how many times its text occurs, so a
drifted source fails loudly instead of deleting the wrong thing. For each candidate the script copies the sources to a
scratch directory, applies only that candidate and type-checks both targets (the Linux harness and the phone build):
"compiles" means nothing else refers to the deleted thing. Then it applies all candidates to one scratch copy, builds
it with -O and runs tools/golden.sh check against the committed manifest: IDENTICAL means that deleting all of them
together changes nothing the identity check observes. Output: one line per candidate, then the totals and the metrics that the deletions move."""
import os, re, shutil, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOST = os.environ.get('SWIFT_HOST', '/home/claude/ios/tc/linux/host')
TC = os.environ.get('TC', '/home/claude/ios/tc/linux/iphone')
SDK = os.environ.get('SDK', '/home/claude/ios/sdk/iPhoneOS16.5.sdk')
G, U, M, S, W, T, MAIN = 'Core/Game.swift', 'Core/UI.swift', 'Core/MapArt.swift', 'Core/StoneArt.swift', 'Core/Words.swift', 'Linux/tests.swift', 'Linux/main.swift'
PAL_UNUSED = 'seaL seaD grA grB rkHi rkL rkM rkD rkDD pineL pineM pineD waterL irL irD tar tarL salt saltD saltL'.split()

# (id, what, [(file, old text or regex, new text, expected count, is regex)])
ITEMS = [
    ('HP_N', 'global tuning variable never read', [(G, ', HP_N = 0.65', '', 1, False)]),
    ('ATK_DIV', 'global never read', [(G, 'var ATK_DIV = 6\n', '', 1, False)]),
    ('firstLoadAt', 'method never called', [(G, '    func firstLoadAt(_ c: Cell) -> [String: Int] { return firstLoad[c] ?? [:] }\n', '', 1, False)]),
    ('swapCost', 'constant never read', [(G, '    let swapCost = 2\n', '', 1, False)]),
    ('bossKills', 'counter written, never read', [(G, '    var bossKills = 0\n', '', 1, False), (G, 'bossKills += 1; ', '', 1, False)]),
    ('report.grew', 'counter written, never read', [(G, '    var grew = 0\n', '', 1, False), (G, '; report.grew += 1 }', ' }', 2, False)]),
    ('fighters', 'local kept alive by `_ = fighters`, never read', [
        (G, '        var fighters = false; _ = fighters\n', '', 1, False),
        (G, '; fighters = stones.contains { $0.kind != "N" } }', ' }', 2, False)]),
    ('_ = k', 'silencer for a name the where clause already uses', [(G, '{ _ = k; return nil }', '{ return nil }', 1, False)]),
    ('place/got', 'result of a pure call discarded through `_ = got`', [
        (G, r'        if s\.yields > 0 && !free \{\n            let got = gather\(c: s\.c, r: s\.r, reach: s\.reach, cap: s\.yields\)\n            _ = got\n        \}\n', '', 1, True)]),
    ('drawPlay/got', 'unused result of a pure call (the one compiler warning in UI.swift)', [
        (U, '                let got = g.gather(c: s.c, r: s.r, reach: max(s.reach, 1), cap: 1)\n', '', 1, False)]),
    ('endRun', 'private method never called', [(U, '    private func endRun() { runSnap = nil; save() }\n', '', 1, False)]),
    ('lastIsland', 'property written, never read', [
        (U, '    private var lastIsland = ""\n', '', 1, False), (U, '; lastIsland = g.word\n', '\n', 1, False), (U, '        lastIsland = g.word\n', '', 1, False)]),
    ('storesRect(g)', 'parameter never read', [(U, 'storesRect(_ g: Game)', 'storesRect()', 1, False), (U, 'storesRect(g)', 'storesRect()', 2, False)]),
    ('renderStone(kindColour:)', 'parameter never read; its lookup table in the harness goes with it', [
        (S, 'kindColour: UInt32, ', '', 1, False), (U, r'kindColour: [^,\n]+, ', '', 3, True), (T, r'kindColour: [^,\n]+, ', '', 3, True),
        (MAIN, r'kindColour: [^,\n]+, ', '', 1, True), (MAIN, r'    let kc: \[Character: UInt32\] = \[[^\n]*\]\n', '', 1, True)]),
    ('renderStone/box', 'nested function never called', [(S, r'    func box\([^\n]*\n', '', 1, True)]),
    ('_ = lite', 'local kept alive by `_ = lite`, never read', [(S, ', lite = hi\n', '\n', 1, False), (S, '    _ = lite\n', '', 1, False)]),
    ('renderIsland/land', 'nested function never called', [(M, r'    func land\([^\n]*\n', '', 1, True)]),
    ('renderIsland(night:)', 'parameter that is always false: the night palette is unreachable', [
        (M, ', night: Bool = false', '', 1, False), (M, r'    // by night[^\n]*\n    if night \{[^\n]*\}\n', '', 1, True),
        (M, 'paperC = night ? RGB(0xb9c6cc) : Pal.paper, paperFar = night ? RGB(0xa9b8c0) : RGB(0xe2dac4), ghostC = night ? RGB(0xa3b2ba) : Pal.ghost',
         'paperC = Pal.paper, paperFar = RGB(0xe2dac4), ghostC = Pal.ghost', 1, False)]),
    ('Pal colours', '%d palette entries never read' % len(PAL_UNUSED), [(M, 'PAL', '', len(PAL_UNUSED), False)]),
    ('romans', 'global never read', [(W, r'let romans = [^\n]*\n', '', 1, True)]),
    ('expertKills', 'harness counter written, never read', [(T, '; expertKills += gm.kills', '', 1, False), (T, ', expertKills = 0', '', 1, False)]),
]


def apply(root, edits):
    for f, old, new, count, is_re in edits:
        p = os.path.join(root, f); s = open(p, encoding='utf-8').read()
        if old == 'PAL':
            a = s.index('enum Pal {'); z = s.index('\n}', a); pal = s[a:z]      # only the palette is touched
            for name in PAL_UNUSED:
                pal, n = re.subn(r'\b%s = RGB\(0x[0-9a-f]{6}\)(, )?' % name, '', pal)
                assert n == 1, (name, n)
            pal = re.sub(r', *\n', '\n', pal)                # an entry removed from the end of its line
            pal = re.sub(r' *static let *\n', '', pal)       # a line with nothing left on it
            s = s[:a] + pal + s[z:]
        elif is_re:
            s, n = re.subn(old, new, s); assert n == count, (f, old, n)
        else:
            assert s.count(old) == count, (f, old, s.count(old)); s = s.replace(old, new)
        open(p, 'w', encoding='utf-8').write(s)


def scratch():
    d = tempfile.mkdtemp(prefix='verify-unused-')
    for sub in ('Core', 'Linux', 'iOS', 'tools', 'golden', 'Resources'): shutil.copytree(os.path.join(ROOT, sub), os.path.join(d, sub))
    return d


def swift_files(d, *subs):
    return sorted(os.path.join(sub, f) for sub in subs for f in os.listdir(os.path.join(d, sub)) if f.endswith('.swift'))


def typecheck(d):
    """(ok, warnings from our sources) for the Linux harness and the phone target"""
    a = subprocess.run([HOST + '/bin/swiftc', '-typecheck'] + swift_files(d, 'Core', 'Linux'), cwd=d, capture_output=True, text=True)
    b = subprocess.run([TC + '/bin/swiftc', '-typecheck', '-target', 'arm64-apple-ios15.0', '-sdk', SDK, '-resource-dir', TC + '/lib/swift', '-module-name', 'UnsaidShore']
                       + swift_files(d, 'Core') + ['iOS/main.swift'], cwd=d, capture_output=True, text=True)
    return a.returncode == 0 and b.returncode == 0, a.stderr.count(' warning: '), (a.stderr + b.stderr)


def main():
    ok_count = 0
    if 'together' not in sys.argv:
        for name, what, edits in ITEMS:
            d = scratch()
            try:
                apply(d, edits); ok, warns, err = typecheck(d)
            finally: shutil.rmtree(d)
            ok_count += ok
            print('%-26s %s  (%s)' % (name, 'compiles without it, both targets' if ok else 'FAILS TO COMPILE', what), flush=True)
            if not ok: print('\n'.join(l for l in err.split('\n') if ' error: ' in l)[:600])
        print('candidates %d, compile without it %d, fail %d' % (len(ITEMS), ok_count, len(ITEMS) - ok_count))
    d = scratch()
    try:
        _, before, _ = typecheck(d)
        for name, what, edits in ITEMS: apply(d, edits)
        ok, after, err = typecheck(d)
        print('all %d together: %s; compiler warnings from our sources %d -> %d' % (len(ITEMS), 'compiles, both targets' if ok else 'FAILS TO COMPILE', before, after), flush=True)
        if ok:
            os.makedirs(os.path.join(d, 'build'))
            subprocess.run([HOST + '/bin/swiftc', '-O'] + swift_files(d, 'Core', 'Linux') + ['-o', 'build/core_test'], cwd=d, capture_output=True, check=True)
            r = subprocess.run(['sh', 'tools/golden.sh', 'check'], cwd=d, capture_output=True, text=True)
            print('all %d together, identity check against the committed manifest: %s' % (len(ITEMS), r.stdout.strip().split('\n')[-1]))
            lines = lambda root: sum(open(os.path.join(root, f), encoding='utf-8').read().count('\n') for f in swift_files(root, 'Core', 'Linux', 'iOS'))
            print('source lines %d -> %d' % (lines(ROOT), lines(d)))
            met = lambda root: subprocess.run([sys.executable, 'tools/metrics.py'], cwd=root, capture_output=True, text=True).stdout.split('\n')
            print('metrics that move (tools/metrics.py, before -> after):')
            for x, y in zip(met(ROOT), met(d)):
                if x != y: print('  %-34s %s -> %s' % (x.split('#')[0].rsplit(None, 1)[0], x.split('#')[0].split()[-1], y.split('#')[0].split()[-1]))
            sys.exit(0 if r.returncode == 0 else 1)
        print('\n'.join(l for l in err.split('\n') if ' error: ' in l)[:1200]); sys.exit(1)
    finally: shutil.rmtree(d)


main()
