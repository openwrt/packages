# SPDX-License-Identifier: MIT
#
# Quark Drive -> WebDAV bridge (upstream: chenqimiao/quarkdrive-webdav, MIT)
#
# Official OpenWrt feeds do not accept prebuilt binaries, so this builds the
# upstream Rust crate from source through lang/rust (rust-package.mk), the same
# way ripgrep/fd are packaged.  Output is a static musl binary.

include $(TOPDIR)/rules.mk

PKG_NAME:=quarkdrive-webdav
PKG_VERSION:=1.3.9
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-github
PKG_VENDOR_REPO:=chenqimiao/$(PKG_NAME)
PKG_VENDOR_TAG:=v$(PKG_VERSION)
PKG_VENDOR_HASH:=b3bcee816ab9bec92373aec4b1f222358b39e0b39dab857d05df840ae3ee8bcb
PKG_HASH:=a42a10d40748fe258bc1e51d94e10f3d9237ea2837dd3febce3ee5ecf3314f44

PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=fisher feng <3474734759@qq.com>

PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

# Without this the shipped binary embeds the build machine's paths verbatim
# (/home/<user>/.../dl/cargo/registry/src/...) in panic locations and
# dependency string literals.  Remap them to a neutral prefix.
CARGO_RUSTFLAGS += --remap-path-prefix=$(TOPDIR)=/build

define Package/quarkdrive-webdav
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Web Servers/Proxies
  TITLE:=Quark Drive to WebDAV bridge
  URL:=https://github.com/chenqimiao/quarkdrive-webdav
  DEPENDS:=$(RUST_PKG_DEPENDS)
endef

define Package/quarkdrive-webdav/description
  Exposes Quark Drive (Quark Pan) as a WebDAV endpoint, so any WebDAV client
  or file manager can mount it.  Authentication uses the user's Quark cookie,
  which is stored in /etc/quarkdrive/cookie.
endef

define Package/quarkdrive-webdav/conffiles
/etc/config/quarkdrive-webdav
endef

define Package/quarkdrive-webdav/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/quarkdrive-webdav $(1)/usr/bin/
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/quarkdrive-webdav.init $(1)/etc/init.d/quarkdrive-webdav
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/quarkdrive-webdav.config $(1)/etc/config/quarkdrive-webdav
	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) ./files/quarkdrive-webdav.uci-defaults $(1)/etc/uci-defaults/90_quarkdrive-webdav
endef

$(eval $(call RustBinPackage,quarkdrive-webdav))
$(eval $(call BuildPackage,quarkdrive-webdav))
