# Copyright (C) 2026 tokisaki galaxy <moebest@outlook.jp>
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=webauthn-helper
PKG_VERSION:=1.0.3
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-github
PKG_VENDOR_REPO:=tokisaki-galaxy/webauthn-helper
PKG_VENDOR_TAG:=v$(PKG_VERSION)
PKG_VENDOR_HASH:=574f72498f5c092a275252a549ea978f766b5b181b4eee1ac9a87c17fdb51ab0
PKG_HASH:=92ef47e5a2b27b056189b4dc6306e431981d938fd4260496db8df6a84937aa19

PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=tokisaki galaxy <moebest@outlook.jp>

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

define Package/webauthn-helper
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=webauthn helper tools for OpenWrt
  URL:=https://github.com/tokisaki-galaxy/webauthn-helper
  DEPENDS:=$(RUST_PKG_DEPENDS)
endef

define Package/webauthn-helper/description
  This is a webauthn tools written in Rust, optimized for OpenWrt.
endef

define Package/webauthn-helper/install
	$(INSTALL_DIR) $(1)/usr/libexec
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/$(PKG_NAME) $(1)/usr/libexec/
endef

$(eval $(call RustBinPackage,webauthn-helper))
$(eval $(call BuildPackage,webauthn-helper))
