#!/usr/bin/env bash
set -euo pipefail
kit=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
out=$1
mkdir -p -- "$out"
source "$kit/ports/upstream-sources.sh"
for i in "${!source[@]}"; do
    ref=${source[i]}
    url=${ref##*::}
    name=${ref%%::*}
    [[ $name != "$url" ]] || name=${url##*/}
    if [[ ! -f "$out/$name" ]]; then
        curl --proto '=https' --fail --silent --show-error --location --retry 3 \
            --max-time 300 --output "$out/$name.part" "$url"
        printf '%s  %s\n' "${sha256sums[i]}" "$out/$name.part" | sha256sum --check --status
        mv -- "$out/$name.part" "$out/$name"
    fi
    printf '%s  %s\n' "${sha256sums[i]}" "$out/$name" | sha256sum --check --status
done
