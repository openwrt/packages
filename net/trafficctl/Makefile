# SPDX-License-Identifier: Apache-2.0

include $(TOPDIR)/rules.mk

PKG_NAME:=trafficctl
PKG_VERSION:=2.4.1
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.xz
PKG_SOURCE_URL:=https://github.com/YusDyr/luci-app-trafficctl/releases/download/v$(PKG_VERSION)
PKG_HASH:=461b89c1d22df9c339b02f7eeb41f565b9f2b76836a2ccc837b5fe909c95e2ac
PKG_BUILD_DIR:=$(BUILD_DIR)/luci-app-trafficctl-$(PKG_VERSION)

PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=Denis Iusupov <yusdyr@gmail.com>

include $(INCLUDE_DIR)/package.mk

define Package/trafficctl/Default
  SECTION:=net
  CATEGORY:=Network
  URL:=https://github.com/YusDyr/luci-app-trafficctl
  PKGARCH:=all
endef

# trafficctl-shaper, trafficctl-wifi and trafficctl-full hold no files: they
# pull in the tools of the optional parts, which trafficctl checks for at
# run time.
define Package/trafficctl
  $(call Package/trafficctl/Default)
  TITLE:=Per-device traffic monitoring and control
  DEPENDS:=+conntrack +kmod-nft-netdev +firewall4 +ucode +ucode-mod-fs +ucode-mod-uci +ucode-mod-ubus
endef

define Package/trafficctl-shaper
  $(call Package/trafficctl/Default)
  TITLE:=Traffic shaping (tc/HTB) for trafficctl
  DEPENDS:=+trafficctl +tc +kmod-sched-core +kmod-ifb
  EXTRA_DEPENDS:=trafficctl (=$(PKG_VERSION)-r$(PKG_RELEASE))
endef

define Package/trafficctl-wifi
  $(call Package/trafficctl/Default)
  TITLE:=WiFi clients and WiFi blocking for trafficctl
  DEPENDS:=+trafficctl +iw +hostapd-utils
  EXTRA_DEPENDS:=trafficctl (=$(PKG_VERSION)-r$(PKG_RELEASE))
endef

define Package/trafficctl-telegram
  $(call Package/trafficctl/Default)
  TITLE:=Telegram bot for trafficctl
  DEPENDS:=+trafficctl +curl
  EXTRA_DEPENDS:=trafficctl (=$(PKG_VERSION)-r$(PKG_RELEASE))
endef

define Package/trafficctl-full
  $(call Package/trafficctl/Default)
  TITLE:=trafficctl with every optional part
  DEPENDS:=+trafficctl +trafficctl-shaper +trafficctl-wifi +trafficctl-telegram
  EXTRA_DEPENDS:=trafficctl (=$(PKG_VERSION)-r$(PKG_RELEASE)), trafficctl-shaper (=$(PKG_VERSION)-r$(PKG_RELEASE)), trafficctl-wifi (=$(PKG_VERSION)-r$(PKG_RELEASE)), trafficctl-telegram (=$(PKG_VERSION)-r$(PKG_RELEASE))
endef

define Package/trafficctl/description
  Per-device traffic monitoring (conntrack), rate limiting (nftables),
  internet blocking, a global internet cut, port-forward control, device
  notifications and a Prometheus exporter. Optional parts are packages of
  their own: trafficctl-shaper (traffic shaping with tc/HTB), trafficctl-wifi
  (WiFi clients and WiFi MAC filtering) and trafficctl-telegram (the Telegram
  bot), or trafficctl-full for all of them. The web interface is
  luci-app-trafficctl. The ntfy, webhook and Telegram notification senders
  need curl.
endef

define Package/trafficctl-shaper/description
  Traffic shaping for trafficctl: per-device tc/HTB queues on the LAN device
  (download) and an IFB device (upload). Pulls in tc, kmod-sched-core and
  kmod-ifb; holds no files of its own.
endef

define Package/trafficctl-wifi/description
  WiFi support for trafficctl: the WiFi clients with their band and signal,
  and WiFi MAC filtering through the radio's ACL. Pulls in iw and
  hostapd-utils; holds no files of its own. Without this package a WiFi
  block is a temporary (one hour) hostapd ban over ubus.
endef

define Package/trafficctl-full/description
  trafficctl with every optional part: trafficctl-shaper, trafficctl-wifi and
  trafficctl-telegram. Holds no files of its own; install trafficctl and only
  the parts you need instead for a smaller install.
endef

define Package/trafficctl-telegram/description
  A Telegram bot for trafficctl: device status, and block, WiFi block,
  limit and shape buttons per device. Configured in /etc/config/trafficctl
  (section telegram) or from luci-app-trafficctl.
endef

define Package/trafficctl/conffiles
/etc/config/trafficctl
endef

define Build/Compile
endef

# The config holds the bot and metrics tokens, so it is installed at 0600.
define Package/trafficctl/install
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/trafficctl.config $(1)/etc/config/trafficctl
	$(INSTALL_DIR) $(1)/etc/hotplug.d/dhcp
	$(INSTALL_DATA) ./files/trafficctl-newdevice.hotplug $(1)/etc/hotplug.d/dhcp/99-trafficctl-newdevice
	$(INSTALL_DIR) $(1)/etc/hotplug.d/iface
	$(INSTALL_DATA) ./files/trafficctl-shapes.hotplug $(1)/etc/hotplug.d/iface/99-trafficctl-shapes
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/trafficctl-cut.init $(1)/etc/init.d/trafficctl-cut
	$(INSTALL_BIN) ./files/trafficctl-history.init $(1)/etc/init.d/trafficctl-history
	$(INSTALL_BIN) ./files/trafficctl-notify.init $(1)/etc/init.d/trafficctl-notify
	$(INSTALL_DIR) $(1)/lib/upgrade/keep.d
	$(INSTALL_DATA) ./files/trafficctl.keep $(1)/lib/upgrade/keep.d/trafficctl
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/trafficctl/files/usr/sbin/trafficctl $(1)/usr/sbin/
	$(INSTALL_DIR) $(1)/usr/share/ucode/trafficctl
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/trafficctl/files/usr/share/ucode/trafficctl/ctl.uc $(1)/usr/share/ucode/trafficctl/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/trafficctl/files/usr/share/ucode/trafficctl/cut.uc $(1)/usr/share/ucode/trafficctl/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/trafficctl/files/usr/share/ucode/trafficctl/history.uc $(1)/usr/share/ucode/trafficctl/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/trafficctl/files/usr/share/ucode/trafficctl/lib.uc $(1)/usr/share/ucode/trafficctl/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/trafficctl/files/usr/share/ucode/trafficctl/limit.uc $(1)/usr/share/ucode/trafficctl/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/trafficctl/files/usr/share/ucode/trafficctl/net.uc $(1)/usr/share/ucode/trafficctl/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/trafficctl/files/usr/share/ucode/trafficctl/notify.uc $(1)/usr/share/ucode/trafficctl/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/trafficctl/files/usr/share/ucode/trafficctl/portfw.uc $(1)/usr/share/ucode/trafficctl/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/trafficctl/files/usr/share/ucode/trafficctl/report.uc $(1)/usr/share/ucode/trafficctl/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/trafficctl/files/usr/share/ucode/trafficctl/shape.uc $(1)/usr/share/ucode/trafficctl/
	$(INSTALL_DIR) $(1)/www/cgi-bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/trafficctl/files/www/cgi-bin/trafficctl-metrics $(1)/www/cgi-bin/
endef

# Restart the running services so that they pick up the upgraded scripts.
define Package/trafficctl/postinst
#!/bin/sh
if [ -z "$${IPKG_INSTROOT}" ]; then
	if [ -f /var/run/trafficctl/cut.state ] && [ -x /etc/init.d/trafficctl-cut ]; then
		/etc/init.d/trafficctl-cut restart 2>/dev/null || true
	fi
	if [ -x /etc/init.d/trafficctl-notify ] && /etc/init.d/trafficctl-notify enabled; then
		/etc/init.d/trafficctl-notify restart 2>/dev/null || true
	fi
	if [ -x /etc/init.d/trafficctl-history ]; then
		if [ "$$(uci -q get trafficctl.history.enabled)" = "1" ]; then
			/etc/init.d/trafficctl-history enable 2>/dev/null || true
		fi
		if /etc/init.d/trafficctl-history enabled; then
			/etc/init.d/trafficctl-history restart 2>/dev/null || true
		fi
	fi
	if [ -x /usr/sbin/trafficctl ]; then
		TCTL_NOTIFY=0 /usr/sbin/trafficctl restore >/dev/null 2>&1 || true
	fi
	if [ -f /usr/share/rpcd/ucode/luci.trafficctl.uc ]; then
		/etc/init.d/rpcd reload 2>/dev/null || true
	fi
fi
exit 0
endef

# Release a global internet cut on removal: its drop rule must not outlive
# the package.
define Package/trafficctl/prerm
#!/bin/sh
if [ -z "$${IPKG_INSTROOT}" ]; then
	/usr/sbin/trafficctl cut release >/dev/null 2>&1 || true
	rm -f /var/run/trafficctl/cut.state /etc/trafficctl/cut.state
	nft delete table inet tctl_cut 2>/dev/null || true
fi
exit 0
endef

define Package/trafficctl-telegram/postinst
#!/bin/sh
if [ -z "$${IPKG_INSTROOT}" ] && [ -x /etc/init.d/trafficctl-telegram ] && [ "$$(uci -q get trafficctl.telegram.enabled)" = "1" ]; then
	/etc/init.d/trafficctl-telegram enable 2>/dev/null || true
	/etc/init.d/trafficctl-telegram restart 2>/dev/null || true
fi
exit 0
endef

define Package/trafficctl-telegram/install
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/trafficctl-telegram.init $(1)/etc/init.d/trafficctl-telegram
	$(INSTALL_DIR) $(1)/usr/libexec/trafficctl
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/trafficctl/files-telegram/usr/libexec/trafficctl/trafficctl-telegram.uc $(1)/usr/libexec/trafficctl/
	$(INSTALL_DIR) $(1)/usr/share/ucode/trafficctl
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/trafficctl/files-telegram/usr/share/ucode/trafficctl/telegram.uc $(1)/usr/share/ucode/trafficctl/
endef

define Package/trafficctl-shaper/install
	true
endef

define Package/trafficctl-wifi/install
	true
endef

define Package/trafficctl-full/install
	true
endef

$(eval $(call BuildPackage,trafficctl))
$(eval $(call BuildPackage,trafficctl-shaper))
$(eval $(call BuildPackage,trafficctl-wifi))
$(eval $(call BuildPackage,trafficctl-telegram))
$(eval $(call BuildPackage,trafficctl-full))
