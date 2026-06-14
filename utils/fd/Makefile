include $(TOPDIR)/rules.mk

PKG_NAME:=fd
PKG_VERSION:=10.5.2
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-github
PKG_VENDOR_REPO:=sharkdp/fd
PKG_VENDOR_TAG:=v$(PKG_VERSION)
PKG_VENDOR_HASH:=8991b6504cac33c00528050622dfe3f2a0db1be1a6faf99f69b46d1a8f737dc5
PKG_HASH:=2cc7b4cfd061e6aef5f0cc821650c5874bb70234a1d423dea7ddc7b3c7b028c6

PKG_MAINTAINER:=John Audia <therealgraysky@proton.me>
PKG_LICENSE:=Apache-2.0 MIT
PKG_LICENSE_FILES:=LICENSE-APACHE LICENSE-MIT

PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

define Package/fd
  SECTION:=utils
  CATEGORY:=Utilities
  DEPENDS:=$(RUST_PKG_DEPENDS)
  TITLE:=Simple, fast and user-friendly alternative to find
  URL:=https://github.com/sharkdp/fd
endef

define Package/fd/description
  fd is a simple, fast and user-friendly alternative to 'find'. While it
  does not aim to mirror all of find's powerful functionality, it provides
  sensible defaults for the most common use cases: an intuitive syntax,
  colorized output, smart case, regular-expression matching, and parallel
  directory traversal.
endef

define Package/fd-completions
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Zsh completion for fd
  URL:=https://github.com/sharkdp/fd
  DEPENDS:=fd
  PKGARCH:=all
endef

define Package/fd-completions/description
  Zsh shell completion for fd.
endef

define Package/fd/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/fd $(1)/usr/bin/fd
endef

define Package/fd-completions/install
	$(INSTALL_DIR) $(1)/usr/share/zsh/site-functions
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/contrib/completion/_fd \
		$(1)/usr/share/zsh/site-functions/_fd
endef

# Disable use-jemalloc: a custom #[global_allocator] with dynamic libstd
# splits allocations between jemalloc and libc (rust-lang/rust#114518).
RUST_PKG_FEATURES:=completions
CARGO_PKG_ARGS+= --no-default-features

$(eval $(call RustBinPackage,fd))
$(eval $(call BuildPackage,fd))
$(eval $(call BuildPackage,fd-completions))
