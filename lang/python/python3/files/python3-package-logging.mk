# Copyright (C) 2006-2016 OpenWrt.org
#
# SPDX-License-Identifier: GPL-2.0-only

define Package/python3-logging
$(call Package/python3/Default)
  TITLE+= logging module
  DEPENDS:=+python3-light
endef

define Package/python3-logging/description
$(call Package/python3/Default/description)

This package contains the logging module.
endef

$(eval $(call Py3BasePackage,python3-logging, \
	/usr/lib/python$(PYTHON3_VERSION)/logging \
))
