# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (c) 2025-2026 Pierre Gaufillet <pierre.gaufillet@bergamote.eu>

include $(TOPDIR)/rules.mk

PKG_NAME:=lease-sync
PKG_VERSION:=1.2.2
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/pgaufillet/lease-sync/tar.gz/v$(PKG_VERSION)?
PKG_HASH:=ca46b3364ea1b547f3c401c58200c805b705c575e44df97862c6ea626a53fb8a

PKG_MAINTAINER:=Pierre Gaufillet <pierre.gaufillet@bergamote.eu>
PKG_LICENSE:=GPL-2.0-or-later
PKG_LICENSE_FILES:=LICENSE

PKG_BUILD_PARALLEL:=1
MAKE_PATH:=daemon

include $(INCLUDE_DIR)/package.mk

MAKE_FLAGS += STATEDIR=/var/lib/lease-sync

define Package/lease-sync
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=IP Addresses and Names
  TITLE:=DHCP Lease Synchronization Daemon
  URL:=https://github.com/pgaufillet/lease-sync
  DEPENDS:=+libubus +libubox +libopenssl +dnsmasq
endef

define Package/lease-sync/description
  Keeps the DHCP lease tables of several dnsmasq nodes in sync. Each
  node sends its lease changes to its peers over UDP and applies
  theirs through the dnsmasq ubus lease methods.
  Without ha-cluster, add script-on-renewal to /etc/dnsmasq.conf:
  otherwise lease renewals are not synced.
endef

define Package/lease-sync/conffiles
/etc/config/lease-sync
endef

define Package/lease-sync/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/daemon/lease-sync $(1)/usr/sbin/

	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/lease-sync.init $(1)/etc/init.d/lease-sync

	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/lease-sync.config $(1)/etc/config/lease-sync

	$(INSTALL_DIR) $(1)/etc/hotplug.d/dhcp
	$(INSTALL_DATA) ./files/lease-sync.hotplug $(1)/etc/hotplug.d/dhcp/50-lease-sync

endef

define Package/lease-sync/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
[ -f /etc/lease-sync/config ] && {
	echo "NOTE: As of 1.2.2, /etc/lease-sync/config is not used when lease-sync"
	echo "  is enabled in /etc/config/lease-sync. In that case,"
	echo "  /etc/lease-sync/config can be removed."
}
[ "$${PKG_UPGRADE}" = 1 ] && exit 0
echo "NOTE: Restart dnsmasq to activate the DHCP hotplug handler:"
echo "  /etc/init.d/dnsmasq restart"
echo "NOTE: Without ha-cluster, lease renewals are synced only if dnsmasq"
echo "  runs its DHCP script on renewals: add 'script-on-renewal' to"
echo "  /etc/dnsmasq.conf, then restart dnsmasq."
exit 0
endef

$(eval $(call BuildPackage,lease-sync))
