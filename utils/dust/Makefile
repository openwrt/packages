include $(TOPDIR)/rules.mk

PKG_NAME:=dust
PKG_VERSION:=1.2.6
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-github
PKG_VENDOR_REPO:=bootandy/dust
PKG_VENDOR_TAG:=v$(PKG_VERSION)
PKG_VENDOR_HASH:=9dd1ec7576d43574e6f48342cb96a5087338b4c308460a848f5895f72ddc3bc9
PKG_HASH:=5e009ecee671e76a784e120aff6de217313cb5d384c3037587dca16d8663719c

PKG_MAINTAINER:=John Audia <therealgraysky@proton.me>
PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE

PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

define Package/dust
  SECTION:=utils
  CATEGORY:=Utilities
  DEPENDS:=$(RUST_PKG_DEPENDS)
  TITLE:=A more intuitive version of du in Rust
  URL:=https://github.com/bootandy/dust
endef

define Package/dust/description
  A more intuitive, modern take on the classic 'du' command. Written
  in Rust, it offers a human readable overview of disk space using a
  top-down size sorting, graphical tree layout, and multi-threaded
  scanning for high-performance directory analysis.
endef

define Package/dust-completions
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Shell completions for dust
  URL:=https://github.com/bootandy/dust
  DEPENDS:=dust
endef

define Package/dust-completions/description
  Fish and Zsh shell completions for dust.
endef

define Package/dust/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/dust $(1)/usr/bin/dust
endef

define Package/dust-completions/install
	$(INSTALL_DIR) $(1)/usr/share/fish/vendor_completions.d
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/completions/dust.fish \
		$(1)/usr/share/fish/vendor_completions.d/dust.fish

	$(INSTALL_DIR) $(1)/usr/share/zsh/site-functions
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/completions/_dust \
		$(1)/usr/share/zsh/site-functions/_dust
endef

$(eval $(call RustBinPackage,dust))
$(eval $(call BuildPackage,dust))
$(eval $(call BuildPackage,dust-completions))
