include $(TOPDIR)/rules.mk

PKG_NAME:=gdu
PKG_VERSION:=6.0.0
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/dundee/gdu/tar.gz/refs/tags/v$(PKG_VERSION)?
PKG_HASH:=ab421e606b95e22b92ad281259cc36a106c6daf315210543a0ac16e720c6f448

PKG_MAINTAINER:=John Audia <therealgraysky@proton.me>
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE.md

PKG_BUILD_DEPENDS:=golang/host
PKG_BUILD_PARALLEL:=1
PKG_BUILD_FLAGS:=no-mips16

GO_PKG:=github.com/dundee/gdu/v6
GO_PKG_BUILD_PKG:=github.com/dundee/gdu/v6/cmd/gdu

GO_PKG_LDFLAGS_X:=$(GO_PKG)/build.Version=$(PKG_VERSION)

include $(INCLUDE_DIR)/package.mk
include ../../lang/golang/golang-package.mk

define Package/gdu
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Fast disk usage analyzer
  URL:=https://github.com/dundee/gdu
  DEPENDS:=$(GO_ARCH_DEPENDS)
endef

define Package/gdu/description
  Fast disk usage analyzer with console interface written in Go.
  GDU is intended primarily for SSD disks where it can fully
  utilize parallel processing.
endef

define Package/gdu/install
	$(call GoPackage/Package/Install/Bin,$(1))
	$(INSTALL_DIR) $(1)/etc
	$(INSTALL_DATA) ./files/gdu.yaml $(1)/etc/gdu.yaml
endef

define Package/gdu/conffiles
/etc/gdu.yaml
endef

$(eval $(call GoBinPackage,gdu))
$(eval $(call BuildPackage,gdu))
