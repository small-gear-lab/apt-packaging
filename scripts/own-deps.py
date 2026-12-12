#!/usr/bin/env python3
"""The dependencies between our own packages, from what is on disk: the Packages index of the repository of a release
(what is registered, with its Depends) and every debian/control under packaging/ (Build-Depends).

  scripts/own-deps.py [--release resolute] [--dot] [--order]

Prints, for each source package of ours, the other sources of ours it needs to build (Build-Depends) and to run (Depends
of its binary packages). --order prints a build order (a topological order of the build edges), --dot a graph for graphviz.
Names that only one side knows are reported at the end, so that a package that is registered but has no debian/control
(a repack with a build.sh) is visible as such: its Build-Depends cannot be read from here.
"""
import argparse, glob, os, re, sys
from collections import defaultdict

here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def paragraphs(text):
    for block in re.split(r'\n\s*\n', text):
        d, key = {}, None
        for line in block.split('\n'):
            if not line or line.startswith('#'):
                continue
            if line[0] in ' \t' and key:
                d[key] += ' ' + line.strip()
            elif ':' in line:
                key, v = line.split(':', 1)
                d[key] = v.strip()
        if d:
            yield d

def names(field):
    """package names out of a Depends-like field: alternatives and versions dropped, every alternative kept"""
    out = []
    for part in (field or '').split(','):
        for alt in part.split('|'):
            n = re.sub(r'\(.*?\)|\[.*?\]|<.*?>', '', alt).strip().split(':')[0].strip()
            if n and not n.startswith('$'):
                out.append(n)
    return out

ap = argparse.ArgumentParser()
ap.add_argument('--release', default='resolute')
ap.add_argument('--dot', action='store_true')
ap.add_argument('--order', action='store_true')
a = ap.parse_args()

# 1. what is registered: binary package -> source, and its Depends
base = os.path.join(here, 'repos', 'small-gear-lab', a.release, 'dists')
bin_src, bin_dep, virt_src = {}, {}, defaultdict(set)
for idx in glob.glob(f'{base}/*/main/binary-amd64/Packages'):
    for p in paragraphs(open(idx).read()):
        pkg = p['Package']
        bin_src[pkg] = p.get('Source', pkg).split()[0]
        bin_dep[pkg] = names(p.get('Depends', '')) + names(p.get('Pre-Depends', ''))
        for v in names(p.get('Provides', '')):
            virt_src[v].add(bin_src[pkg])
ours_src = set(bin_src.values())

# 2. Build-Depends from every debian/control of packaging/
build_dep, control_of = defaultdict(set), {}
for ctl in glob.glob(f'{here}/packaging/**/control', recursive=True):
    if '/debian/' not in ctl:
        continue
    for p in paragraphs(open(ctl).read()):
        if 'Source' in p:
            s = p['Source']
            control_of[s] = os.path.relpath(ctl, here)
            for f in ('Build-Depends', 'Build-Depends-Indep'):
                build_dep[s].update(names(p.get(f, '')))

# 3. edges between sources of ours
edges_build, edges_run = defaultdict(set), defaultdict(set)
for s, deps in build_dep.items():
    for d in deps:
        t = bin_src.get(d)
        if t and t != s:
            edges_build[s].add((t, d))
        elif d in virt_src and d not in bin_src:
            for t in virt_src[d]:
                if t != s:
                    edges_build[s].add((t, d + ' [virtual]'))
for b, deps in bin_dep.items():
    s = bin_src[b]
    for d in deps:
        t = bin_src.get(d)
        if t and t != s:
            edges_run[s].add((t, d))
        elif d in virt_src and d not in bin_src:
            for t in virt_src[d]:
                if t != s:
                    edges_run[s].add((t, d + ' [virtual]'))

if a.dot:
    print('digraph own {\n  rankdir=LR;')
    for s in sorted(edges_build):
        for t, d in sorted(edges_build[s]):
            print(f'  "{s}" -> "{t}" [label="build: {d}"];')
    for s in sorted(edges_run):
        for t, d in sorted(edges_run[s]):
            print(f'  "{s}" -> "{t}" [style=dashed,label="run: {d}"];')
    print('}')
    sys.exit(0)

if a.order:
    # build edge s -> t: t must be built (and installed) before s
    srcs = sorted(ours_src)
    done, order = set(), []
    deps = {s: {t for t, _ in edges_build.get(s, ())} for s in srcs}
    while len(done) < len(srcs):
        ready = [s for s in srcs if s not in done and deps[s] <= done]
        if not ready:
            print('cycle among: ' + ', '.join(s for s in srcs if s not in done), file=sys.stderr)
            sys.exit(1)
        order.append(ready)
        done.update(ready)
    for i, level in enumerate(order, 1):
        print(f'{i}: ' + ' '.join(level))
    sys.exit(0)

print(f'release {a.release}: {len(ours_src)} sources, {len(bin_src)} binary packages registered\n')
for s in sorted(ours_src):
    bs, rs = sorted(edges_build.get(s, ())), sorted(edges_run.get(s, ()))
    if bs or rs:
        print(s)
        for t, d in bs:
            print(f'  build-needs {t}  (via {d})')
        for t, d in rs:
            print(f'  runs-with   {t}  (via {d})')
nocontrol = sorted(s for s in ours_src if s not in control_of)
print(f'\nregistered sources with no debian/control (Build-Depends unknown from here): {len(nocontrol)}')
print('  ' + ' '.join(nocontrol))
unreg = sorted(s for s in control_of if s not in ours_src)
print(f'\nsources with a debian/control that are not registered in {a.release}: {len(unreg)}')
print('  ' + ' '.join(unreg))
