#
# Copyright (C) 2021 CZ.NIC, z. s. p. o. (https://www.nic.cz/)
#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=tailscale
PKG_VERSION:=1.106.5
PKG_RELEASE:=2

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/tailscale/tailscale/tar.gz/v$(PKG_VERSION)?
PKG_HASH:=bd66c6e2f1ab47b34c648d701ec3c3e0c47ac18dbaf2d49182328c7bee08f450

PKG_MAINTAINER:=Zephyr Lykos <self@mochaa.ws>, \
		Sandro Jäckel <sandro.jaeckel@gmail.com>
PKG_LICENSE:=BSD-3-Clause
PKG_LICENSE_FILES:=LICENSE
PKG_CPE_ID:=cpe:/a:tailscale:tailscale

PKG_BUILD_DIR:=$(BUILD_DIR)/tailscale-$(PKG_VERSION)
PKG_BUILD_DEPENDS:=golang/host
PKG_BUILD_PARALLEL:=1
PKG_BUILD_FLAGS:=no-mips16

GO_PKG:=tailscale.com/cmd/tailscaled
GO_PKG_LDFLAGS:=-X 'tailscale.com/version.longStamp=$(PKG_VERSION)-$(PKG_RELEASE) (OpenWrt)'
GO_PKG_LDFLAGS_X:=tailscale.com/version.shortStamp=$(PKG_VERSION)

TS_TAGS_FULL:= \
	ts_include_cli \
	ts_omit_androidbin \
	ts_omit_androiddns \
	ts_omit_aws \
	ts_omit_clientupdate \
	ts_omit_cloud \
	ts_omit_completion \
	ts_omit_completion_scripts \
	ts_omit_dbus \
	ts_omit_desktop_sessions \
	ts_omit_flashappliance \
	ts_omit_identityfederation \
	ts_omit_kube \
	ts_omit_networkmanager \
	ts_omit_resolved \
	ts_omit_sdnotify \
	ts_omit_serviceclientprefs \
	ts_omit_ssh \
	ts_omit_synology \
	ts_omit_syspolicy \
	ts_omit_systray \
	ts_omit_tap \
	ts_omit_webbrowser

TS_TAGS_DEFAULT:=$(TS_TAGS_FULL) \
	ts_omit_acme \
	ts_omit_bakedroots \
	ts_omit_bird \
	ts_omit_conn25 \
	ts_omit_drive \
	ts_omit_gro \
	ts_omit_netstack \
	ts_omit_outboundproxy \
	ts_omit_qrcodes \
	ts_omit_relayserver \
	ts_omit_serve \
	ts_omit_taildrop \
	ts_omit_tailnetlock \
	ts_omit_tpm \
	ts_omit_webclient

TS_TAGS_MINI:=$(TS_TAGS_DEFAULT) \
	ts_omit_ace \
	ts_omit_appconnectors \
	ts_omit_captiveportal \
	ts_omit_capture \
	ts_omit_cliconndiag \
	ts_omit_clientmetrics \
	ts_omit_colorable \
	ts_omit_connreject \
	ts_omit_debug \
	ts_omit_debugeventbus \
	ts_omit_debugportmapper \
	ts_omit_dnsresolvecache \
	ts_omit_doctor \
	ts_omit_favorites \
	ts_omit_hujsonconf \
	ts_omit_ipnbus \
	ts_omit_iptables \
	ts_omit_linkspeed \
	ts_omit_linuxdnsfight \
	ts_omit_listenrawdisco \
	ts_omit_logtail \
	ts_omit_netlog \
	ts_omit_oauthkey \
	ts_omit_portlist \
	ts_omit_portmapper \
	ts_omit_posture \
	ts_omit_remoteconfig \
	ts_omit_routecheck \
	ts_omit_runtimemetrics \
	ts_omit_syslog \
	ts_omit_tundevstats \
	ts_omit_unixsocketidentity \
	ts_omit_useproxy \
	ts_omit_usermetrics \
	ts_omit_wakeonlan

ifeq ($(BUILD_VARIANT),full)
	TS_TAGS:=$(TS_TAGS_FULL)
else ifeq ($(BUILD_VARIANT),mini)
	TS_TAGS:=$(TS_TAGS_MINI)
else
	TS_TAGS:=$(TS_TAGS_DEFAULT)
endif

GO_PKG_TAGS:=$(subst $(space),$(comma),$(TS_TAGS))

include $(INCLUDE_DIR)/package.mk
include ../../lang/golang/golang-package.mk

define Package/tailscale/Default
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=VPN
  TITLE:=Zero config VPN
  URL:=https://tailscale.com
  DEPENDS:=$(GO_ARCH_DEPENDS) +ca-bundle +kmod-tun
  PROVIDES:=tailscaled
endef

define Package/tailscale-full
  $(Package/tailscale/Default)
  TITLE += (full)
  VARIANT:=full
  PROVIDES+=tailscale
  CONFLICTS:=tailscale tailscale-mini
endef

define Package/tailscale
  $(Package/tailscale/Default)
  VARIANT:=default
  DEFAULT_VARIANT:=1
  CONFLICTS:=tailscale-full tailscale-mini
endef

define Package/tailscale-mini
  $(Package/tailscale/Default)
  TITLE += (mini)
  VARIANT:=mini
  PROVIDES+=tailscale
  CONFLICTS:=tailscale tailscale-full
endef

define Package/tailscale/description
  It creates a secure network between your servers, computers,
  and cloud instances. Even when separated by firewalls or subnets.
endef

Package/tailscale-full/description = $(Package/tailscale/description) \
  This variant is built with the full feature set.
Package/tailscale-mini/description = $(Package/tailscale/description) \
  This variant is built with a minimal feature set for exit node usage.

define Package/tailscale/conffiles
/etc/config/tailscale
/etc/tailscale/
endef

Package/tailscale-full/conffiles = $(Package/tailscale/conffiles)
Package/tailscale-mini/conffiles = $(Package/tailscale/conffiles)

define Package/tailscale/install
	$(INSTALL_DIR) $(1)/usr/sbin $(1)/etc/init.d $(1)/etc/config
	$(INSTALL_BIN) $(GO_PKG_BUILD_BIN_DIR)/tailscaled $(1)/usr/sbin
	$(LN) tailscaled $(1)/usr/sbin/tailscale
	$(INSTALL_BIN) ./files//tailscale.init $(1)/etc/init.d/tailscale
	$(INSTALL_DATA) ./files//tailscale.conf $(1)/etc/config/tailscale
endef

Package/tailscale-full/install = $(Package/tailscale/install)
Package/tailscale-mini/install = $(Package/tailscale/install)

$(eval $(call BuildPackage,tailscale-full))
$(eval $(call BuildPackage,tailscale))
$(eval $(call BuildPackage,tailscale-mini))
