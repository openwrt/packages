# SPDX-License-Identifier: GPL-3.0-only
#
# Optional runtime package for MTUN-XD: browser configuration generator.
# This is GPL-3.0 content and is therefore kept out of the MIT mtun-xd and
# luci-app-mtun-xd packages.  The pinned archive is the generator kit published
# with the matching source tag (dist/mihomo-deploy.tar.gz).  PKG_VERSION must
# name an already-published release whose dist kit matches PKG_HASH; a new
# kit's hash is only known after CI builds and commits dist.
# Not built by the repository's local IPK helper (requires an OpenWrt SDK).

include $(TOPDIR)/rules.mk

PKG_NAME:=mtun-xd-generator
PKG_VERSION:=1.2.11
PKG_RELEASE:=1

PKG_SOURCE:=mihomo-deploy.tar.gz
PKG_SOURCE_URL:=https://raw.githubusercontent.com/OpenWrt-MTUN-XD/OpenWrt-MTUN-XD/v$(PKG_VERSION)/dist/
PKG_HASH:=5aecf66490e3d30af9cb4eb6f31690a7a973a35436ddde5ede9b10ff62dd3015
PKG_BUILD_DIR:=$(BUILD_DIR)/mtun-xd-generator-$(PKG_VERSION)

PKG_MAINTAINER:=Lima Droid <ggooggllee888888@gmail.com>
PKG_LICENSE:=GPL-3.0-only
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

define Package/mtun-xd-generator
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Web Servers/Proxies
  TITLE:=MTUN-XD browser configuration generator
  URL:=https://github.com/OpenWrt-MTUN-XD/OpenWrt-MTUN-XD
  DEPENDS:=+mtun-xd
  PKGARCH:=all
endef

define Package/mtun-xd-generator/description
  Optional GPL-3.0 browser configuration generator for MTUN-XD.  The pinned kit
  is installed under /etc/mihomo/ui/config.  It is a separate package so the
  MIT backend and LuCI frontend do not redistribute GPL-3.0 content.
endef

define Build/Prepare
	$(call Build/Prepare/Default)
	$(CP) ./LICENSE $(PKG_BUILD_DIR)/LICENSE
endef

define Build/Compile
endef

define Package/mtun-xd-generator/install
	$(INSTALL_DIR) $(1)/etc/mihomo/ui/config
	$(CP) $(PKG_BUILD_DIR)/config/. $(1)/etc/mihomo/ui/config/
	$(INSTALL_DIR) $(1)/usr/share/doc/mtun-xd-generator
	$(INSTALL_DATA) ./LICENSE $(1)/usr/share/doc/mtun-xd-generator/LICENSE
endef

$(eval $(call BuildPackage,mtun-xd-generator))
