# SPDX-License-Identifier: GPL-3.0-only
#
# Optional runtime package for MTUN-XD: Mihomo core (GPL-3.0).
# It installs only the binary at the path the backend already consumes; init,
# config and policy remain in the MIT `mtun-xd` package.  Not built by the
# repository's local IPK helper (requires an OpenWrt SDK with golang/host).

include $(TOPDIR)/rules.mk

PKG_NAME:=mihomo
PKG_VERSION:=1.19.36
PKG_RELEASE:=1

PKG_SOURCE:=mihomo-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://github.com/MetaCubeX/mihomo/archive/refs/tags/
PKG_SOURCE_URL_FILE:=v$(PKG_VERSION).tar.gz
PKG_HASH:=5aa7833cb1aa17b39131f6423da2c87180d7a7e18a556634b3339b809b00122a
PKG_BUILD_DIR:=$(BUILD_DIR)/mihomo-$(PKG_VERSION)
PKG_BUILD_DEPENDS:=golang/host
PKG_BUILD_PARALLEL:=1
PKG_BUILD_FLAGS:=no-mips16

PKG_MAINTAINER:=Lima Droid <ggooggllee888888@gmail.com>
PKG_LICENSE:=GPL-3.0-only
PKG_LICENSE_FILES:=LICENSE

GO_PKG:=github.com/metacubex/mihomo
GO_PKG_LDFLAGS_X:=github.com/metacubex/mihomo/constant.Version=$(PKG_VERSION)

include $(INCLUDE_DIR)/package.mk
include ../../lang/golang/golang-package.mk

define Package/mihomo
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Web Servers/Proxies
  TITLE:=Mihomo core for MTUN-XD
  URL:=https://github.com/MetaCubeX/mihomo
  DEPENDS:=$(GO_ARCH_DEPENDS) +ca-bundle +kmod-tun
  PKGARCH:=$(GO_ARCH)
endef

define Package/mihomo/description
  Optional Mihomo core package for MTUN-XD.  Installing it makes a runtime
  binary available locally so MTUN-XD does not need to fetch the core.  The
  package intentionally ships no init script or config to avoid conflicting
  with the mtun-xd backend package.
endef

define Build/Compile
	$(call GoPackage/Build/Compile)
endef

define Package/mihomo/install
	$(INSTALL_DIR) $(1)/etc/mihomo
	$(INSTALL_BIN) $(GO_PKG_BUILD_BIN_DIR)/mihomo $(1)/etc/mihomo/mihomo
	$(INSTALL_DIR) $(1)/usr/share/doc/mihomo
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/LICENSE $(1)/usr/share/doc/mihomo/LICENSE
endef

$(eval $(call GoBinPackage,mihomo))
$(eval $(call BuildPackage,mihomo))
