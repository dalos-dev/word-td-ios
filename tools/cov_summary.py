#!/usr/bin/env python3
"""Summarise an llvm-cov export of the identity check. Usage: cov_summary.py export.json swift-demangle export-hashed.json [detail]
Prints one `coverage-...` line per metric (same shape as tools/metrics.sh), then the functions the identity check never
runs. A "region" is llvm-cov's unit: a stretch of code with one execution count (a branch arm, a closure body, ...).
Regions are used instead of lines because this code base puts many statements on one line."""
import json, os, subprocess, sys
exp, demangle = sys.argv[1], sys.argv[2]
detail = len(sys.argv) > 4 and sys.argv[4] == 'detail'
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + '/'
data = json.load(open(exp))['data'][0]
rel = lambda p: p[len(root):] if p.startswith(root) else p
tot = {'Core': [0, 0, 0, 0], 'Linux': [0, 0, 0, 0]}
rows = []
for f in sorted(data['files'], key=lambda f: f['filename']):
    s, name = f['summary'], rel(f['filename'])
    r, fn = s['regions'], s['functions']
    rows.append((name, r['count'], r['count'] - r['covered'], fn['count'], fn['count'] - fn['covered']))
    t = tot[name.split('/')[0]]
    t[0] += r['count']; t[1] += r['covered']; t[2] += fn['count']; t[3] += fn['covered']
for d in ('Core', 'Linux'):
    t = tot[d]
    print('coverage-regions-%s %d of %d executed (%.2f%%), %d missed' % (d, t[1], t[0], 100.0 * t[1] / t[0], t[0] - t[1]))
    print('coverage-functions-%s %d of %d executed (%.2f%%), %d missed (closures count as functions)' % (d, t[3], t[2], 100.0 * t[3] / t[2], t[2] - t[3]))
for name, rc, rm, fc, fm in rows:
    print('coverage-file %-22s regions %4d missed %3d   functions %3d missed %3d' % (name, rc, rm, fc, fm))
fns = data['functions']
names = subprocess.run([demangle, '--simplified'], input='\n'.join(f['name'] for f in fns), capture_output=True, text=True).stdout.split('\n')
named, partial = [], []
for f, n in zip(fns, names):
    path = rel(f['filenames'][0]); n = n.split(':', 1)[-1]
    regs = [r for r in f['regions'] if r[7] == 0]          # code regions only
    missed = [r for r in regs if r[4] == 0]
    if f['count'] == 0:
        if 'closure #' not in n: named.append((path, regs[0][0] if regs else 0, n))
    elif missed: partial.append((len(missed), len(regs), path, f['regions'][0][0], n, sorted(set(r[0] for r in missed))))
named.sort(); core = [x for x in named if x[0].startswith('Core/')]
print('coverage-unreached-named-functions-Core %d' % len(core))
print('coverage-unreached-named-functions-Linux %d' % (len(named) - len(core)))
# regions that run only under the unit checks or the fuzz (whose output is a few summary lines)
hashed = {}
for f in json.load(open(sys.argv[3]))['data'][0]['functions']:
    hashed[(f['filenames'][0], f['name'])] = set(tuple(r[:4]) for r in f['regions'] if r[7] == 0 and r[4] > 0)
weak, weak_total = [], 0
for f, n in zip(fns, names):
    path = rel(f['filenames'][0])
    if not path.startswith('Core/'): continue
    ran = set(tuple(r[:4]) for r in f['regions'] if r[7] == 0 and r[4] > 0)
    only = ran - hashed.get((f['filenames'][0], f['name']), set())
    weak_total += len(only)
    if only: weak.append((len(only), len(ran), path, f['regions'][0][0], n.split(':', 1)[-1], sorted(set(r[0] for r in only))))
t = tot['Core']
print('coverage-regions-Core-fully-hashed %d of %d (%.2f%%) run under a command whose whole output is hashed (ui, trace, art, erasures)' % (t[1] - weak_total, t[0], 100.0 * (t[1] - weak_total) / t[0]))
print('coverage-regions-Core-weakly-observed %d run only under the unit checks or the fuzz' % weak_total)
print('\n# Named functions in Core that the identity check never executes')
for p, l, n in core: print('%s:%d  %s' % (p, l, n))
print('\n# Functions in Core that run but have regions the identity check never executes (top 25 by missed regions)')
part = sorted([x for x in partial if x[2].startswith('Core/')], key=lambda x: (-x[0], x[2], x[3]))
for m, t, p, l, n, lines in (part if detail else part[:25]):
    print('%s:%d  %s  missed %d of %d regions%s' % (p, l, n, m, t, ('  lines ' + ','.join(map(str, lines))) if detail else ''))
print('\n# Functions in Core with regions that run only under the unit checks or the fuzz (top 25, closures excluded from the list)')
weak = sorted([w for w in weak if 'closure #' not in w[4]], key=lambda x: (-x[0], x[2], x[3]))
for m, t_, p, l, n, lines in (weak if detail else weak[:25]):
    print('%s:%d  %s  %d of %d executed regions%s' % (p, l, n, m, t_, ('  lines ' + ','.join(map(str, lines))) if detail else ''))
if detail:
    print('\n# Named functions in Linux (the harness) that the identity check never executes')
    for p, l, n in named:
        if not p.startswith('Core/'): print('%s:%d  %s' % (p, l, n))
