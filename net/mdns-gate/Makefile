#
# Copyright (c) 2026-2027 Dirk Brenken (dev@brenken.org)
# This is free software, licensed under the GNU General Public License v3.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=mdns-gate
PKG_VERSION:=0.5.0
PKG_RELEASE:=1
PKG_LICENSE:=GPL-3.0-or-later
PKG_LICENSE_FILES:=
PKG_MAINTAINER:=Dirk Brenken <dev@brenken.org>

include $(INCLUDE_DIR)/package.mk

define Package/mdns-gate
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=IP Addresses and Names
  TITLE:=Directional mDNS reflector written in ucode
  DEPENDS:=+ucode +ucode-mod-fs +ucode-mod-socket
  USERID:=mdns-gate=5354:mdns-gate=5354
  PKGARCH:=all
endef

define Package/mdns-gate/description
  Forwards mDNS packets verbatim between networks: queries only from client to service networks,
  responses only from service to client networks.
endef

define Package/mdns-gate/conffiles
/etc/config/mdns-gate
endef

define Build/Prepare
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/mdns-gate/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/mdns-gate.uc $(1)/usr/sbin/mdns-gate

	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/mdns-gate.init $(1)/etc/init.d/mdns-gate

	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/mdns-gate.conf $(1)/etc/config/mdns-gate
endef

$(eval $(call BuildPackage,mdns-gate))
