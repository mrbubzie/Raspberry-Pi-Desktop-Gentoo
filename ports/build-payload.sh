#!/usr/bin/env bash
set -euo pipefail
phase=$1
startdir=$2
srcdir=$3
pkgdir=$4
rpd_jobs=$5
pkgname=rpd-gentoo
: "${CPPFLAGS:=}" "${CFLAGS:=}" "${CXXFLAGS:=}" "${LDFLAGS:=}"
: "${RPD_PYTHON:=python3.14}" "${CC:=cc}" "${CXX:=c++}"

patch_sources() {
  patch --directory="$srcdir/raspi-config" --strip=1 < "$startdir/ports/gentoo-raspi-config.patch"
  patch --directory="$srcdir/gui-updater" --strip=1 < "$startdir/ports/gentoo-gui-updater.patch"
  patch --directory="$srcdir/pplug-bluetooth" --strip=1 < "$startdir/ports/gentoo-bluetooth.patch"
  patch --directory="$srcdir/appset" --strip=1 < "$startdir/ports/pipanel-dock-osk.patch"
  patch --directory="$srcdir/pi-greeter" --strip=1 < "$startdir/ports/pi-greeter-session.patch"
  patch --directory="$srcdir/pplug-menu" --strip=1 < "$startdir/ports/classic-menu-overflow.patch"
  patch --directory="$srcdir/pplug-updater" --strip=1 < "$startdir/ports/gentoo-updater.patch"
  patch --directory="$srcdir/rpcc" --strip=1 < "$startdir/ports/rpcc-compact.patch"
  patch --directory="$srcdir/rasputin" --strip=1 < "$startdir/ports/rasputin-wayland-keyboard.patch"
}

build_payload() {
  "$CC" -std=gnu17 $CPPFLAGS $CFLAGS $LDFLAGS \
    '-DGETTEXT_PACKAGE="gui-updater"' '-DPACKAGE_LOCALE_DIR="/usr/share/locale"' \
    '-DPACKAGE_DATA_DIR="/usr/share/gui-updater"' \
    $(pkg-config --cflags gtk+-3.0) "$srcdir/gui-updater/src/updater.c" \
    $(pkg-config --libs gtk+-3.0) -o "$srcdir/gui-updater-gentoo"

  "$CC" -std=gnu17 -D_GNU_SOURCE $CPPFLAGS $CFLAGS $LDFLAGS \
    '-DGETTEXT_PACKAGE="pi-greeter"' '-DLOCALEDIR="/usr/share/locale"' \
    '-DGREETER_DATA_DIR="/usr/share/pi-greeter"' '-DCONFIG_FILE="/etc/lightdm/pi-greeter.conf"' \
    $(pkg-config --cflags gtk+-3.0 gmodule-export-2.0 gio-unix-2.0 liblightdm-gobject-1 x11 gtk-layer-shell-0) \
    "$srcdir/pi-greeter/src/pi-greeter.c" \
    $(pkg-config --libs gtk+-3.0 gmodule-export-2.0 gio-unix-2.0 liblightdm-gobject-1 x11 gtk-layer-shell-0) \
    -o "$srcdir/pi-greeter-gentoo"

  meson setup --wrap-mode=nodownload --prefix=/usr --libdir=lib/aarch64-linux-gnu \
    "$srcdir/pipanel-build" "$srcdir/appset"
  meson compile -j "$rpd_jobs" -C "$srcdir/pipanel-build" rpcc_pipanel

  local updater_src="$srcdir/pplug-updater/src"
  local panel_headers="$srcdir/wf-panel-pi/src/wf-panel-pi"
  local -a updater_defines=(
    '-DPACKAGE_DATA_DIR="/usr/share/wf-panel-pi"'
    '-DPACKAGE_LOCALE_DIR="/usr/share/locale"'
    '-DPLUGIN_NAME="updater"'
    '-DGETTEXT_PACKAGE="wfplug_updater"'
  )
  "$CC" -std=gnu17 -D_GNU_SOURCE -fPIC $CPPFLAGS $CFLAGS "${updater_defines[@]}" \
    $(pkg-config --cflags gtk+-3.0 gtk-layer-shell-0) -I"$panel_headers" \
    -c "$updater_src/updater.c" -o "$srcdir/rpd-updater.o"
  "$CXX" -std=c++17 -D_GNU_SOURCE -fPIC -shared $CPPFLAGS $CXXFLAGS $LDFLAGS "${updater_defines[@]}" \
    $(pkg-config --cflags gtkmm-3.0 gtk-layer-shell-0) -I"$panel_headers" \
    "$updater_src/updater.cpp" "$srcdir/rpd-updater.o" \
    $(pkg-config --libs gtkmm-3.0 gtk-layer-shell-0) -o "$srcdir/libupdater.so"

  local bluetooth_src="$srcdir/pplug-bluetooth/src"
  local -a bluetooth_defines=(
    '-DPACKAGE_DATA_DIR="/usr/share/wf-panel-pi"'
    '-DGETTEXT_PACKAGE="wfplug_bluetooth"'
    '-DPACKAGE_LOCALE_DIR="/usr/share/locale"'
    '-DPLUGIN_NAME="bluetooth"'
  )
  "$CC" -std=gnu17 -D_GNU_SOURCE -fPIC $CPPFLAGS $CFLAGS "${bluetooth_defines[@]}" \
    $(pkg-config --cflags gtk+-3.0 gtk-layer-shell-0) -I"$panel_headers" \
    -c "$bluetooth_src/bluetooth.c" -o "$srcdir/rpd-bluetooth.o"
  "$CXX" -std=c++17 -D_GNU_SOURCE -fPIC -shared $CPPFLAGS $CXXFLAGS $LDFLAGS "${bluetooth_defines[@]}" \
    $(pkg-config --cflags gtkmm-3.0 gtk-layer-shell-0) -I"$panel_headers" \
    "$bluetooth_src/bluetooth.cpp" "$srcdir/rpd-bluetooth.o" \
    $(pkg-config --libs gtkmm-3.0 gtk-layer-shell-0) -o "$srcdir/libbluetooth.so"

  local menu_src="$srcdir/pplug-menu/src"
  local -a menu_defines=(
    '-DPACKAGE_DATA_DIR="/usr/share/wf-panel-pi"'
    '-DPACKAGE_LOCALE_DIR="/usr/share/locale"'
    '-DPLUGIN_NAME="smenu"'
    '-DGETTEXT_PACKAGE="wfplug_smenu"'
    -DUSES_MENUCACHE
  )
  local -a menu_objects=()
  local unit
  for unit in smenu gtk-launch properties; do
    "$CC" -std=gnu17 -D_GNU_SOURCE -fPIC $CPPFLAGS $CFLAGS "${menu_defines[@]}" \
      $(pkg-config --cflags gtk+-3.0 gtk-layer-shell-0 libmenu-cache) -I"$panel_headers" \
      -c "$menu_src/$unit.c" -o "$srcdir/rpd-menu-$unit.o"
    menu_objects+=("$srcdir/rpd-menu-$unit.o")
  done
  "$CXX" -std=c++17 -D_GNU_SOURCE -fPIC -shared $CPPFLAGS $CXXFLAGS $LDFLAGS "${menu_defines[@]}" \
    $(pkg-config --cflags gtkmm-3.0 gtk-layer-shell-0 libmenu-cache) -I"$panel_headers" \
    "$menu_src/smenu.cpp" "${menu_objects[@]}" \
    $(pkg-config --libs gtkmm-3.0 gtk-layer-shell-0 libmenu-cache) -o "$srcdir/libsmenu.so"

  meson setup --wrap-mode=nodownload --prefix=/usr --libdir=lib/aarch64-linux-gnu \
    "$srcdir/rpcc-build" "$srcdir/rpcc"
  meson compile -j "$rpd_jobs" -C "$srcdir/rpcc-build" rpcc
  meson setup --wrap-mode=nodownload --prefix=/usr --libdir=lib/aarch64-linux-gnu \
    "$srcdir/rasputin-build" "$srcdir/rasputin"
  meson compile -j "$rpd_jobs" -C "$srcdir/rasputin-build" rpcc_rasputin

  "$RPD_PYTHON" -c 'import sys; assert sys.version_info[:2] == (3, 14), "Refresh the ARM64 camera wheel pins for Gentoo Python 3.14"'

  (
    cd "$srcdir/libxml2-2.13.9"
    ./configure --prefix=/usr --libdir=/usr/lib/rpd-compat --disable-static --without-python --without-lzma
    make -j "$rpd_jobs"
    make DESTDIR="$srcdir/libxml-image" install
  )
  install -d "$srcdir/camera-image/usr/bin"
  bash "$startdir/ports/build-camera.sh" "$srcdir" "$srcdir/camera-image" "$rpd_jobs"
  meson setup --wrap-mode=nodownload --prefix=/usr "$srcdir/bookshelf-build" "$srcdir/bookshelf"
  meson compile -j "$rpd_jobs" -C "$srcdir/bookshelf-build"
  meson setup --wrap-mode=nodownload --prefix=/usr --libdir=lib \
    -Dpykms=enabled -Dutils=false -Domap=disabled \
    "$srcdir/kmsxx-build" "$srcdir/kms++-0~git20250807.1813ada"
  meson compile -j "$rpd_jobs" -C "$srcdir/kmsxx-build"
  (cd "$srcdir/pidng-4.0.9"; "$RPD_PYTHON" -m build --wheel --no-isolation)
}

install_payload() {
  "$RPD_PYTHON" "$startdir/ports/package-pi-apps.py" \
    "$srcdir/pi-apps-353da562cb1e600aad6967f8df9feb3c0631bae7" \
    "$startdir/ports/pi-apps-packages.tsv" "$pkgdir"
  # Use the stock Raspberry Pi agent and translations. labwc starts it from the
  # session autostart, so the Debian XDG launcher is unnecessary here.
  local mate_payload="$srcdir/mate-polkit-payload"
  dpkg-deb -x "$srcdir/mate-polkit_1.26.1-3+rpt3_arm64.deb" "$mate_payload"
  dpkg-deb -x "$srcdir/mate-polkit-common_1.26.1-3+rpt3_all.deb" "$mate_payload"
  install -Dm755 "$mate_payload/usr/libexec/polkit-mate-authentication-agent-1" \
    "$pkgdir/usr/libexec/rpd-mate-authentication-agent"
  # Relocate only the pinned binary's gettext directory to avoid sharing
  # file ownership with an installed Gentoo mate-polkit package.
  "$RPD_PYTHON" - "$pkgdir/usr/libexec/rpd-mate-authentication-agent" <<'PYTHON'
from pathlib import Path
import sys

agent = Path(sys.argv[1])
original = b"/usr/share/locale\0"
private = b"/usr/lib/rpd-l10n\0"
data = agent.read_bytes()
if len(original) != len(private) or data.count(original) != 1:
    raise SystemExit("Unexpected gettext directory in Raspberry Pi MATE agent")
agent.write_bytes(data.replace(original, private))
PYTHON
  install -d "$pkgdir/usr/lib/rpd-l10n"
  cp -a "$mate_payload/usr/share/locale/." "$pkgdir/usr/lib/rpd-l10n/"
  install -Dm644 "$mate_payload/usr/share/doc/mate-polkit/copyright" \
    "$pkgdir/usr/share/licenses/rpd-gentoo/mate-polkit"
  cp -a "$startdir/staged/." "$srcdir/camera-image/." "$pkgdir/"
  install -d "$pkgdir/usr/lib/rpd-compat"
  cp -a "$srcdir/libxml-image/usr/lib/rpd-compat/"libxml2.so.2* "$pkgdir/usr/lib/rpd-compat/"
  install -m755 "$srcdir/pipanel-build/src/librpcc_pipanel.so" \
    "$pkgdir/usr/lib/aarch64-linux-gnu/rpcc/librpcc_pipanel.so"
  install -m755 "$srcdir/pi-greeter-gentoo" "$pkgdir/usr/bin/pi-greeter"
  install -m755 "$srcdir/libsmenu.so" "$pkgdir/usr/lib/aarch64-linux-gnu/wf-panel-pi/libsmenu.so"
  install -Dm755 "$srcdir/raspi-config/raspi-config" "$pkgdir/usr/bin/raspi-config"
  install -Dm755 "$startdir/session/rpd-openrc-config" "$pkgdir/usr/libexec/rpd-openrc-config"
  install -Dm644 "$srcdir/raspi-config/LICENSE" "$pkgdir/usr/share/licenses/rpd-gentoo/raspi-config"
  install -m755 "$srcdir/gui-updater-gentoo" "$pkgdir/usr/bin/gui-updater"
  install -Dm644 "$srcdir/gui-updater/data/gui-updater.ui" "$pkgdir/usr/share/gui-updater/gui-updater.ui"
  install -Dm644 "$srcdir/pplug-updater/data/lxplug-updater.ui" "$pkgdir/usr/share/wf-panel-pi/ui/lxplug-updater.ui"
  install -m755 "$srcdir/libbluetooth.so" "$pkgdir/usr/lib/aarch64-linux-gnu/wf-panel-pi/libbluetooth.so"
  install -m755 "$srcdir/libupdater.so" "$pkgdir/usr/lib/aarch64-linux-gnu/wf-panel-pi/libupdater.so"
  install -m755 "$srcdir/rpcc-build/src/rpcc" "$pkgdir/usr/bin/rpcc"
  install -m755 "$srcdir/rasputin-build/src/librpcc_rasputin.so" \
    "$pkgdir/usr/lib/aarch64-linux-gnu/rpcc/librpcc_rasputin.so"
  # Raspberry Pi's hotspot dialog is a downstream libnma addition.
  local panel_lib="$pkgdir/usr/lib/aarch64-linux-gnu/wf-panel-pi/libnetman.so"
  local private_lib=/usr/lib/rpd-compat/libnma.so.0
  test -f "$pkgdir$private_lib"
  patchelf --set-soname libnma-rpd.so.0 "$pkgdir${private_lib}.0.0"
  patchelf --replace-needed libnma.so.0 "$private_lib" "$panel_lib"
  patchelf --print-needed "$panel_lib" | grep -Fx "$private_lib"
  DESTDIR="$pkgdir" meson install --no-rebuild -C "$srcdir/bookshelf-build"
  DESTDIR="$pkgdir" meson install --no-rebuild -C "$srcdir/kmsxx-build"
  install -Dm644 "$srcdir/kms++-0~git20250807.1813ada/LICENSE" "$pkgdir/usr/share/licenses/rpd-gentoo/kmsxx"
  install -Dm644 "$srcdir/pidng-4.0.9/LICENSE" "$pkgdir/usr/share/licenses/rpd-gentoo/pidng"
  local site_packages
  site_packages=$("$RPD_PYTHON" -c 'import sysconfig; print(sysconfig.get_path("platlib"))')
  mkdir -p "$pkgdir$site_packages"
  mv "$pkgdir/usr/lib/python3/dist-packages/"* "$pkgdir$site_packages/"
  rmdir "$pkgdir/usr/lib/python3/dist-packages" "$pkgdir/usr/lib/python3"
  for wheel in "$srcdir"/simplejpeg-*.whl "$srcdir"/pidng-4.0.9/dist/*.whl; do
    "$RPD_PYTHON" -m installer --destdir="$pkgdir" "$wheel"
  done
  install -Dm644 "$srcdir/bookshelf/debian/copyright" "$pkgdir/usr/share/licenses/rpd-gentoo/rp-bookshelf"
  "$RPD_PYTHON" -m installer --destdir="$pkgdir" "$srcdir/thonny-5.0.1-py3-none-any.whl"
  local thonny="$srcdir/thonny-5.0.1"
  install -Dm644 "$thonny/packaging/linux/org.thonny.Thonny.desktop" \
    "$pkgdir/usr/share/applications/org.thonny.Thonny.desktop"
  install -Dm644 "$thonny/packaging/icons/thonny-128x128.png" \
    "$pkgdir/usr/share/icons/hicolor/128x128/apps/thonny.png"
  install -Dm644 "$thonny/LICENSE.txt" "$pkgdir/usr/share/licenses/rpd-gentoo/thonny"
  install -d "$pkgdir/usr/share/licenses/$pkgname"
  install -Dm644 "$srcdir/libxml2-2.13.9/Copyright" "$pkgdir/usr/share/licenses/$pkgname/libxml2"
  find "$pkgdir/usr" -type f -print0 | while IFS= read -r -d '' file; do
    [[ $(od -An -v -N4 -tx1 -- "$file") == ' 7f 45 4c 46' ]] || continue
    local needed
    needed=$(patchelf --print-needed "$file" 2>/dev/null) || continue
    if grep -Fxq libxml2.so.2 <<< "$needed"; then
      patchelf --add-rpath /usr/lib/rpd-compat "$file"
    fi
  done
  for name in $(<"$startdir/vendor.list"); do
    license_file="$pkgdir/usr/share/doc/$name/copyright"
    if [[ -f $license_file ]]; then
      install -m644 "$license_file" "$pkgdir/usr/share/licenses/$pkgname/$name"
    fi
  done
}

case "$phase" in
  prepare) patch_sources ;;
  compile) build_payload ;;
  install) install_payload ;;
  *) exit 2 ;;
esac
