include $(TOPDIR)/rules.mk

PKG_NAME:=pipewire
PKG_VERSION:=1.6.9
PKG_RELEASE:=2

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.bz2
PKG_SOURCE_URL:=https://gitlab.freedesktop.org/pipewire/$(PKG_NAME)/-/archive/$(PKG_VERSION)
PKG_HASH:=0cde58c124825bad462b32ab79f9aa286ee7b113cc73a5cda923a4365e752657

PKG_MAINTAINER:=Mirko Vogt <mirko-openwrt@nanl.de>
# libpipewire also contains LGPL-2.1-or-later code (from PulseAudio, BlueZ and
# LADSPA) and BSD-3-Clause code (audioconvert filters from Chromium OS)
PKG_LICENSE:=MIT LGPL-2.1-or-later BSD-3-Clause
PKG_LICENSE_FILES:=COPYING LICENSE

PKG_BUILD_PARALLEL:=1
# gdbus-codegen for the bluez5 plugin
PKG_BUILD_DEPENDS:=PIPEWIRE_BLUETOOTH:glib2/host

PKG_CONFIG_DEPENDS:= \
	CONFIG_PIPEWIRE_ALSA \
	CONFIG_PIPEWIRE_PULSE \
	CONFIG_PIPEWIRE_PULSE_TUNNEL \
	CONFIG_PIPEWIRE_UDEV \
	CONFIG_PIPEWIRE_DBUS \
	CONFIG_PIPEWIRE_BLUETOOTH \
	CONFIG_PIPEWIRE_BLUETOOTH_AAC \
	CONFIG_PIPEWIRE_BLUETOOTH_LDAC \
	CONFIG_PIPEWIRE_BLUETOOTH_APTX \
	CONFIG_PIPEWIRE_BLUETOOTH_OPUS \
	CONFIG_PIPEWIRE_RAOP \
	CONFIG_PIPEWIRE_AVAHI \
	CONFIG_PIPEWIRE_V4L2 \
	CONFIG_PIPEWIRE_FFMPEG \
	CONFIG_PIPEWIRE_SNDFILE

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/meson.mk

# The Valgrind client requests have no use on OpenWrt targets, and their MIPS
# assembly cannot be assembled in MIPS16 mode.
TARGET_CFLAGS += -DNVALGRIND

define Package/libpipewire
  SECTION:=libs
  CATEGORY:=Libraries
  TITLE:=PipeWire client library, modules and SPA plugins
  URL:=https://pipewire.org
  DEPENDS:= \
	$(ATOMIC64_DEPENDS) \
	+PIPEWIRE_ALSA:alsa-lib \
	+PIPEWIRE_PULSE_TUNNEL:libpulse \
	+PIPEWIRE_UDEV:libudev-zero \
	+PIPEWIRE_UDEV:libudev-zero-hotplug \
	+PIPEWIRE_DBUS:libdbus \
	+PIPEWIRE_BLUETOOTH:glib2 \
	+PIPEWIRE_BLUETOOTH:bluez-libs \
	+PIPEWIRE_BLUETOOTH:libusb-1.0 \
	+PIPEWIRE_BLUETOOTH:sbc \
	+PIPEWIRE_BLUETOOTH_AAC:fdk-aac \
	+PIPEWIRE_BLUETOOTH_LDAC:libldac \
	+PIPEWIRE_BLUETOOTH_APTX:libfreeaptx \
	+PIPEWIRE_BLUETOOTH_OPUS:libopus \
	+PIPEWIRE_RAOP:libopenssl \
	+PIPEWIRE_AVAHI:libavahi-client \
	+PIPEWIRE_FFMPEG:ffmpeg \
	+PIPEWIRE_SNDFILE:libsndfile
endef

define Package/libpipewire/description
  The PipeWire client library libpipewire, together with the PipeWire modules,
  the SPA plugins, the ALSA card profile data and the client configuration.
  These are loaded by every PipeWire process: the pipewire daemon, the session
  manager and all clients.
endef

define Package/libpipewire/conffiles
/etc/pipewire/client.conf.d/20-openwrt-rt.conf
endef

define Package/pipewire
  SECTION:=sound
  CATEGORY:=Sound
  TITLE:=PipeWire multimedia server (minimal)
  URL:=https://pipewire.org
  LICENSE:=MIT
  DEPENDS:=audio-support +libpipewire +PIPEWIRE_ALSA:alsa-lib
  # supplementary groups for the ALSA playback, capture and MIDI devices and
  # the V4L2 capture devices
  USERID:=pipewire:pipewire:audio=29,audio-capture=32,midi=55,video-capture=36
endef

define Package/pipewire/description
  PipeWire multimedia server, running as a single system-wide instance under
  the dedicated pipewire user. Optional features (the PulseAudio compatible
  server, Bluetooth, udev, D-Bus, RAOP, Avahi, V4L2, FFmpeg and libsndfile) are
  selectable individually; the default selection is ALSA, udev and the
  PulseAudio compatible server. No session manager is built: install
  wireplumber. JACK, GStreamer and systemd support are not built. Every meson
  option is set explicitly.
endef

define Package/pipewire/conffiles
/etc/pipewire/pipewire.conf.d/20-openwrt-rt.conf
$(if $(CONFIG_PIPEWIRE_PULSE),/etc/pipewire/pipewire-pulse.conf.d/20-openwrt-rt.conf)
endef

define Package/pipewire/config
	source "$(SOURCE)/Config.in"
endef

MESON_ARGS += \
	-Ddocs=disabled \
	-Dman=disabled \
	-Dexamples=disabled \
	-Dtests=disabled \
	-Dinstalled_tests=disabled \
	-Dgstreamer=disabled \
	-Dgstreamer-device-provider=disabled \
	-Dlibsystemd=disabled \
	-Dlogind=disabled \
	-Dlogind-provider=libsystemd \
	-Dsystemd-system-service=disabled \
	-Dsystemd-user-service=disabled \
	-Dselinux=disabled \
	-Dpipewire-alsa=$(if $(CONFIG_PIPEWIRE_ALSA),enabled,disabled) \
	-Dpipewire-jack=disabled \
	-Dpipewire-v4l2=$(if $(CONFIG_PIPEWIRE_V4L2),enabled,disabled) \
	-Djack-devel=false \
	-Dlibjack-path='' \
	-Dlibv4l2-path='' \
	-Dspa-plugins=enabled \
	-Dalsa=$(if $(CONFIG_PIPEWIRE_ALSA),enabled,disabled) \
	-Daudiomixer=enabled \
	-Daudioconvert=enabled \
	-Dbluez5=$(if $(CONFIG_PIPEWIRE_BLUETOOTH),enabled,disabled) \
	-Dbluez5-backend-hsp-native=$(if $(CONFIG_PIPEWIRE_BLUETOOTH),enabled,disabled) \
	-Dbluez5-backend-hfp-native=$(if $(CONFIG_PIPEWIRE_BLUETOOTH),enabled,disabled) \
	-Dbluez5-backend-native-mm=disabled \
	-Dbluez5-backend-ofono=disabled \
	-Dbluez5-backend-hsphfpd=disabled \
	-Dbluez5-codec-aptx=$(if $(CONFIG_PIPEWIRE_BLUETOOTH_APTX),enabled,disabled) \
	-Dbluez5-codec-ldac=$(if $(CONFIG_PIPEWIRE_BLUETOOTH_LDAC),enabled,disabled) \
	-Dbluez5-codec-ldac-dec=disabled \
	-Dbluez5-codec-aac=$(if $(CONFIG_PIPEWIRE_BLUETOOTH_AAC),enabled,disabled) \
	-Dbluez5-codec-lc3plus=disabled \
	-Dbluez5-codec-opus=$(if $(CONFIG_PIPEWIRE_BLUETOOTH_OPUS),enabled,disabled) \
	-Dbluez5-codec-lc3=disabled \
	-Dbluez5-codec-g722=disabled \
	-Dbluez5-plc-spandsp=disabled \
	-Dcontrol=enabled \
	-Daudiotestsrc=disabled \
	-Dffmpeg=$(if $(CONFIG_PIPEWIRE_FFMPEG),enabled,disabled) \
	-Djack=disabled \
	-Dsupport=enabled \
	-Devl=disabled \
	-Dtest=disabled \
	-Dv4l2=$(if $(CONFIG_PIPEWIRE_V4L2),enabled,disabled) \
	-Ddbus=$(if $(CONFIG_PIPEWIRE_DBUS),enabled,disabled) \
	-Dlibcamera=disabled \
	-Dvideoconvert=disabled \
	-Dvideotestsrc=disabled \
	-Dvolume=disabled \
	-Dvulkan=disabled \
	-Dpw-cat=$(if $(CONFIG_PIPEWIRE_SNDFILE),enabled,disabled) \
	-Dpw-cat-ffmpeg=disabled \
	-Dudev=$(if $(CONFIG_PIPEWIRE_UDEV),enabled,disabled) \
	-Dsdl2=disabled \
	-Dsndfile=$(if $(CONFIG_PIPEWIRE_SNDFILE),enabled,disabled) \
	-Dlibmysofa=disabled \
	-Dlibpulse=$(if $(CONFIG_PIPEWIRE_PULSE_TUNNEL),enabled,disabled) \
	-Droc=disabled \
	-Davahi=$(if $(CONFIG_PIPEWIRE_AVAHI),enabled,disabled) \
	-Decho-cancel-webrtc=disabled \
	-Dlibusb=$(if $(CONFIG_PIPEWIRE_BLUETOOTH),enabled,disabled) \
	-Dsession-managers='[]' \
	-Draop=$(if $(CONFIG_PIPEWIRE_RAOP),enabled,disabled) \
	-Dlv2=disabled \
	-Dx11=disabled \
	-Dx11-xfixes=disabled \
	-Dlibcanberra=disabled \
	-Dlegacy-rtkit=false \
	-Davb=disabled \
	-Dflatpak=disabled \
	-Dreadline=disabled \
	-Dgsettings=disabled \
	-Dcompress-offload=disabled \
	-Dpam-defaults-install=false \
	-Dpam-memlock-default=8192 \
	-Drlimits-install=false \
	-Drlimits-match='@pipewire' \
	-Drtprio-server=88 \
	-Drtprio-client=83 \
	-Drlimits-rtprio=95 \
	-Drlimits-memlock=4194304 \
	-Drlimits-nice=-19 \
	-Dopus=$(if $(CONFIG_PIPEWIRE_BLUETOOTH_OPUS),enabled,disabled) \
	-Dlibffado=disabled \
	-Dgsettings-pulse-schema=disabled \
	-Dsnap=disabled \
	-Debur128=disabled \
	-Dfftw=disabled \
	-Donnxruntime=disabled

# remaining options, set to their upstream defaults so that every option is
# explicit
MESON_ARGS += \
	-Dresampler-precomp-tuples="['32000,44100','32000,48000','48000,44100','44100,48000']" \
	-Ddocdir=/usr/share/doc/pipewire \
	-Ddoc-prefix-value='' \
	-Ddoc-sysconfdir-value='' \
	-Dudevrulesdir=/lib/udev/rules.d \
	-Dsystemd-system-unit-dir=/usr/lib/systemd/system \
	-Dsystemd-user-unit-dir=/usr/lib/systemd/user

define Build/InstallDev
	$(INSTALL_DIR) $(1)/usr/include
	$(CP) $(PKG_INSTALL_DIR)/usr/include/pipewire-0.3 $(1)/usr/include/
	$(CP) $(PKG_INSTALL_DIR)/usr/include/spa-0.2 $(1)/usr/include/

	$(INSTALL_DIR) $(1)/usr/lib
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/lib*.so* $(1)/usr/lib/

	$(INSTALL_DIR) $(1)/usr/lib/pkgconfig
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/pkgconfig/lib*.pc $(1)/usr/lib/pkgconfig/
endef

define Package/libpipewire/install
	$(INSTALL_DIR) $(1)/usr/lib
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libpipewire-0.3.so.* $(1)/usr/lib/
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/pipewire-0.3 $(1)/usr/lib/
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/spa-0.2 $(1)/usr/lib/

	$(if $(CONFIG_PIPEWIRE_BLUETOOTH),$(INSTALL_DIR) $(1)/usr/share/spa-0.2)
	$(if $(CONFIG_PIPEWIRE_BLUETOOTH),$(CP) $(PKG_INSTALL_DIR)/usr/share/spa-0.2/bluez5 $(1)/usr/share/spa-0.2/)

	$(if $(CONFIG_PIPEWIRE_ALSA),$(INSTALL_DIR) $(1)/usr/share/alsa-card-profile)
	$(if $(CONFIG_PIPEWIRE_ALSA),$(CP) $(PKG_INSTALL_DIR)/usr/share/alsa-card-profile/* $(1)/usr/share/alsa-card-profile/)

	$(INSTALL_DIR) $(1)/usr/share/pipewire
	$(CP) $(PKG_INSTALL_DIR)/usr/share/pipewire/client.conf $(1)/usr/share/pipewire/
	$(CP) $(PKG_INSTALL_DIR)/usr/share/pipewire/client.conf.avail $(1)/usr/share/pipewire/

	$(INSTALL_DIR) $(1)/etc/pipewire/client.conf.d
	$(INSTALL_DATA) ./files/20-openwrt-rt.conf $(1)/etc/pipewire/client.conf.d/20-openwrt-rt.conf
endef

define Package/pipewire/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(CP) $(PKG_INSTALL_DIR)/usr/bin/pipewire $(1)/usr/bin/

	# alsa-lib reads /etc/alsa/conf.d, not /usr/share/alsa/alsa.conf.d
	$(if $(CONFIG_PIPEWIRE_ALSA),$(INSTALL_DIR) $(1)/usr/lib)
	$(if $(CONFIG_PIPEWIRE_ALSA),$(CP) $(PKG_INSTALL_DIR)/usr/lib/alsa-lib $(1)/usr/lib/)
	$(if $(CONFIG_PIPEWIRE_ALSA),$(INSTALL_DIR) $(1)/etc/alsa/conf.d)
	$(if $(CONFIG_PIPEWIRE_ALSA),$(INSTALL_DATA) $(PKG_INSTALL_DIR)/usr/share/alsa/alsa.conf.d/50-pipewire.conf $(1)/etc/alsa/conf.d/)

	$(INSTALL_DIR) $(1)/usr/share/pipewire
	$(CP) $(PKG_INSTALL_DIR)/usr/share/pipewire/* $(1)/usr/share/pipewire/
	$(RM) -r $(1)/usr/share/pipewire/client.conf $(1)/usr/share/pipewire/client.conf.avail

	$(INSTALL_DIR) $(1)/etc/pipewire/pipewire.conf.d
	$(INSTALL_DATA) ./files/20-openwrt-rt.conf $(1)/etc/pipewire/pipewire.conf.d/20-openwrt-rt.conf

	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/pipewire.init $(1)/etc/init.d/pipewire

	$(if $(CONFIG_PIPEWIRE_PULSE),$(CP) $(PKG_INSTALL_DIR)/usr/bin/pipewire-pulse $(1)/usr/bin/)
	$(if $(CONFIG_PIPEWIRE_PULSE),$(INSTALL_DIR) $(1)/etc/pipewire/pipewire-pulse.conf.d)
	$(if $(CONFIG_PIPEWIRE_PULSE),$(INSTALL_DATA) ./files/20-openwrt-rt.conf $(1)/etc/pipewire/pipewire-pulse.conf.d/20-openwrt-rt.conf)
	$(if $(CONFIG_PIPEWIRE_PULSE),$(INSTALL_BIN) ./files/pipewire-pulse.init $(1)/etc/init.d/pipewire-pulse)

	# not installed: the default D-Bus policies appear to allow BlueZ access
	#$(if $(CONFIG_PIPEWIRE_BLUETOOTH),$(INSTALL_DIR) $(1)/etc/dbus-1/system.d)
	#$(if $(CONFIG_PIPEWIRE_BLUETOOTH),$(INSTALL_DATA) ./files/pipewire-bluez.dbus.conf $(1)/etc/dbus-1/system.d/pipewire-bluez.conf)
endef

define Package/pipewire-tools
  SECTION:=sound
  CATEGORY:=Sound
  TITLE:=PipeWire command-line tools (pw-*)
  URL:=https://pipewire.org
  LICENSE:=MIT
  DEPENDS:=+libpipewire +libncurses
endef

define Package/pipewire-tools/description
  The PipeWire command-line utilities: pw-cli, pw-dump, pw-mon, pw-top, pw-link,
  pw-metadata, pw-loopback, pw-config, pw-dot, pw-profiler, ... - and the
  pw-cat family (pw-cat/pw-play/pw-record/pw-midi*), which is only present when
  the pipewire package is built with libsndfile support (PIPEWIRE_SNDFILE).
  They are packaged separately, so that images can leave them out.
endef

define Package/pipewire-tools/install
	$(INSTALL_DIR) $(1)/usr/bin
	# $(CP) keeps the pw-cat symlinks (pw-play, pw-record, ...)
	$(CP) $(PKG_INSTALL_DIR)/usr/bin/pw-* $(1)/usr/bin/
endef

$(eval $(call BuildPackage,libpipewire))
$(eval $(call BuildPackage,pipewire))
$(eval $(call BuildPackage,pipewire-tools))
