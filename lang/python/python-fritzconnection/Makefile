#
# Copyright (C) 2026 Luigi Baldoni
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=python-fritzconnection
PKG_VERSION:=1.15.1
PKG_RELEASE:=1

PYPI_NAME:=fritzconnection
PKG_HASH:=aa40b0a850f65fd7ea0483e65f733aa534d63c5e5bb9a8306c63e9dfd0bcf5dd

PKG_MAINTAINER:=Luigi Baldoni <aloisio@gmx.com>
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE.txt

PKG_BUILD_DEPENDS:=python-setuptools/host

include $(TOPDIR)/feeds/packages/lang/python/pypi.mk
include $(INCLUDE_DIR)/package.mk
include $(TOPDIR)/feeds/packages/lang/python/python3-package.mk

define Package/python3-fritzconnection
  SECTION:=lang
  CATEGORY:=Languages
  SUBMENU:=Python
  TITLE:=Communicate with the Fritz!Box
  URL:=https://github.com/kbr/fritzconnection
  DEPENDS:=+python3-light +python3-requests
endef

define Package/python3-fritzconnection/description
  fritzconnection is a python tool to communicate with the AVM Fritz!Box by the
  TR-064 protocol and the AHA-HTTP-Interface
endef

$(eval $(call Py3Package,python3-fritzconnection))
$(eval $(call BuildPackage,python3-fritzconnection))
$(eval $(call BuildPackage,python3-fritzconnection-src))
