# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=doorman
PKG_VERSION:=4.2.0
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/darsaliq00/doorman/tar.gz/v$(PKG_VERSION)?
PKG_HASH:=391acd3403179dc10073f038a9fcfd728c8c56e6d8d80fc8f78206de8bd40520

PKG_LICENSE:=GPL-3.0-or-later
PKG_LICENSE_FILES:=LICENSE NOTICE
PKG_MAINTAINER:=Mohammad Saliq <darsaliq001@proton.me>

include $(INCLUDE_DIR)/package.mk

define Package/doorman
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Doorman router management agent
  URL:=https://github.com/darsaliq00/doorman
  DEPENDS:=+ucode +ucode-mod-fs +ucode-mod-uci +ucode-mod-ubus +uhttpd +firewall4
  PKGARCH:=all
endef

define Package/doorman/description
  Provides device access controls, schedules and diagnostics for Doorman.
  Remote access requires separate network configuration.
  Set a random token and enable the service in /etc/config/doorman.
endef

define Package/doorman/conffiles
/etc/config/doorman
endef

define Build/Compile
endef

define Package/doorman/install
	$(INSTALL_DIR) $(1)/usr/share/ucode/doorman
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/router/doorman/*.uc $(1)/usr/share/ucode/doorman/
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/router/doorman/doorman $(1)/usr/bin/doorman
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/doorman.init $(1)/etc/init.d/doorman
	$(INSTALL_DIR) $(1)/www-doorman/cgi-bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/router/doorman/api $(1)/www-doorman/cgi-bin/api
	$(INSTALL_DIR) $(1)/www-doorman-portal/cgi-bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/router/doorman/portal.cgi $(1)/www-doorman-portal/cgi-bin/portal
	$(INSTALL_DIR) $(1)/www-doorman-ask/cgi-bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/router/doorman/ask.cgi $(1)/www-doorman-ask/cgi-bin/ask
	$(INSTALL_DIR) $(1)/etc/hotplug.d/iface
	$(INSTALL_DATA) ./files/90-doorman.hotplug $(1)/etc/hotplug.d/iface/90-doorman
	$(INSTALL_DIR) $(1)/usr/share/doorman
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/router/doorman/mesh.sh $(1)/usr/share/doorman/mesh.sh
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/router/doorman/ts-zone.sh $(1)/usr/share/doorman/ts-zone.sh
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/NOTICE $(1)/usr/share/doorman/
	echo "$(PKG_VERSION)" > $(1)/usr/share/doorman/version
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/doorman.config $(1)/etc/config/doorman
endef

$(eval $(call BuildPackage,doorman))
