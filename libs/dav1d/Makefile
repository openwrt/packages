# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=dav1d
PKG_VERSION:=1.5.5
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.xz
PKG_SOURCE_URL:=https://downloads.videolan.org/pub/videolan/dav1d/$(PKG_VERSION)/
PKG_HASH:=ca96b1d0ba3f01f55de7231d775892b64994ba061aaeeaaa4f662a390b3abf9e

PKG_MAINTAINER:=Daniel Golle <daniel@makrotopia.org>
PKG_LICENSE:=BSD-2-Clause
PKG_LICENSE_FILES:=COPYING

PKG_CONFIG_DEPENDS:=CONFIG_NASM

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/meson.mk

define Package/libdav1d
  SECTION:=libs
  CATEGORY:=Libraries
  TITLE:=AV1 decoder library
  URL:=https://code.videolan.org/videolan/dav1d
  CONFLICTS:=librav1d
endef

define Package/libdav1d/description
  dav1d is VideoLAN's AV1 decoder, a small and fast cross-platform
  library. This package holds the shared library.
endef

MESON_ARGS += \
	-Denable_tools=false \
	-Denable_tests=false \
	-Denable_examples=false \
	-Denable_docs=false

ifneq ($(CONFIG_i386)$(CONFIG_x86_64),)
  ifneq ($(CONFIG_NASM),y)
    MESON_ARGS += -Denable_asm=false
  endif
endif

define Build/InstallDev
	$(INSTALL_DIR) $(1)/usr/include/dav1d
	$(CP) $(PKG_INSTALL_DIR)/usr/include/dav1d/*.h $(1)/usr/include/dav1d/
	$(INSTALL_DIR) $(1)/usr/lib
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libdav1d.so* $(1)/usr/lib/
	$(INSTALL_DIR) $(1)/usr/lib/pkgconfig
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/pkgconfig/dav1d.pc $(1)/usr/lib/pkgconfig/
endef

define Package/libdav1d/install
	$(INSTALL_DIR) $(1)/usr/lib
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libdav1d.so.* $(1)/usr/lib/
endef

$(eval $(call BuildPackage,libdav1d))
