# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=rav1d
PKG_VERSION:=1.1.0
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-github
PKG_VENDOR_REPO:=memorysafety/rav1d
PKG_VENDOR_TAG:=v$(PKG_VERSION)
PKG_VENDOR_HASH:=464399004fb5bee61d94ec24726e488d373a13dadf5147b0f7c9b1887959d0cb
PKG_HASH:=7ff2c392af57defdb602d37f9ae2e1310cf6cf1195dd422c2c352ae9de12d455

PKG_MAINTAINER:=Daniel Golle <daniel@makrotopia.org>
PKG_LICENSE:=BSD-2-Clause
PKG_LICENSE_FILES:=COPYING

PKG_CONFIG_DEPENDS:=CONFIG_NASM

DAV1D_ABI_VERSION:=7.0.0

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

ifndef CONFIG_DEBUG
CARGO_PKG_VARS += \
	CARGO_PROFILE_RELEASE_OPT_LEVEL=3 \
	CARGO_PROFILE_RELEASE_OVERFLOW_CHECKS=false
endif

RAV1D_CARGO_ARGS:=-p rav1d --lib

ifeq ($(CONFIG_x86_64),y)
  ifneq ($(CONFIG_NASM),y)
    RAV1D_CARGO_ARGS += --no-default-features --features bitdepth_8,bitdepth_16
  endif
endif

define Package/librav1d
  SECTION:=libs
  CATEGORY:=Libraries
  TITLE:=AV1 decoder library written in Rust
  URL:=https://github.com/memorysafety/rav1d
  DEPENDS:=$(RUST_ARCH_DEPENDS) @(aarch64||x86_64) +libgcc
  PROVIDES:=@libdav1d
endef

define Package/librav1d/description
  rav1d is the Rust port of the dav1d AV1 decoder and exposes the same
  C API. This package installs it as libdav1d.so.7 and so takes the
  place of the libdav1d package.
endef

define Build/Compile
	$(call Build/Compile/Cargo/Build,,$(RAV1D_CARGO_ARGS))
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) -shared \
		-Wl,-soname,libdav1d.so.$(firstword $(subst ., ,$(DAV1D_ABI_VERSION))) \
		-Wl,--version-script=$(CURDIR)/files/libdav1d.map \
		-Wl,--gc-sections \
		-Wl,--whole-archive \
		$(PKG_BUILD_DIR)/target/$(RUSTC_TARGET_ARCH)/$(CARGO_PKG_PROFILE)/librav1d.a \
		-Wl,--no-whole-archive \
		-o $(PKG_BUILD_DIR)/libdav1d.so.$(DAV1D_ABI_VERSION)
endef

define Package/librav1d/install
	$(INSTALL_DIR) $(1)/usr/lib
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/libdav1d.so.$(DAV1D_ABI_VERSION) $(1)/usr/lib/
	$(LN) libdav1d.so.$(DAV1D_ABI_VERSION) $(1)/usr/lib/libdav1d.so.$(firstword $(subst ., ,$(DAV1D_ABI_VERSION)))
endef

$(eval $(call BuildPackage,librav1d))
