# SPDX-License-Identifier: MIT

include $(TOPDIR)/rules.mk

PKG_NAME:=hotspot-failover
PKG_VERSION:=1.0.0
PKG_RELEASE:=1
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=
PKG_MAINTAINER:=Grzegorz Kaczor <grzegorz914@icloud.com>

include $(INCLUDE_DIR)/package.mk

define Package/hotspot-failover
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Backup uplink over a Wi-Fi hotspot through the access points
  DEPENDS:=+ucode +ucode-mod-fs +ucode-mod-uci +ucode-mod-ubus +ucode-mod-uloop \
	  +nftables +kmod-nft-nat +iw +uclient-fetch +uhttpd +dropbear
  PKGARCH:=all
endef

define Package/hotspot-failover/description
  Backup internet over a Wi-Fi hotspot, for example a phone's, when the main
  uplink of the router is down. Install it on the router and on the access
  points, enable it on the router only. During an outage the access point that
  hears an enabled source best joins it and the router sends all traffic
  through it. Passwords stay on the router and reach the access points over SSH.
  Please see https://github.com/openwrt/packages/blob/master/net/hotspot-failover/README.md
endef

define Package/hotspot-failover/conffiles
/etc/config/hotspot_failover
/etc/hotspot-failover/
endef

define Build/Prepare
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/hotspot-failover/install
	$(INSTALL_DIR) $(1)/usr/share/hotspot-failover
	$(INSTALL_DATA) ./files/hotspot-failover.uc $(1)/usr/share/hotspot-failover/daemon.uc

	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/hotspot-failover.init $(1)/etc/init.d/hotspot-failover

	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/hotspot-failover.config $(1)/etc/config/hotspot_failover

	$(INSTALL_DIR) $(1)/www/cgi-bin
	$(INSTALL_BIN) ./files/hotspot-failover.cgi $(1)/www/cgi-bin/hotspot-failover
endef

$(eval $(call BuildPackage,hotspot-failover))
