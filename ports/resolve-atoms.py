#!/usr/bin/env python3
"""Resolve renamed categories against the Gentoo snapshot used by the build."""
from pathlib import Path
import re
import sys

repository, ebuild, settings = map(Path, sys.argv[1:])
pattern = re.compile(r"([a-z][a-z0-9-]+/)([a-zA-Z0-9][a-zA-Z0-9+_.-]*)")
categories = (repository / "profiles/categories").read_text().splitlines()
port = "gui-apps/rpd-gentoo"
changes = {}

for category, name in pattern.findall(ebuild.read_text().split("src_unpack", 1)[0]):
    atom = category + name
    if category.rstrip("/") not in categories or atom == port:
        continue
    if any((repository / atom).glob("*.ebuild")):
        continue
    candidates = [f"{entry}/{name}" for entry in categories
                  if any((repository / entry / name).glob("*.ebuild"))]
    if len(candidates) == 1:
        changes[atom] = candidates[0]
        print(f"{atom} → {candidates[0]}")

for path in (ebuild, settings):
    text = path.read_text()
    path.write_text(pattern.sub(lambda match: changes.get(match[0], match[0]), text))
