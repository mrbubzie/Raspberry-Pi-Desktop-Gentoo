#!/usr/bin/env python3
"""Allow a binary plan to replace packages from the exact build base."""
import json
import re
import sys

import portage

with open(sys.argv[1]) as base_file:
    baseline = json.load(base_file)
installed = portage.db["/"]["vartree"].dbapi
failed = False
for line in sys.stdin:
    match = re.match(r"^\[(?:binary|ebuild)\s+([^]]*)\]\s+(\S+)", line)
    if not match or not set(match[1]) & set("UDR"):
        continue
    cpv, _, slot_spec = match[2].partition(":")
    package = portage.cpv_getkey(cpv)
    slot = slot_spec.split("/", 1)[0].split(":", 1)[0]
    candidates = installed.match(f"{package}:{slot}" if slot else package)
    if not candidates or any(
        package_cpv not in baseline
        or installed.aux_get(package_cpv, ["SLOT", "USE", "repository"]) != baseline[package_cpv]
        for package_cpv in candidates
    ):
        print(f"The planned replacement for {package} differs from the build base.", file=sys.stderr)
        failed = True
sys.exit(int(failed))
