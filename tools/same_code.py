#!/usr/bin/env python3
"""Show that an edit changed only comments and white space.

Usage: tools/same_code.py [--semicolons] [REV]   (default HEAD)
For every Swift file changed since REV, strips comments and all white space outside string literals from both versions and
compares what is left. Prints one line per file and exits 1 if any differs. White space inside a line never separates two
tokens that could otherwise join in these sources only if it sits between two word characters, so a single space is kept there.
"""
import subprocess, sys, re

def string_end(src, i):
    """index just past the string literal that opens at i, following \\( ... ) interpolation and strings nested in it"""
    j = i + 1
    while src[j] != '"':
        if src[j] == '\\' and src[j + 1] == '(':
            depth, j = 1, j + 2
            while depth:
                if src[j] == '"': j = string_end(src, j); continue
                depth += (src[j] == '(') - (src[j] == ')'); j += 1
        elif src[j] == '\\': j += 2
        else: j += 1
    return j + 1

SEMI = False

def strip(src):
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if src.startswith('"""', i):
            j = src.index('"""', i + 3) + 3; out.append(src[i:j]); i = j
        elif c == '"':
            j = string_end(src, i); out.append(src[i:j]); i = j
        elif src.startswith('//', i):
            j = src.find('\n', i); i = n if j < 0 else j
        elif src.startswith('/*', i):
            i = src.index('*/', i + 2) + 2
        elif c.isspace() or (SEMI and c == ';'):
            j = i
            while j < n and (src[j].isspace() or (SEMI and src[j] == ';')): j += 1
            prev = out[-1][-1] if out else ''
            nxt = src[j] if j < n else ''
            if (prev.isalnum() or prev == '_') and (nxt.isalnum() or nxt == '_'): out.append(' ')
            i = j
        else:
            out.append(c); i += 1
    return ''.join(out)

argv = [a for a in sys.argv[1:] if a != '--semicolons']
SEMI = '--semicolons' in sys.argv      # also treat a statement separator `;` as white space (a line break replaces it)
rev = argv[0] if argv else 'HEAD'
files = [f for f in subprocess.run(['git', 'diff', '--name-only', rev, '--', '*.swift'], capture_output=True, text=True).stdout.split() ]
bad = 0
for f in files:
    old = subprocess.run(['git', 'show', rev + ':' + f], capture_output=True, text=True).stdout
    new = open(f, encoding='utf-8').read()
    same = strip(old) == strip(new)
    bad += not same
    print(('same code   ' if same else 'DIFFERENT   ') + f)
print('files compared', len(files), 'different', bad)
sys.exit(1 if bad else 0)
