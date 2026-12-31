# SPDX-License-Identifier: MIT
#
# Optional runtime package for MTUN-XD: MetaCubeXD static panel (MIT).
# The release tarball is pinned by SHA-256 and installed at /etc/mihomo/ui.
# Not built by the repository's local IPK helper (requires an OpenWrt SDK).

include $(TOPDIR)/rules.mk

PKG_NAME:=metacubexd
PKG_VERSION:=1.281.1
PKG_RELEASE:=1

PKG_SOURCE:=compressed-dist.tgz
PKG_SOURCE_URL:=https://github.com/MetaCubeX/metacubexd/releases/download/v$(PKG_VERSION)/
PKG_HASH:=fc9da9bdeebfad817584379cb955d38188417a961e3ba2f0a345de1cdf9b0b1e

PKG_MAINTAINER:=Lima Droid <ggooggllee888888@gmail.com>
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

define Package/metacubexd
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Web Servers/Proxies
  TITLE:=MetaCubeXD panel for MTUN-XD
  URL:=https://github.com/MetaCubeX/metacubexd
  DEPENDS:=+mtun-xd
  PKGARCH:=all
endef

define Package/metacubexd/description
  Optional MetaCubeXD static dashboard for MTUN-XD.  Files are installed to
  /etc/mihomo/ui so the backend can serve them without downloading the panel.
endef

define Build/Prepare
	$(call Build/Prepare/Default)
	$(CP) ./LICENSE $(PKG_BUILD_DIR)/LICENSE
endef

define Build/Compile
endef

define Package/metacubexd/install
	$(INSTALL_DIR) $(1)/etc/mihomo/ui
	$(CP) $(PKG_BUILD_DIR)/. $(1)/etc/mihomo/ui/
	$(INSTALL_DIR) $(1)/usr/share/doc/metacubexd
	$(INSTALL_DATA) ./LICENSE $(1)/usr/share/doc/metacubexd/LICENSE
endef

$(eval $(call BuildPackage,metacubexd))
