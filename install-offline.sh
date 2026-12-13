#!/usr/bin/env bash
set -euo pipefail
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $(uname -m) == aarch64 ]] || fail 'Use a Gentoo ARM64 system.'
[[ $(id -u) == 0 ]] || fail 'Run this script as root.'
[[ -x /sbin/openrc && -x /usr/bin/emerge ]] || fail 'Gentoo with OpenRC is required.'
[[ $# == 0 ]] || fail 'Usage: install-offline.sh'
bundle=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
cd "$bundle"
sha256sum --quiet --strict -c SHA256SUMS
[[ -L /etc/portage/make.profile ]] || fail 'Select the Gentoo profile recorded in profile.txt.'
gentoo=$(portageq get_repo_path / gentoo 2>/dev/null) || gentoo=/var/db/repos/gentoo
gentoo=${gentoo:-/var/db/repos/gentoo}
if [[ ! -f $gentoo/profiles/repo_name ]]; then
    [[ $gentoo == /var/db/repos/gentoo && ! -L $gentoo ]] ||
        fail 'The configured Gentoo repository is incomplete.'
    if [[ -e $gentoo && ( ! -d $gentoo || -n $(ls -A -- "$gentoo") ) ]]; then
        fail 'The configured Gentoo repository is incomplete.'
    fi
    mkdir -p /var/db/repos
    tar -C /var/db/repos -I zstd -xf gentoo-repository.tar.zst
fi
profile=$(readlink -f /etc/portage/make.profile)
[[ $profile == "$gentoo/$(<profile.txt)" ]] ||
    fail 'The target Gentoo profile differs from the bundle. See profile.txt.'
[[ $(portageq envvar CHOST) == "$(<chost.txt)" ]] || fail 'The target CHOST differs from the bundle.'

# Register the local ebuild and configure its required desktop features.
# Keep existing administrator configuration files intact.
copy_config() {
    local source=$1 target=$2
    if [[ -e $target ]]; then
        cmp -s -- "$source" "$target" || fail "Configuration differs: $target"
    else
        install -Dm644 -- "$source" "$target"
    fi
}
for dir in /etc/portage/{repos.conf,package.use,package.accept_keywords,package.license}; do
    [[ ! -f $dir ]] || fail "Convert $dir to a directory before installing the bundle."
done
repo=/var/db/repos/rpd-gentoo
if [[ -e $repo || -L $repo ]]; then
    diff -qr -- overlay "$repo" >/dev/null || fail "The local overlay differs: $repo"
else
    cp -a overlay "$repo"
fi
copy_config portage/repos.conf /etc/portage/repos.conf/rpd-gentoo.conf
for config in package.use package.accept_keywords package.license; do
    copy_config "portage/$config" "/etc/portage/$config/rpd-gentoo"
done
distdir=$(portageq envvar DISTDIR)
[[ -n $distdir ]] || fail 'Portage DISTDIR is empty.'
mkdir -p -- "$distdir"
for archive in distfiles/*; do
    copy_config "$archive" "$distdir/${archive##*/}"
done

# shellcheck source=portage/environment
source portage/environment
export PKGDIR="$bundle/binpkgs" PORTAGE_BINHOST=''
export FEATURES="-binpkg-request-signature"
args=(--ignore-default-opts --usepkgonly --getbinpkg=n --autounmask=n --verbose
      --binpkg-respect-use=y --binpkg-changed-deps=y --noreplace =gui-apps/rpd-gentoo-2026.12.03-r35)
plan=$(mktemp)
trap 'rm -f -- "$plan"' EXIT
LC_ALL=C emerge --color=n --pretend "${args[@]}" | tee "$plan"
python3 portage/check-base.py base-packages.json < "$plan" ||
    fail 'Use the build stage3 recorded in stage-image.txt or review the Portage plan separately.'
emerge "${args[@]}"
printf '%s\n' 'Raspberry Pi Desktop installed. See README.md for OpenRC service setup.'
