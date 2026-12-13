# Raspberry Pi Desktop for Gentoo OpenRC ARM64

This kit ports the Raspberry Pi OS Trixie desktop snapshot from the supplied
Arch workflow to a bootable Gentoo ARM64 system with OpenRC, glibc, and elogind.
It targets Raspberry Pi 5 hardware with working DRM/KMS and a mounted Raspberry
Pi firmware partition. The workflow produces an offline Portage repository for
use with the existing kernel and bootloader.

| Area | What the package includes |
| --- | --- |
| Desktop | labwc, XWayland, LightDM with the Pi greeter, wf-panel-pi, PCManFM, PiXtrix, wallpapers, screenshot and shutdown tools, and Raspberry Pi Control Centre. |
| Services | OpenRC integration for D-Bus, elogind, LightDM, NetworkManager, and BlueZ. The Wayland session starts PipeWire, WirePlumber, and Squeekboard as the signed-in user. |
| Software | Portage update applet and GUI, package browser, Recommended Software, and Pi-Apps with Gentoo package atoms. |
| Hardware and setup | Raspberry Pi firmware settings, the setup wizard and local user provisioning, and an SD Card Copier for equal-size unmounted disks. |
| Camera | Raspberry Pi libcamera and rpicam-apps, Picamera2, KMS preview, PiDNG, and Python 3.14 bindings. |
| Apps and browsers | Thonny, Pi Bookshelf, Firefox, Chromium, Widevine, and Raspberry Pi browser assets. |
| Remote access | Raspberry Pi Connect is opt-in and starts inside the user's Wayland session. |

## Build in GitHub Actions

1. Put the contents of this directory at the root of a GitHub repository.
2. Open **Actions → Raspberry Pi Desktop for Gentoo OpenRC ARM64 → Run workflow**.
3. Download the **rpd-gentoo-arm64-offline** artifact after both the build and
   network-disabled install checks pass.

The workflow defaults to GitHub's ubuntu-24.04-arm runner and the official
gentoo/stage3:arm64-openrc image. Set the runner input to the label of a native
ARM64 self-hosted runner if Chromium or Firefox must be built from source and
the hosted runner runs out of disk or time. The workflow records the stage3
image digest, Gentoo profile, CHOST, and package list. Pass the recorded digest
as the stage_image input to reuse the container base. The Gentoo repository
is synchronized at build time and the resulting snapshot is included.

From the downloaded artifact directory, reassemble and check the archive.

    cat rpd-gentoo-arm64-offline.tar.zst.part-* > rpd-gentoo-arm64-offline.tar.zst
    sha256sum -c rpd-gentoo-arm64-offline.tar.zst.sha256
    tar -I zstd -xf rpd-gentoo-arm64-offline.tar.zst

## Install offline

Run the installer from the extracted directory on the matching ARM64 OpenRC
profile. It uses the bundled Gentoo snapshot if the target has no Gentoo
repository and registers the local overlay and checked source archives.
The bundle accepts ~arm64 packages while resolving the offline transaction
and contains redistributable firmware and the proprietary Widevine CDM.
The installer checks package hashes, uses the local binary repository, and
checks any planned replacement against the build's recorded base packages.

    cd rpd-gentoo-offline
    sudo ./install-offline.sh

Review profile.txt, stage-image.txt, and the Portage plan if the installer
reports a profile, dependency, or USE mismatch. The installation defaults are
in portage/package.use. If binary packages cannot be used on a customized
system, its administrator can adapt the overlay and emerge gui-apps/rpd-gentoo
from source using the bundle's distfiles.

### Enable graphical login

From a console with administrator access, set DISPLAYMANAGER="lightdm" in
/etc/conf.d/display-manager. Enable the system services and start the display
manager when you are ready to switch to the graphical login.

    sudo rc-update add dbus default
    sudo rc-update add elogind boot
    sudo rc-update add display-manager default
    sudo rc-service dbus start
    sudo rc-service elogind start
    sudo rc-service display-manager start

Select **Raspberry Pi Desktop** in LightDM. On a host managed by NetworkManager,
enable and start the NetworkManager OpenRC service. Start and enable the
bluetooth service if Bluetooth should be available at boot.

## Use the port

- Use **System Updates** to sync the Gentoo repository and review a deep world
  update. The panel and GUI updater check the local Portage snapshot. Pi-Apps
  installs through Portage and offers a targeted depclean after deselecting an app.
- Run **sudo rpd-provision-user** from a console to create an account and offer
  the setup wizard at the first desktop login.
- Use **raspi-config --hardware show** and **sudo raspi-config --hardware set
  i2c on** for firmware features. Use **--boot** if the firmware partition uses
  a different mount point. Add i2c-dev to the OpenRC modules configuration if
  it is a loadable kernel module and you need it at boot.
- Run **rpicam-hello --list-cameras** on a Pi with a supported camera attached.
  Picamera2 runs with python3.14.
- Run **rpi-connect on** and **rpi-connect signin** in the desktop session to
  enable Raspberry Pi Connect. Use **rpi-connect off** to disable it.
- Check **chrome://policy** for Raspberry Pi bookmarks and
  **chrome://components** for Widevine. Firefox retains the packaged Raspberry
  Pi extensions when supported by the browser.

## Remove the package

Run **sudo ./uninstall-offline.sh** from the bundle. The script asks Portage to
remove the desktop package. Pass **--remove-unused** to review a full depclean
afterward. If you configured LightDM as the system display manager, make
display-manager changes from a console before removing it.

## Verification

    python3 stage.py /tmp/rpd-unused --check-index

This verifies the signed Raspberry Pi package index and the lock entries. The
workflow also checks source hashes and tests a clean offline merge, desktop
and greeter assets, installed ELF dependencies, camera imports, Thonny, and
the Portage catalog. OpenRC boot, graphical login, camera capture, SD card
cloning, Connect sign-in, and Widevine playback require a Pi for validation.
