# Copyright (C) 2011 OpenWrt.org
#
# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=maccalc
PKG_RELEASE:=2
PKG_LICENSE:=GPL-2.0-only

PKG_BUILD_DIR := $(BUILD_DIR)/$(PKG_NAME)

include $(INCLUDE_DIR)/package.mk

define Package/maccalc
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=MAC address calculation
endef

define Package/maccalc/description
 This package contains a MAC address manipulation utility.
endef

define Build/Configure
endef

define Build/Compile
	$(MAKE) -C $(PKG_BUILD_DIR) \
		CC="$(TARGET_CC)" \
		CFLAGS="$(TARGET_CFLAGS) -Wall" \
		LDFLAGS="$(TARGET_LDFLAGS)"
endef

define Package/maccalc/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/maccalc $(1)/usr/sbin/
endef

$(eval $(call BuildPackage,maccalc))
