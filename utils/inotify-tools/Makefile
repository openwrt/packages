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

# Link the Rust stdlib statically: libstd-rust is packaged from the
# base feed and is not available in the CI runtime test feeds.
RUST_PREFER_DYNAMIC:=0

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

RUST_TARGET_DIR:=$(PKG_BUILD_DIR)/target/$(RUSTC_TARGET_ARCH)/release

# The crate's build.rs sets the SONAME of the original C library
# (libtool -version-info 4:1:4).
LIB_SOFILE:=libinotifytools.so.0.4.1

define Build/Compile
	$(call Build/Compile/Cargo/Build)
	if printf '#include <sys/inotify.h>\nint main(void) { return (-1 == inotify_init()); }' | \
	  $(TARGET_CC) $(TARGET_CFLAGS) -x c -c -o /dev/null - >/dev/null 2>&1; \
	then { echo '/* libinotifytools/src/inotifytools/inotify.h.  Generated from inotify.h.in by make.  */'; \
	  sed 's/^#undef SYS_INOTIFY_H_EXISTS_AND_WORKS/#define SYS_INOTIFY_H_EXISTS_AND_WORKS 1/' \
	  	$(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/inotify.h.in; \
	} > $(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/inotify.h; \
	else { echo '/* libinotifytools/src/inotifytools/inotify.h.  Generated from inotify.h.in by make.  */'; \
	  cat $(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/inotify.h.in; \
	} > $(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/inotify.h; \
	fi
	if printf '#include <sys/fanotify.h>\nint main(void) { return (-1 == fanotify_init(FAN_REPORT_DFID_NAME, 0)); }' | \
	  $(TARGET_CC) $(TARGET_CFLAGS) -x c -c -o /dev/null - >/dev/null 2>&1; \
	then { echo '/* libinotifytools/src/inotifytools/fanotify.h.  Generated from fanotify.h.in by make.  */'; \
	  sed 's/^#undef SYS_FANOTIFY_H_EXISTS_AND_WORKS/#define SYS_FANOTIFY_H_EXISTS_AND_WORKS 1/' \
	  	$(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/fanotify.h.in; \
	} > $(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/fanotify.h; \
	else { echo '/* libinotifytools/src/inotifytools/fanotify.h.  Generated from fanotify.h.in by make.  */'; \
	  cat $(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/fanotify.h.in; \
	} > $(PKG_BUILD_DIR)/libinotifytools/src/inotifytools/fanotify.h; \
	fi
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
	$(INSTALL_DIR) $(1)/usr/man/man1
	sed 's|@MAN_DATE@|2026-12-16|g; s|@MAN_PACKAGE_VERSION@|$(PKG_VERSION)|g' \
		$(PKG_BUILD_DIR)/man/inotifywait.1.in > $(1)/usr/man/man1/inotifywait.1
	ln -sf inotifywait.1 $(1)/usr/man/man1/fsnotifywait.1
endef

define Package/inotifywatch/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(RUST_TARGET_DIR)/inotifywatch $(1)/usr/bin/
	ln -sf inotifywatch $(1)/usr/bin/fsnotifywatch
	$(INSTALL_DIR) $(1)/usr/man/man1
	sed 's|@MAN_DATE@|2026-12-16|g; s|@MAN_PACKAGE_VERSION@|$(PKG_VERSION)|g' \
		$(PKG_BUILD_DIR)/man/inotifywatch.1.in > $(1)/usr/man/man1/inotifywatch.1
	ln -sf inotifywatch.1 $(1)/usr/man/man1/fsnotifywatch.1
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
	ln -sf $(LIB_SOFILE) $(1)/usr/lib/libinotifytools.so
endef

$(eval $(call BuildPackage,libinotifytools))
$(eval $(call BuildPackage,inotifywait))
$(eval $(call BuildPackage,inotifywatch))
