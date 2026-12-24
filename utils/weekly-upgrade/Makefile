include $(TOPDIR)/rules.mk

PKG_NAME:=weekly-upgrade
PKG_VERSION:=2.0.0
PKG_RELEASE:=1
PKG_SOURCE:=openwrt-auto-upgrade-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/wywywywycloud/openwrt-auto-upgrade/tar.gz/refs/tags/v$(PKG_VERSION)?
PKG_HASH:=fc4945378ed6e23448ddc058c1fe605c77350279d455e2153cceaf54bceded60
PKG_BUILD_DIR:=$(BUILD_DIR)/openwrt-auto-upgrade-$(PKG_VERSION)

PKG_MAINTAINER:=Mikhail Levin <frostutuna@gmail.com>
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

define Package/weekly-upgrade
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Prepare OpenWrt images for manual review
  URL:=https://github.com/wywywywycloud/openwrt-auto-upgrade
  DEPENDS:=@USE_APK +owut +jsonfilter +flock +ca-bundle +uclient-fetch \
    +ucode +ucode-mod-fs +libustream-mbedtls
  PKGARCH:=all
endef

define Package/weekly-upgrade/description
  Schedule stable patch, same-release or advisory-triggered image
  preparation with owut. All jobs default to off. Installation is manual.
endef

define Package/weekly-upgrade/conffiles
/etc/config/weeklyupgrade
endef

define Build/Compile
endef

define Package/weekly-upgrade/install
	$(INSTALL_DIR) $(1)/etc/config $(1)/etc/uci-defaults $(1)/usr/sbin
	$(INSTALL_BIN) ./files/99-weekly-upgrade $(1)/etc/uci-defaults/99-weekly-upgrade
	$(INSTALL_CONF) ./files/weeklyupgrade $(1)/etc/config/weeklyupgrade
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/weekly-upgrade $(1)/usr/sbin/weekly-upgrade
endef

define Package/weekly-upgrade/prerm
#!/bin/sh
[ -z "$$IPKG_INSTROOT" ] || exit 0
if [ -f /etc/crontabs/root ]; then
	sed -i '\| /usr/sbin/weekly-upgrade scheduled |d' /etc/crontabs/root
	/etc/init.d/cron reload
fi
exit 0
endef

$(eval $(call BuildPackage,weekly-upgrade))
