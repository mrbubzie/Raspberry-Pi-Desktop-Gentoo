#!/usr/bin/env bash
set -eEuo pipefail
trap 'status=$?; printf "Offline verification failed at line %s (exit %s): %s\n" "$LINENO" "$status" "$BASH_COMMAND" >&2' ERR
bundle=$(realpath "$1")
cd "$bundle"
bash "$bundle/install-offline.sh"

for binary in rpd-pi-apps labwc wf-panel-pi pcmanfm rpcc pi-greeter rp-prefapps thonny rpicam-hello rpi-connect pi-packages gui-updater rp-bookshelf piclone raspi-config rpd-setup-launcher rpd-provision-user rpd-chromium rpd-emerge-updates gui-pkinst whiptail fakeroot rpd-system-upgrade rpd-bluetooth; do
  command -v "$binary"
done
session=/usr/share/rpd-gentoo/wayland-sessions/rpd-gentoo.desktop
python3.14 - /usr/share/wayland-sessions/rpd-gentoo.desktop "$session" <<'PYTHON'
from pathlib import Path
import sys

first, second = map(Path, sys.argv[1:])
if first.read_bytes() != second.read_bytes():
    raise SystemExit(f"Wayland session entries differ: {first} and {second}")
PYTHON
grep -Fxq 'Exec=/usr/bin/rpd-gentoo-session' "$session"
grep -Fxq 'X-LightDM-Session-Type=wayland' "$session"
test -x /usr/bin/rpd-gentoo-session
sd_test=/usr/share/agnostics/sdtest.sh
bash -n "$sd_test"
grep -Fxq 'rpd_sdtest_main() {' "$sd_test"
test "$(tail -n 1 "$sd_test")" = 'rpd_sdtest_main "$@"'
test -x /usr/libexec/rpd-mate-authentication-agent
test -r /usr/lib/rpd-l10n/fr/LC_MESSAGES/mate-polkit.mo
grep -aqF /usr/lib/rpd-l10n /usr/libexec/rpd-mate-authentication-agent
package_contents=/var/db/pkg/gui-apps/rpd-gentoo-2026.12.03-r35/CONTENTS
test -f "$package_contents"
if grep -Eq ' /usr/share/locale/.*/mate-polkit[.]mo ' "$package_contents"; then
  echo 'The bundled MATE agent must keep translations in its private directory.' >&2
  exit 1
fi
test -x /usr/bin/rpd-osk
test -x /usr/libexec/rpd-session-process
grep -aqF "On-screen keyboard" /usr/lib/aarch64-linux-gnu/rpcc/librpcc_pipanel.so
test -r /usr/share/pi-greeter/pi-greeter.glade
lightdm_status=0
lightdm_config=$(lightdm --show-config 2>&1) || lightdm_status=$?
printf '%s\n' "$lightdm_config"
if (( lightdm_status > 1 )); then
  exit "$lightdm_status"
fi
# Validate the effective settings even if the config dump returns status 1.
grep -Fq 'sessions-directory=/usr/share/rpd-gentoo/wayland-sessions:' <<< "$lightdm_config"
grep -Eq 'greeter-session=pi-greeter-x$' <<< "$lightdm_config"
grep -Eq 'greeters-directory=.*:/usr/share/xgreeters$' <<< "$lightdm_config"
grep -Fxq 'Exec=/usr/bin/pi-greeter' /usr/share/xgreeters/pi-greeter-x.desktop
grep -Fxq 'xserver-share=false' /etc/lightdm/lightdm.conf.d/60-rpd-gentoo.conf
if ! gsettings list-schemas | grep -Fx 'org.gnome.desktop.interface' >/dev/null; then
  echo 'GSettings could not load the desktop interface schema after installation.' >&2
  exit 1
fi
# The Pi runs the full decode as lightdm. The offline Docker verifier checks
# format detection without relying on nested sandbox support for Glycin.
gio info -a standard::content-type /usr/share/icons/Adwaita/scalable/status/image-missing.svg \
  | grep -Fq 'standard::content-type: image/svg+xml'
grep -aqF 'rpd-wallpaper.jpg' /usr/bin/pi-greeter
grep -Fq '/usr/bin/rpd-pi-apps --recommended' /usr/bin/rp-prefapps
grep -Fq '/usr/bin/rpd-pi-apps --packages' /usr/bin/pi-packages
test -r /usr/share/rpd-wallpaper/sunrise.jpg
test -r /usr/share/rpd-wallpaper/license-trixie.txt
test -r /usr/share/icons/hicolor/24x24/places/rp-pi-menu.png
for menu in libsmenu.so libnmenu.so; do
  grep -aqF 'rp-pi-menu' "/usr/lib/aarch64-linux-gnu/wf-panel-pi/$menu"
done
test -r /usr/share/themes/PiXtrix/gtk-3.0/gtk.css
grep -aqF 'More items' /usr/lib/aarch64-linux-gnu/wf-panel-pi/libsmenu.so
grep -Fxq 'sGtk/FontName=Nunito Sans 10' /etc/xdg/lxsession/rpd-x/desktop.conf
grep -aqF system-software-update-symbolic /usr/lib/aarch64-linux-gnu/wf-panel-pi/libupdater.so
test -r /usr/lib/aarch64-linux-gnu/rpcc/librpcc_about.so
test -r /usr/lib/rpd-compat/libnma.so.0
test -r /usr/lib/aarch64-linux-gnu/rpcc/librpcc_raindrop.so
test -r /usr/share/rpd-gentoo/connect-commands.json
test -x /usr/bin/rpd-keyboard-layout
grep -aqF /usr/bin/rpd-keyboard-layout /usr/lib/aarch64-linux-gnu/rpcc/librpcc_rasputin.so
test -r /usr/share/X11/xkb/rules/evdev.xml
test -x /usr/bin/rpd-desktop
test -r /usr/share/rpd-gentoo/applications/rpd-screens.desktop
test -r /etc/xdg/pcmanfm/default/desktop-items-0.conf
grep -qx 'big_icon_size=32' /etc/xdg/pcmanfm/default/pcmanfm.conf
grep -qx 'tmargin=56' /etc/xdg/pcmanfm/default/desktop-items-0.conf
grep -qx 'single_click=1' /etc/xdg/pcmanfm/default/pcmanfm.conf
panel_config=/etc/xdg/wf-panel-pi/wf-panel-pi.ini
grep -q '^widgets_left=smenu ' "$panel_config"
read -ra launchers <<< "$(sed -n 's/^launchers=//p' "$panel_config")"
test "${#launchers[@]}" -eq 3
for launcher in "${launchers[@]}"; do
  test -r "/usr/share/applications/$launcher.desktop"
done
grep -aqF 'test -x /usr/bin/rpi-connect' /usr/lib/aarch64-linux-gnu/wf-panel-pi/libconnect.so
test -r /usr/share/applications/rpd-system-updates.desktop
test -r /usr/share/gui-updater/gui-updater.ui
test "$(fakeroot -- id -u)" = 0
python3.14 -c 'import gi; gi.require_version("Gdk", "3.0"); from gi.repository import Gdk, GLib'
test -r /usr/share/wf-panel-pi/ui/lxplug-updater.ui
python3.14 - <<'PYTHON'
from pathlib import Path
from xml.etree import ElementTree

for path in sorted(Path("/usr/share/wf-panel-pi/ui").glob("*.ui")):
    try:
        ElementTree.parse(path)
    except ElementTree.ParseError as error:
        raise SystemExit(f"{path}: {error}") from error
PYTHON
grep -aqF /usr/bin/rpd-emerge-install /usr/bin/gui-updater
grep -aqF /usr/bin/rpd-emerge-updates /usr/lib/aarch64-linux-gnu/wf-panel-pi/libupdater.so
grep -aqF /usr/bin/gui-updater /usr/lib/aarch64-linux-gnu/wf-panel-pi/libupdater.so
grep -aqF /usr/bin/rpd-bluetooth /usr/lib/aarch64-linux-gnu/wf-panel-pi/libbluetooth.so
echo 'Checking installed Raspberry Pi ELF dependencies...'
package_paths=$(awk '$1=="obj" { print $2 }' "$package_contents")
link_check_failed=0
while IFS= read -r path; do
  [[ -f $path && ! -L $path ]] || continue
  case "$path" in
    /usr/bin/*|/usr/lib/*|/usr/lib64/*|/usr/libexec/*) ;;
    *) continue ;;
  esac
  [[ $(od -An -v -N4 -tx1 "$path") == ' 7f 45 4c 46' ]] || continue
  if [[ $path == /usr/libexec/rpd-rpi-connect || $path == /usr/bin/rpi-connectd ]] && readelf -d "$path" | grep -Fq "There is no dynamic section"; then
    test -x "$path"
    continue
  fi
  if ! result=$(ldd "$path" 2>&1) || [[ $result == *"not found"* ]]; then
    printf '%s\n' "$path" >&2
    grep -F 'not found' <<< "$result" >&2 || printf '%s\n' "$result" >&2
    link_check_failed=1
  fi
done <<< "$package_paths"
if (( link_check_failed )); then
  exit 1
fi
labwc_binary=$(readlink -f "$(command -v labwc)")
labwc_capabilities=$(getcap "$labwc_binary")
if [[ ${labwc_capabilities#"$labwc_binary "} == cap_sys_nice=ep ]]; then
  # Docker omits CAP_SYS_NICE. Clear it on the disposable container's copy.
  setcap -r "$labwc_binary"
fi
"$labwc_binary" --version
rpicam-hello --version
python3.14 -c "from importlib.metadata import version; print(version('thonny'))"
test -x /sbin/rc-service
test -x /usr/libexec/rpd-openrc-config
python3.14 -c 'import libcamera, picamera2, pykms, simplejpeg, OpenEXR, videodev2; from pidng.core import PICAM2DNG'
test -r /usr/lib64/chromium-browser/WidevineCdm/_platform_specific/linux_arm64/libwidevinecdm.so
test -r /usr/share/doc/rpd-gentoo/firefox/distribution.ini
test -r /etc/chromium/policies/managed/rpd-gentoo-bookmarks.json
raspi-config --hardware --help >/dev/null
rpd-pi-apps --check-catalog
test -r /usr/share/applications/rpd-pi-apps.desktop
grep -q 'Part of raspi-config' /usr/bin/raspi-config
grep -Fxq "NoDisplay=true" /usr/share/applications/piwiz.desktop
if raspi-config nonint --expand-rootfs; then
  echo 'Unsupported Raspberry Pi OS command was exposed.' >&2
  exit 1
fi
piclone --help >/dev/null
