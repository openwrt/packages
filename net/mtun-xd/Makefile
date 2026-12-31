# SPDX-License-Identifier: MIT
#
# MTUN-XD backend package (OpenWrt packages feed layout).
#
# The package ships the engine, init/hotplug integration, policy wrappers and
# defaults.  It deliberately contains no LuCI assets and no runtime binaries:
# Mihomo, MetaCubeXD and the browser configuration tool are separate runtime
# components fetched only after an explicit user opt-in.
# All integration files live in files/ next to this Makefile; there is no
# external source archive, so no PKG_SOURCE / PKG_MIRROR_HASH is defined.

include $(TOPDIR)/rules.mk

PKG_NAME:=mtun-xd
PKG_VERSION:=1.2.11
PKG_RELEASE:=1

PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=Lima Droid <ggooggllee888888@gmail.com>

include $(INCLUDE_DIR)/package.mk

define Package/mtun-xd
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Web Servers/Proxies
  TITLE:=MTUN-XD Mihomo management backend
  URL:=https://github.com/OpenWrt-MTUN-XD/OpenWrt-MTUN-XD
  DEPENDS:=+curl +ca-bundle +kmod-tun
  PKGARCH:=all
endef

define Package/mtun-xd/description
  MTUN-XD backend: policy command wrapper, procd services, WAN hotplug guard,
  UCI defaults and the on-demand runtime installer used by LuCI.  Installing
  this package does not download Mihomo, MetaCubeXD or the configuration tool;
  the user must explicitly start the runtime setup from LuCI or the CLI.
endef

define Package/mtun-xd/conffiles
/etc/config/mtun-xd
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Compile
endef

define Package/mtun-xd/install
	$(INSTALL_DIR) $(1)/etc/config $(1)/etc/init.d $(1)/etc/hotplug.d/iface
	$(INSTALL_CONF) ./files/etc/config/mtun-xd $(1)/etc/config/mtun-xd
	$(INSTALL_BIN) ./files/etc/init.d/mihomo $(1)/etc/init.d/mihomo
	$(INSTALL_BIN) ./files/etc/init.d/mtun-xd-selfcheck $(1)/etc/init.d/mtun-xd-selfcheck
	$(INSTALL_BIN) ./files/etc/hotplug.d/iface/90-mtun-xd-wan $(1)/etc/hotplug.d/iface/90-mtun-xd-wan
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/usr/sbin/mtun-xd $(1)/usr/sbin/mtun-xd
	$(INSTALL_DIR) $(1)/usr/libexec/mtun-xd
	$(INSTALL_BIN) ./files/usr/libexec/mtun-xd/* $(1)/usr/libexec/mtun-xd/
	$(INSTALL_DIR) $(1)/usr/share/doc/mtun-xd
	$(INSTALL_DATA) ./LICENSE $(1)/usr/share/doc/mtun-xd/LICENSE
endef

define Package/mtun-xd/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
# No network access, package-manager calls or runtime setup on install.
# pkg-only reinstalls must not migrate expose or touch the port 80 mount.
pkg_only=0
if [ "$${MTUN_XD_PKG_ONLY:-0}" = 1 ] || [ -f /tmp/mtun-xd.pkg-only ]; then
	pkg_only=1
fi
# Restore the historical default: auto-expose port 80 unless explicitly off.
if [ "$$pkg_only" = 0 ] && [ -f /etc/config/mtun-xd ] && [ ! -f /etc/mtun-xd.expose-off ] \
   && command -v uci >/dev/null 2>&1; then
	if [ "$$(uci -q get mtun-xd.main.expose 2>/dev/null)" = "0" ]; then
		uci -q set mtun-xd.main.expose=1 2>/dev/null && uci -q commit mtun-xd 2>/dev/null || true
	fi
fi
/etc/init.d/mtun-xd-selfcheck enable >/dev/null 2>&1 || true
# Refresh the generated panel config.js so MetaCubeXD language/theme follows LuCI
# after upgrading an older runtime; local-only and skipped in pkg-only mode.
if [ "$$pkg_only" = 0 ] && [ -x /usr/sbin/mtun-xd ]; then
	/usr/sbin/mtun-xd seed-panel >/dev/null 2>&1 || true
fi
if [ "$$pkg_only" = 0 ] && [ -x /usr/sbin/mtun-xd ] && [ ! -f /etc/mtun-xd.expose-off ] \
   && command -v uci >/dev/null 2>&1; then
	if [ "$$(uci -q get mtun-xd.main.expose 2>/dev/null)" != "0" ] \
	   && [ -f /etc/mihomo/config.yaml ] && [ -f /etc/mihomo/ui/index.html ] \
	   && [ -f /etc/mihomo/ui/config/index.html ]; then
		/usr/sbin/mtun-xd expose ensure >/dev/null 2>&1 || true
	fi
fi
rm -rf /tmp/luci-indexcache /tmp/luci-indexcache.* /tmp/luci-modulecache 2>/dev/null
exit 0
endef

define Package/mtun-xd/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
case "$${1:-}" in
	upgrade*) exit 0 ;;
esac
# Stop only what this package owns.  Runtime files, config.yaml, GEO data and
# toolpass are intentionally preserved; use `mtun-xd uninstall` explicitly.
/etc/init.d/mtun-xd-selfcheck disable >/dev/null 2>&1 || true
/etc/init.d/mihomo stop >/dev/null 2>&1 || true
if [ -x /usr/sbin/mtun-xd ] && { [ -x /usr/share/mtun-xd/mihomo-haproxy.sh ] || [ -x /usr/share/mtun-xd/mihomo-kwrt-nginx.sh ]; }; then
	/usr/sbin/mtun-xd expose off >/dev/null 2>&1 || true
fi
rm -rf /tmp/luci-indexcache /tmp/luci-modulecache 2>/dev/null
exit 0
endef

$(eval $(call BuildPackage,mtun-xd))
