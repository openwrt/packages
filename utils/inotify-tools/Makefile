include $(TOPDIR)/rules.mk

PKG_NAME:=inotify-tools
PKG_VERSION:=4.26.298
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-archive
PKG_VENDOR_FILE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_VENDOR_URL:=https://github.com/inotify-tools/inotify-tools/releases/download/$(PKG_VERSION)
PKG_VENDOR_HASH:=f3864ecb73ebb95cec034bd1257d2c268f75ba4b25c93a7e59147fbc17eb4fdc
PKG_HASH:=85c71c5e4c0300b9e07e4bfaa7987ccdce65fc247d7fc53f20c9a15ea08d988e

PKG_MAINTAINER:=Daniel Golle <daniel@makrotopia.org>
PKG_LICENSE:=GPL-2.0-or-later
PKG_LICENSE_FILES:=COPYING

# C programs load libinotifytools.so; it carries its own libstd.
RUST_PREFER_DYNAMIC:=0

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

RUST_TARGET_DIR:=$(PKG_BUILD_DIR)/target/$(RUSTC_TARGET_ARCH)/$(CARGO_PKG_PROFILE)

# SONAME libinotifytools.so.0 is set by the crate's build.rs.
LIB_SOFILE:=libinotifytools.so.0.4.1

define Build/Configure
	$(MAKE) -C $(PKG_BUILD_DIR) headers CC="$(TARGET_CC)" CFLAGS="$(TARGET_CFLAGS)"
endef

define Build/Compile
	$(call Build/Compile/Cargo/Build)
endef

define Package/inotify-tools/Default
  URL:=https://github.com/inotify-tools/inotify-tools
  DEPENDS:=$(RUST_PKG_DEPENDS)
endef

define Package/libinotifytools
  $(call Package/inotify-tools/Default)
  SECTION:=libs
  CATEGORY:=Libraries
  TITLE:=libinotifytools
  ABI_VERSION:=0
endef

define Package/inotifywait
  $(call Package/inotify-tools/Default)
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=inotifywait tool
endef

define Package/inotifywatch
  $(call Package/inotify-tools/Default)
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=inotifywatch tool
endef

define Package/inotify-tools/description
  inotify-tools is a library and a set of command-line programs for
  Linux providing a simple interface to inotify and fanotify. These
  programs can be used to monitor and act upon filesystem events. The
  library and tools are written in Rust, and the shared library keeps
  the ABI of the original C library.
endef

define Package/inotifywait/description
  $(call Package/inotify-tools/description)

  This package provides the inotifywait tool (and the fsnotifywait
  alias for fanotify).
endef

define Package/inotifywatch/description
  $(call Package/inotify-tools/description)

  This package provides the inotifywatch tool (and the fsnotifywatch
  alias for fanotify).
endef

define Package/libinotifytools/description
  $(call Package/inotify-tools/description)

  This package provides the libinotifytools shared library.
endef

define Package/inotifywait/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(RUST_TARGET_DIR)/inotifywait $(1)/usr/bin/
	ln -sf inotifywait $(1)/usr/bin/fsnotifywait
endef

define Package/inotifywatch/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(RUST_TARGET_DIR)/inotifywatch $(1)/usr/bin/
	ln -sf inotifywatch $(1)/usr/bin/fsnotifywatch
endef

define Package/libinotifytools/install
	$(INSTALL_DIR) $(1)/usr/lib
	$(INSTALL_BIN) $(RUST_TARGET_DIR)/libinotifytools.so $(1)/usr/lib/$(LIB_SOFILE)
	ln -sf $(LIB_SOFILE) $(1)/usr/lib/libinotifytools.so.0
endef

define Build/InstallDev
	$(INSTALL_DIR) $(1)/usr/include/inotifytools
	$(INSTALL_DATA) \
		$(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/inotifytools.h \
		$(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/inotify-nosys.h \
		$(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/inotify.h \
		$(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/fanotify.h \
		$(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/fanotify-dfid-name.h \
		$(1)/usr/include/inotifytools/
	$(INSTALL_DIR) $(1)/usr/lib
	$(INSTALL_DATA) $(RUST_TARGET_DIR)/libinotifytools.a $(1)/usr/lib/
	$(INSTALL_BIN) $(RUST_TARGET_DIR)/libinotifytools.so $(1)/usr/lib/$(LIB_SOFILE)
	ln -sf $(LIB_SOFILE) $(1)/usr/lib/libinotifytools.so.0
	ln -sf $(LIB_SOFILE) $(1)/usr/lib/libinotifytools.so
endef

$(eval $(call BuildPackage,libinotifytools))
$(eval $(call BuildPackage,inotifywait))
$(eval $(call BuildPackage,inotifywatch))
