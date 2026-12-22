# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=onlinkd
PKG_VERSION:=0.3.0
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.xz
PKG_SOURCE_URL:=https://github.com/Yamar50/onlinkd/releases/download/v$(PKG_VERSION)
PKG_HASH:=973074bd713b5ae68e6b5e36c246d63c97d6829f076e9aee45ac041b0a69fcf8

PKG_MAINTAINER:=Hiroya YAMAUCHI <hiroya@hotmail.co.jp>
PKG_LICENSE:=GPL-2.0-only
PKG_LICENSE_FILES:=COPYING

include $(INCLUDE_DIR)/package.mk

define Package/onlinkd
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Direct host routes for resolved IPv4 and IPv6 neighbours
  URL:=https://github.com/Yamar50/onlinkd
  DEPENDS:=@IPV6
endef

define Package/onlinkd/description
  Install /32 and /128 routes for ARP and NDP neighbours on trusted
  links. Hardware offload may bypass firewall rules.
endef

define Package/onlinkd/conffiles
/etc/config/onlinkd
endef

define Package/onlinkd/install
	$(INSTALL_DIR) $(1)/usr/sbin $(1)/etc/config $(1)/etc/init.d
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/onlinkd $(1)/usr/sbin/onlinkd
	$(INSTALL_CONF) ./files/onlinkd.config $(1)/etc/config/onlinkd
	$(INSTALL_BIN) ./files/onlinkd.init $(1)/etc/init.d/onlinkd
endef

$(eval $(call BuildPackage,onlinkd))
