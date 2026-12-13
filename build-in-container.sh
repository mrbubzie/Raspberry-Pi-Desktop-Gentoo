#!/usr/bin/env bash
set -euo pipefail
[[ $(uname -m) == aarch64 && $(id -u) == 0 ]]
kit=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
out=$(realpath -- "$1")
[[ -d $out && -z $(ls -A -- "$out") ]]
bundle=$out/rpd-gentoo-offline
scratch=$(mktemp -d)
chmod 755 "$scratch"
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$bundle"/{binpkgs,distfiles} "$scratch/rpd-gentoo/distfiles"
cp -a "$kit"/{overlay,portage,install-offline.sh,uninstall-offline.sh,README.md,upstream-lock.json} "$bundle/"
cp -a "$kit"/{stage.py,session,ports,vendor.list,upstream-lock.json,InRelease,Packages.arm64.gz,raspberrypi-archive.gpg} "$scratch/rpd-gentoo/"

# Capture the starting base before any package is changed.
python3 - > "$bundle/base-packages.json" <<'PYTHON'
import json
import sys

import portage

db = portage.db["/"]["vartree"].dbapi
json.dump({cpv: db.aux_get(cpv, ["SLOT", "USE", "repository"]) for cpv in db.cpv_all()},
          sys.stdout, indent=2, sort_keys=True)
PYTHON
# shellcheck source=portage/environment
source "$bundle/portage/environment"
export PKGDIR="$bundle/binpkgs" BINPKG_FORMAT=gpkg
# Docker provides the process and mount namespaces for this build.
export FEATURES="buildpkg -binpkg-request-signature -ipc-sandbox -network-sandbox -pid-sandbox -mount-sandbox"
export MAKEOPTS="-j${RPD_JOBS:-2}"
export DISTDIR="$scratch/cache"
mkdir -p "$DISTDIR" /etc/portage/{repos.conf,package.use,package.accept_keywords,package.license}
cat > /etc/portage/repos.conf/gentoo.conf <<'CONFIG'
[gentoo]
location = /var/db/repos/gentoo
sync-type = rsync
sync-uri = rsync://rsync.gentoo.org/gentoo-portage
CONFIG
emerge-webrsync
test -f /var/db/repos/gentoo/profiles/repo_name
# Use the official Gentoo binhost where the stage provides one and matching binaries exist.
emerge --getbinpkg --oneshot app-arch/dpkg app-crypt/gnupg net-misc/curl app-arch/zstd
python3 "$scratch/rpd-gentoo/stage.py" "$scratch/rpd-gentoo/staged"
bash "$kit/ports/fetch-sources.sh" "$scratch/rpd-gentoo/distfiles"
tar -C "$scratch" -I 'zstd -T0 -3' -cf "$DISTDIR/rpd-gentoo-2026.12.03-r35.tar.zst" rpd-gentoo
xml=libxml2-2.13.9.tar.xz
xml_url=https://download.gnome.org/sources/libxml2/2.13
curl --proto '=https' --fail --silent --show-error --location --retry 3 \
    "$xml_url/$xml" -o "$DISTDIR/$xml"
curl --proto '=https' --fail --silent --show-error --location --retry 3 \
    "$xml_url/libxml2-2.13.9.sha256sum" -o "$scratch/libxml2.sha256sum"
awk -v file="$xml" '$2 == file { print; found=1 } END { exit !found }' "$scratch/libxml2.sha256sum" |
    (cd "$DISTDIR"; sha256sum --strict -c -)


ebuild_files=("$bundle"/overlay/gui-apps/rpd-gentoo/*.ebuild)
[[ ${#ebuild_files[@]} == 1 ]]
python3 "$kit/ports/resolve-atoms.py" /var/db/repos/gentoo "${ebuild_files[0]}" "$bundle/portage/package.use"
for config in package.use package.accept_keywords package.license; do
    cp "$bundle/portage/$config" "/etc/portage/$config/rpd-gentoo"
done
cp -a "$bundle/overlay" /var/db/repos/rpd-gentoo
cp "$bundle/portage/repos.conf" /etc/portage/repos.conf/rpd-gentoo.conf
ebuild_dir=/var/db/repos/rpd-gentoo/gui-apps/rpd-gentoo
ebuild "$ebuild_dir/${ebuild_files[0]##*/}" manifest
cp "$ebuild_dir/Manifest" "$bundle/overlay/gui-apps/rpd-gentoo/"
emerge --pretend --verbose --getbinpkg --with-bdeps=y --autounmask=n gui-apps/rpd-gentoo
emerge --getbinpkg --with-bdeps=y --autounmask=n gui-apps/rpd-gentoo

# Persist the keyword exception only for packages that resolved to ~arm64.
python3 - >> "$bundle/portage/package.accept_keywords" <<'PYTHON'
import portage

db = portage.db["/"]["vartree"].dbapi
atoms = set()
for cpv in db.cpv_all():
    keywords = db.aux_get(cpv, ["KEYWORDS"])[0].split()
    atom = portage.cpv_getkey(cpv)
    if "arm64" not in keywords and "~arm64" in keywords and atom != "gui-apps/rpd-gentoo":
        atoms.add(atom)
for atom in sorted(atoms):
    print(f"{atom} ~arm64")
PYTHON

# A binhost may have supplied packages without leaving local gpkg copies.
# Create binary packages from the exact installed versions used by the image.
python3 -c 'import portage; print("\n".join("=" + cpv for cpv in portage.db["/"]["vartree"].dbapi.cpv_all()))' |
    xargs -r -n 100 quickpkg --include-config=n
emaint binhost --fix
test -s "$PKGDIR/Packages"
grep -Fqx 'CPV: gui-apps/rpd-gentoo-2026.12.03-r35' "$PKGDIR/Packages"
awk '/^CPV: / {print $2}' "$PKGDIR/Packages" | LC_ALL=C sort -u > "$bundle/packages.txt"
cp "$DISTDIR"/{rpd-gentoo-2026.12.03-r35.tar.zst,"$xml"} "$bundle/distfiles/"
tar -C /var/db/repos -I 'zstd -T0 -3' -cf "$bundle/gentoo-repository.tar.zst" gentoo
portageq envvar CHOST > "$bundle/chost.txt"
profile=$(readlink -f /etc/portage/make.profile)
printf '%s\n' "${profile#/var/db/repos/gentoo/}" > "$bundle/profile.txt"
printf '%s\n' "${GENTOO_STAGE_DIGEST:?}" > "$bundle/stage-image.txt"
(
    cd "$bundle"
    find . -type f ! -name SHA256SUMS -print0 |
        LC_ALL=C sort -z | xargs -0 sha256sum > SHA256SUMS
)
