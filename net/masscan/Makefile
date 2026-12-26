#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=masscan
PKG_VERSION:=1.3.2
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/robertdavidgraham/masscan/tar.gz/refs/tags/$(PKG_VERSION)?
PKG_HASH:=0363e82c07e6ceee68a2da48acd0b2807391ead9a396cf9c70b53a2a901e3d5f
PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)

PKG_MAINTAINER:=WebWire-NL <daanbiere@gmail.com>
PKG_LICENSE:=AGPL-3.0-only
PKG_LICENSE_FILES:=LICENSE

PKG_BUILD_PARALLEL:=1
PKG_INSTALL:=1

include $(INCLUDE_DIR)/package.mk

define Package/masscan
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Mass IP port scanner
  URL:=https://github.com/robertdavidgraham/masscan
  DEPENDS:=+libpcap +libpthread
endef

define Package/masscan/description
  Masscan is an asynchronous TCP port scanner that can scan the entire
  Internet in under 5 minutes from a single machine.
endef

define Package/masscan/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/usr/bin/masscan $(1)/usr/bin/
endef

$(eval $(call BuildPackage,masscan))
