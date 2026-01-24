#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=libproxyprotocol
PKG_VERSION:=1.3.4
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://github.com/kosmas-valianos/libproxyprotocol/archive/refs/tags/v$(PKG_VERSION).tar.gz?
PKG_HASH:=e54f7d03924d607042f0ce8f3ce04e1b73e509b913a75a89781416edf4c4337e

PKG_MAINTAINER:=Peter Meiser <peter.meiser@gmx.com>
PKG_LICENSE:=LGPL-3.0-or-later
PKG_LICENSE_FILES:=COPYING COPYING.LESSER

include $(INCLUDE_DIR)/package.mk

define Package/libproxyprotocol
  SECTION:=libs
  CATEGORY:=Libraries
  TITLE:=PROXY Protocol v1/v2 parsing library
  URL:=https://github.com/kosmas-valianos/libproxyprotocol
  ABI_VERSION:=1
endef

define Package/libproxyprotocol/description
  An ANSI C library to parse and create PROXY Protocol v1 and v2 headers.
endef

TARGET_CFLAGS += -fPIC
MAKE_FLAGS += \
	CFLAGS="$(TARGET_CFLAGS)" \
	LDFLAGS="$(TARGET_LDFLAGS)"

define Build/Compile
	$(call Build/Compile/Default,build)
endef

define Build/InstallDev
	$(INSTALL_DIR) $(1)/usr/include $(1)/usr/lib
	$(CP) $(PKG_BUILD_DIR)/src/proxy_protocol.h $(1)/usr/include/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/libs/libproxyprotocol.so $(1)/usr/lib/libproxyprotocol.so.$(PKG_VERSION)
	$(LN) libproxyprotocol.so.$(PKG_VERSION) $(1)/usr/lib/libproxyprotocol.so.1
	$(LN) libproxyprotocol.so.$(PKG_VERSION) $(1)/usr/lib/libproxyprotocol.so
endef

define Package/libproxyprotocol/install
	$(INSTALL_DIR) $(1)/usr/lib
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/libs/libproxyprotocol.so $(1)/usr/lib/libproxyprotocol.so.$(PKG_VERSION)
	$(LN) libproxyprotocol.so.$(PKG_VERSION) $(1)/usr/lib/libproxyprotocol.so.1
endef

$(eval $(call BuildPackage,libproxyprotocol))
