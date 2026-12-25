# SPDX-License-Identifier: GPL-3.0-only
#
# Copyright (C) 2026 Facundo Acevedo

include $(TOPDIR)/rules.mk

PKG_NAME:=arp-whisper
PKG_VERSION:=1.0.0
PKG_RELEASE:=2

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-github
PKG_VENDOR_REPO:=FacundoAcevedo/arp-whisper
PKG_VENDOR_TAG:=f17ddcc5f996107638c4c6c8abceae5691445dc6
PKG_VENDOR_HASH:=fb9838fe8c26a97901d0055c5ef69f1381c8d632f94a29e1a7e612ca34306552
PKG_HASH:=8962b223760d8cefb3895f8645321dca730b0bbb9e993e750cd285e169d4a260

PKG_MAINTAINER:=Facundo Acevedo <facevedo@disroot.org>
PKG_LICENSE:=GPL-3.0-or-later
PKG_LICENSE_FILES:=LICENCE

PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/rust-package.mk

define Package/arp-whisper
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=ARP responses based on MAC-IP pairs
  DEPENDS:=$(RUST_PKG_DEPENDS)
  URL:=https://github.com/FacundoAcevedo/arp-whisper
endef

define Package/arp-whisper/description
  arp-whisper listens to ARP requests on a network interface and responds
  to them based on a list of IP-MAC address mappings defined in a
  configuration file.
endef

define Package/arp-whisper/conffiles
/etc/arp-whisper/arp-whisper
endef

define Package/arp-whisper/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/arp-whisper $(1)/usr/sbin/
	$(INSTALL_DIR) $(1)/etc
	$(INSTALL_DIR) $(1)/etc/arp-whisper
	$(INSTALL_CONF) ./files/etc/arp-whisper/arp-whisper $(1)/etc/arp-whisper
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/arp-whisper.init $(1)/etc/init.d/arp-whisper
endef

$(eval $(call RustBinPackage,arp-whisper))
$(eval $(call BuildPackage,arp-whisper))
