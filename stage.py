#!/usr/bin/env python3
"""Stage the verified ARM64 vendor payload and Gentoo session files."""
import argparse
import concurrent.futures
import gzip
import hashlib
from html.parser import HTMLParser
import json
import re
import shutil
import shlex
import subprocess
import tempfile
from pathlib import Path

KIT = Path(__file__).resolve().parent


def digest(data):
    return hashlib.sha256(data).hexdigest()


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def signed_packages(lock):
    with tempfile.TemporaryDirectory() as home:
        release = run("gpg", "--homedir", home, "--batch", "--no-default-keyring",
                      "--keyring", str(KIT / "raspberrypi-archive.gpg"), "--decrypt",
                      str(KIT / "InRelease"), stdout=subprocess.PIPE).stdout
    if digest((KIT / "InRelease").read_bytes()) != lock["inrelease_sha256"]:
        raise ValueError("InRelease differs from the source lock")
    matches = re.search(rb"(?m)^SHA256:\n((?: [^\n]+\n)+)", release)
    if not matches:
        raise ValueError("Missing signed SHA256 index")
    signed_files = {name: (checksum, int(size)) for checksum, size, name
                    in (line.split() for line in matches[1].decode().splitlines())}
    data = gzip.decompress((KIT / "Packages.arm64.gz").read_bytes())
    if (digest(data), len(data)) != signed_files["main/binary-arm64/Packages"]:
        raise ValueError("Package index differs from signed release")
    records = {}
    for paragraph in data.decode().split("\n\n"):
        fields = dict(re.findall(r"^([\w-]+): (.*)$", paragraph, re.M))
        if "Package" in fields and fields["Architecture"] in {"arm64", "all"}:
            records[fields["Package"]] = {key.lower(): fields[key] for key in
                                          ("Version", "Architecture", "Filename", "SHA256", "Size")}
    for name, entry in lock["packages"].items():
        if records[name] != entry:
            raise ValueError(f"Locked metadata differs from signed index for {name}")


def extract(item, base, scratch):
    name, entry = item
    area = scratch / name
    area.mkdir()
    deb = area / "package.deb"
    run("curl", "--fail", "--silent", "--show-error", "--location",
        "--retry", "3", "--max-time", "300", base + entry["filename"], "-o", str(deb))
    data = deb.read_bytes()
    if len(data) != int(entry["size"]) or digest(data) != entry["sha256"]:
        raise ValueError(f"Checksum or length mismatch for {name}")
    root = area / "root"
    run("dpkg-deb", "-x", str(deb), str(root))
    return name, root


def target_path(path):
    location = path.as_posix()
    if location in {
        "usr/lib/aarch64-linux-gnu/libnma.so.0",
        "usr/lib/aarch64-linux-gnu/libnma.so.0.0.0",
    }:
        return Path("usr/lib/rpd-compat") / path.name
    if path.parts[:2] == ("opt", "WidevineCdm"):
        return Path("usr/lib64/chromium-browser") / path.relative_to("opt")
    if location == "usr/share/firefox/distribution/distribution.ini":
        return Path("usr/share/doc/rpd-gentoo/firefox/distribution.ini")
    if path.parts[:4] == ("usr", "share", "firefox", "distribution"):
        return Path("usr/lib64/firefox") / path.relative_to("usr/share/firefox")
    if location in {"usr/bin/rpi-connect", "usr/sbin/rpi-connect"}:
        return Path("usr/libexec/rpd-rpi-connect")
    if location.startswith("usr/sbin/"):
        return Path("usr/bin") / path.relative_to("usr/sbin")
    if location.startswith("usr/lib/systemd/"):
        return Path("usr/share/rpd-gentoo/upstream-units") / path.name
    return path


def copy_vendor(name, src, dest):
    for source in sorted(src.rglob("*")):
        if not source.is_symlink() and source.is_dir():
            continue
        relative = source.relative_to(src)
        if name in {"gui-pkinst", "pi-package", "pi-package-session", "rp-prefapps"} and (
            relative.parts[:2] in {("usr", "bin"), ("usr", "libexec"), ("usr", "lib"),
                                   ("usr", "sbin")} or
            relative.parts[:3] in {("usr", "share", "dbus-1"), ("usr", "share", "man")}
        ):
            continue
        if relative.parts[:2] == ("lib", "systemd"):
            relative = Path("usr") / relative
        if relative.parts[:3] == ("usr", "lib", "systemd") and (
            name != "rpi-connect" or relative.name not in
            {"rpi-connect.service", "rpi-connect-wayvnc.service"}
        ):
            continue
        if relative.parts[:3] in {
            ("usr", "share", "lintian"), ("usr", "share", "polkit-1")
        }:
            continue
        if relative.parts[0] == "etc" and relative.as_posix() not in {
            "etc/lightdm/pi-greeter.conf", "etc/xdg/pcmanfm/default/pcmanfm.conf",
            "etc/rpi-connect/wayvnc.config", "etc/chromium/bookmarks.html"
        }:
            continue
        if name == "rpi-firefox-mods" and relative.name == "raspberrypi.js":
            # The upstream legacy override disables Firefox's insecure-download check.
            continue
        if relative.parts[0] not in {"usr", "etc"} and relative.parts[:2] != ("opt", "WidevineCdm"):
            raise ValueError(f"Unexpected payload path in {name}: {relative}")
        target = dest / target_path(relative)
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.exists() or target.is_symlink():
            identical = (target.is_symlink() and source.is_symlink()
                         and target.readlink() == source.readlink())
            if not target.is_symlink() and not source.is_symlink():
                identical = target.read_bytes() == source.read_bytes()
            if not identical:
                raise ValueError(f"Conflicting file from {name}: {relative}")
            continue
        shutil.copy2(source, target, follow_symlinks=False)


class BrowserBookmarks(HTMLParser):
    def __init__(self):
        super().__init__()
        self.entries = []
        self.url = None
        self.title = ""

    def handle_starttag(self, tag, attrs):
        if tag == "a":
            self.url = dict(attrs).get("href")
            self.title = ""

    def handle_data(self, data):
        if self.url:
            self.title += data

    def handle_endtag(self, tag):
        if tag == "a" and self.url:
            if self.url.startswith("https://") and self.title.strip():
                self.entries.append({"name": self.title.strip(), "url": self.url})
            self.url = None


def install_session(root):
    files = {
        "rpd-pi-apps": "usr/bin/rpd-pi-apps",
        "rpd-pi-apps.desktop": "usr/share/applications/rpd-pi-apps.desktop",
        "rpd-gentoo-session": "usr/bin/rpd-gentoo-session",
        "raspi-config.desktop": "usr/share/applications/raspi-config.desktop",
        "rpd-hardware": "usr/bin/rpd-hardware",
        "rpd-provision-user": "usr/bin/rpd-provision-user",
        "piclone": "usr/bin/piclone",
        "piclone.desktop": "usr/share/applications/piclone.desktop",
        "rpi-connect-env": "usr/bin/rpi-connect-env",
        "rpd-bluetooth": "usr/bin/rpd-bluetooth",
        "rpd-system-upgrade": "usr/bin/rpd-system-upgrade",
        "rpd-system-updates.desktop": "usr/share/applications/rpd-system-updates.desktop",
        "rpd-keyboard-layout": "usr/bin/rpd-keyboard-layout",
        "rpd-osk": "usr/bin/rpd-osk",
        "rpd-session-process": "usr/libexec/rpd-session-process",
        "rpd-session-launch": "usr/libexec/rpd-session-launch",
        "rpd-save-session-environment": "usr/libexec/rpd-save-session-environment",
        "rpd-connect-session": "usr/libexec/rpd-connect-session",
        "rpi-connect": "usr/bin/rpi-connect",
        "rpd-emerge-updates": "usr/bin/rpd-emerge-updates",
        "rpd-emerge-install": "usr/bin/rpd-emerge-install",
        "rpd-openrc-reboot": "usr/bin/rpd-openrc-reboot",
        "rp-prefapps": "usr/bin/rp-prefapps",
        "pi-packages": "usr/bin/pi-packages",
        "pi-package": "usr/bin/pi-package",
        "gui-pkinst": "usr/bin/gui-pkinst",
        "rpd-desktop": "usr/bin/rpd-desktop",
        "lxsession-desktop.conf": "etc/xdg/lxsession/rpd-x/desktop.conf",
        "desktop-items-0.conf": "etc/xdg/pcmanfm/default/desktop-items-0.conf",
        "rpd-screens.desktop": "usr/share/rpd-gentoo/applications/rpd-screens.desktop",
        "piwiz": "usr/bin/piwiz",
        "rpd-setup-launcher": "usr/bin/rpd-setup-launcher",
        "piwiz.desktop": "usr/share/applications/piwiz.desktop",
        "browser-choice": "usr/bin/browser-choice",
        "rpd-chromium": "usr/bin/rpd-chromium",
        "rpd-chromium.desktop": "usr/share/applications/rpd-chromium.desktop",
        "browser-choice.desktop": "usr/share/applications/browser-choice.desktop",
        "rpd-gentoo.desktop": "usr/share/wayland-sessions/rpd-gentoo.desktop",
        "autostart": "etc/xdg/rpd-gentoo/labwc/autostart",
        "rc.xml": "etc/xdg/rpd-gentoo/labwc/rc.xml",
        "gtk-settings.ini": "etc/xdg/rpd-gentoo/gtk-3.0/settings.ini",
        "xsettingsd.conf": "etc/xdg/rpd-gentoo/xsettingsd.conf",
        "wf-panel-pi.ini": "etc/xdg/wf-panel-pi/wf-panel-pi.ini",
        "lightdm.conf": "etc/lightdm/lightdm.conf.d/60-rpd-gentoo.conf",
    }
    for name, location in files.items():
        target = root / location
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(KIT / "session" / name, target)
        target.chmod(0o755 if location.startswith(("usr/bin/", "usr/libexec/")) or name == "autostart" else 0o644)

    lightdm_sessions = root / "usr/share/rpd-gentoo/wayland-sessions"
    lightdm_sessions.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(root / "usr/share/wayland-sessions/rpd-gentoo.desktop",
                    lightdm_sessions / "rpd-gentoo.desktop")

    # These desktop IDs otherwise expose X11 or another compositor's tools in this session.
    overrides = root / "usr/share/rpd-gentoo/applications"
    overrides.mkdir(parents=True, exist_ok=True)
    for filename in ("lxrandr.desktop", "arandr.desktop", "lxqt-config-monitor.desktop",
                     "xfce-display-settings.desktop"):
        (overrides / filename).write_text("[Desktop Entry]\nType=Application\nName=Screens\n"
                                          "Exec=rpcc screens\nNoDisplay=true\n")

    unit_dir = root / "usr/share/rpd-gentoo/upstream-units"
    commands = {}
    for unit in ("rpi-connect", "rpi-connect-wayvnc"):
        lines = (unit_dir / f"{unit}.service").read_text().replace("\\\n", " ").splitlines()
        starts = [shlex.split(line.split("=", 1)[1]) for line in lines if line.startswith("ExecStart=")]
        if len(starts) != 1 or not starts[0] or not starts[0][0].startswith("/"):
            raise ValueError(f"Unexpected Connect command in {unit}")
        commands[unit] = starts[0]
    shutil.rmtree(unit_dir)
    (unit_dir.parent / "connect-commands.json").write_text(json.dumps(commands, indent=2) + "\n")
    binaries = root / "usr/bin"
    if (binaries / "rpi-connectd").exists():
        # The upstream daemon remains at the path used by its service command.
        (binaries / "rpi-connectd").chmod(0o755)

    # The pinned Connect plugin checks Debian's package database before showing its icon.
    # Replace only the exact NUL-terminated commands in the verified payload.
    connect = root / "usr/lib/aarch64-linux-gnu/wf-panel-pi/libconnect.so"
    payload = connect.read_bytes()
    for package in ("rpi-connect", "rpi-connect-lite"):
        old = f"dpkg -l {package} | tail -n 1 | cut -d ' ' -f 1 | grep -q i".encode() + b"\0"
        new = f"test -x /usr/bin/{package}".encode() + b"\0"
        if payload.count(old) != 1 or len(new) > len(old):
            raise ValueError(f"Unexpected Connect plugin package probe for {package}")
        payload = payload.replace(old, new.ljust(len(old), b"\0"), 1)
    connect.write_bytes(payload)

    # Use a dedicated icon name so other GTK icon themes cannot select GNOME's menu emblem.
    for plugin in ("libsmenu.so", "libnmenu.so"):
        menu = connect.with_name(plugin)
        payload = menu.read_bytes()
        old_icon, pi_icon = b"\0start-here\0", b"\0rp-pi-menu\0"
        if payload.count(old_icon) != 1:
            raise ValueError(f"Unexpected menu icon reference in {plugin}")
        menu.write_bytes(payload.replace(old_icon, pi_icon, 1))

    icons = root / "usr/share/icons"
    for source in sorted((icons / "PiXtrix").glob("*/places/start-here.*")):
        target = icons / "hicolor" / source.relative_to(icons / "PiXtrix").parent / (
            "rp-pi-menu" + source.suffix
        )
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)

    replacements = {
        "etc/lightdm/pi-greeter.conf": {"/usr/share/rpd-wallpaper/RPiSystem.png":
                                      "/usr/share/rpd-wallpaper/sunrise.jpg",
                                      "/usr/share/raspberrypi-artwork/raspberry-pi-logo.png":
                                      "/usr/share/rpd-wallpaper/raspberry-pi-logo.png"},
        "etc/xdg/pcmanfm/default/pcmanfm.conf": {"x-terminal-emulator": "lxterminal",
                                                "single_click=0": "single_click=1",
                                                "big_icon_size=48": "big_icon_size=32",
                                                "wallpaper_mode=0": "wallpaper_mode=crop\nwallpaper=/usr/share/rpd-wallpaper/sunrise.jpg"},
    }
    for location, edits in replacements.items():
        path = root / location
        text = path.read_text()
        for before, after in edits.items():
            if before not in text:
                raise ValueError(f"Expected {before!r} in {location}")
            text = text.replace(before, after)
        path.write_text(text)

    # Run the benchmark body as a function so its returns determine the exit status.
    sd_test = root / "usr/share/agnostics/sdtest.sh"
    shebang, separator, body = sd_test.read_text().partition("\n")
    if not separator or not shebang.startswith("#!") or not body.strip():
        raise ValueError(f"Unexpected shell script format in {sd_test}")
    body = body.rstrip("\n")
    sd_test.write_text(
        f'{shebang}\nrpd_sdtest_main() {{\n{body}\n}}\nrpd_sdtest_main "$@"\n'
    )

    greeters = root / "usr/share/xgreeters"
    greeters.mkdir(parents=True, exist_ok=True)
    (greeters / "pi-greeter-x.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Raspberry Pi Greeter\n"
        "Exec=/usr/bin/pi-greeter\n",
        encoding="utf-8",
    )
    (greeters / "pi-greeter-labwc.desktop").unlink(missing_ok=True)
    (root / "usr/bin/lp-connection-editor").symlink_to("nm-connection-editor")
    bookmarks = BrowserBookmarks()
    bookmarks.feed((root / "etc/chromium/bookmarks.html").read_text())
    if not bookmarks.entries:
        raise ValueError("Raspberry Pi Chromium bookmarks are empty")
    policy_dir = root / "etc/chromium/policies/managed"
    policy_dir.mkdir(parents=True)
    policy = {"ManagedBookmarks": [{"toplevel_name": "Raspberry Pi"}, *bookmarks.entries]}
    (policy_dir / "rpd-gentoo-bookmarks.json").write_text(json.dumps(policy, indent=2) + "\n")

    camera_init = root / "usr/lib/python3/dist-packages/picamera2/__init__.py"
    text = camera_init.read_text()
    line = '    dirs = [\n'
    if line not in text:
        raise ValueError("Picamera2 pipeline configuration lookup changed")
    camera_init.write_text(text.replace(line, line +
        '        "/usr/lib/rpd-camera/share/libcamera/pipeline/rpi/" + platform_dir,\n', 1))
    docs = root / "usr/share/doc/rpd-gentoo"
    docs.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(KIT / "upstream-lock.json", docs / "upstream-lock.json")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("stage", type=Path)
    parser.add_argument("--check-index", action="store_true")
    parser.add_argument("--extracted", type=Path,
                        help="Use existing unpacked fixtures for a staging-only test")
    args = parser.parse_args()
    lock = json.loads((KIT / "upstream-lock.json").read_text())
    if (KIT / "vendor.list").read_text().split() != list(lock["packages"]):
        raise ValueError("Vendor list differs from upstream lock")
    signed_packages(lock)
    if args.check_index:
        return

    args.stage.mkdir()
    if args.extracted:
        for name in lock["packages"]:
            source = args.extracted / name / "data"
            if not source.is_dir():
                raise FileNotFoundError(source)
            copy_vendor(name, source, args.stage)
    else:
        with tempfile.TemporaryDirectory() as scratch:
            with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
                for name, root in pool.map(
                    lambda item: extract(item, lock["base_url"], Path(scratch)),
                    lock["packages"].items(),
                ):
                    copy_vendor(name, root, args.stage)
    install_session(args.stage)


if __name__ == "__main__":
    main()
