# SPDX-License-Identifier: GPL-2.0-only
#
# Copyright (C) 2023 Luca Barbato

include $(TOPDIR)/rules.mk

PKG_NAME:=nvme-cli
PKG_VERSION:=3.3
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://github.com/linux-nvme/nvme-cli/archive/refs/tags/v$(PKG_VERSION)
PKG_HASH:=41cb53ccc6aa2c7678fefef5a047f7920f0c31dee34e3cc96ea4389d236d6fe5

PKG_LICENSE:=GPL-2.0-or-later LGPL-2.1-or-later
PKG_LICENSE_FILES:=LICENSE libnvme/COPYING
PKG_MAINTAINER:=Luca Barbato <lu_zero@luminem.org>

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/meson.mk

define Package/nvme-cli
  SECTION:=utils
  CATEGORY:=Utilities
  SUBMENU:=Disc
  TITLE:=NVMe management command line interface
  URL:=https://nvmexpress.org/
  DEPENDS:=+libnvme +libjson-c
endef

define Package/nvme-cli/description
  NVM-Express user space tooling for Linux.
endef

define Package/libnvme
  SECTION:=libs
  CATEGORY:=Libraries
  TITLE:=C Library for NVM Express on Linux
  URL:=https://github.com/linux-nvme/nvme-cli
endef

define Package/libnvme/description
  This is the libnvme development C library. libnvme provides type
  definitions for NVMe specification structures, enumerations, and
  bit fields, helper functions to construct, dispatch, and decode
  commands and payloads, and utilities to connect, scan, and manage
  nvme devices on a Linux system.
endef

# Build the plugins into nvme instead of loading them as modules.
MESON_ARGS += \
	-Ddocs=false \
	-Dexamples=false \
	-Dfabrics=enabled \
	-Djson-c=enabled \
	-Dkeyutils=disabled \
	-Dlibarchive=disabled \
	-Dlibdbus=disabled \
	-Dlibkmod=disabled \
	-Dliburing=disabled \
	-Dmi=enabled \
	-Dnvme-discoverd=disabled \
	-Dnvmf-autoconnect=disabled \
	-Dopenssl=disabled \
	-Dplugin-modules=disabled \
	-Dpython=disabled \
	-Drundir=/var/run \
	-Dtests=false

define Build/InstallDev
	$(INSTALL_DIR) $(1)/usr/include
	$(CP) $(PKG_INSTALL_DIR)/usr/include/libnvme3 $(1)/usr/include/
	$(INSTALL_DIR) $(1)/usr/lib
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libnvme3.so* $(1)/usr/lib/
	$(INSTALL_DIR) $(1)/usr/lib/pkgconfig
	$(INSTALL_DATA) $(PKG_INSTALL_DIR)/usr/lib/pkgconfig/libnvme3.pc $(1)/usr/lib/pkgconfig/
endef

define Package/nvme-cli/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(CP) $(PKG_INSTALL_DIR)/usr/sbin/nvme $(1)/usr/sbin/
endef

define Package/libnvme/install
	$(INSTALL_DIR) $(1)/usr/lib
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libnvme3.so.* $(1)/usr/lib/
endef

$(eval $(call BuildPackage,libnvme))
$(eval $(call BuildPackage,nvme-cli))
