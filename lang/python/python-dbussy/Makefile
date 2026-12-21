#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=python-dbussy
PKG_SOURCE_DATE:=2026-10-29
PKG_SOURCE_VERSION:=6bd52a849e631e0432a7d7bc7b07651bdbff9f0e
PKG_RELEASE:=1

PKG_SOURCE_PROTO:=git
PKG_SOURCE_URL:=https://gitlab.com/ldo/dbussy.git
PKG_MIRROR_HASH:=b07c737256cdc88147bddf7288590cb93f059c3525ecda083c0d81b05961a6c2

PKG_LICENSE:=LGPL-2.1-or-later
PKG_LICENSE_FILES:=COPYING
PKG_MAINTAINER:=Daniel Golle <daniel@makrotopia.org>

PKG_BUILD_DEPENDS:=python-setuptools/host

PYTHON3_PKG_WHEEL_NAME:=dbussy
PYTHON3_PKG_WHEEL_VERSION:=1.3

include $(INCLUDE_DIR)/package.mk
include ../python3-package.mk

define Package/python3-dbussy
  SECTION:=lang
  CATEGORY:=Languages
  SUBMENU:=Python
  TITLE:=D-Bus bindings over libdbus with asyncio support
  URL:=https://gitlab.com/ldo/dbussy
  DEPENDS:=+python3-light +python3-asyncio +python3-ctypes +python3-xml +libdbus
endef

define Package/python3-dbussy/description
  DBussy is a pure-Python binding for libdbus, the reference D-Bus
  implementation, accessed through ctypes. It provides the dbussy module,
  a close mapping of the libdbus API, and the ravel module, a higher-level
  interface for exporting and calling D-Bus objects, both with asyncio
  event loop integration.
endef

$(eval $(call Py3Package,python3-dbussy))
$(eval $(call BuildPackage,python3-dbussy))
$(eval $(call BuildPackage,python3-dbussy-src))
