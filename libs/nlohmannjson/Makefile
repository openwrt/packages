#
# This is free software, licensed under the GNU General Public License v2.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=nlohmannjson
PKG_VERSION:=3.12.0
PKG_RELEASE:=1

PKG_SOURCE:=json-$(PKG_VERSION).tar.xz
PKG_SOURCE_URL:=https://github.com/nlohmann/json/releases/download/v$(PKG_VERSION)
PKG_SOURCE_URL_FILE:=json.tar.xz
PKG_HASH:=42f6e95cad6ec532fd372391373363b62a14af6d771056dbfc86160e6dfff7aa
# Release tarball extracts to a top-level json/ directory
PKG_BUILD_DIR:=$(BUILD_DIR)/json

PKG_MAINTAINER:=Leonid Esman <leonid.esman@gmail.com>
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE.MIT
PKG_CPE_ID:=cpe:/a:json-for-modern-cpp_project:json-for-modern-cpp

CMAKE_INSTALL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/cmake.mk

CMAKE_OPTIONS += \
	-DJSON_BuildTests=OFF \
	-DJSON_CI=OFF \
	-DJSON_Install=ON

define Package/nlohmannjson
  SECTION:=libs
  CATEGORY:=Libraries
  TITLE:=JSON for Modern C++
  URL:=https://nlohmann.github.io/json/
  BUILDONLY:=1
endef

define Package/nlohmannjson/description
  Niels Lohmann's JSON headers-only library for modern C++
endef

define Build/InstallDev
	$(INSTALL_DIR) $(1)/usr/include $(1)/usr/share
	$(CP) $(PKG_INSTALL_DIR)/usr/include/nlohmann $(1)/usr/include/
	$(CP) $(PKG_INSTALL_DIR)/usr/share/cmake $(1)/usr/share/
	$(CP) $(PKG_INSTALL_DIR)/usr/share/pkgconfig $(1)/usr/share/
endef

$(eval $(call BuildPackage,nlohmannjson))
