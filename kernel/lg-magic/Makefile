include $(TOPDIR)/rules.mk
include $(INCLUDE_DIR)/kernel.mk

PKG_NAME:=lg-magic
PKG_RELEASE:=1

PKG_SOURCE_PROTO:=git
PKG_SOURCE_URL:=https://github.com/brainrom/lg-magic.git
PKG_SOURCE_DATE:=2026-12-24
PKG_SOURCE_VERSION:=905de9b1abfd78f49f139f74fdb05bc84198f3d0
PKG_MIRROR_HASH:=5f0781f82d02e1ae2de6daaae14b4379a47c183db36ac59e5b7f80e618fe8363

PKG_MAINTAINER:=Daniel Golle <daniel@makrotopia.org>
PKG_LICENSE:=GPL-2.0-or-later
PKG_LICENSE_FILES:=COPYING

include $(INCLUDE_DIR)/package.mk

define KernelPackage/hid-lg-magic
  SUBMENU:=Input modules
  TITLE:=LG Magic Remote HID driver
  URL:=https://github.com/brainrom/lg-magic
  DEPENDS:=+kmod-hid
  FILES:=$(PKG_BUILD_DIR)/kernel/lg_magic.ko
  AUTOLOAD:=$(call AutoProbe,lg_magic)
endef

define KernelPackage/hid-lg-magic/description
  HID driver for the LG Magic Remote (MR2x) paired over Bluetooth. It
  maps the remote's buttons, turns the gyroscope into an air mouse
  calibrated from the sensor calibration data stored in the remote and
  can expose the raw IMU data as a separate input device.
endef

define Package/lg-magic-voice
  SECTION:=sound
  CATEGORY:=Sound
  TITLE:=LG Magic Remote microphone service
  URL:=https://github.com/brainrom/lg-magic
  DEPENDS:=+kmod-hid-lg-magic +libudev +sbc +pipewire
  USERID:=lgmagic:lgmagic
endef

define Package/lg-magic-voice/description
  Publishes the microphone of an LG Magic Remote as a PipeWire source.
  The lgmagicd daemon is the only process that opens the remote's hidraw
  node: it arms the microphone when the microphone key is pressed, keeps
  the stream alive, decodes the mSBC frames and writes 16 kHz mono PCM
  to a FIFO, which PipeWire publishes as the "lg-magic-voice-fifo"
  source through module-pipe-tunnel.
endef

define Package/lg-magic-voice/conffiles
/etc/config/lg-magic
/etc/pipewire/pipewire.conf.d/50-lg-magic-voice.conf
endef

define Build/Compile
	$(KERNEL_MAKE) M="$(PKG_BUILD_DIR)/kernel" modules
ifneq ($(CONFIG_PACKAGE_lg-magic-voice),)
	$(MAKE) -C $(PKG_BUILD_DIR)/voice lgmagicd \
		WITH_SYSTEMD=0 \
		CC="$(TARGET_CC)" \
		PKG_CONFIG="$(PKG_CONFIG)" \
		CFLAGS="$(TARGET_CFLAGS) $(TARGET_CPPFLAGS)" \
		LDFLAGS="$(TARGET_LDFLAGS)" \
		HARDEN_CFLAGS= \
		HARDEN_LDFLAGS=
endif
endef

define Package/lg-magic-voice/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/voice/lgmagicd $(1)/usr/bin/
	$(INSTALL_DIR) $(1)/etc/pipewire/pipewire.conf.d
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/voice/50-lg-magic-voice.conf \
		$(1)/etc/pipewire/pipewire.conf.d/
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/lg-magic-voice.init $(1)/etc/init.d/lg-magic-voice
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/lg-magic-voice.config $(1)/etc/config/lg-magic
	$(INSTALL_DIR) $(1)/etc/hotplug.d/hidraw
	$(INSTALL_DATA) ./files/lg-magic-voice.hotplug \
		$(1)/etc/hotplug.d/hidraw/10-lg-magic-voice
endef

$(eval $(call KernelPackage,hid-lg-magic))
$(eval $(call BuildPackage,lg-magic-voice))
