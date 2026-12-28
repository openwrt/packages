include $(TOPDIR)/rules.mk

PKG_NAME:=fluidsynth
PKG_VERSION:=2.6.3
PKG_RELEASE:=2

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/FluidSynth/fluidsynth/tar.gz/v$(PKG_VERSION)?
PKG_HASH:=c51ebe04c8a445f4a7dd5a86e09a27b5c5af547756574edc52fc61c88ebe8427

PKG_MAINTAINER:=Daniel Golle <daniel@makrotopia.org>
PKG_LICENSE:=LGPL-2.1-only
PKG_LICENSE_FILES:=LICENSE
PKG_CPE_ID:=cpe:/a:fluidsynth:fluidsynth

# fluidsynth >= 2.5 build-depends on the gcem header-only constexpr math
# library; the OpenWrt 'gcem' package installs its headers into staging.
# fluidsynth's own FindGCEM.cmake only looks in its source tree, so point
# it at the staged headers (no download from GitHub at build time).
PKG_BUILD_DEPENDS:=gcem

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/cmake.mk
include $(INCLUDE_DIR)/nls.mk

CMAKE_INSTALL:=1

CMAKE_OPTIONS += \
	-DGCEM_INCLUDE_DIR=$(STAGING_DIR)/usr/include \
	-Denable-coverage=off \
	-Denable-floats=off \
	-Denable-fpe-check=off \
	-Denable-portaudio=off \
	-Denable-profiling=off \
	-Denable-trap-on-fpe=off \
	-Denable-ubsan=off \
	-Denable-alsa=on \
	-Denable-aufile=off \
	-DBUILD_SHARED_LIBS=on \
	-Denable-dbus=off \
	-Denable-ipv6=off \
	-Denable-jack=off \
	-Denable-ladspa=off \
	-Denable-libsndfile=on \
	-Denable-midishare=off \
	-Denable-opensles=off \
	-Denable-oboe=off \
	-Denable-native-dls=off \
	-Denable-network=off \
	-Denable-oss=off \
	-Denable-dsound=off \
	-Denable-wasapi=off \
	-Denable-waveout=off \
	-Denable-winmidi=off \
	-Denable-sdl2=off \
	-Denable-sdl3=off \
	-Denable-pulseaudio=off \
	-Denable-pipewire=off \
	-Denable-readline=off \
	-Denable-threads=off \
	-Denable-openmp=off \
	-Denable-systemd=off \
	-Denable-coreaudio=off \
	-Denable-coremidi=off \
	-Denable-framework=off \
	-Denable-dart=off \
	-Denable-kai=off \
	-Denable-signalsmith=off

define Package/libfluidsynth
  SECTION:=sound
  CATEGORY:=Sound
  TITLE:=A SoundFont Synthesizer
  URL:=https://www.fluidsynth.org
  DEPENDS:=+alsa-lib +libsndfile +libstdcpp
endef

define Package/libfluidsynth/description
FluidSynth is a cross-platform, real-time software synthesizer based on the Soundfont 2 specification.
endef

define Package/libfluidsynth/install
	$(INSTALL_DIR) $(1)/usr/lib
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/*.so* $(1)/usr/lib/
endef

$(eval $(call BuildPackage,libfluidsynth))
