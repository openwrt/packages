# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 51DDNS

include $(TOPDIR)/rules.mk

PKG_NAME:=51ddns-agent
PKG_VERSION:=0.6.8
PKG_RELEASE:=1

PKG_SOURCE_PROTO:=git
PKG_SOURCE_URL:=https://github.com/21hkcloud/51ddns-openwrt.git
PKG_SOURCE_VERSION:=6dc3d03f4d99782181bd7891de639881ffc677c6
PKG_SOURCE_SUBDIR:=51ddns-openwrt-$(PKG_VERSION)
PKG_SOURCE:=$(PKG_SOURCE_SUBDIR).tar.gz
PKG_MIRROR_HASH:=6ac0d00076d58ce6c71fc07cfb3d5b334f9847024c71adbd45e17b21ff8602eb
PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_SOURCE_SUBDIR)

PKG_MAINTAINER:=Jinshuan Wang <21hkcloud@gmail.com>
PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE

PKG_BUILD_DEPENDS:=golang/host
PKG_BUILD_PARALLEL:=1
PKG_BUILD_FLAGS:=no-mips16

GO_PKG:=github.com/21hkcloud/51ddns-openwrt
GO_PKG_BUILD_PKG:=$(GO_PKG)/cmd/51ddns-agent
GO_PKG_LDFLAGS_X:=main.agentVersion=$(PKG_VERSION)-r$(PKG_RELEASE)

include $(INCLUDE_DIR)/package.mk
include ../../lang/golang/golang-package.mk

define Package/51ddns-agent
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=VPN
  TITLE:=Client for the 51DDNS remote access cloud
  URL:=https://github.com/21hkcloud/51ddns-openwrt
  DEPENDS:=$(GO_ARCH_DEPENDS) +ca-bundle +frpc
  EXTRA_DEPENDS:=frpc (>=0.52.0)
  USERID:=ddns51:ddns51
endef

define Package/51ddns-agent/description
  Client for the vendor-hosted 51DDNS remote access service. It contacts
  api.51ddns.com and uses feed-provided frpc. Local administrators must
  allow the protocol, destination IP and port before forwarding can start.
endef

define Package/51ddns-agent/conffiles
/etc/config/51ddns
endef

define Package/51ddns-agent/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(GO_PKG_BUILD_BIN_DIR)/51ddns-agent $(1)/usr/bin/51ddns-agent
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/51ddns.config $(1)/etc/config/51ddns
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/51ddns-agent.init $(1)/etc/init.d/51ddns-agent
	$(INSTALL_DIR) $(1)/usr/libexec
	$(INSTALL_BIN) ./files/51ddns-agent-start $(1)/usr/libexec/51ddns-agent-start
	$(INSTALL_DIR) $(1)/lib/upgrade/keep.d
	$(INSTALL_DATA) ./files/51ddns-agent.upgrade $(1)/lib/upgrade/keep.d/51ddns-agent
endef

$(eval $(call BuildPackage,51ddns-agent))
