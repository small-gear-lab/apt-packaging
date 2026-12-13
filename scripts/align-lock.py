#!/usr/bin/env python3 -I
"""Which crates of the Cargo.lock of an application could be the version that the other applications use, so that their compiled crates are shared.

  scripts/align-lock.py <codename> <lock-file> <crates-directory-of-this-application>

cargo gives a compiled crate a hash that includes the versions of every crate below it: one crate of another version (libc, unicode-ident, syn) and everything
above it is compiled again. The versions that the other applications of the family use (the directories storytold-*) are in their lists of crate packages (<data>/sgl-packaging/<codename>/storytold-*/crates/build-depends.txt):
only the family is aligned among itself, and not with the components of COSMIC.
A crate of this lock with one version is moved to the newest version that one of the other applications uses, when that version is newer than its own and compatible with it (the same
major version, for 0.x the same minor). Nothing is moved back: an older version could lack what the application uses. The newest and not the most used: with a majority the applications that
have the newest stay where they are and the others stop at the majority, and the family never becomes one version; with the newest every application ends there, whoever moved first. Prints `name old new` per line, and
what it leaves alone as a comment (#).
"""
import os, re, sys, tomllib
from collections import Counter, defaultdict
from pathlib import Path

if len(sys.argv) != 4 or sys.argv[1] in ("-h", "--help"):
    print(__doc__.strip()); sys.exit(0 if len(sys.argv) > 1 and sys.argv[1] in ("-h", "--help") else 2)
codename, lock_file, own_dir = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]).resolve()
data = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")) / "sgl-packaging" / codename

def parse(v):
    m = re.match(r"(\d+)\.(\d+)\.(\d+)(.*)", v)
    return (int(m[1]), int(m[2]), int(m[3]), m[4] == "") if m else None   # the pre-release is older than the release
def compatible(a, b):
    pa, pb = parse(a), parse(b)
    if not pa or not pb: return False
    return pa[0] == pb[0] and (pa[0] != 0 or pa[1] == pb[1])

# the registry crates that the other applications use: sgl-crate-<name>-<version> (a git crate has +git...: not a candidate)
used = defaultdict(Counter)
apps = 0
for f in sorted(data.glob("storytold-*/crates/build-depends.txt")):
    if f.parent.resolve() == own_dir: continue
    apps += 1
    for line in f.read_text().replace(",", "\n").splitlines():
        m = re.match(r"\s*sgl-crate-(.+?)-(\d+\.\d+\.\d+[^\s(+]*)\s*(\(|$)", line)
        if m and "+git" not in line: used[m[1]][m[2]] += 1

lock = tomllib.loads(lock_file.read_text())
by_name = defaultdict(list)
for p in lock["package"]:
    if (p.get("source") or "").startswith(("registry+", "sparse+")): by_name[p["name"]].append(p["version"])

moves = []
for name, versions in sorted(by_name.items()):
    key = name.lower().replace("_", "-")
    if len(versions) != 1:
        continue   # two versions of a crate: which one the others mean is not told by the name
    v = versions[0]
    cand = {x: n for x, n in used.get(key, {}).items() if x != v and compatible(x, v) and parse(x) and parse(v) and parse(x) > parse(v)}
    if not cand: continue
    best = max(cand.items(), key=lambda kv: parse(kv[0]))
    moves.append((name, v, best[0], best[1]))
print(f"# {apps} other applications; {len(by_name)} registry crates in this lock; {len(moves)} to move")
for name, old, new, n in moves:
    print(f"{name} {old} {new}   # used by {n} of the others")
