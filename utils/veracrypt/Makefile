include $(TOPDIR)/rules.mk

PKG_NAME:=veracrypt
PKG_VERSION:=1.26.31
PKG_RELEASE:=1

PKG_SOURCE:=VeraCrypt_$(PKG_VERSION)_Source.tar.bz2
PKG_SOURCE_URL:=https://github.com/veracrypt/VeraCrypt/releases/download/VeraCrypt_$(PKG_VERSION)
PKG_HASH:=6e9447c63a3a9c6f2b17ae4341caf973ed327bf7c9458b7d0c8f4f7b20a62da2

PKG_MAINTAINER:=Ville Takio <ville+git@takio.fi>
PKG_LICENSE:=Apache-2.0 AND LicenseRef-TrueCrypt-3.0
PKG_LICENSE_FILES:=License.txt
PKG_CPE_ID:=cpe:/a:idrix:veracrypt

PKG_BUILD_PARALLEL:=1
PKG_BUILD_DEPENDS:=pcsc-lite

include $(INCLUDE_DIR)/package.mk

# The release tarball has no top-level directory.
TAR_CMD=$(HOST_TAR) -C $(1) $(TAR_OPTIONS)

define Package/veracrypt
  SECTION:=utils
  CATEGORY:=Utilities
  SUBMENU:=Encryption
  TITLE:=VeraCrypt disk encryption (console)
  URL:=https://www.veracrypt.fr/
  DEPENDS:=+libstdcpp +libwxbase +libfuse3 +losetup +kmod-loop
endef

define Package/veracrypt/description
  Console-only VeraCrypt. Volumes are mounted through FUSE3, or through
  kernel dm-crypt when lvm2 is installed. dm-crypt needs kmod-crypto-xts
  and works for AES volumes only; Serpent, Twofish and Camellia volumes
  then fail to mount instead of falling back to FUSE3 unless their
  mount_options include nokernelcrypto. The init script mounts the
  volumes in /etc/config/veracrypt that have auto_mount '1'.
endef

MAKE_PATH:=src

MAKE_FLAGS += \
	$(if $(filter i386 x86_64,$(ARCH)),NOASM=1) \
	NOGUI=1 \
	WITHFUSE3=1 \
	NOTEST=1 \
	NOSTRIP=1 \
	TC_EXTRA_CFLAGS="$(TARGET_CFLAGS) $(TARGET_CPPFLAGS)" \
	TC_EXTRA_CXXFLAGS="$(TARGET_CXXFLAGS) $(TARGET_CPPFLAGS)" \
	TC_EXTRA_LFLAGS="$(TARGET_LDFLAGS)"

define Package/veracrypt/conffiles
/etc/config/veracrypt
endef

define Package/veracrypt/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/src/Main/veracrypt $(1)/usr/bin/
	$(INSTALL_DIR) $(1)/sbin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/src/Setup/Linux/mount.veracrypt $(1)/sbin/
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/veracrypt.config $(1)/etc/config/veracrypt
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/veracrypt.init $(1)/etc/init.d/veracrypt
	$(INSTALL_DIR) $(1)/etc/hotplug.d/block
	$(INSTALL_DATA) ./files/veracrypt.hotplug $(1)/etc/hotplug.d/block/90-veracrypt
	# TrueCrypt License 3.0 requires a copy with every distributed binary.
	$(INSTALL_DIR) $(1)/usr/share/licenses/veracrypt
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/License.txt $(1)/usr/share/licenses/veracrypt/
endef

$(eval $(call BuildPackage,veracrypt))
