#!/usr/bin/env python3
"""Resolve append-only conflicts by keeping both sides, ours first. For the shared append-only files only."""
import sys, re
for p in sys.argv[1:]:
    s = open(p).read()
    n = len(re.findall(r'^<<<<<<< ', s, flags=re.M))
    s = re.sub(r'^<<<<<<< .*\n', '', s, flags=re.M)
    s = re.sub(r'^=======\n', '', s, flags=re.M)
    s = re.sub(r'^>>>>>>> .*\n', '', s, flags=re.M)
    open(p, 'w').write(s)
    print(p, "conflict blocks joined:", n)
