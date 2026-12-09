# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=llhttp
PKG_VERSION:=9.5.0
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/nodejs/llhttp/tar.gz/release/v$(PKG_VERSION)?
PKG_HASH:=956d68fbe263eecd774aadc4e8880fdb380526f712745ab4ee1402d251a3b362
PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-release-v$(PKG_VERSION)

PKG_MAINTAINER:=Josef Schlehofer <pepe.schlehofer@gmail.com>
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE-MIT
PKG_CPE_ID:=cpe:/a:llhttp:llhttp

CMAKE_INSTALL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/cmake.mk

define Package/libllhttp
  SECTION:=libs
  CATEGORY:=Libraries
  TITLE:=HTTP request and response parser
  URL:=https://github.com/nodejs/llhttp
  ABI_VERSION:=9.5
endef

define Package/libllhttp/description
  llhttp is the HTTP request and response parser used by Node.js.
  It replaces the unmaintained http-parser.
endef

define Build/InstallDev
	$(call Build/InstallDev/cmake,$(1))
	$(SED) 's,/usr/include,$$$${prefix}/include,g' $(1)/usr/lib/pkgconfig/libllhttp.pc
	$(SED) 's,/usr/lib,$$$${prefix}/lib,g' $(1)/usr/lib/pkgconfig/libllhttp.pc
endef

define Package/libllhttp/install
	$(INSTALL_DIR) $(1)/usr/lib
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libllhttp.so.* $(1)/usr/lib/
endef

$(eval $(call BuildPackage,libllhttp))
