include $(TOPDIR)/rules.mk

PKG_NAME:=weekly-upgrade
PKG_VERSION:=1.2.0
PKG_RELEASE:=1
PKG_SOURCE_VERSION:=8ae4ed74c7e4bc5b75f9ab5e8fca0c7c3447687f
PKG_SOURCE:=openwrt-auto-upgrade-$(PKG_SOURCE_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/wywywywycloud/openwrt-auto-upgrade/tar.gz/$(PKG_SOURCE_VERSION)?
PKG_HASH:=128be04c017e7775a93a52df29c27ae5c7fdea97af7f7d708fa5d27747929a8a
PKG_BUILD_DIR:=$(BUILD_DIR)/openwrt-auto-upgrade-$(PKG_SOURCE_VERSION)
PKG_MAINTAINER:=Mikhail Levin <frostutuna@gmail.com>
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

define Package/weekly-upgrade
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Schedule owut upgrades
  URL:=https://github.com/wywywywycloud/openwrt-auto-upgrade
  DEPENDS:=+owut +jsonfilter +flock +ca-bundle
  PKGARCH:=all
endef

define Package/weekly-upgrade/description
  Schedule same-release upgrades for matching security fixes and
  stable patch upgrades with owut. Both schedules default to off.
endef

define Package/weekly-upgrade/conffiles
/etc/config/weeklyupgrade
endef

define Build/Compile
endef

define Package/weekly-upgrade/install
	$(INSTALL_DIR) $(1)/etc/config $(1)/usr/sbin
	$(INSTALL_CONF) ./files/weeklyupgrade $(1)/etc/config/weeklyupgrade
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/weekly-upgrade $(1)/usr/sbin/weekly-upgrade
endef

define Package/weekly-upgrade/postinst
#!/bin/sh
[ -z "$$IPKG_INSTROOT" ] || exit 0
mkdir -p /etc/crontabs
line='* * * * * /usr/sbin/weekly-upgrade scheduled 2>&1 | logger -t weekly-upgrade'
grep -Fqx "$$line" /etc/crontabs/root 2>/dev/null || echo "$$line" >> /etc/crontabs/root
/etc/init.d/cron reload
endef

define Package/weekly-upgrade/prerm
#!/bin/sh
[ -z "$$IPKG_INSTROOT" ] || exit 0
sed -i '\| /usr/sbin/weekly-upgrade scheduled |d' /etc/crontabs/root
/etc/init.d/cron reload
endef

$(eval $(call BuildPackage,weekly-upgrade))
