include $(TOPDIR)/rules.mk

PKG_NAME:=graft
PKG_VERSION:=0.2.2
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-github
PKG_VENDOR_REPO:=eonik-ai/graft
PKG_VENDOR_TAG:=v$(PKG_VERSION)
PKG_VENDOR_HASH:=aa736b49bd825eaabcd0d713b3c0e502f794766c1c65cf061d18963daa69bf3b
PKG_HASH:=e46dcd8f08e64e1e29a415e988d132b65ed5a04df207dcf672c42020fbe049c8

PKG_MAINTAINER:=Abinash Senapati <abinashsena@gmail.com>
PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE

PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

define Package/graft
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Change the hook. Keep the body
  URL:=https://github.com/eonik-ai/graft
  DEPENDS:=$(RUST_PKG_DEPENDS) +ffmpeg
endef

define Package/graft/description
  Local-first composition workspace. Incremental compiler for video.
  Git owns recipe history; graft owns scions, layers, and compile.
  Runtime ffmpeg is not linked; graft shells out.
endef

define Package/graft/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/graft $(1)/usr/bin
endef

$(eval $(call RustBinPackage,graft))
$(eval $(call BuildPackage,graft))
