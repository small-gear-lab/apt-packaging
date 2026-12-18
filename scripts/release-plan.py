#!/usr/bin/env python3
"""What has to be built again for another Ubuntu release, in which order, and with which commands.

  scripts/release-plan.py [--from resolute] [--to stonking] [--run] [--only name,name] [--skip name,name] [--level N] [--stop-on-error]

Without --run it prints the plan: one line per source of ours that is registered in the repository of --from (the suites <from> and
<from>-testing), in build order (scripts/own-deps.py --order), with the suite it goes to in --to, the packaging directory and the steps
(`build.sh` arguments, one container run each: scripts/build-in-release.sh). Sources that are only in `stable` (the same deb for every
release) are not listed: nothing is built for them.
With --run it runs the steps, then registers the debs (without -dbgsym) with `sgl-reprepro includedeb <suite>` and writes a line per
source to ~/.cache/sgl-build/<to>/status.tsv (source, result, seconds). A source that is already registered in --to is skipped. A failure
does not stop the run (--stop-on-error does); what failed is in the status file and the log of the container run.
The steps of a directory come from the first lines of its build.sh (`build.sh fetch` and `build.sh build` verbs); STEPS below overrides.
--from declared: for a machine whose repositories are still empty. The sources are every one that a packaging/*/own-build-deps declares
(scripts/own-deps.py --order --declared), not those registered in a release. A directory whose build.sh says `Suite: stable` (or
`includedeb stable`) in its header goes to the repository `stable`, built once in the container of --stable-release (default: the
release of this machine, so that a changelog written for it keeps its plain `~smallgearlab<N>`); the others go to <to>.
--skip takes source names and packaging directories (--skip cosmic leaves out every component of COSMIC).
What this machine never builds is written down outside the tree, in ${XDG_CONFIG_HOME:-~/.config}/sgl-apt-packaging.d/*.conf (every file, in
the order of their names): one source or packaging directory a line, `#` starts a comment. It is left out like --skip, and the plan says so
(`# <source>: skipped on this machine (<file>)`). A machine under WSL, for one, needs no desktop (docs/README.md).
"""
import argparse, glob, os, re, subprocess, sys, time

here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
repos = os.path.join(here, "repos", "small-gear-lab")

# directories whose steps cannot be read from the header of build.sh; {source} is replaced
# the cache directory of the user (XDG_CACHE_HOME, ~/.cache by default); the container has its own home, with the default
CACHE = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")

# where, besides .cache, the debs of a directory end up in the home of the container
DEB_ROOTS = {"mozc": [".local/src/mozc"]}

STEPS = {
    "storytold-filmcraft": [["fetch"], ["@host", "crates"], ["build"]],
    "storytold-photocraft": [["fetch"], ["@host", "crates"], ["build"]],
    "storytold-vectorcraft": [["fetch"], ["@host", "crates"], ["build"]],
    "storytold-effectcraft": [["fetch"], ["@host", "crates"], ["build"]],
    "neovide": [["fetch"], ["@host", "crates"], ["build"]],
    "ripgsed": [["fetch"], ["@host", "crates"], ["build"]],
    "rbw": [["fetch"], ["@host", "crates"], ["build"]],
    "tree-sitter-cli": [["fetch"], ["@host", "crates"], ["build"]],
    "chatwork-cli": [["fetch"], ["@host", "crates"], ["build"]],
    "oxihead": [["fetch"], ["@host", "crates"], ["build"]],
    "rustls-ffi": [["fetch"], ["@host", "crates"], ["build"]],
    "rustls-ffi-quic": [["fetch"], ["@host", "crates"], ["build"]],
    "sgl-apt-serve": [["fetch"], ["@host", "crates"], ["build"]],
    "cosmic": [["fetch", "{source}"], ["@host", "crates", "{source}"], ["build", "{source}"]],   # @host: run on the host (build.sh of the directory), not in the container
    "mozc": [["fetch"], ["dict"], ["build"]],   # dict: the UT dictionaries are merged between the two
}

def packages(repo, suite):
    p = os.path.join(repos, repo, "dists", suite, "main", "binary-amd64", "Packages")
    out = {}
    if not os.path.exists(p):
        return out
    for block in re.split(r"\n\n+", open(p).read()):
        d = dict(re.findall(r"^([A-Za-z-]+): (.*)$", block, re.M))
        if "Package" in d:
            src = d.get("Source", d["Package"]).split(" ")[0]
            out.setdefault(src, []).append(d["Package"])
    return out

def declared():
    """source -> packaging directory, from packaging/<dir>/own-build-deps"""
    m = {}
    for f in glob.glob(os.path.join(here, "packaging", "*", "own-build-deps")):
        d = os.path.basename(os.path.dirname(f))
        for line in open(f):
            line = line.split("#")[0]
            if ":" in line:
                for s in line.split(":")[0].split():
                    m[s] = d
    return m

def order():
    out = subprocess.run([os.path.join(here, "scripts", "own-deps.py"), "--order"], capture_output=True, text=True, check=True).stdout
    levels = []
    for line in out.splitlines():
        m = re.match(r"(\d+): (.*)", line)
        if m:
            levels.append((int(m.group(1)), m.group(2).split()))
    return levels

def skipped_for(d, codename):
    """the reason why packaging/<d> is not built for this release (its file skip-releases: `<codename>: <reason>`), else None"""
    f = os.path.join(here, "packaging", d, "skip-releases")
    if os.path.exists(f):
        for line in open(f):
            line = line.strip()
            if line and not line.startswith("#") and line.split(":", 1)[0].strip() == codename:
                return line.split(":", 1)[1].strip()
    return None

def steps_for(d, source):
    if d in STEPS:
        # a directory of several sources: the component is the source, or <source>-epoch where the directory is called so (cosmic-workspaces-epoch)
        comp = source
        if not os.path.isdir(os.path.join(here, "packaging", d, "debian", comp)) and os.path.isdir(os.path.join(here, "packaging", d, "debian", comp + "-epoch")):
            comp = comp + "-epoch"
        return [[a.format(source=comp) for a in s] for s in STEPS[d]]
    head = open(os.path.join(here, "packaging", d, "build.sh")).read().split("set -e", 1)[0]
    verbs = set(re.findall(r"^#\s+(?:\./)?build\.sh\s+([a-z][a-z-]*)\b", head, re.M))
    if "fetch" in verbs and "build" in verbs:
        return [["fetch"], ["build"]]
    if "build" in verbs and not ({"fetch"} & verbs):
        return [["build"]]
    return [[]]

def stable_dir(d):
    """packaging/<d> goes to the repository `stable` (its build.sh says so in its header)"""
    head = open(os.path.join(here, "packaging", d, "build.sh")).read().split("set -e", 1)[0]
    return re.search(r"^#.*(Suite: stable\b|includedeb stable\b)", head, re.M) is not None

def declared_order():
    out = subprocess.run([os.path.join(here, "scripts", "own-deps.py"), "--order", "--declared"], capture_output=True, text=True, check=True).stdout
    return [(int(m.group(1)), m.group(2).split()) for m in (re.match(r"(\d+): (.*)", l) for l in out.splitlines()) if m]

def machine_skips():
    """what this machine never builds: name (source or packaging directory) -> the file that says so"""
    conf = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "sgl-apt-packaging.d")
    out = {}
    for f in sorted(glob.glob(os.path.join(conf, "*.conf"))):
        for line in open(f):
            name = line.split("#", 1)[0].strip()
            if name:
                out.setdefault(name, f.replace(os.path.expanduser("~"), "~", 1))
    return out

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--from", dest="src", default="resolute", help="a release, or `declared`: every declared source (see above)")
    ap.add_argument("--to", default="stonking")
    ap.add_argument("--run", action="store_true")
    ap.add_argument("--only", default="")
    ap.add_argument("--force", action="store_true", help="build the sources that are registered in the release already too (their version must be a new one)")
    ap.add_argument("--skip", default="", help="sources left out (e.g. one whose files are being edited: the container gets a copy of the working tree, uncommitted changes included)")
    ap.add_argument("--level", type=int)
    ap.add_argument("--stable-release", default=None, help="the container that builds what goes to `stable` (default: the release of this machine)")
    ap.add_argument("--stop-on-error", action="store_true")
    a = ap.parse_args()
    dirs = declared()
    all_declared = a.src == "declared"
    from_main, from_test = ({}, {}) if all_declared else (packages(a.src, a.src), packages(a.src, a.src + "-testing"))
    to_main, to_test = packages(a.to, a.to), packages(a.to, a.to + "-testing")
    in_stable = packages("stable", "stable")
    only = set(filter(None, a.only.split(",")))
    skip = set(filter(None, a.skip.split(",")))
    mskip = machine_skips()
    plan = []
    levels = declared_order() if all_declared else order()
    # the metapackage depends on everything and is needed by nothing to build: last
    levels = [(l, [s for s in ss if s != "sgl-workstation"]) for l, ss in levels] + [(99, ["sgl-workstation"])]
    for lvl, srcs in levels:
        for s in srcs:
            if not all_declared and s not in from_main and s not in from_test:
                continue
            if s not in dirs:
                print(f"# {s}: registered in {a.src} but declared in no own-build-deps: left out", file=sys.stderr)
                continue
            why = skipped_for(dirs[s], a.to)
            if why:
                print(f"# {s}: not built for {a.to}: {why}", file=sys.stderr)
                continue
            m = mskip.get(s) or mskip.get(dirs[s])
            if m:
                print(f"# {s}: skipped on this machine ({m})", file=sys.stderr)
                continue
            if all_declared and stable_dir(dirs[s]):
                suite, done = "stable", s in in_stable
            else:
                suite = a.to + "-testing" if s in from_test and s not in from_main else a.to
                done = s in to_main or s in to_test
            plan.append((lvl, s, dirs[s], suite, steps_for(dirs[s], s), done))
    for lvl, s, d, suite, steps, done in plan:
        if (only and s not in only) or (a.level and lvl != a.level) or s in skip or d in skip:
            continue
        print(f"L{lvl} {s:<28} {d:<24} -> {suite:<18} {'DONE ' if done else ''}{' ; '.join(' '.join(x) or '(plain)' for x in steps)}")
    if not a.run:
        return
    state = os.path.join(CACHE, "sgl-build", a.to)
    os.makedirs(state, exist_ok=True)
    stat = open(os.path.join(state, "status.tsv"), "a")
    env = dict(os.environ, SGL_REPREPRO_RELEASE=a.to, PATH=os.path.expanduser("~/.cargo/bin") + ":" + os.environ["PATH"])
    stable_rel = a.stable_release or subprocess.run(["sh", "-c", ". /etc/os-release && echo $VERSION_CODENAME"], capture_output=True, text=True).stdout.strip()
    built_dirs = set()
    for lvl, s, d, suite, steps, done in plan:
        if (only and s not in only) or (a.level and lvl != a.level) or (done and not a.force) or s in skip or d in skip:
            continue
        t0, result = time.time(), "ok"
        rel = stable_rel if suite == "stable" else a.to                      # the container (and its cache) that builds it
        renv = dict(env, SGL_REPREPRO_RELEASE="stable" if suite == "stable" else a.to)
        print(f"##### {s} ({d}) -> {suite}", flush=True)
        # A source that is registered already (--force) gets the next number: ~smallgearlab<VERSION_ID>.<N+1>, so that it is a new version (build-in-release.sh and the build.sh that
        # make their own number take it from SGL_BUILD_NUMBER). Not registered: nothing is set and the number is <VERSION_ID>.1.
        step_env = dict(os.environ)
        if done:
            top = 0
            prefix = None
            for su in (("stable",) if suite == "stable" else (a.to, a.to + "-testing")):
                r = subprocess.run(["sgl-reprepro", "listfilter", su, f"Package (== {s}) | Source (== {s})"], capture_output=True, text=True, env=renv)
                for m in re.finditer(r"smallgearlab(\d+\.\d+)\.(\d+)\b", r.stdout):
                    if int(m.group(2)) >= top:
                        top, prefix = int(m.group(2)), m.group(1)
            if prefix:
                step_env["SGL_BUILD_NUMBER"] = f"{prefix}.{top + 1}"
                print(f"##### {s}: registered as ...smallgearlab{prefix}.{top}, the new one is {prefix}.{top + 1}", flush=True)
        key = d if d not in STEPS else (d, s)
        try:
            if key in built_dirs and d not in STEPS:
                pass  # one directory, one build (a directory of several sources builds them all)
            else:
                for st in steps:
                    if st and st[0] == "@host":
                        subprocess.run([os.path.join(here, "packaging", d, "build.sh"), *st[1:]], check=True, env=dict(renv, SGL_CODENAME=rel))
                    else:
                        subprocess.run([os.path.join(here, "scripts", "build-in-release.sh"), rel, d, *st], check=True, env=step_env)
                built_dirs.add(key)
            home = os.path.join(CACHE, "sgl-build", rel, "home")
            # the debs of a build are somewhere in .cache of the container's home; mozc's are in .local/src/mozc (see DEB_ROOTS)
            roots = [os.path.join(home, ".cache")] + [os.path.join(home, r) for r in DEB_ROOTS.get(d, [])]
            debs = [f for r in roots for f in glob.glob(os.path.join(r, "**", "*.deb"), recursive=True)
                    if "-dbgsym" not in f and os.path.getmtime(f) >= t0 - 1]
            if not debs:
                raise RuntimeError("no deb was produced")
            subprocess.run(["sgl-reprepro", "includedeb", suite, *debs], check=True, env=renv)
        except Exception as e:
            result = f"FAILED: {e}"
            print(result, flush=True)
            if a.stop_on_error:
                stat.write(f"{s}\t{result}\t{int(time.time()-t0)}\n"); stat.flush()
                sys.exit(1)
        stat.write(f"{s}\t{result}\t{int(time.time()-t0)}\n"); stat.flush()

main()
