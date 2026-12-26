# SPDX-License-Identifier: GPL-3.0-or-later

include $(TOPDIR)/rules.mk

PKG_NAME:=profiletime
PKG_VERSION:=0.5.7
PKG_RELEASE:=1
PKG_SOURCE:=profiletime-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/owrtpc/core/tar.gz/v$(PKG_VERSION)?
PKG_HASH:=8cd0263aefcd298b673832b5046aa8401323820998a5d072f1a95a504e3c578b
PKG_BUILD_DIR:=$(BUILD_DIR)/core-$(PKG_VERSION)

PKG_LICENSE:=GPL-3.0-or-later
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=Fabrizio Pellegrini <desmofab@gmail.com>

include $(INCLUDE_DIR)/package.mk

define Package/profiletime
  SECTION:=net
  CATEGORY:=Network
  TITLE:=ProfileTime parental control service and APIs
  URL:=https://github.com/owrtpc/core
  PKGARCH:=all
  DEPENDS:=+firewall4 +jshn +jsonfilter +nftables-json +rpcd +ubus +uci \
	+ucode +ucode-mod-fs +ucode-mod-uci
endef

define Package/profiletime/description
  Profile-based parental control with shared daily allowances, UCI configuration,
  local CLI and authenticated rpcd APIs. Rules apply to assigned MAC
  addresses. When a device uses a different address, assign it to the
  profile again. No LuCI web interface is required.
endef

define Package/profiletime/conffiles
/etc/config/profiletime
endef

define Build/Compile
endef

define Package/profiletime/install
	$(INSTALL_DIR) $(1)/etc/config $(1)/etc/init.d $(1)/etc/uci-defaults
	$(INSTALL_CONF) ./files/etc/config/profiletime $(1)/etc/config/profiletime
	$(INSTALL_BIN) ./files/etc/init.d/profiletime $(1)/etc/init.d/profiletime
	$(INSTALL_BIN) ./files/etc/uci-defaults/90-profiletime $(1)/etc/uci-defaults/90-profiletime
	$(INSTALL_DIR) $(1)/usr/sbin $(1)/usr/libexec/rpcd
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/profiletime/files/usr/sbin/profiletimectl \
		$(PKG_BUILD_DIR)/profiletime/files/usr/sbin/profiletimed $(1)/usr/sbin/
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/profiletime/files/usr/libexec/rpcd/profiletime $(1)/usr/libexec/rpcd/profiletime
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/profiletime/files/usr/libexec/profiletime-devices $(1)/usr/libexec/profiletime-devices
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/profiletime/files/usr/libexec/profiletime-reset $(1)/usr/libexec/profiletime-reset
	$(INSTALL_DIR) $(1)/usr/share/profiletime $(1)/usr/share/rpcd/acl.d
	$(INSTALL_BIN) ./files/usr/share/profiletime/firewall.include $(1)/usr/share/profiletime/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/profiletime/files/usr/share/profiletime/lock.sh $(1)/usr/share/profiletime/
	$(INSTALL_DIR) $(1)/usr/share/profiletime/defaults
	$(INSTALL_DATA) ./files/etc/config/profiletime $(1)/usr/share/profiletime/defaults/profiletime
	$(INSTALL_DATA) ./files/usr/share/rpcd/acl.d/profiletime.json $(1)/usr/share/rpcd/acl.d/
	$(INSTALL_DIR) $(1)/usr/share/licenses/profiletime
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/LICENSE $(1)/usr/share/licenses/profiletime/LICENSE
endef

define Package/profiletime/postinst
#!/bin/sh
[ -n "$$IPKG_INSTROOT" ] || /etc/init.d/rpcd reload
endef

define Package/profiletime/prerm
#!/bin/sh
[ -z "$$IPKG_INSTROOT" ] && [ "$${PKG_UPGRADE:-0}" != 1 ] || exit 0
[ -f /etc/config/firewall ] || exit 0

# Load the committed config by filename, bypassing staged UCI deltas.
ucode -e '
	import { cursor } from "uci";
	let config = cursor();
	if (!config.load("/etc/config/firewall"))
		exit(1);
	let sections = [];
	config.foreach("firewall", "include", (section) => {
		if (section.path == "/usr/share/profiletime/firewall.include")
			push(sections, section[".name"]);
	});
	for (let name in sections)
		if (!config.delete("firewall", name))
			exit(1);
	if (length(sections) && !config.commit("firewall"))
		exit(1);
'
endef

$(eval $(call BuildPackage,profiletime))
