#!/usr/bin/env python3
"""The dependencies between our own packages, from what is on disk: the Packages index of the repository of a release
(what is registered, with its Depends) and every debian/control under packaging/ (Build-Depends).

  scripts/own-deps.py [--release resolute] [--dot] [--order [--declared]] [--check]

Prints, for each source package of ours, the other sources of ours it needs to build (Build-Depends) and to run (Depends
of its binary packages). --order prints a build order (a topological order of the declared build edges), --dot a graph
for graphviz. --order orders the sources that are registered; with --declared it orders every source that a packaging/*/own-build-deps
declares, registered or not: the order for a machine whose repositories are still empty (every recipe built from nothing). --check compares what is declared (packaging/<dir>/own-build-deps, the source of truth for the build order)
with what is registered and with the Build-Depends of the debian/control files, and exits 1 on any difference.
A release whose repository has a FROZEN file (repos/small-gear-lab/<release>/FROZEN) is not built for any more: --check does not fail on what is
missing from it, only on what is registered there and not declared, and on the rest. A line `dropped: <source> (...)` of the FROZEN file names a
source whose recipe was removed while its packages stay registered in that release (they still serve the machines on it): it is not reported.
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
ap.add_argument('--declared', action='store_true', help='with --order: every declared source, not only the registered ones')
ap.add_argument('--check', action='store_true')
a = ap.parse_args()

frozen_file = os.path.join(here, 'repos', 'small-gear-lab', a.release, 'FROZEN')
frozen = os.path.exists(frozen_file)
# `dropped: <source> (...)`: the recipe is gone, the packages stay registered in the frozen release
dropped = set(re.findall(r'(?m)^dropped:\s*(\S+)', open(frozen_file).read())) if frozen else set()

# 1. what is registered: binary package -> source, and its Depends
# the release's own repository, and `stable`, the one for packages that do not depend on a release
bin_src, bin_dep, virt_src, bin_repo = {}, {}, defaultdict(set), {}
for repo in (a.release, 'stable'):
  base = os.path.join(here, 'repos', 'small-gear-lab', repo, 'dists')
  # the -crates suites hold the packages sgl-crate-* of sgl-cargo: they are declared by the list of the crates of each application
  # (build-depends.txt, made by `build.sh crates`), not by own-build-deps
  for idx in glob.glob(f'{base}/*/main/binary-amd64/Packages'):
    if os.path.basename(os.path.dirname(os.path.dirname(os.path.dirname(idx)))).endswith('-crates'):
        continue
    for p in paragraphs(open(idx).read()):
        pkg = p['Package']
        bin_repo[pkg] = repo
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

# 4. what is declared: packaging/<dir>/own-build-deps
declared, declared_in, problems = {}, {}, []
for d in sorted(os.listdir(f'{here}/packaging')):
    if not os.path.isdir(f'{here}/packaging/{d}'):
        continue
    f = f'{here}/packaging/{d}/own-build-deps'
    if not os.path.exists(f):
        problems.append(f'packaging/{d}: no own-build-deps')
        continue
    for n, line in enumerate(open(f), 1):
        line = line.split('#', 1)[0].strip()
        if not line:
            continue
        if ':' not in line:
            problems.append(f'packaging/{d}/own-build-deps:{n}: no ":" in "{line}"')
            continue
        left, right = line.split(':', 1)
        needs = [n.split('/')[0] for n in right.split()]   # "<source>/<binary>" names one binary of the source
        if needs == ['none']:
            needs = []
        elif 'none' in needs:
            problems.append(f'packaging/{d}/own-build-deps:{n}: "none" together with other names')
        for src in left.split():
            if src in declared:
                problems.append(f'{src}: declared twice (packaging/{declared_in[src]} and packaging/{d})')
            declared[src] = set(needs)
            declared_in[src] = d

def check():
    for src in sorted(ours_src - set(declared) - dropped):
        problems.append(f'{src}: registered in {a.release} but declared in no packaging/*/own-build-deps')
    for src in sorted(set(declared) - ours_src):
        if frozen:   # nothing is registered for a frozen release any more: a source that was never built for it is not a problem
            continue
        problems.append(f'{src}: declared (packaging/{declared_in[src]}) but not registered in {a.release}')
    for src, needs in sorted(declared.items()):
        for n in sorted(needs):
            if n not in ours_src and not frozen:
                problems.append(f'{src}: needs {n}, which is not a registered source of ours')
            if n == src:
                problems.append(f'{src}: needs itself')
        if src in control_of:   # Build-Depends are readable: they must say the same
            derived = {t for t, _ in edges_build.get(src, ())}
            for t in sorted(derived - needs):
                problems.append(f'{src}: Build-Depends needs {t} ({control_of[src]}) but own-build-deps does not say so')
            for t in sorted((needs & ours_src) - derived):
                problems.append(f'{src}: own-build-deps says {t} but no Build-Depends of {control_of[src]} needs it')
    # `stable` is for packages that do not depend on a release: none of them may depend on a package of the release's repository
    for b, deps in sorted(bin_dep.items()):
        if bin_repo[b] != 'stable':
            continue
        for d in deps:
            if bin_repo.get(d) == a.release:
                problems.append(f'{b} (stable) depends on {d}, which is in {a.release}: it cannot be release independent')
    # a cycle
    todo = {s: set(n) & set(declared) for s, n in declared.items()}
    done = set()
    while todo:
        ready = [s for s, n in todo.items() if n <= done]
        if not ready:
            problems.append('cycle among: ' + ', '.join(sorted(todo)))
            break
        for s in ready:
            done.add(s)
            del todo[s]

if a.check:
    check()
    for line in problems:
        print('FAIL ' + line)
    if frozen:
        print(f'{a.release} is frozen: what is not registered in it is not checked')
        for src in sorted(dropped):
            print(f'{a.release}: {src} is registered and its recipe is dropped (FROZEN)' + ('' if src in ours_src else ', but it is not registered: take the line out of FROZEN'))
    kn = sum(1 for s in declared if s in control_of)
    print(f'{len(declared)} sources declared in {len(set(declared_in.values()))} directories; '
          f'{kn} compared with a debian/control, {len(declared) - kn} declared only')
    sys.exit(1 if problems else 0)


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
    srcs = sorted(set(declared) if a.declared else ours_src)
    done, order = set(), []
    deps = {s: set(declared.get(s, ())) & set(srcs) for s in srcs}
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
