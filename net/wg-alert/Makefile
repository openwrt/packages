include $(TOPDIR)/rules.mk

PKG_NAME:=wg-alert
PKG_VERSION:=0.1.0
PKG_RELEASE:=1

PKG_MAINTAINER:=James Ran <golfjim@proton.me>
PKG_LICENSE:=GPL-2.0-only
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

define Package/wg-alert
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=VPN
  TITLE:=Alert when a WireGuard tunnel stops responding
  DEPENDS:=+wireguard-tools +uclient-fetch +ca-bundle
  PKGARCH:=all
endef

define Package/wg-alert/description
  Watches a WireGuard interface and sends a push notification
  (ntfy or Telegram) when the tunnel goes down or comes back up.
endef

define Package/wg-alert/conffiles
/etc/config/wg-alert
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(CP) ./LICENSE $(PKG_BUILD_DIR)/
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/wg-alert/install
	$(INSTALL_DIR) $(1)/usr/bin $(1)/etc/init.d $(1)/etc/config
	$(INSTALL_BIN) ./files/wg-alert.sh $(1)/usr/bin/wg-alert
	$(INSTALL_BIN) ./files/wg-alert.init $(1)/etc/init.d/wg-alert
	$(INSTALL_CONF) ./files/wg-alert.config $(1)/etc/config/wg-alert
endef

$(eval $(call BuildPackage,wg-alert))
