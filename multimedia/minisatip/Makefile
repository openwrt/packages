#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=minisatip
PKG_VERSION:=2.0.247
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/catalinii/minisatip/tar.gz/v$(PKG_VERSION)?
PKG_HASH:=b3c884c98ee14f228e1f571c94d0cbf8fde1331154ac1b0e6bd34c2180d89153

# Upstream CMake pulls nlohmann-json via FetchContent; point it at the feed's
# nlohmannjson package so no download happens at configure time.

PKG_MAINTAINER:=Daniel Kucera <github@danman.eu>
PKG_LICENSE:=GPL-2.0-or-later
PKG_LICENSE_FILES:=COPYING

PKG_BUILD_PARALLEL:=1
PKG_BUILD_DEPENDS:=nlohmannjson
PKG_CONFIG_DEPENDS:= \
	CONFIG_MINISATIP_AES

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/cmake.mk

define Package/minisatip
  TITLE:=SATIP server
  URL:=https://github.com/catalinii/minisatip
  SECTION:=multimedia
  CATEGORY:=Multimedia
  DEPENDS:=+libatomic +libstdcpp +MINISATIP_AES:libopenssl +libdvbcsa
endef

define Package/minisatip/config
	if PACKAGE_minisatip

		config MINISATIP_AES
			bool "OpenSSL (AES as part of DVBAPI)"
			default n

	endif
endef

CMAKE_OPTIONS += \
	-DVERSION_STRING=$(PKG_VERSION) \
	-DFETCHCONTENT_TRY_FIND_PACKAGE_MODE=ALWAYS \
	-DFETCHCONTENT_FULLY_DISCONNECTED=ON \
	-DDVBCSA=ON \
	-D$(if $(CONFIG_MINISATIP_AES),DVBCA=ON,DVBCA=OFF) \
	-DNETCVCLIENT=OFF \
	-DDDCI=OFF \
	-DCXX23=OFF \
	-DSRT=OFF \
	-DBUILD_TESTING=OFF

define Package/minisatip/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/usr/bin/minisatip $(1)/usr/bin/
	$(INSTALL_DIR) $(1)/usr/share/minisatip/html/
	$(INSTALL_DATA) $(PKG_INSTALL_DIR)/usr/share/minisatip/html/* $(1)/usr/share/minisatip/html/
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/minisatip.init $(1)/etc/init.d/minisatip
endef

$(eval $(call BuildPackage,minisatip))
