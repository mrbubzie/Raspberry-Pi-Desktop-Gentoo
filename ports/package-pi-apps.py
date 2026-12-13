#!/usr/bin/env python3
"""Stage catalog metadata and artwork from the pinned upstream Pi-Apps source."""
import json
from pathlib import Path
import re
import shutil
import sys

source, mapping, root = map(Path, sys.argv[1:])
destination = root / "usr/share/rpd-pi-apps"
destination.mkdir(parents=True, exist_ok=True)
categories = dict(line.split("|", 1) for line in
                  (source / "etc/categories").read_text().splitlines() if "|" in line)

apps = []
for line in mapping.read_text().splitlines():
    name, package = line.split("\t")
    if not re.fullmatch(r"[a-z0-9][a-z0-9._+-]*/[A-Za-z0-9][A-Za-z0-9._+-]*", package):
        raise ValueError(f"Invalid Gentoo package atom: {package}")
    path = source / "apps" / name
    description = next(line.strip() for line in (path / "description").read_text().splitlines()
                       if line.strip())
    icon_name = package.replace("/", "_") + ".png"
    shutil.copyfile(path / "icon-64.png", destination / icon_name)
    apps.append({"name": name, "package": package,
                 "description": description, "category": categories[name], "icon": icon_name})

(destination / "catalog.json").write_text(json.dumps(apps, indent=2, ensure_ascii=False) + "\n")
licenses = root / "usr/share/licenses/rpd-gentoo"
licenses.mkdir(parents=True, exist_ok=True)
shutil.copyfile(source / "COPYING", licenses / "pi-apps")
icon = root / "usr/share/pixmaps/rpd-pi-apps.png"
icon.parent.mkdir(parents=True, exist_ok=True)
shutil.copyfile(source / "icons/logo.png", icon)
