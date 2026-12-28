# Copyright (C) 2021 Alexandru Ardelean <ardeleanalex@gmail.com>
#
# SPDX-License-Identifier: GPL-2.0-only

define Package/python3-readline
$(call Package/python3/Default)
  TITLE+= readline module
  DEPENDS:=+python3-light +libreadline
endef

define Package/python3-readline/description
$(call Package/python3/Default/description)

This package contains the readline module.
endef

$(eval $(call Py3BasePackage,python3-readline, \
	/usr/lib/python$(PYTHON3_VERSION)/lib-dynload/readline.$(PYTHON3_SO_SUFFIX) \
))
