# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=sinqtt
PKG_VERSION:=1.2.0
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-github
PKG_VENDOR_REPO:=hardwario/sinqtt
PKG_VENDOR_TAG:=v$(PKG_VERSION)
PKG_VENDOR_HASH:=574fc01c183f11ecfa5aae5cf93b67017930462da7ea3b72854bb4285e68f419
PKG_HASH:=38c54e9565603de0878e186586b83c96578b6619d7b6a89b04b702b87a9e9cdd

PKG_MAINTAINER:=Josef Schlehofer <pepe.schlehofer@gmail.com>
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

# sinqtt declares Rust 1.100 as its minimum and OpenWrt builds with an
# older one. Drop this when OpenWrt has that version.
CARGO_PKG_ARGS += --ignore-rust-version

# The ring crate needs SSE2 on x86 and OpenWrt builds Rust for i586 on
# every 32-bit x86 target.
define Package/sinqtt
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=MQTT to InfluxDB bridge
  URL:=https://github.com/hardwario/sinqtt
  DEPENDS:=$(RUST_PKG_DEPENDS) @!i386 +ca-bundle
endef

define Package/sinqtt/description
  Subscribes to MQTT topics and writes the values as points to InfluxDB 3,
  2.x or 1.8. Fields and tags are picked from the topic and the payload
  with JSONPath and expressions.
endef

define Package/sinqtt/conffiles
/etc/sinqtt/config.yml
endef

define Package/sinqtt/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/sinqtt $(1)/usr/bin/

	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/sinqtt.init $(1)/etc/init.d/sinqtt

	$(INSTALL_DIR) $(1)/etc/sinqtt
	$(INSTALL_CONF) ./files/config.yml $(1)/etc/sinqtt/config.yml
endef

$(eval $(call BuildPackage,sinqtt))
