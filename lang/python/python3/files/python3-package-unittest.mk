# Copyright (C) 2006-2016 OpenWrt.org
#
# SPDX-License-Identifier: GPL-2.0-only

define Package/python3-unittest
$(call Package/python3/Default)
  TITLE+= unittest module
  DEPENDS:=+python3-light
endef

define Package/python3-unittest/description
$(call Package/python3/Default/description)

This package contains the unittest module.
endef

$(eval $(call Py3BasePackage,python3-unittest, \
	/usr/lib/python$(PYTHON3_VERSION)/unittest \
))
