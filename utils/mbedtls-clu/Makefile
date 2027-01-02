include $(TOPDIR)/rules.mk

PKG_NAME:=mbedtls-clu
PKG_VERSION:=2.0.1
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/lantis1008/mbedtls-clu/tar.gz/v$(PKG_VERSION)?
PKG_HASH:=6d78c3843bacaf9cdbeabeadb63c5789d449f4ea2c3d65c44365f2017459550a

PKG_MAINTAINER:=Michael Gray <support@lantisproject.com>
PKG_LICENSE:=GPL-2.0-or-later
PKG_LICENSE_FILES:=COPYING

MAKE_PATH:=src

include $(INCLUDE_DIR)/package.mk

define Package/mbedtls-clu
  SECTION:=utils
  CATEGORY:=Utilities
  SUBMENU:=Encryption
  TITLE:=OpenSSL-compatible PKI command line tool for Mbed TLS
  URL:=https://github.com/lantis1008/mbedtls-clu
  DEPENDS:=+libmbedtls
endef

define Package/mbedtls-clu/description
  A command line tool for building a public key infrastructure with
  Mbed TLS: private keys, certificate requests, a small certificate
  authority with CRLs, chain verification and file encryption. Its
  options and output follow the openssl command line, so scripts such
  as EasyRSA 3 can use it in place of openssl. Installed as
  /usr/bin/mbedtls.
endef

define Package/mbedtls-clu/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/src/mbedtls-clu $(1)/usr/bin/mbedtls
endef

$(eval $(call BuildPackage,mbedtls-clu))
