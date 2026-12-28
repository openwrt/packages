# Copyright (C) 2006-2016 OpenWrt.org
#
# SPDX-License-Identifier: GPL-2.0-only

define Package/python3-openssl
$(call Package/python3/Default)
  TITLE+= ssl module
  DEPENDS:=+python3-light +libopenssl +ca-certs
endef

define Package/python3-openssl/description
$(call Package/python3/Default/description)

This package contains the ssl module.
endef

$(eval $(call Py3BasePackage,python3-openssl, \
	/usr/lib/python$(PYTHON3_VERSION)/lib-dynload/_hashlib.$(PYTHON3_SO_SUFFIX) \
	/usr/lib/python$(PYTHON3_VERSION)/lib-dynload/_ssl.$(PYTHON3_SO_SUFFIX) \
))
