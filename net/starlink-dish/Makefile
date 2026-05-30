# SPDX-License-Identifier: MIT
include $(TOPDIR)/rules.mk

PKG_NAME:=starlink-dish
PKG_VERSION:=0.1.4
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-archive
PKG_VENDOR_URL:=https://github.com/bigmalloy/starlink-panel/releases/download/v$(PKG_VERSION)/
PKG_VENDOR_FILE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_VENDOR_HASH:=69ca69adb98f0f4b7bf9dd9220e5d3fa2c44bffa84bea570ddbe1e30b941ffa2
PKG_HASH:=41ab5c4a7b514387647bb69158a3e76db6ec248313d6170e5b0d5fa1d1745cee

PKG_MAINTAINER:=Mike Eiberg <eiberg.michael@gmail.com>
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE

PKG_BUILD_DEPENDS:=protobuf/host
PKG_BUILD_PARALLEL:=1
PKG_BUILD_FLAGS:=no-mips16

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

define Package/starlink-dish
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Starlink dish gRPC client
  URL:=https://github.com/bigmalloy/starlink-panel
  DEPENDS:=$(RUST_PKG_DEPENDS)
endef

define Package/starlink-dish/description
  CLI tool that queries the Starlink dish gRPC API and outputs
  JSON telemetry. Supports 'dish' (full status), 'reboot' and
  'set-heater-on/off/auto' (snow melt mode) commands.
  Used by luci-app-starlink-panel; can also be called from scripts.
endef

CARGO_PKG_VARS += PROTOC=$(STAGING_DIR_HOSTPKG)/bin/protoc

$(eval $(call RustBinPackage,starlink-dish))
$(eval $(call BuildPackage,starlink-dish))
