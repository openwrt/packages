# Copyright (c) 2016, prpl Foundation
#
# SPDX-License-Identifier: ISC
#
# Author: Nils Koenig <openwrt@newk.it> 

include $(TOPDIR)/rules.mk

PKG_NAME:=wifischedule
PKG_VERSION:=1.1.0
PKG_RELEASE:=0
PKG_LICENSE:=PRPL

PKG_MAINTAINER:=Nils Koenig <openwrt@newk.it> 

include $(INCLUDE_DIR)/package.mk

define Package/wifischedule
  SUBMENU:=Wireless
  TITLE:=Turns WiFi on and off according to a schedule
  SECTION:=net
  CATEGORY:=Network
  PKGARCH:=all
endef

define Package/wifischedule/description
Turns WiFi on and off according to a schedule defined in UCI.
endef

define Package/wifischedule/conffiles
/etc/config/wifi_schedule
endef

define Build/Prepare
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/wifischedule/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) ./net/usr/bin/wifi_schedule.sh $(1)/usr/bin/wifi_schedule.sh
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_DATA) ./net/etc/config/wifi_schedule $(1)/etc/config/wifi_schedule
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./net/etc/init.d/wifi_schedule $(1)/etc/init.d/wifi_schedule
endef

define Package/wifischedule/postinst
#!/bin/sh
# check if we are on real system
if [ -z "$${IPKG_INSTROOT}" ]; then
	echo "Enabling rc.d symlink for wifischedule"
	/etc/init.d/wifi_schedule enable
fi
exit 0
endef

$(eval $(call BuildPackage,wifischedule))
