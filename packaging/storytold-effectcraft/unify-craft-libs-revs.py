"""Every dependency on storytold/craft-libs in the Cargo.toml files below a directory gets the same revision.

  unify-craft-libs-revs.py <directory> <revision>

effectcraft names a revision of craft-libs for each of its crates, and the crates of craft-libs name others: the lock has the same crate (name and version) from several
revisions, which `cargo vendor` refuses and which cannot be a crate package. Made by make-lock-patch.sh.
"""
import re, sys
from pathlib import Path
NEW = sys.argv[2]
n = 0
for m in sorted(Path(sys.argv[1]).rglob("Cargo.toml")):
    if "/target/" in str(m): continue
    lines = m.read_text().split("\n")
    out, block_start = [], 0
    # a block: a [header] and the lines after it; for `[dependencies.x]` style the whole block is one dependency
    blocks, cur = [], []
    for l in lines:
        if l.startswith("[") and cur: blocks.append(cur); cur = []
        cur.append(l)
    blocks.append(cur)
    new_lines = []
    for b in blocks:
        head = b[0]
        single = bool(re.match(r"\[(?:\w+\.)*(?:dependencies|dev-dependencies|build-dependencies)\.[^\]]+\]", head)) or bool(re.match(r"\[patch\.", head) and False)
        for l in b:
            if "storytold/craft-libs" in l and re.search(r'rev\s*=\s*"[0-9a-f]{40}"', l):
                l2 = re.sub(r'(rev\s*=\s*")[0-9a-f]{40}(")', r"\g<1>%s\g<2>" % NEW, l); n += (l2 != l); l = l2
            elif single and re.match(r'\s*rev\s*=\s*"[0-9a-f]{40}"', l) and any("storytold/craft-libs" in x for x in b):
                l2 = re.sub(r'"[0-9a-f]{40}"', '"%s"' % NEW, l); n += (l2 != l); l = l2
            new_lines.append(l)
    m.write_text("\n".join(new_lines))
print("rev lines changed:", n)
