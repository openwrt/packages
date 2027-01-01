include $(TOPDIR)/rules.mk

PKG_NAME:=rpcd-acl-aioubus
PKG_VERSION:=0.3.1
PKG_RELEASE:=1

PKG_MAINTAINER:=Max Kristen <max@kristenonline.de>
PKG_LICENSE:=GPL-3.0-or-later
PKG_LICENSE_FILES:=

include $(INCLUDE_DIR)/package.mk

define Package/rpcd-acl-aioubus
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Read-only rpcd ACL and login for Home Assistant
  URL:=https://github.com/kristbaum/aioubus
  DEPENDS:=+rpcd +rpcd-mod-file +rpcd-mod-iwinfo +arp-scan
  USERID:=hass=10001:hass=10001
  PKGARCH:=all
endef

define Package/rpcd-acl-aioubus/description
  Read-only rpcd ACL and login for Home Assistant's OpenWrt (ubus)
  integration, which detects the clients on the network. Creates the
  system user "hass" without a password; set one with "passwd hass".
  arp-scan runs only through a wrapper that checks its arguments.
  Without rpcd-mod-luci, only the device's own Wi-Fi clients are detected.
endef

define Build/Compile
endef

define Package/rpcd-acl-aioubus/install
	$(INSTALL_DIR) $(1)/usr/share/rpcd/acl.d
	$(INSTALL_DATA) ./files/aioubus.json $(1)/usr/share/rpcd/acl.d/aioubus.json
	$(INSTALL_DIR) $(1)/usr/libexec
	$(INSTALL_BIN) ./files/aioubus-arp-scan $(1)/usr/libexec/aioubus-arp-scan
	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) ./files/rpcd-acl-aioubus.defaults $(1)/etc/uci-defaults/90-rpcd-acl-aioubus
endef

define Package/rpcd-acl-aioubus/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
/etc/init.d/rpcd reload
[ -e /usr/lib/rpcd/luci.so ] || {
	echo "rpcd-mod-luci is not installed: only Wi-Fi clients will be detected."
	echo "To detect every LAN client: apk add rpcd-mod-luci"
}
exit 0
endef

define Package/rpcd-acl-aioubus/postrm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || /etc/init.d/rpcd reload
exit 0
endef

$(eval $(call BuildPackage,rpcd-acl-aioubus))
