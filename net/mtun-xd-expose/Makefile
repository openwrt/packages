# SPDX-License-Identifier: MIT
#
# Optional MTUN-XD package: 80-port adapters for nginx-fronted firmware and
# uhttpd builds without raw stream proxy support.  Keeping these helpers out of
# the regular backend package avoids silently changing port 80 on install.
# All files are carried in files/; no external source archive or hash is needed.

include $(TOPDIR)/rules.mk

PKG_NAME:=mtun-xd-expose
PKG_VERSION:=1.2.11
PKG_RELEASE:=1

PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=Lima Droid <ggooggllee888888@gmail.com>

include $(INCLUDE_DIR)/package.mk

define Package/mtun-xd-expose
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Web Servers/Proxies
  TITLE:=Optional 80-port adapters for MTUN-XD
  URL:=https://github.com/OpenWrt-MTUN-XD/OpenWrt-MTUN-XD
  DEPENDS:=+mtun-xd
  PKGARCH:=all
endef

define Package/mtun-xd-expose/description
  Optional nginx and HAProxy adapters used by `mtun-xd expose on` when uhttpd
  has no native raw stream proxy.  They are only invoked after an explicit
  expose action and never change port 80 during installation or boot.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Compile
endef

define Package/mtun-xd-expose/install
	$(INSTALL_DIR) $(1)/usr/share/mtun-xd
	$(INSTALL_BIN) ./files/usr/share/mtun-xd/mihomo-haproxy.sh $(1)/usr/share/mtun-xd/mihomo-haproxy.sh
	$(INSTALL_BIN) ./files/usr/share/mtun-xd/mihomo-kwrt-nginx.sh $(1)/usr/share/mtun-xd/mihomo-kwrt-nginx.sh
	$(INSTALL_DIR) $(1)/usr/share/doc/mtun-xd-expose
	$(INSTALL_DATA) ./LICENSE $(1)/usr/share/doc/mtun-xd-expose/LICENSE
endef

define Package/mtun-xd-expose/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
case "$${1:-}" in
	upgrade*) exit 0 ;;
esac
if [ -x /usr/sbin/mtun-xd ]; then
	/usr/sbin/mtun-xd expose off >/dev/null 2>&1 || true
fi
exit 0
endef

$(eval $(call BuildPackage,mtun-xd-expose))
