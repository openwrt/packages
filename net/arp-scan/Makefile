#
# Copyright (C) 2016 OpenWrt.org
#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=arp-scan
PKG_RELEASE:=1

PKG_SOURCE_PROTO:=git
PKG_SOURCE_URL:=https://github.com/royhills/arp-scan.git
PKG_SOURCE_DATE:=2025-03-08
PKG_SOURCE_VERSION:=a0466d5fc7fa8a1e5625b7aae568ffb384e3f5a5
PKG_MIRROR_HASH:=4d71ef8abe7f951db916a9e36f05bdd9579bb639ffe740068c6f26e36456b9a4

PKG_MAINTAINER:=Sergey Urushkin <urusha.v1.0@gmail.com>
PKG_LICENSE:=GPL-3.0-or-later
PKG_LICENSE_FILES:=COPYING

PKG_FIXUP:=autoreconf

PKG_BUILD_PARALLEL:=1
PKG_INSTALL:=1

include $(INCLUDE_DIR)/package.mk

define Package/arp-scan/default
  SUBMENU:=arp-scan
  SECTION:=net
  CATEGORY:=Network
  URL:=https://github.com/royhills/arp-scan
endef

define Package/arp-scan
$(call Package/arp-scan/default)
  TITLE:=ARP scanner
  DEPENDS:=+libpcap
endef

define Package/arp-scan/description
    ARP scanner
endef

CONFIGURE_ARGS += \
	--without-libcap

define Package/arp-scan/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/usr/bin/arp-scan $(1)/usr/bin/
endef

define Package/arp-scan/postinst
#!/bin/sh
[ -f "$${IPKG_INSTROOT}/usr/share/arp-scan/ieee-oui.txt" ] || cat <<EOF

Please install the arp-scan-database package in order to let arp-scan
display additional information about vendor/manufacturer for each
discovered device.

EOF
endef

$(eval $(call BuildPackage,arp-scan))

define Package/arp-scan-database
$(call Package/arp-scan/default)
  TITLE:=MAC database for ARP scanner
  DEPENDS:=+ucode +ucode-mod-fs +ucode-mod-uclient +ucode-mod-uloop
endef

define Package/arp-scan-database/description
    MAC database for ARP scanner

    Includes arp-scan-update-oui, which refreshes the vendor database
    from the IEEE registry on the device (needs a libustream TLS
    library).
endef

define Package/arp-scan-database/install
	$(INSTALL_DIR) $(1)/usr/share/arp-scan
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/ieee-oui.txt $(1)/usr/share/arp-scan/
	$(INSTALL_DIR) $(1)/etc/arp-scan
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/mac-vendor.txt $(1)/etc/arp-scan/
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/arp-scan-update-oui $(1)/usr/sbin/
endef

define Package/arp-scan-database/postrm
#!/bin/sh
rm -rf "$${IPKG_INSTROOT}/usr/share/arp-scan" \
	"$${IPKG_INSTROOT}/etc/arp-scan"
endef

$(eval $(call BuildPackage,arp-scan-database))
