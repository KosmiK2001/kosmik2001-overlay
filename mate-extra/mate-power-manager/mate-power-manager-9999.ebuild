# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2
#
# Live-версия (9999): git master upstream, mate-desktop/mate-power-manager.
# Зависимости, USE-флаги, аргументы configure и фазы совпадают с релизным
# ebuildом ::gentoo 1.28.1-r1, чтобы сборка из исходников не отличалась от
# «натуральной». Установка и dev-цикл (форк, своя ветка, локальный клон) —
# README оверлея, секция «MATE live (9999)».

EAPI=8

# Live-пакеты собираются против релизной 1.28-ветки MATE, а не тянут
# за собой весь DE: иначе eclass взял бы MATE_BRANCH=9999.
MATE_BRANCH="1.28"

inherit mate virtualx

# ВРЕМЕННО: сборка из нашего PR mate-power-manager#439 «brightness: support
# desktops through DDC/CI and a gamma fallback» — ветка brightness-ddc в форке
# KosmiK2001/mate-power-manager. Ветка живёт в форке, поэтому EGIT_REPO_URI тоже
# указывает на форк: в upstream такой ветки нет.
# Когда PR вольют в master — удалить обе строки ниже, и ebuild снова начнёт
# брать upstream (eclass задаёт https://github.com/mate-desktop/mate-power-manager.git).
EGIT_REPO_URI="https://github.com/KosmiK2001/mate-power-manager.git"
EGIT_BRANCH="brightness-ddc"

DESCRIPTION="Session daemon for MATE that makes it easy to manage your laptop or desktop"

LICENSE="FDL-1.1+ GPL-2+ LGPL-2+"
SLOT="0"
KEYWORDS="**"
IUSE="+applet +ddcutil +elogind keyring policykit systemd test wayland"

# configure.ac: --enable-wayland (по умолчанию auto) требует wayland-client и
# wayland-protocols — включает Wayland-бэкенд для ингибиторов/DPMS.

# Interactive testsuite.
RESTRICT="test"

COMMON_DEPEND="
	>=dev-libs/dbus-glib-0.70
	>=dev-libs/glib-2.50:2
	|| (
		media-libs/libcanberra-gtk3
		>=media-libs/libcanberra-0.10[gtk3(-)]
	)
	>=sys-apps/dbus-1
	>=sys-power/upower-0.99.8:=
	>=x11-apps/xrandr-1.3
	>=x11-libs/cairo-1
	>=x11-libs/gdk-pixbuf-2.11:2
	>=x11-libs/gtk+-3.22:3
	x11-libs/libX11
	x11-libs/libXext
	x11-libs/libXrandr
	>=x11-libs/libnotify-0.7:0
	x11-libs/pango
	wayland? (
		dev-libs/wayland
		dev-libs/wayland-protocols
	)
	applet? ( >=mate-base/mate-panel-1.28.0 )
	keyring? ( >=app-crypt/libsecret-0.11 )
	ddcutil? ( >=app-misc/ddcutil-2.0.0 )
"

RDEPEND="${COMMON_DEPEND}
	virtual/libintl
	policykit? ( >=mate-extra/mate-polkit-1.28.0 )
	systemd? ( sys-apps/systemd )
	elogind? ( sys-auth/elogind )
"

BDEPEND="${COMMON_DEPEND}
	app-text/docbook-xml-dtd:4.3
	app-text/yelp-tools
	dev-libs/libxml2
	dev-util/glib-utils
	>=sys-devel/gettext-0.19.8
	virtual/pkgconfig
	x11-base/xorg-proto
"

src_configure() {
	mate_src_configure \
		--enable-compile-warnings=minimum \
		$(use_with keyring libsecret) \
		$(use_enable applet applets) \
		$(use_enable applet applets-in-process) \
		$(use_enable test tests) \
		$(use_enable wayland) \
		$(use_enable ddcutil)
}

src_test() {
	unset DBUS_SESSION_BUS_ADDRESS

	virtx emake check || die "Test phase failed"
}
