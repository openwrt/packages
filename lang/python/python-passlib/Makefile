# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.

include $(TOPDIR)/rules.mk

PKG_NAME:=python-passlib
PKG_VERSION:=1.9.6
PKG_RELEASE:=1

PYPI_NAME:=passlib
PKG_HASH:=f9d440ac69d82781df69bc231b1f48b09f8578766c3baed45d2eb734ae320b46

PKG_MAINTAINER:=Daniel F. Dickinson <dfdpublic@wildtechgarden.ca>

PKG_LICENSE:=BSD-3-Clause
PKG_LICENSE_FILES:=LICENSE

include ../pypi.mk
include $(INCLUDE_DIR)/package.mk
include ../python3-package.mk

PKG_BUILD_DEPENDS:=python-hatchling/host

define Package/python3-passlib
  SUBMENU:=Python
  SECTION:=lang
  CATEGORY:=Languages
  TITLE:=Comprehensive password hashing framework
  URL:=https://github.com/notypecheck/passlib
  DEPENDS:=+python3
  PROVIDES:=python3-libpass
endef

define Package/python3-passlib/description
  Passlib is a maintained fork of the  origin Passlib package. It was
  name Libpass for version 1.7.5 through 1.9.4. Passlib is a password
  hashing library for Python 2 & 3, which provides cross-platform
  implementations of over 30 password hashing algorithms, as well as a
  framework for managing existing password hashes. It’s designed to be
  useful for a wide range of tasks, from verifying a hash found in
  /etc/shadow, to providing full-strength password hashing for
  multi-user applications.
endef

$(eval $(call Py3Package,python3-passlib))
$(eval $(call BuildPackage,python3-passlib))
$(eval $(call BuildPackage,python3-passlib-src))
