EAPI=8

PYTHON_COMPAT=( python3_14 )
inherit gnome2-utils python-single-r1 toolchain-funcs xdg

DESCRIPTION="Raspberry Pi Trixie Wayland desktop adapted for Gentoo OpenRC"
HOMEPAGE="https://github.com/raspberrypi-ui/rpd-metas"
SRC_URI="rpd-gentoo-2026.12.03-r35.tar.zst
    https://download.gnome.org/sources/libxml2/2.13/libxml2-2.13.9.tar.xz"
S="${WORKDIR}/rpd-gentoo"
LICENSE="GPL-2 GPL-3 LGPL-2.1 LGPL-3 MIT BSD Apache-2.0 OFL-1.1
    raspberrypi-widevine"
SLOT="0"
KEYWORDS="~arm64"
IUSE=""
REQUIRED_USE="${PYTHON_REQUIRED_USE}"
RESTRICT="fetch mirror bindist strip test"

RDEPEND="
    ${PYTHON_DEPS}
    !x11-misc/pcmanfm
    !dev-python/thonny
    !media-video/rpicam-apps
    sys-apps/openrc
    sys-apps/portage[python_targets_python3_14]
    sys-auth/elogind
    sys-auth/pambase[elogind]
    sys-apps/dbus
    sys-auth/polkit
    gui-wm/labwc
    x11-misc/lightdm
    x11-base/xorg-server
    x11-base/xwayland
    gui-apps/kanshi
    gui-apps/swayidle
    gui-apps/swaylock
    gui-apps/swaybg
    gui-apps/wlopm
    gui-apps/grim
    gui-apps/slurp
    gui-apps/wl-clipboard
    gui-apps/wayvnc
    gui-apps/squeekboard
    gui-apps/wlr-randr
    x11-misc/xsettingsd
    x11-misc/xdg-user-dirs
    x11-misc/xdg-utils
    x11-misc/qt5ct
    x11-misc/qt6ct
    app-text/hyphen
    sys-apps/xdg-desktop-portal
    gui-libs/xdg-desktop-portal-wlr
    sys-apps/xdg-desktop-portal-gtk
    lxde-base/lxmenu-data
    x11-misc/desktop-file-utils
    x11-libs/gtk+:3[introspection,X,wayland]
    dev-cpp/gtkmm:3.0
    gui-libs/gtk-layer-shell
    dev-libs/libdbusmenu[gtk3]
    lxde-base/menu-cache
    net-libs/libnma
    app-crypt/gcr:4
    app-crypt/libsecret
    gnome-base/gnome-keyring
    gnome-base/gvfs
    gnome-base/dconf
    gnome-base/gsettings-desktop-schemas
    x11-libs/gdk-pixbuf[jpeg,introspection]
    gnome-base/librsvg
    x11-themes/adwaita-icon-theme
    media-fonts/noto
    media-fonts/liberation-fonts
    x11-misc/shared-mime-info
    sys-process/procps
    sys-apps/util-linux
    dev-libs/libxml2
    app-text/xmlstarlet
    dev-libs/newt
    sys-libs/ncurses
    net-misc/networkmanager
    gnome-extra/nm-applet
    net-wireless/bluez
    net-wireless/wpa_supplicant
    net-wireless/iw
    net-wireless/wireless-regdb
    net-fs/nfs-utils
    net-fs/samba
    sys-kernel/linux-firmware
    media-video/pipewire[sound-server]
    media-video/wireplumber
    media-libs/libpulse
    media-sound/alsa-utils
    media-sound/pavucontrol
    app-misc/brightnessctl
    net-print/cups
    net-print/cups-filters
    net-print/cups-browsed
    net-print/cups-pk-helper
    app-admin/system-config-printer
    sys-apps/accountsservice
    sys-apps/gnome-disk-utility
    app-editors/mousepad
    app-text/atril
    app-text/evince
    lxde-base/lxtask
    sci-calculators/galculator
    app-arch/xarchiver
    x11-terms/lxterminal
    media-video/rpi-imager
    sys-block/fio
    app-dicts/myspell-en
    app-dicts/words
    dev-util/geany
    www-client/firefox
    www-client/chromium[wayland,widevine]
    media-video/vlc
    media-libs/libcamera
    media-libs/libpisp
    dev-libs/boost
    x11-libs/libdrm
    media-libs/libepoxy
    media-libs/libexif
    virtual/jpeg
    media-libs/libpng
    media-libs/tiff
    dev-libs/libyaml
    net-misc/curl
    net-libs/gnutls
    dev-qt/qtbase:6[gui,widgets]
    dev-qt/qtwayland:6
    dev-libs/wayland
    dev-libs/wayland-protocols
    dev-lang/tk
    dev-vcs/git
    dev-embedded/openocd
    media-libs/gst-plugins-base
    media-libs/gst-plugins-good
    media-libs/gst-plugins-bad
    media-plugins/gst-plugins-libav
    media-video/ffmpeg
    media-libs/mesa[vulkan]
    dev-util/vulkan-tools
    x11-apps/xinput
    x11-misc/xkeyboard-config
    dev-libs/libinput
    dev-libs/libevdev
    net-misc/openssh
    app-admin/sudo
    sys-apps/shadow
    sys-apps/net-tools
    app-admin/fakeroot
    virtual/udev
    gui-libs/display-manager-init
    dev-libs/glib:2
    x11-libs/libX11
    x11-libs/libxkbcommon
    sys-boot/plymouth
    dev-libs/libpeas:0
    dev-libs/dbus-glib
    x11-libs/libnotify
    gnome-extra/zenity
    dev-libs/nspr
    dev-libs/libfmt
    media-libs/openexr
    $(python_gen_cond_dep '
        dev-python/pygobject[${PYTHON_USEDEP}]
        dev-python/PyQt5[${PYTHON_USEDEP}]
        dev-python/pyopengl[${PYTHON_USEDEP}]
        dev-python/pygame[${PYTHON_USEDEP}]
        dev-python/pyserial[${PYTHON_USEDEP}]
        dev-python/pip[${PYTHON_USEDEP}]
        dev-python/numpy[${PYTHON_USEDEP}]
        dev-python/packaging[${PYTHON_USEDEP}]
        dev-python/jedi[${PYTHON_USEDEP}]
        dev-python/setuptools[${PYTHON_USEDEP}]
        dev-python/pylint[${PYTHON_USEDEP}]
        dev-python/docutils[${PYTHON_USEDEP}]
        dev-python/mypy[${PYTHON_USEDEP}]
        dev-python/asttokens[${PYTHON_USEDEP}]
        dev-python/send2trash[${PYTHON_USEDEP}]
        dev-python/wheel[${PYTHON_USEDEP}]
        dev-python/av[${PYTHON_USEDEP}]
        dev-python/libarchive-c[${PYTHON_USEDEP}]
        dev-python/piexif[${PYTHON_USEDEP}]
        dev-python/pillow[${PYTHON_USEDEP}]
        dev-python/tqdm[${PYTHON_USEDEP}]
        dev-python/jsonschema[${PYTHON_USEDEP}]
        dev-python/python-prctl[${PYTHON_USEDEP}]
        dev-python/openexr[${PYTHON_USEDEP}]
    ')
"
DEPEND="${RDEPEND}"
BDEPEND="
    ${PYTHON_DEPS}
    app-arch/dpkg
    app-arch/unzip
    app-arch/zstd
    dev-build/meson
    dev-build/ninja
    dev-util/patchelf
    virtual/pkgconfig
    $(python_gen_cond_dep '
        dev-python/build[${PYTHON_USEDEP}]
        dev-python/installer[${PYTHON_USEDEP}]
        dev-python/jinja2[${PYTHON_USEDEP}]
        dev-python/ply[${PYTHON_USEDEP}]
        dev-python/pybind11[${PYTHON_USEDEP}]
        dev-python/pyyaml[${PYTHON_USEDEP}]
    ')
"

src_unpack() {
    default
    mkdir "${WORKDIR}/sources" || die
    (
        cd "${WORKDIR}/sources" || exit
        source "${S}/ports/upstream-sources.sh" || exit
        for index in "${!source[@]}"; do
            ref=${source[index]}
            name=${ref%%::*}
            [[ ${name} != "${ref}" ]] || name=${ref##*/}
            printf '%s  %s\n' "${sha256sums[index]}" "${S}/distfiles/${name}" |
                sha256sum --check --status || exit 1
            case " ${noextract[*]} " in
                *" ${name} "*) cp -- "${S}/distfiles/${name}" . || exit ;;
                *) unpack "${S}/distfiles/${name}" || exit ;;
            esac
        done
        mv ../libxml2-2.13.9 . || exit
    ) || die "Could not unpack the pinned Raspberry Pi sources"
}

rpd_build_phase() {
    export CC=$(tc-getCC) CXX=$(tc-getCXX)
    python_setup
    export RPD_PYTHON=${EPYTHON}
    local jobs=${RPD_JOBS:-2}
    bash "${S}/ports/build-payload.sh" "$1" "${S}" "${WORKDIR}/sources" "${D}" "${jobs}" ||
        die "Raspberry Pi Desktop $1 phase failed"
}

src_prepare() {
    default
    rpd_build_phase prepare
}

src_compile() {
    rpd_build_phase compile
}

src_install() {
    rpd_build_phase install
    python_fix_shebang "${D}/usr/bin" "${D}/usr/libexec"
}

pkg_preinst() {
    gnome2_schemas_savelist
}

pkg_postinst() {
    xdg_pkg_postinst
    gnome2_schemas_update
}

pkg_postrm() {
    xdg_pkg_postrm
    gnome2_schemas_update
}
