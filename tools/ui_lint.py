#!/usr/bin/env python3
"""Checks frame dumps (core_test ui / core_test shots) the way a designer's ruler would.
  text that is wider than its box (the platform would shrink it, so sizes stop matching)
  touch targets smaller than 44 points (only dumps from `core_test shots` carry targets)
  pure black, and how many type sizes and corner radii are in use
Usage: tools/ui_lint.py <dir> [name-fragment...]"""
import sys, json, glob, os, collections
from PIL import ImageFont
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Resources', 'Fonts')
faces = {(0, 0): 'AtkinsonHyperlegible-Regular', (0, 1): 'AtkinsonHyperlegible-Bold', (1, 0): 'Besley-Medium', (1, 1): 'Besley-ExtraBold'}
cache = {}
def width(c):
    key = (c['f'], 1 if c['wt'] >= 700 else 0, round(c['z'] * 4))
    if key not in cache: cache[key] = ImageFont.truetype(os.path.join(root, faces[key[:2]] + '.ttf'), 64)
    return cache[key].getlength(c['s']) * c['z'] / 64
d = sys.argv[1]; only = sys.argv[2:]
sizes = collections.Counter(); radii = collections.Counter(); bad = 0
for f in sorted(glob.glob(d + '/*.json')):
    if f.endswith('save.json') or (only and not any(o in f for o in only)): continue
    fr = json.load(open(f)); name = os.path.basename(f)[:-5]; out = []
    for c in fr['cmds']:
        if c['k'] == 2 and c['s']:
            sizes[round(c['z'], 1)] += 1
            w = width(c)
            if w > c['w'] + 0.75: out.append("  shrinks  %5.1f > %5.1f  size %-4g '%s'" % (w, c['w'], c['z'], c['s'][:60]))
        if c['k'] in (0, 1):
            if c['r'] > 0: radii[round(c['r'], 1)] += 1
            if c['c'] == 0 and c['a'] > 0: out.append("  pure black %s at %d,%d" % ('rect' if c['k'] == 0 else 'stroke', c['x'], c['y']))
    for h in fr.get('hits', []):
        if (h['w'] < 43.5 or h['h'] < 43.5) and h['w'] < 800: out.append("  small target %3.0f x %3.0f  '%s'" % (h['w'], h['h'], h['l'] or '(unnamed)'))
    for l in fr.get('lint', []): out.append("  collision: " + l)
    if out: bad += len(out); print(name); print('\n'.join(sorted(set(out))))
print('type sizes:', ' '.join('%g(%d)' % kv for kv in sorted(sizes.items())))
print('corner radii:', ' '.join('%g(%d)' % kv for kv in sorted(radii.items())))
print('findings:', bad)
