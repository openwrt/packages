
include $(TOPDIR)/rules.mk

PKG_NAME:=passh
PKG_VERSION:=1.0.3
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/clarkwang/passh/tar.gz/v$(PKG_VERSION)?
PKG_HASH:=c6ef53b98dea7288e26ffa6b0ab061c6aaa6f9e4f29b05a510b80be73bada76e

PKG_MAINTAINER:=Clark Wang <dearvoid@gmail.com>
PKG_LICENSE:=GPL-3.0-only
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

define Package/passh
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=an sshpass alternative
  URL:=https://github.com/clarkwang/passh
endef

define Package/passh/description
  Passh is an sshpass alternative.
endef

define Build/Compile
	$(TARGET_CC) $(TARGET_CFLAGS) -D_GNU_SOURCE -Wall $(TARGET_LDFLAGS) \
	    $(PKG_BUILD_DIR)/passh.c -o $(PKG_BUILD_DIR)/$(PKG_NAME)
endef

define Package/passh/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/passh $(1)/usr/bin/
endef

$(eval $(call BuildPackage,passh))
