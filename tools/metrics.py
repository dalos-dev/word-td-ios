#!/usr/bin/env python3
"""Code-quality metrics for Archipelingo. Run through tools/metrics.sh (which adds the compiler-warning lines).

    tools/metrics.py                  one line per metric:  name value  # better direction; what it is
    tools/metrics.py --list NAME      the items behind a metric (file:line for each)
    tools/metrics.py --token-hash     sha256 of each file's code tokens: proves a comment-only or indent-only edit
       NAME: force unused-func unused-param unused-decl write-only silencer fixed-param harness-only long-func complex dup legacy colours

Everything is computed from a small Swift tokeniser in this file (comments dropped, string literals kept as one
token, the code inside "\\( )" interpolations tokenised as code). No compiler is involved, so the output depends only
on the source text: same tree, same numbers. The unused-* detectors are name based and therefore INFERRED: a
declaration is reported when its name occurs nowhere else as an identifier in Core/, Linux/ or iOS/. They miss
anything that shares its name with something that is used, and they can report a declaration that is reached without
its name appearing (a protocol requirement, an enum case reached through allCases or a raw value). Each reported item
must be proved by deleting it, compiling both targets and running tools/golden.sh check; docs/QUALITY_AUDIT.md
records which ones have been.

Scopes: Core = Core/*.swift, Linux = Linux/*.swift, iOS = iOS/*.swift. Core/LandmarkFont.swift is generated letter data
and is left out of the duplicate, magic-number and long-line metrics (it is still counted in lines-total)."""
import glob, os, re, sys
from collections import defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GENERATED = {'Core/LandmarkFont.swift'}
LONG_LINE = 160      # characters
LONG_FUNC = 60       # lines, declaration to closing brace inclusive
COMPLEX = 20         # decision points + 1
DUP_WINDOW = 40      # tokens
LEGACY_WORDS = {'stone', 'stones', 'gap', 'gaps', 'salt', 'tar', 'glass'}   # the game now says landmark, erasure, timber, ink, shells
MULTI = ['===', '!==', '...', '..<', '==', '!=', '&&', '||', '??', '+=', '-=', '*=', '/=', '%=', '<=', '>=', '->', '&+', '&-', '&*', '<<', '>>']
ASSIGN = {'=', '+=', '-=', '*=', '/=', '%='}
KEYWORDS = set('''func let var if else guard for while repeat switch case default return break continue in where is as try
catch throw throws rethrows do defer struct class enum protocol extension typealias init deinit self Self super nil true false
static private fileprivate internal public open final mutating nonmutating lazy weak unowned override convenience required
indirect inout import operator subscript'''.split())


class Tok:
    __slots__ = ('k', 't', 'line', 'sp', 'f')   # kind (i ident, n number, s string, p punctuation), text, line, space-before, file

    def __init__(self, k, t, line, sp, f):
        self.k, self.t, self.line, self.sp, self.f = k, t, line, sp, f


def tokenise(src, f, line=1):
    out, i, n, sp = [], 0, len(src), True
    while i < n:
        c = src[i]
        if c == '\n': line += 1; i += 1; sp = True; continue
        if c in ' \t\r': i += 1; sp = True; continue
        if src.startswith('//', i):
            j = src.find('\n', i); i = n if j < 0 else j; continue
        if c == '"':
            j, start = i + 1, line
            inner = []
            while j < n and src[j] != '"':
                if src[j] == '\\' and j + 1 < n and src[j + 1] == '(':
                    depth, k = 1, j + 2
                    while k < n and depth:
                        if src[k] == '(': depth += 1
                        elif src[k] == ')': depth -= 1
                        elif src[k] == '"':             # a nested literal inside the interpolation
                            k += 1
                            while k < n and src[k] != '"': k += 2 if src[k] == '\\' else 1
                        k += 1
                    inner.append((src[j + 2:k - 1], line)); j = k; continue
                if src[j] == '\\': j += 1
                if src[j] == '\n': line += 1
                j += 1
            out.append(Tok('s', src[i:j + 1], start, sp, f))
            for code, ln in inner: out.extend(tokenise(code, f, ln))
            i = j + 1; sp = False; continue
        if c.isalpha() or c == '_' or c == '$' or c == '`':
            j = i + 1
            while j < n and (src[j].isalnum() or src[j] in '_`'): j += 1
            out.append(Tok('i', src[i:j].strip('`'), line, sp, f)); i = j; sp = False; continue
        if c.isdigit():
            m = re.compile(r'0x[0-9a-fA-F_]+|[0-9][0-9_]*(\.[0-9][0-9_]*)?([eE][-+]?[0-9]+)?').match(src, i)
            out.append(Tok('n', m.group(0), line, sp, f)); i = m.end(); sp = False; continue
        for m in MULTI:
            if src.startswith(m, i): break
        else: m = c
        out.append(Tok('p', m, line, sp, f)); i += len(m); sp = False
    return out


def files(scope):
    return sorted(os.path.relpath(p, ROOT) for p in glob.glob(os.path.join(ROOT, scope, '**', '*.swift'), recursive=True))


SRC = {f: open(os.path.join(ROOT, f), encoding='utf-8').read() for s in ('Core', 'Linux', 'iOS') for f in files(s)}
TOK = {f: tokenise(s, f) for f, s in SRC.items()}


def match(toks, i, open_, close):
    """index of the token closing the bracket opened at toks[i]"""
    depth = 0
    for j in range(i, len(toks)):
        if toks[j].t == open_ and toks[j].k == 'p': depth += 1
        elif toks[j].t == close and toks[j].k == 'p':
            depth -= 1
            if depth == 0: return j
    return len(toks) - 1


class Func:
    pass


def functions(f):
    """every func / init with a body: name, parameter internal names, token span of the body, nesting parent"""
    toks, out = TOK[f], []
    for i, t in enumerate(toks):
        if t.k != 'i' or t.t not in ('func', 'init'): continue
        if t.t == 'init':
            if i and toks[i - 1].t == '.': continue
            j = i + 1
            if j < len(toks) and toks[j].t in ('?', '!'): j += 1
            name = 'init'
        else:
            name = toks[i + 1].t; j = i + 2
        if j < len(toks) and toks[j].t == '<': j = match(toks, j, '<', '>') + 1
        if j >= len(toks) or toks[j].t != '(': continue
        close = match(toks, j, '(', ')')
        params, depth, cur = [], 0, []
        for k in range(j + 1, close + 1):
            x = toks[k]
            if x.k == 'p' and x.t in '([{': depth += 1
            if x.k == 'p' and x.t in ')]}': depth -= 1
            if (x.t == ',' and depth == 0) or k == close:
                names = []
                for y in cur:
                    if y.t == ':': break
                    if y.k == 'i': names.append(y)
                if names and names[-1].t != '_': params.append(names[-1])
                cur = []
            else: cur.append(x)
        b = close + 1
        while b < len(toks) and not (toks[b].k == 'p' and toks[b].t in '{}') and not (toks[b].k == 'i' and toks[b].t in ('func', 'var', 'let', 'case', 'init')): b += 1
        if b >= len(toks) or toks[b].t != '{': continue          # a protocol requirement: no body
        fn = Func(); fn.f, fn.name, fn.decl, fn.params, fn.open, fn.close = f, name, i, params, b, match(toks, b, '{', '}')
        fn.line, fn.end = t.line, toks[fn.close].line
        out.append(fn)
    for fn in out:
        fn.parent = None
        for o in out:
            if o is not fn and o.open < fn.decl < o.close and (fn.parent is None or o.open > fn.parent.open): fn.parent = o
    return out


FUNCS = {f: functions(f) for f in TOK}
ALLF = [fn for f in sorted(FUNCS) for fn in FUNCS[f]]


def qual(fn):
    return (qual(fn.parent) + '/' if fn.parent else '') + fn.name


def body(fn):
    return TOK[fn.f][fn.open + 1:fn.close]


# ---- identifier occurrences across the whole program -------------------------------------------------------------
OCC = defaultdict(list)       # name -> [(file, index)]
for f, toks in TOK.items():
    for i, t in enumerate(toks):
        if t.k == 'i' and t.t not in KEYWORDS: OCC[t.t].append((f, i))


def in_func(f, i):
    return any(fn.open < i < fn.close for fn in FUNCS[f])


def declarations():
    """(kind, name, file, index) for every func, and every let/var/case/type declared outside function bodies"""
    out = []
    for f, toks in TOK.items():
        for fn in FUNCS[f]:
            if fn.name != 'init': out.append(('func', fn.name, f, fn.decl + 1))
        for i, t in enumerate(toks[:-1]):
            if t.k != 'i' or in_func(f, i): continue
            nx = toks[i + 1]
            if t.t in ('let', 'var') and nx.k == 'i':
                out.append((t.t, nx.t, f, i + 1))
                j, d = i + 2, 0                      # var a = 1, b = 2: the further names on the same line
                while j + 2 < len(toks) and toks[j].line == t.line and not (d == 0 and (toks[j].t in (';', '}') or toks[j].t in ('let', 'var', 'func'))):
                    x = toks[j]
                    if x.k == 'p' and x.t in '([{': d += 1
                    elif x.k == 'p' and x.t in ')]}': d -= 1
                    elif d == 0 and x.t == ',' and toks[j + 1].k == 'i' and toks[j + 2].t in ('=', ':'): out.append((t.t, toks[j + 1].t, f, j + 1))
                    j += 1
            elif t.t in ('struct', 'class', 'enum', 'protocol', 'typealias') and nx.k == 'i' and (i == 0 or toks[i - 1].t != '.'): out.append(('type', nx.t, f, i + 1))
            elif t.t == 'case':
                j = i + 1
                while j < len(toks) and toks[j].k == 'i' and toks[j].t not in KEYWORDS:
                    out.append(('case', toks[j].t, f, j)); j += 1
                    if j < len(toks) and toks[j].t == '(': j = match(toks, j, '(', ')') + 1
                    if j < len(toks) and toks[j].t == '=': j += 2
                    if j < len(toks) and toks[j].t == ',': j += 1
                    else: break
    return out


DECLS = declarations()
DECL_AT = defaultdict(set)
for kind, name, f, i in DECLS: DECL_AT[name].add((f, i))


def uses(name):
    return [(f, i) for f, i in OCC[name] if (f, i) not in DECL_AT[name]]


def where(f, i):
    return '%s:%d' % (f, TOK[f][i].line)


def unused(kinds, scope='Core'):
    out = []
    if 'func' in kinds:                              # a nested function is visible only inside its parent
        for fn in ALLF:
            if fn.parent and fn.f.startswith(scope) and sum(1 for t in body(fn.parent) if t.k == 'i' and t.t == fn.name) == 1:
                out.append((fn.f, fn.line, 'func', qual(fn)))
    for kind, name, f, i in DECLS:
        if kind in kinds and f.startswith(scope) and not uses(name) and name not in ('main', '_'): out.append((f, TOK[f][i].line, kind, name))
    nested = set((f, l) for f, l, k, n in out if '/' in n)
    return sorted(set(x for x in out if '/' in x[3] or (x[0], x[1]) not in nested or x[2] != 'func'))


def harness_only():
    """declared in Core, used, but only from Linux/ (the test harness): dead in the shipped game"""
    out = []
    for kind, name, f, i in DECLS:
        if not f.startswith('Core'): continue
        u = uses(name)
        if u and all(x[0].startswith('Linux') for x in u): out.append((f, TOK[f][i].line, kind, name))
    return sorted(set(out))


def write_only(scope='Core'):
    """stored properties and globals whose every other occurrence is the target of an assignment"""
    out = []
    for kind, name, f, i in DECLS:
        if kind != 'var' or not f.startswith(scope): continue
        u = uses(name)
        if u and all(x + 1 < len(TOK[g]) and TOK[g][x + 1].t in ASSIGN for g, x in u): out.append((f, TOK[f][i].line, kind, name, len(u)))
    return sorted(set(out))


def unused_params():
    out = []
    for fn in ALLF:
        if fn.f.startswith('iOS'): continue
        names = set(t.t for t in body(fn) if t.k == 'i')
        for p in fn.params:
            if p.t not in names: out.append((fn.f, p.line, qual(fn), p.t))
    return sorted(out)


def silencers():
    """`_ = name`: a statement whose only purpose is to hide an unused-variable warning"""
    out = []
    for f in sorted(TOK):
        toks = TOK[f]
        for i in range(1, len(toks) - 3):
            a, b, c, d, p = toks[i], toks[i + 1], toks[i + 2], toks[i + 3], toks[i - 1]
            if a.t == '_' and b.t == '=' and c.k == 'i' and c.t not in KEYWORDS and (d.t in (';', '}') or d.line > c.line) and (p.t in (';', '{', '}') or p.line < a.line):
                out.append((f, a.line, c.t))
    return out


def fixed_params():
    """parameters that never vary: a default no caller overrides, or the same literal at every call (2+ calls).
    Only functions whose name is declared once are examined; arguments are matched by label."""
    count = defaultdict(int)
    for fn in ALLF: count[fn.name] += 1
    out = []
    for fn in ALLF:
        if fn.name == 'init' or count[fn.name] != 1 or len(DECL_AT[fn.name]) != 1: continue
        toks = TOK[fn.f]
        j = fn.decl + 2
        if toks[j].t == '<': j = match(toks, j, '<', '>') + 1
        close = match(toks, j, '(', ')')
        params, d, cur = [], 0, []                   # (label, has default, token)
        for k in range(j + 1, close + 1):
            x = toks[k]
            if x.k == 'p' and x.t in '([{': d += 1
            if x.k == 'p' and x.t in ')]}': d -= 1
            if (x.t == ',' and d == 0) or k == close:
                if cur and cur[0].k == 'i': params.append((cur[0].t, any(y.t == '=' for y in cur), cur[0]))
                cur = []
            else: cur.append(x)
        calls = []
        for g, i in uses(fn.name):
            tk = TOK[g]
            if i + 1 >= len(tk) or tk[i + 1].t != '(' or tk[i + 1].sp: continue
            end, args, d, cur = match(tk, i + 1, '(', ')'), {}, 0, []
            for k in range(i + 2, end + 1):
                x = tk[k]
                if x.k == 'p' and x.t in '([{': d += 1
                if x.k == 'p' and x.t in ')]}': d -= 1
                if (x.t == ',' and d == 0) or k == end:
                    if len(cur) > 1 and cur[0].k == 'i' and cur[1].t == ':': args[cur[0].t] = ' '.join(y.t for y in cur[2:])
                    cur = []
                else: cur.append(x)
            calls.append(args)
        if not calls: continue
        for label, has_default, tok in params:
            if label == '_': continue
            vals = [c.get(label) for c in calls]
            if has_default and all(v is None for v in vals): out.append((fn.f, tok.line, qual(fn), label, 'default never overridden (%d calls)' % len(calls)))
            elif len(calls) > 1 and None not in vals and len(set(vals)) == 1 and re.match(r'^(-? ?[0-9][0-9a-fx._]*|true|false|nil|"[^"]*"|\[ \])$', vals[0]):
                out.append((fn.f, tok.line, qual(fn), label, 'always %s (%d calls)' % (vals[0], len(calls))))
    return sorted(out)


# ---- force operations ---------------------------------------------------------------------------------------------
def force_ops(scope):
    bang, tryb, asb, tryq = [], [], [], []
    for f in files(scope):
        toks = TOK[f]
        for i, t in enumerate(toks):
            if t.k != 'p' or i == 0: continue
            p = toks[i - 1]
            if t.t == '!' and not t.sp:
                if p.k == 'i' and p.t == 'try': tryb.append((f, t.line))
                elif p.k == 'i' and p.t == 'as': asb.append((f, t.line))
                elif p.k in 'is' and p.t not in KEYWORDS - {'self', 'Self'} or p.t in (')', ']', '>', '?'): bang.append((f, t.line))
            elif t.t == '?' and not t.sp and p.k == 'i' and p.t == 'try': tryq.append((f, t.line))
    return bang, tryb, asb, tryq


# ---- function size and shape --------------------------------------------------------------------------------------
def complexity(fn):
    b, n = body(fn), 1
    for i, t in enumerate(b):
        if t.k == 'i' and t.t in ('if', 'guard', 'for', 'while', 'catch', 'where'): n += 1
        elif t.k == 'i' and t.t == 'case' and (i == 0 or b[i - 1].t not in ('if', 'guard', 'for', 'while', ',')): n += 1
        elif t.k == 'p' and t.t in ('&&', '||', '??'): n += 1
        elif t.k == 'p' and t.t == '?' and t.sp and i + 1 < len(b) and b[i + 1].sp: n += 1      # the ternary operator
    return n


def depth(fn):
    d = m = 0
    for t in body(fn):
        if t.k == 'p' and t.t == '{': d += 1; m = max(m, d)
        elif t.k == 'p' and t.t == '}': d -= 1
    return m


# ---- duplicated code ----------------------------------------------------------------------------------------------
def duplicates():
    """token windows of DUP_WINDOW identical tokens that occur more than once anywhere in Core/Linux/iOS.
    Returns the maximal duplicated stretches as (tokens, file, first line, last line) and the total tokens covered."""
    seen = defaultdict(list)
    for f in sorted(TOK):
        if f in GENERATED: continue
        txt = [t.t for t in TOK[f]]
        for i in range(len(txt) - DUP_WINDOW + 1): seen[tuple(txt[i:i + DUP_WINDOW])].append((f, i))
    cover = defaultdict(set)
    for places in seen.values():
        if len(places) > 1:
            for f, i in places: cover[f].update(range(i, i + DUP_WINDOW))
    blocks, total = [], 0
    for f in sorted(cover):
        idx = sorted(cover[f]); total += len(idx); start = prev = idx[0]
        for i in idx[1:] + [None]:
            if i is None or i != prev + 1:
                blocks.append((prev - start + 1, f, TOK[f][start].line, TOK[f][prev].line)); start = i
            prev = i
    return sorted(blocks, key=lambda b: (-b[0], b[1], b[2])), total


# ---- names and literals -------------------------------------------------------------------------------------------
def words(ident):
    return [w.lower() for w in re.findall(r'[A-Z]+(?![a-z])|[A-Z]?[a-z]+', ident)]


def legacy():
    out = defaultdict(list)
    for f in files('Core') + files('Linux') + files('iOS'):
        for t in TOK[f]:
            if t.k == 'i' and LEGACY_WORDS & set(words(t.t)): out[t.t].append((f, t.line))
    return out


def legacy_comments():
    out = []
    for f in sorted(SRC):
        for n, line in enumerate(SRC[f].split('\n'), 1):
            j = line.find('//')
            if j >= 0 and LEGACY_WORDS & set(re.findall(r'[a-z]+', line[j:].lower())): out.append((f, n))
    return out


def numbers():
    magic, colours = 0, defaultdict(list)
    for f in files('Core'):
        if f in GENERATED: continue
        for fn in FUNCS[f]:
            if fn.parent: continue
            for t in body(fn):
                if t.k != 'n': continue
                if t.t.startswith('0x'): colours[t.t.lower()].append((f, t.line))
                elif t.t not in ('0', '1', '2', '0.0', '1.0', '0.5', '2.0'): magic += 1
    return magic, colours


def token_hashes():
    """sha256 of each file's code tokens (text, space before, line break before), comments left out. Two versions of
    a file with the same hash differ only in comments, indentation and blank lines: nothing the compiler acts on."""
    import hashlib
    for f in sorted(TOK):
        h, prev = hashlib.sha256(), 0
        for t in TOK[f]:
            h.update(('%s\0%d%d\n' % (t.t, t.sp, t.line != prev)).encode('utf-8')); prev = t.line
        print('%s  %s  %d tokens' % (h.hexdigest(), f, len(TOK[f])))


def main():
    if len(sys.argv) > 1 and sys.argv[1] == '--token-hash': return token_hashes()
    lst = sys.argv[2] if len(sys.argv) > 2 and sys.argv[1] == '--list' else None
    rows = []

    def emit(name, value, note):
        rows.append('%-34s %-8s # %s' % (name, value, note))

    core, linux, ios = files('Core'), files('Linux'), files('iOS')
    for scope in ('Core', 'Linux', 'iOS'):
        bang, tryb, asb, tryq = force_ops(scope)
        emit('force-unwrap-%s' % scope, len(bang), 'lower is better; postfix ! (crashes on nil), includes implicitly unwrapped types')
        emit('force-try-%s' % scope, len(tryb), 'lower is better; try! (crashes on a thrown error)')
        emit('force-cast-%s' % scope, len(asb), 'lower is better; as! (crashes on a wrong type)')
        emit('try-optional-%s' % scope, len(tryq), 'information; try? (silently discards the error)')
        if lst == 'force':
            for kind, items in (('!', bang), ('try!', tryb), ('as!', asb)):
                for f, l in items: print('%s:%d  %s' % (f, l, kind))
    uf, ud, up, wo, ho = unused({'func'}), unused({'let', 'var', 'case', 'type'}), unused_params(), write_only(), harness_only()
    emit('unused-functions-Core', len(uf), 'lower is better; name never referenced in Core, Linux or iOS (inferred by name)')
    emit('unused-functions-Linux', len(unused({'func'}, 'Linux')), 'lower is better; same, for harness functions')
    emit('unused-declarations-Core', len(ud), 'lower is better; let, var, enum case or type never referenced anywhere (inferred by name)')
    emit('unused-declarations-Linux', len(unused({'let', 'var', 'case', 'type'}, 'Linux')), 'lower is better; same, for the harness')
    emit('unused-parameters', len(up), 'lower is better; parameter never read in its function body, Core and Linux (inferred by name)')
    emit('write-only-variables-Core', len(wo), 'lower is better; var that is assigned but never read (inferred by name)')
    wol, sil, fx = write_only('Linux'), silencers(), fixed_params()
    emit('write-only-variables-Linux', len(wol), 'lower is better; same, for the harness')
    emit('warning-silencers', len(sil), 'lower is better; `_ = name` statements that only hide an unused-variable warning')
    emit('fixed-parameters', len(fx), 'lower is better; parameter that never varies: default never overridden, or one literal at every call (inferred by label)')
    emit('harness-only-declarations-Core', len(ho), 'information; declared in Core, used only from Linux/: dead in the shipped game unless it is a test hook')
    if lst == 'unused-func':
        for f, l, k, n in uf + unused({'func'}, 'Linux'): print('%s:%d  func %s' % (f, l, n))
    if lst == 'unused-decl':
        for f, l, k, n in ud + unused({'let', 'var', 'case', 'type'}, 'Linux'): print('%s:%d  %s %s' % (f, l, k, n))
    if lst == 'unused-param':
        for f, l, fn, n in up: print('%s:%d  %s(%s)' % (f, l, fn, n))
    if lst == 'silencer':
        for f, l, n in sil: print('%s:%d  _ = %s' % (f, l, n))
    if lst == 'fixed-param':
        for f, l, fn, n, why in fx: print('%s:%d  %s(%s:)  %s' % (f, l, fn, n, why))
    if lst == 'write-only':
        for f, l, k, n, c in wo + wol: print('%s:%d  var %s (%d assignments, no read)' % (f, l, n, c))
    if lst == 'harness-only':
        for f, l, k, n in ho: print('%s:%d  %s %s' % (f, l, k, n))

    for scope in ('Core', 'Linux', 'iOS'):
        fns = [fn for fn in ALLF if fn.f.startswith(scope)]
        long_ = sorted([fn for fn in fns if fn.end - fn.line + 1 > LONG_FUNC], key=lambda fn: (-(fn.end - fn.line), fn.f, fn.line))
        cx = sorted([(complexity(fn), fn) for fn in fns], key=lambda x: (-x[0], x[1].f, x[1].line))
        emit('functions-%s' % scope, len(fns), 'information; func and init declarations with a body (nested ones included)')
        emit('functions-over-%d-lines-%s' % (LONG_FUNC, scope), len(long_), 'lower is better; a function nobody can hold in their head')
        emit('longest-function-lines-%s' % scope, max(fn.end - fn.line + 1 for fn in fns), 'lower is better; %s' % max(fns, key=lambda fn: (fn.end - fn.line, fn.f)).name)
        emit('functions-over-%d-branches-%s' % (COMPLEX, scope), sum(1 for c, _ in cx if c > COMPLEX), 'lower is better; decision points + 1 (if guard for while case catch where && || ?? ?:), nested functions counted in their parent too')
        emit('max-branches-%s' % scope, cx[0][0], 'lower is better; %s' % cx[0][1].name)
        emit('max-brace-depth-%s' % scope, max(depth(fn) for fn in fns), 'lower is better; deepest { } nesting inside one function')
        if lst == 'long-func':
            for fn in long_: print('%s:%d  %s  %d lines' % (fn.f, fn.line, qual(fn), fn.end - fn.line + 1))
        if lst == 'complex':
            for c, fn in cx:
                if c > COMPLEX: print('%s:%d  %s  %d branches, depth %d, %d lines' % (fn.f, fn.line, qual(fn), c, depth(fn), fn.end - fn.line + 1))

    for scope, fs in (('Core', core), ('Linux', linux), ('iOS', ios)):
        lens = [len(l) for f in fs if f not in GENERATED for l in SRC[f].split('\n')]
        emit('lines-over-%d-chars-%s' % (LONG_LINE, scope), sum(1 for x in lens if x > LONG_LINE), 'lower is better; cannot be read or diffed without scrolling')
        emit('longest-line-chars-%s' % scope, max(lens), 'lower is better')

    blocks, total = duplicates()
    emit('duplicate-tokens', total, 'lower is better; tokens inside a %d-token window that occurs more than once (Core+Linux+iOS, generated file excluded)' % DUP_WINDOW)
    emit('duplicate-blocks', len(blocks), 'lower is better; maximal duplicated stretches behind the line above')
    if lst == 'dup':
        for n, f, a, b in blocks: print('%s:%d-%d  %d tokens' % (f, a, b, n))

    leg = legacy()
    emit('legacy-identifiers', len(leg), 'lower is better; distinct identifiers with a retired word (%s)' % ' '.join(sorted(LEGACY_WORDS)))
    emit('legacy-identifier-occurrences', sum(len(v) for v in leg.values()), 'lower is better; how often those identifiers are written')
    emit('legacy-comment-lines', len(legacy_comments()), 'lower is better; comment lines that still use a retired word')
    if lst == 'legacy':
        for n in sorted(leg, key=lambda n: (-len(leg[n]), n)): print('%-22s %4d  first %s:%d' % (n, len(leg[n]), leg[n][0][0], leg[n][0][1]))
    magic, colours = numbers()
    rep = {c: v for c, v in colours.items() if len(v) >= 3}
    emit('magic-numbers-Core', magic, 'lower is better (crude); numeric literals other than 0 1 2 0.5 inside Core function bodies, hex excluded')
    emit('hex-literals-Core', sum(len(v) for v in colours.values()), 'information; hex literals (colours) inside Core function bodies')
    emit('repeated-hex-literals-Core', len(rep), 'lower is better; distinct hex values written 3 or more times: one colour, many copies')
    if lst == 'colours':
        for c in sorted(rep, key=lambda c: (-len(rep[c]), c)): print('%s  %d times  first %s:%d' % (c, len(rep[c]), rep[c][0][0], rep[c][0][1]))

    emit('comment-lines', sum(1 for f in SRC for l in SRC[f].split('\n') if l.strip().startswith('//')), 'information; whole-line comments')
    for f in core + linux + ios: emit('lines %s' % f, SRC[f].count('\n'), 'information')
    emit('lines-total', sum(s.count('\n') for s in SRC.values()), 'information; Core + Linux + iOS')
    if not lst: print('\n'.join(rows))


main()
