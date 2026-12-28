# Copyright (C) 2006-2016 OpenWrt.org
#
# SPDX-License-Identifier: GPL-2.0-only

define Package/python3-multiprocessing
$(call Package/python3/Default)
  TITLE+= multiprocessing module
  DEPENDS:=+python3-light
endef

define Package/python3-multiprocessing/description
$(call Package/python3/Default/description)

This package contains the multiprocessing module.
endef

$(eval $(call Py3BasePackage,python3-multiprocessing, \
	/usr/lib/python$(PYTHON3_VERSION)/multiprocessing \
	/usr/lib/python$(PYTHON3_VERSION)/lib-dynload/_multiprocessing.$(PYTHON3_SO_SUFFIX) \
))
