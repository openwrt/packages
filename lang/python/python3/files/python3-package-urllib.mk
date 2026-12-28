# Copyright (C) 2019 Alexandru Ardelean <ardeleanalex@gmail.com>
#
# SPDX-License-Identifier: GPL-2.0-only

define Package/python3-urllib
$(call Package/python3/Default)
  TITLE+= URL handling modules
  DEPENDS:=+python3-light
endef

define Package/python3-urllib/description
$(call Package/python3/Default/description)

This package contains the URL handling modules.
endef

$(eval $(call Py3BasePackage,python3-urllib, \
	/usr/lib/python$(PYTHON3_VERSION)/email \
	/usr/lib/python$(PYTHON3_VERSION)/urllib \
))
