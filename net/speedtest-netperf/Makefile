# Copyright (c) 2018-2024 Tony Ambardar
#
# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=speedtest-netperf
PKG_VERSION:=1.1.0
PKG_RELEASE:=2
PKG_LICENSE:=GPL-2.0-only
PKG_MAINTAINER:=Tony Ambardar <itugrok@yahoo.com>

include $(INCLUDE_DIR)/package.mk

define Package/speedtest-netperf
	SECTION:=net
	CATEGORY:=Network
	TITLE:=Script to measure the performance of your network and router
	DEPENDS:=+netperf
	CONFLICTS:=speedtest
	PKGARCH:=all
endef

define Package/speedtest-netperf/description
Script to measure the performance of your network and router.

Please see https://github.com/openwrt/packages/blob/master/net/speedtest-netperf/files/README.md for further information.
endef

define Build/Prepare
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/speedtest-netperf/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) ./files/speedtest-netperf.sh $(1)/usr/bin/
endef

$(eval $(call BuildPackage,speedtest-netperf))
