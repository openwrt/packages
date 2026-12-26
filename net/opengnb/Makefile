# SPDX-License-Identifier: GPL-3.0-or-later
#
# Copyright 2026 Charles Chan <hollidgelongsun157@gmail.com>
#

include $(TOPDIR)/rules.mk

PKG_NAME:=opengnb
PKG_VERSION:=1.6.9
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://github.com/opengnb/opengnb/releases/download/$(PKG_VERSION)/
PKG_HASH:=f78d749f45beb4e09b0b9f213a2485fcce2b59fa0e1fd635727644a61fec003f

PKG_MAINTAINER:=Charles Chan <hollidgelongsun157@gmail.com>
PKG_LICENSE:=GPL-3.0-or-later
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

define Package/opengnb
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=VPN
  TITLE:=OpenGNB - P2P Decentralized Virtual Network
  URL:=https://github.com/opengnb/opengnb
  DEPENDS:=+kmod-tun +libpthread +zlib
endef

define Package/opengnb/description
  OpenGNB is an open source P2P decentralized Software Defined Virtual Network
  with extreme intranet penetration capability.
endef

define Package/opengnb/conffiles
/etc/config/opengnb
/etc/opengnb/
endef

define Build/Prepare
	$(call Build/Prepare/Default)
	rm -rf \
		$(PKG_BUILD_DIR)/libs/libnatpmp \
		$(PKG_BUILD_DIR)/libs/miniupnpc \
		$(PKG_BUILD_DIR)/libs/tap-windows \
		$(PKG_BUILD_DIR)/libs/wintun \
		$(PKG_BUILD_DIR)/libs/zlib
	$(SED) 's,#include "zlib/zlib.h",#include <zlib.h>,' \
		$(PKG_BUILD_DIR)/src/packet_filter/gnb_pf_zip.c
endef

define Build/Compile
	$(MAKE) -C $(PKG_BUILD_DIR) \
		$(TARGET_CONFIGURE_OPTS) \
		CFLAGS="$(TARGET_CFLAGS) $(TARGET_CPPFLAGS)" \
		LDFLAGS="$(TARGET_LDFLAGS)" \
		-f Makefile.openwrt
endef

define Package/opengnb/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/gnb        $(1)/usr/sbin/
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/gnb_ctl    $(1)/usr/sbin/
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/gnb_crypto $(1)/usr/sbin/
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/gnb_es     $(1)/usr/sbin/
	$(INSTALL_DIR) $(1)/etc/opengnb
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/opengnb.config $(1)/etc/config/opengnb
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/opengnb.init $(1)/etc/init.d/opengnb
endef

$(eval $(call BuildPackage,opengnb))
