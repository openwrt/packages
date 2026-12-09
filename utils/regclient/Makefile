# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=regclient
PKG_VERSION:=0.12.0
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/regclient/regclient/tar.gz/v$(PKG_VERSION)?
PKG_HASH:=5da3b423ad9f0d2389a6f59ac3c000907317bdc019b7e61fc1e1bacc3b3b25b1

PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=Bruce Chen <a805899926@gmail.com>

PKG_BUILD_DEPENDS:=golang/host
PKG_BUILD_PARALLEL:=1
PKG_BUILD_FLAGS:=no-mips16

GO_PKG:=github.com/regclient/regclient

REGCLIENT_VERSION_TAG:=v$(PKG_VERSION)
REGCLIENT_VERSION_PKG:=github.com/regclient/regclient/internal/version
GO_PKG_LDFLAGS_X:=$(REGCLIENT_VERSION_PKG).vcsTag=$(REGCLIENT_VERSION_TAG)

include $(INCLUDE_DIR)/package.mk
include ../../lang/golang/golang-package.mk

define Package/regclient
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=regclient is an OCI client for registry servers and the OCI Image Layout.
  URL:=https://github.com/regclient/regclient
  DEPENDS:=$(GO_ARCH_DEPENDS)
endef

define Package/regclient/description
  regclient is an OCI client for registry servers and the OCI Image Layout.
endef

define Package/regclient/install
	$(call GoPackage/Package/Install/Bin,$(1))
endef

$(eval $(call GoBinPackage,regclient))
$(eval $(call BuildPackage,regclient))
