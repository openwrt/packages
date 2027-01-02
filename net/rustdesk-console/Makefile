# SPDX-License-Identifier: AGPL-3.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=rustdesk-console
PKG_VERSION:=1.11.0
PKG_RELEASE:=1
PKG_LICENSE:=AGPL-3.0-only
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=Zhiyuan Yu <YuZhiYuanDev@outlook.com>
PKG_CPE_ID:=cpe:/a:rustdesk:rustdesk-console

# Web frontend version (may differ from backend PKG_VERSION)
WEB_VERSION:=1.9.0

# Frontend source for Rust compilation
PKG_SOURCE:=rustdesk-console-web-$(WEB_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/databk/rustdesk-console-web/tar.gz/$(WEB_VERSION)
PKG_HASH:=796f898c329a2e281dcb58bcd4f80de3b3beee6f9bab5014a9b5d5607b5e0958

PKG_BUILD_DEPENDS:=rust/host
PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

STRIP:=:
RSTRIP:=

# Pre-built static assets for rust-embed
WEB_DIST_FILE:=rustdesk-console-web-dist-$(WEB_VERSION).tar.gz
WEB_DIST_HASH:=bca46c78b9057d2c85a16d65eecd99a0c1f318c5412823089ca6dfad30070473

define Download/web-dist
  URL:=https://github.com/databk/rustdesk-console-web/releases/download/$(WEB_VERSION)/
  URL_FILE:=rustdesk-console-web-$(WEB_VERSION).tar.gz
  FILE:=$(WEB_DIST_FILE)
  HASH:=$(WEB_DIST_HASH)
endef

define Package/rustdesk-console
  SECTION:=net
  CATEGORY:=Network
  TITLE:=RustDesk Console with its native web frontend
  URL:=https://github.com/databk/rustdesk-console
  DEPENDS:=@(x86_64||aarch64) +libstdcpp +libgcc $(RUST_PKG_DEPENDS)
  USERID:=rustdesk-console:rustdesk-console
endef

define Package/rustdesk-console/description
  Native Console API and web UI, supervised by procd. The backend ships as
  a private Node runtime bundle; the web frontend is a self-contained Rust
  binary with embedded static assets. Disabled until configured.
endef

define Package/rustdesk-console/conffiles
/etc/config/rustdesk-console
/etc/rustdesk-console/credentials
endef

define Build/Prepare
	$(call Build/Prepare/Default)
	mkdir -p $(PKG_BUILD_DIR)/web-src/dist
	tar xzf $(DL_DIR)/$(WEB_DIST_FILE) -C $(PKG_BUILD_DIR)/web-src/dist --strip-components=1
	test -n "$(CONSOLE_BUNDLE)" && test -x "$(CONSOLE_BUNDLE)/rustdesk-console"
	test ! -e "$(CONSOLE_BUNDLE)/sea-prep.blob"
endef

MAKE_PATH:=web-src/server

define Package/rustdesk-console/install
	$(INSTALL_DIR) $(1)/usr/lib/rustdesk-console/backend $(1)/usr/lib/rustdesk-console/web
	$(CP) $(CONSOLE_BUNDLE)/rustdesk-console $(CONSOLE_BUNDLE)/node \
		$(CONSOLE_BUNDLE)/console.cjs $(CONSOLE_BUNDLE)/node_modules \
		$(CONSOLE_BUNDLE)/templates $(CONSOLE_BUNDLE)/build-info.json \
		$(CONSOLE_BUNDLE)/release-metadata.json $(1)/usr/lib/rustdesk-console/backend/
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/rustdesk-console-web $(1)/usr/lib/rustdesk-console/web/
	$(INSTALL_DIR) $(1)/etc/config $(1)/etc/init.d $(1)/usr/libexec
	$(INSTALL_CONF) ./files/rustdesk-console.config $(1)/etc/config/rustdesk-console
	$(INSTALL_BIN) ./files/rustdesk-console.init $(1)/etc/init.d/rustdesk-console
	$(INSTALL_BIN) ./files/rustdesk-console-run $(1)/usr/libexec/rustdesk-console-run
	sh ./normalize-musl.sh $(1)/usr/lib/rustdesk-console $(STAGING_DIR_HOST)/bin/patchelf
	find $(1)/usr/lib/rustdesk-console -type d -exec chmod 755 '{}' +
	find $(1)/usr/lib/rustdesk-console -type f -exec chmod 644 '{}' +
	chmod 755 $(1)/usr/lib/rustdesk-console/backend/node \
		$(1)/usr/lib/rustdesk-console/backend/rustdesk-console \
		$(1)/usr/lib/rustdesk-console/web/rustdesk-console-web
endef

$(eval $(call Download,web-dist))
$(eval $(call RustBinPackage,rustdesk-console))
$(eval $(call BuildPackage,rustdesk-console))
