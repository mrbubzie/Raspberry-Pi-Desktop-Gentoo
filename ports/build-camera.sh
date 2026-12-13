#!/usr/bin/env bash
set -euo pipefail
sources=$1
stage=$2
rpd_jobs=$3
prefix=/usr/lib/rpd-camera
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

common=(
  --wrap-mode=nodownload --prefix="$prefix" --libdir=lib
  --buildtype=release -Dwerror=false
  "-Dc_link_args=-Wl,-rpath,$prefix/lib"
  "-Dcpp_link_args=-Wl,-rpath,$prefix/lib"
)
meson setup "$scratch/libcamera" "$sources/libcamera-0.8.0" "${common[@]}" \
  -Dpipelines=rpi/pisp,rpi/vc4 -Dipas=rpi/pisp,rpi/vc4 \
  -Dudev=enabled -Dgstreamer=disabled -Dv4l2=disabled \
  -Dpycamera=enabled -Dpython.install_env=prefix -Dtracing=disabled -Dcam=disabled -Dqcam=disabled
meson compile -j "$rpd_jobs" -C "$scratch/libcamera"
DESTDIR="$stage" meson install --no-rebuild -C "$scratch/libcamera"
site_packages=$("$RPD_PYTHON" -c 'import sysconfig; print(sysconfig.get_path("platlib"))')
mkdir -p "$stage$site_packages"
private_python=("$stage$prefix"/lib/python*/site-packages/libcamera)
test -d "${private_python[0]}"
mv "${private_python[0]}" "$stage$site_packages/"

# Use this build's headers and libraries for rpicam-apps while preserving the
# Gentoo libcamera used by PipeWire and other desktop software.
mkdir "$scratch/pkgconfig"
for pc in "$stage$prefix"/lib/pkgconfig/*.pc; do
    sed "s|$prefix|$stage$prefix|g" "$pc" > "$scratch/pkgconfig/${pc##*/}"
done
PKG_CONFIG_PATH="$scratch/pkgconfig" meson setup "$scratch/apps" "$sources/rpicam-apps-1.15.0" \
  "${common[@]}" -Denable_libav=enabled -Denable_drm=enabled -Denable_egl=enabled \
  -Denable_wayland=enabled -Denable_qt=enabled -Denable_opencv=disabled \
  -Denable_tflite=disabled -Denable_hailo=disabled
meson compile -j "$rpd_jobs" -C "$scratch/apps"
DESTDIR="$stage" meson install --no-rebuild -C "$scratch/apps"

for binary in "$stage$prefix"/bin/rpicam-*; do
  [[ -f $binary && -x $binary ]] || continue
  ln -s "../lib/rpd-camera/bin/${binary##*/}" "$stage/usr/bin/${binary##*/}"
done
test -x "$stage$prefix/bin/rpicam-hello"
install -Dm644 "$sources/rpicam-apps-1.15.0/license.txt" "$stage/usr/share/licenses/rpd-gentoo/rpicam-apps"
install -Dm644 "$sources/libcamera-0.8.0/COPYING.rst" "$stage/usr/share/licenses/rpd-gentoo/libcamera"
cp -a "$sources/libcamera-0.8.0/LICENSES" "$stage/usr/share/licenses/rpd-gentoo/libcamera-license-texts"
