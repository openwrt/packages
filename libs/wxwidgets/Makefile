include $(TOPDIR)/rules.mk

PKG_NAME:=wxwidgets
PKG_VERSION:=3.4.0
PKG_RELEASE:=1

PKG_SOURCE:=wxWidgets-$(PKG_VERSION).tar.bz2
PKG_SOURCE_URL:=https://github.com/wxWidgets/wxWidgets/releases/download/v$(PKG_VERSION)
PKG_HASH:=e23668b201f7be4379db70006e307414657a1739300c3720f5915947533031f9
PKG_BUILD_DIR:=$(BUILD_DIR)/wxWidgets-$(PKG_VERSION)

PKG_MAINTAINER:=Ville Takio <ville+git@takio.fi>
PKG_LICENSE:=LGPL-2.0-or-later WITH WxWindows-exception-3.1
PKG_LICENSE_FILES:=docs/licence.txt docs/lgpl.txt
PKG_CPE_ID:=cpe:/a:wxwidgets:wxwidgets

PKG_INSTALL:=1
PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk

# The release series, which names the libraries and is their ABI.
WX_SERIES:=$(basename $(PKG_VERSION))

# wx configure aborts on unknown options (--disable-nls).
DISABLE_NLS:=

define Package/libwxbase
  SECTION:=libs
  CATEGORY:=Libraries
  TITLE:=wxWidgets base library (no GUI)
  URL:=https://www.wxwidgets.org/
  DEPENDS:=+libstdcpp
  ABI_VERSION:=$(WX_SERIES)
endef

define Package/libwxbase/description
  The non-GUI part of wxWidgets (wxBase): strings, files, streams,
  threads, configuration and command line parsing. Built without
  networking (sockets, URLs, IPC), archive and compressed streams,
  regular expressions, file system watching and debug assertions.
endef

CONFIGURE_ARGS += \
	--disable-gui \
	--disable-debug_flag \
	--disable-sockets \
	--disable-arcstream \
	--disable-fs_archive \
	--disable-tarstream \
	--disable-fswatcher \
	--disable-secretstore \
	--disable-backtrace \
	--without-zlib \
	--without-regex \
	--without-expat \
	--without-liblzma \
	--without-libcurl

define Build/InstallDev
	$(INSTALL_DIR) $(1)/usr/include $(1)/usr/lib/wx $(1)/usr/bin $(2)/bin
	$(CP) $(PKG_INSTALL_DIR)/usr/include/wx-$(WX_SERIES) $(1)/usr/include/
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libwx_baseu-$(WX_SERIES)*.so* $(1)/usr/lib/
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/wx/include $(1)/usr/lib/wx/
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/usr/lib/wx/config/$(GNU_TARGET_NAME)-base-unicode-$(WX_SERIES) $(2)/bin/wx-config
	$(SED) 's,^\(prefix\|exec_prefix\)=.*,\1=$(STAGING_DIR)/usr,g' $(2)/bin/wx-config
	$(LN) $(STAGING_DIR)/host/bin/wx-config $(1)/usr/bin/wx-config
endef

define Package/libwxbase/install
	$(INSTALL_DIR) $(1)/usr/lib
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libwx_baseu-$(WX_SERIES).so.* $(1)/usr/lib/
endef

$(eval $(call BuildPackage,libwxbase))
