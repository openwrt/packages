#
# Copyright (C) 2026 Josef Schlehofer
#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=librespeed-cli-rust
PKG_VERSION:=1.3.0
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-github
PKG_VENDOR_REPO:=librespeed/speedtest-cli-rust
PKG_VENDOR_TAG:=v$(PKG_VERSION)
PKG_VENDOR_HASH:=8fc9a9b760db3c450d9c2038bcbd2b415c0c316abc43389500885a5d42f0b67b
PKG_HASH:=f7e70698cccc43d329c6f8d3f8c4335b577bb472036ef3c1d482db258702415b

PKG_MAINTAINER:=Josef Schlehofer <pepe.schlehofer@gmail.com>
PKG_LICENSE:=LGPL-3.0-only
PKG_LICENSE_FILES:=LICENSE

PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

define Package/librespeed-cli-rust
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Command line client for LibreSpeed (Rust)
  URL:=https://github.com/librespeed/speedtest-cli-rust
  DEPENDS:=$(RUST_PKG_DEPENDS) +libopenssl
  PROVIDES:=@librespeed-cli
  CONFLICTS:=librespeed-cli
  DEFAULT_VARIANT:=1
endef

define Package/librespeed-cli-rust/description
  LibreSpeed client for measuring internet speed from command line.

  This is a Rust port of librespeed/speedtest-cli. The original is written
  in Go, whose toolchain targets only ppc64 and ppc64le, so librespeed-cli
  is unavailable on 32-bit PowerPC devices. Both packages install
  /usr/bin/librespeed-cli, hence the conflict.
endef

# The default, rustls with AWS-LC, has no assembly for big-endian PowerPC and
# would run portable C there. libopenssl has it and other packages share it, so
# link against that. HTTP/2 is a default feature too and is left out with it.
RUST_PKG_FEATURES:=native-tls
CARGO_PKG_ARGS+= --no-default-features

CARGO_PKG_VARS+= \
	OPENSSL_NO_VENDOR=1 \
	OPENSSL_INCLUDE_DIR=$(STAGING_DIR)/usr/include \
	OPENSSL_LIB_DIR=$(STAGING_DIR)/usr/lib \
	PKG_CONFIG_ALLOW_CROSS=1

$(eval $(call RustBinPackage,librespeed-cli-rust))
$(eval $(call BuildPackage,librespeed-cli-rust))
