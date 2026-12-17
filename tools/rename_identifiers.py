#!/usr/bin/env python3
"""Rename identifiers by word part, in code only.

Usage: tools/rename_identifiers.py OLD=NEW [OLD=NEW ...] [--keep NAME ...] -- FILE...
Each OLD is matched inside identifiers in three spellings (stone, Stone, STONE) and replaced by NEW in the same spelling.
String literals are copied untouched (save-file keys and printed text do not change), except code inside \\( ... )
interpolation. Comments are copied untouched. Identifiers listed after --keep are left alone.
"""
import re, sys

def spellings(old, new):
    return [(old.lower(), new.lower()), (old.capitalize(), new.capitalize()), (old.upper(), new.upper())]

def make(pairs, keep):
    table = [sp for o, n in pairs for sp in spellings(o, n)]
    def ident(m):
        t = m.group(0)
        if t in keep: return t
        for o, n in table: t = t.replace(o, n)
        return t
    word = re.compile(r'[A-Za-z_][A-Za-z0-9_]*')
    def code(src):
        out, i, n = [], 0, len(src)
        start = 0
        def flush(j): out.append(word.sub(ident, src[start:j]))
        while i < n:
            if src.startswith('//', i):
                flush(i); j = src.find('\n', i); j = n if j < 0 else j; out.append(src[i:j]); i = start = j
            elif src.startswith('/*', i):
                flush(i); j = src.index('*/', i + 2) + 2; out.append(src[i:j]); i = start = j
            elif src[i] == '"':
                flush(i); j, text = string(src, i); out.append(text); i = start = j
            else: i += 1
        flush(n)
        return ''.join(out)
    def string(src, i):
        """returns (index past the literal, the literal with interpolated code renamed)"""
        out, j = ['"'], i + 1
        while src[j] != '"':
            if src[j] == '\\' and src[j + 1] == '(':
                depth, k = 1, j + 2
                while depth:
                    if src[k] == '"': k, _ = string(src, k); continue
                    depth += (src[k] == '(') - (src[k] == ')'); k += 1
                out.append('\\(' + code(src[j + 2:k - 1]) + ')'); j = k
            elif src[j] == '\\': out.append(src[j:j + 2]); j += 2
            else: out.append(src[j]); j += 1
        return j + 1, ''.join(out) + '"'
    return code

args = sys.argv[1:]
split = args.index('--'); opts, files = args[:split], args[split + 1:]
keep = set(); pairs = []
it = iter(opts)
for a in it:
    if a == '--keep': continue
    if '=' in a: pairs.append(tuple(a.split('=')))
    else: keep.add(a)
rename = make(pairs, keep)
for f in files:
    s = open(f, encoding='utf-8').read(); t = rename(s)
    if t != s: open(f, 'w', encoding='utf-8').write(t); print('renamed in', f)
