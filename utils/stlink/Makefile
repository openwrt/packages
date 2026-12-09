include $(TOPDIR)/rules.mk

PKG_NAME:=stlink
PKG_VERSION:=1.9.0
PKG_RELEASE:=1

PKG_SOURCE_PROTO:=git
PKG_SOURCE_VERSION:=v$(PKG_VERSION)
PKG_SOURCE_URL:=https://github.com/stlink-org/stlink
PKG_MIRROR_HASH:=d175eb2cee379df23e74bf3ac1ff81440458321f7ae9b369fb8a538e52887a37

PKG_MAINTAINER:=Daniel Golle <daniel@makrotopia.org>
PKG_LICENSE:=BSD-3-Clause
PKG_LICENSE_FILES:=LICENSE.md

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/cmake.mk

define Package/stlink/Default
  SECTION:=utils
  CATEGORY:=Utilities
  URL:=https://github.com/stlink-org/stlink
  TITLE:=stlink - program and debug STM32 devices
  DEPENDS:=+libusb-1.0
endef

define Package/stlink
  $(call Package/stlink/Default)
  MENU:=1
  ABI_VERSION:=1
endef

define Package/stlink/description
 stlink is an open source toolset to program and debug STM32 devices
 and boards manufactured by STMicroelectronics. It supports several so
 called STLINK programmer boards (and clones thereof) which use a
 microcontroller chip to translate commands from USB to JTAG/SWD.
endef

define GenPlugin
  define Package/$(addprefix stlink-,$(1))
    $(call Package/stlink/Default)
    TITLE:=Utility $(1) from stlink
    DEPENDS:=stlink
  endef

   define Package/$(addprefix stlink-,$(1))/description
     Utility $(1) from the stlink package.
   endef
endef

FILES:= \
	st-info \
	st-flash \
	st-trace \
	st-util

$(foreach a,$(FILES),$(eval $(call GenPlugin,$(a))))

define PartInstall
define Package/stlink-$(1)/install
	$(INSTALL_DIR) $$(1)/usr/bin
	$(INSTALL_BIN) \
		$(PKG_INSTALL_DIR)/usr/bin/$(1) \
		$$(1)/usr/bin/
endef
endef

$(foreach file,$(FILES),$(eval $(call PartInstall,$(file))))

define Package/stlink/install
	$(INSTALL_DIR) $(1)/usr/lib $(1)/usr/share/stlink/config/chips/
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libstlink.so.$(ABI_VERSION)* \
		$(1)/usr/lib/
	$(INSTALL_DATA) \
		$(PKG_INSTALL_DIR)/usr/share/stlink/config/chips/*.chip \
		$(1)/usr/share/stlink/config/chips/
endef

$(eval $(call BuildPackage,stlink))
$(foreach file,$(FILES),$(eval $(call BuildPackage,stlink-$(file))))
