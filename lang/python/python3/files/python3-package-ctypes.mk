# Copyright (C) 2006-2016 OpenWrt.org
#
# SPDX-License-Identifier: GPL-2.0-only

define Package/python3-ctypes
$(call Package/python3/Default)
  TITLE+= ctypes module
  DEPENDS:=+python3-light +libffi
endef

define Package/python3-ctypes/description
$(call Package/python3/Default/description)

This package contains the ctypes module.
endef

$(eval $(call Py3BasePackage,python3-ctypes, \
	/usr/lib/python$(PYTHON3_VERSION)/ctypes \
	/usr/lib/python$(PYTHON3_VERSION)/lib-dynload/_ctypes.$(PYTHON3_SO_SUFFIX) \
))
