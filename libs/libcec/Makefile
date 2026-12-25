include $(TOPDIR)/rules.mk

PKG_NAME:=libcec
PKG_VERSION:=8.1.7
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/Pulse-Eight/libcec/tar.gz/libcec-$(PKG_VERSION)?
PKG_HASH:=e4ac4d1dd3559cf83189d29ab40fc5537b5a2beceb82916ef173dac7e50dbfa0
PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_NAME)-$(PKG_VERSION)

PKG_MAINTAINER:=Daniel Golle <daniel@makrotopia.org>
PKG_LICENSE:=GPL-2.0-or-later MIT
PKG_LICENSE_FILES:=LICENSE.md

CMAKE_INSTALL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/cmake.mk

CMAKE_OPTIONS += \
	-DDISABLE_BUILDINFO=ON \
	-DDISABLE_STATIC=ON \
	-DSKIP_PYTHON_WRAPPER=1 \
	-DHAVE_LINUX_API=ON \
	-DHAVE_LIBUDEV=OFF \
	-DHAVE_RANDR=OFF \
	-DHAVE_RPI_API=OFF \
	-DHAVE_TDA995X_API=OFF \
	-DHAVE_CURSES_API=OFF

define Package/libcec/Default
  URL:=https://libcec.pulse-eight.com/
endef

define Package/libcec
$(call Package/libcec/Default)
  SECTION:=libs
  CATEGORY:=Libraries
  TITLE:=HDMI-CEC library
  DEPENDS:=+libstdcpp
  ABI_VERSION:=8
endef

define Package/libcec/description
  libCEC controls devices on the HDMI Consumer Electronics Control bus.
  This build drives the Linux kernel CEC framework (/dev/cecN) and
  Pulse-Eight USB-CEC adapters.
endef

define Package/cec-client
$(call Package/libcec/Default)
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=HDMI-CEC command line client
  DEPENDS:=+libcec +libstdcpp
endef

define Package/cec-client/description
  cec-client sends CEC commands and monitors the CEC bus through libCEC.
endef

# upstream's .pc file carries absolute paths, which the pkg-config wrapper
# does not remap
define Build/InstallDev
	$(call Build/InstallDev/cmake,$(1))
	$(SED) 's,^libdir=.*,libdir=$$$${prefix}/lib,;s,^includedir=.*,includedir=$$$${prefix}/include,' \
		$(1)/usr/lib/pkgconfig/libcec.pc
endef

define Package/libcec/install
	$(INSTALL_DIR) $(1)/usr/lib
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libcec.so.* $(1)/usr/lib/
endef

define Package/cec-client/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/usr/bin/cec-client $(1)/usr/bin/
endef

$(eval $(call BuildPackage,libcec))
$(eval $(call BuildPackage,cec-client))
