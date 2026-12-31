include $(TOPDIR)/rules.mk

PKG_NAME:=cfmon
PKG_VERSION:=1.0
PKG_RELEASE:=6

PKG_MAINTAINER:=Frank Boerkamp <frankboerkamp@hotmail.com>
PKG_LICENSE:=MIT

include $(INCLUDE_DIR)/package.mk

# LuCI UI dependencies (OpenWrt 24.10+/25.x):
#   luci-base  - core JS framework (view.extend, form.Map, uci) and
#                the rpcd uci-access plugin the view talks to
#   rpcd       - hosts the uci-access plugin; the ACL grant in
#                files/root/usr/share/rpcd/acl.d/ permits read/write
#                on the cfmon config only
# The daemon shells out to the nft binary shipped with firewall4 and
# to the conntrack binary from conntrack-tools, so no nftables package
# dependency is needed; luci-mod-rpc is a legacy module this view never
# calls.
define Package/cfmon
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Monitor conntrack for CDN domains and populate nft sets
  DEPENDS:=+luci-base +rpcd +conntrack
endef

define Package/cfmon/description
  Monitors the netfilter connection tracking table for TCP/UDP
  connections to configured CDN domains (reverse-DNS matched),
  appends observed IPs to per-list, per-family files in
  /etc/luci-uploads and keeps nftables sets in the fw4 table in
  sync. Configured via UCI in /etc/config/cfmon, with a LuCI page
  under Network -> CFmon.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(CP) ./cfmon.c $(PKG_BUILD_DIR)/
	$(CP) ./files $(PKG_BUILD_DIR)/
endef

define Build/Compile
	$(TARGET_CC) $(TARGET_CFLAGS) \
		-o $(PKG_BUILD_DIR)/cfmon \
		$(PKG_BUILD_DIR)/cfmon.c \
		$(TARGET_LDFLAGS)
endef

# Install the compiled binary and the files/ tree explicitly. Copying
# files/ into PKG_BUILD_DIR in Build/Prepare is not enough on every
# build system version, so stage everything here:
#   files/etc/config/cfmon            -> /etc/config/cfmon
#   files/etc/init.d/cfmon            -> /etc/init.d/cfmon (executable)
#   files/www/.../view/cfmon.js       -> /www/.../view/cfmon.js
#   files/root/usr/share/...          -> /usr/share/... (menu.d, acl.d)
define Package/cfmon/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/cfmon $(1)/usr/bin/cfmon
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/files/etc/config/cfmon \
		$(1)/etc/config/cfmon
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/files/etc/init.d/cfmon \
		$(1)/etc/init.d/cfmon
	$(INSTALL_DIR) $(1)/www/luci-static/resources/view
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/files/www/luci-static/resources/view/cfmon.js \
		$(1)/www/luci-static/resources/view/cfmon.js
	$(INSTALL_DIR) $(1)/usr/share/luci/menu.d
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/files/root/usr/share/luci/menu.d/luci-app-cfmon.json \
		$(1)/usr/share/luci/menu.d/luci-app-cfmon.json
	$(INSTALL_DIR) $(1)/usr/share/rpcd/acl.d
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/files/root/usr/share/rpcd/acl.d/luci-app-cfmon.json \
		$(1)/usr/share/rpcd/acl.d/luci-app-cfmon.json
endef

define Package/cfmon/postinst
	# enable the service on first install
	/etc/init.d/cfmon enable
endef

$(eval $(call BuildPackage,cfmon))
