# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=rustdesk-server
PKG_VERSION:=1.3.0
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-archive
PKG_VENDOR_FILE:=$(PKG_NAME)-$(PKG_VERSION)-src.tar.gz
PKG_VENDOR_URL:=https://github.com/databk/rustdesk-server/releases/download/$(PKG_VERSION)
PKG_VENDOR_HASH:=a28816f429b9d37cfb23655dee7ad7802260e8033694b3e88b0a70497ad8fc63
PKG_HASH:=a2c0b2a20662eaee28295b3b69f006041598b9c4fa3afe02e920e15e2ffd90e8

PKG_MAINTAINER:=Zhiyuan Yu <YuZhiYuanDev@outlook.com>
PKG_LICENSE:=AGPL-3.0-only
PKG_LICENSE_FILES:=LICENSE

PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

CARGO_PKG_VARS+= \
	SQLX_OFFLINE=true \
	OPENSSL_NO_VENDOR=1 \
	OPENSSL_INCLUDE_DIR=$(STAGING_DIR)/usr/include \
	OPENSSL_LIB_DIR=$(STAGING_DIR)/usr/lib \
	PKG_CONFIG_ALLOW_CROSS=1 \
	SODIUM_USE_PKG_CONFIG=1

define Package/rustdesk-server
  SECTION:=net
  CATEGORY:=Network
  TITLE:=RustDesk Server
  URL:=https://github.com/databk/rustdesk-server
  DEPENDS:=+rustdesk-server-hbbs +rustdesk-server-hbbr
endef

define Package/rustdesk-server/description
  RustDesk is an open-source remote desktop application.
  This package provides the RustDesk server integration files and
  depends on the ID/rendezvous and relay server binaries.
endef

define Package/rustdesk-server/conffiles
/etc/config/rustdesk-server
endef

define Package/rustdesk-server/install
	$(INSTALL_DIR) $(1)/etc/config $(1)/etc/init.d $(1)/etc/uci-defaults
	$(INSTALL_CONF) ./files/rustdesk-server.config $(1)/etc/config/rustdesk-server
	$(INSTALL_BIN) ./files/rustdesk-server.init $(1)/etc/init.d/rustdesk-server
	$(INSTALL_BIN) ./files/rustdesk-server.defaults $(1)/etc/uci-defaults/50-rustdesk-server

	$(INSTALL_DIR) $(1)/usr/libexec
	$(INSTALL_BIN) ./files/rustdesk-server.hbbs $(1)/usr/libexec/rustdesk-hbbs
	$(INSTALL_BIN) ./files/rustdesk-server.hbbr $(1)/usr/libexec/rustdesk-hbbr

	$(INSTALL_DIR) $(1)/lib/upgrade/keep.d
	$(INSTALL_DATA) ./files/rustdesk-server.keep $(1)/lib/upgrade/keep.d/rustdesk-server
endef

define Package/rustdesk-server-hbbs
  SECTION:=net
  CATEGORY:=Network
  TITLE:=RustDesk ID/rendezvous server (hbbs)
  URL:=https://github.com/databk/rustdesk-server
  DEPENDS:=$(RUST_PKG_DEPENDS) +libopenssl +libsodium
endef

define Package/rustdesk-server-hbbs/description
  RustDesk ID/rendezvous server (hbbs).
endef

define Package/rustdesk-server-hbbs/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/hbbs $(1)/usr/bin/
endef

define Package/rustdesk-server-hbbr
  SECTION:=net
  CATEGORY:=Network
  TITLE:=RustDesk relay server (hbbr)
  URL:=https://github.com/databk/rustdesk-server
  DEPENDS:=$(RUST_PKG_DEPENDS) +libopenssl +libsodium
endef

define Package/rustdesk-server-hbbr/description
  RustDesk relay server (hbbr).
endef

define Package/rustdesk-server-hbbr/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/hbbr $(1)/usr/bin/
endef

define Package/rustdesk-server-utils
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=RustDesk server utilities
  URL:=https://github.com/databk/rustdesk-server
  DEPENDS:=$(RUST_PKG_DEPENDS) +libopenssl +libsodium
endef

define Package/rustdesk-server-utils/description
  Command line utilities for RustDesk Server.
endef

define Package/rustdesk-server-utils/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/rustdesk-utils $(1)/usr/bin/
endef

$(eval $(call BuildPackage,rustdesk-server))
$(eval $(call BuildPackage,rustdesk-server-hbbs))
$(eval $(call BuildPackage,rustdesk-server-hbbr))
$(eval $(call BuildPackage,rustdesk-server-utils))
