#!/usr/bin/env python3
"""Break very long single-line literals (word lists, number tables, argument lists) after commas.

Usage: tools/wrap_long_literals.py [--min 300] [--width 120] FILE...
Only lines longer than --min are touched. A break is made only after a comma that is outside every string literal, and a line
that contains string interpolation ("\\(") is left alone, so no token changes: the compiled program is byte-identical
(check with `sha256sum build/core_test` before and after `tools/build-linux.sh`).
"""
import sys

def wrap(line, width):
    if '\\(' in line: return [line]
    indent = len(line) - len(line.lstrip(' '))
    pad = ' ' * (indent + 4)
    out, cur, in_str, i, col_limit = [], '', False, 0, width
    while i < len(line):
        ch = line[i]
        cur += ch
        if in_str:
            if ch == '\\': i += 1; cur += line[i]
            elif ch == '"': in_str = False
        elif ch == '"': in_str = True
        elif ch == ',' and len(cur) >= col_limit and i + 1 < len(line) and line[i + 1] == ' ':
            out.append(cur); cur = pad; i += 1          # drop the space after the comma
        i += 1
    out.append(cur)
    return out

args = sys.argv[1:]; minlen, width = 300, 120
while args and args[0].startswith('--'):
    if args[0] == '--min': minlen = int(args[1])
    elif args[0] == '--width': width = int(args[1])
    args = args[2:]
for path in args:
    src = open(path, encoding='utf-8').read().split('\n')
    res, n = [], 0
    for line in src:
        if len(line) > minlen and '//' not in line.split('"')[0]:
            w = wrap(line, width); n += len(w) > 1; res.extend(w)
        else: res.append(line)
    open(path, 'w', encoding='utf-8').write('\n'.join(res))
    print(path, 'lines wrapped:', n)
