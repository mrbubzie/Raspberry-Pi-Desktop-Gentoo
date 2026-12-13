#!/usr/bin/env bash
set -euo pipefail
[[ $(id -u) == 0 ]] || { echo 'Run this script as root.' >&2; exit 1; }
case "${1:-}" in
    '') ;;
    --remove-unused) ;;
    -h|--help) echo 'Usage: uninstall-offline.sh [--remove-unused]'; exit 0 ;;
    *) exit 2 ;;
esac
(( $# <= 1 )) || exit 2
emerge --ask --unmerge gui-apps/rpd-gentoo
if [[ ${1:-} == --remove-unused ]]; then
    emerge --ask --depclean
fi
