#!/usr/bin/env python3
"""Break very long single-line literals (word lists, number tables, argument lists) after commas.

Usage: tools/wrap_long_literals.py [--statements] [--min 300] [--width 120] FILE...
With --statements a long line of `;`-separated statements is split one statement per line instead.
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

def split_statements(line):
    """Put each `;`-separated statement of a long line on its own line. The `;` is dropped unless the next statement starts
    with a character that could continue the previous one (`(`, `[`, `.`, an operator), where it is kept."""
    indent = ' ' * (len(line) - len(line.lstrip(' ')))
    out, cur, i, depth = [], '', 0, 0
    while i < len(line):
        ch = line[i]
        if ch == '"':
            j = i + 1
            while line[j] != '"': j += 2 if line[j] == '\\' else 1
            cur += line[i:j + 1]; i = j + 1; continue
        if ch in '([': depth += 1
        if ch in ')]': depth -= 1
        if ch == ';' and depth == 0 and i + 2 < len(line) and line[i + 1] == ' ':
            nxt = line[i + 2]
            if nxt.isalnum() or nxt in '_}':
                out.append(cur); cur = indent + ('    ' if cur.count('{') > cur.count('}') or (out and out[-1] != out[0] and False) else ''); i += 2
                if out[0].count('{') > out[0].count('}') or len(out) > 1 and out[1].startswith(indent + '    '): cur = indent + '    '
                continue
        cur += ch; i += 1
    out.append(cur)
    return out

args = sys.argv[1:]; minlen, width = 300, 120
statements = '--statements' in args
args = [a for a in args if a != '--statements']
while args and args[0].startswith('--'):
    if args[0] == '--min': minlen = int(args[1])
    elif args[0] == '--width': width = int(args[1])
    args = args[2:]
for path in args:
    src = open(path, encoding='utf-8').read().split('\n')
    res, n = [], 0
    for line in src:
        if len(line) > minlen and '//' not in line.split('"')[0]:
            w = split_statements(line) if statements and '\\(' not in line else wrap(line, width); n += len(w) > 1; res.extend(w)
        else: res.append(line)
    open(path, 'w', encoding='utf-8').write('\n'.join(res))
    print(path, 'lines wrapped:', n)
