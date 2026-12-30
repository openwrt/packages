include $(TOPDIR)/rules.mk

PKG_NAME:=rustnet
PKG_VERSION:=1.8.0
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION)-vendor.tar.zst
PKG_SOURCE_URL:=@OPENWRT
PKG_SOURCE_PROTO:=cargo-vendor-github
PKG_VENDOR_REPO:=domcyrus/rustnet
PKG_VENDOR_TAG:=v$(PKG_VERSION)
PKG_VENDOR_HASH:=86f4566f02f9266a33c24ed667d15f6f645a810d670f44fe59c113d98d9edd9e
PKG_HASH:=6a6829e730246ea45441107113db846287adcaa71dfe19446c9dabc46c59f35f

PKG_MAINTAINER:=Jonir Rings <i@jonirrings.com>
PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE

PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/bpf.mk
include $(INCLUDE_DIR)/nls.mk
include $(INCLUDE_DIR)/rust-package.mk

# build.rs invokes clang through PATH; prepend the selected BPF toolchain so
# the build uses $(CLANG) rather than whatever host clang happens to be first.
export PATH:=$(dir $(CLANG)):$(PATH)

define Package/rustnet
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Per-process network monitor with DPI
  URL:=https://github.com/domcyrus/rustnet
  DEPENDS:=$(RUST_PKG_DEPENDS) @(aarch64||x86_64) $(BPF_DEPENDS) $(INTL_DEPENDS) \
   @KERNEL_DEBUG_INFO_BTF @KERNEL_BPF_EVENTS \
   +libpcap +libelf
endef

define Package/rustnet/description
  A terminal-based, per-process network monitoring tool with deep
  packet inspection. Maps TCP, UDP, and QUIC connections to owning
  processes using eBPF, with DPI for HTTP, TLS/SNI, DNS, SSH, QUIC,
  and many other protocols.
  Supports exporting annotated PCAPNG files with process metadata
  and GeoIP enrichment.
endef

# Fixes the main/target crate graph link only (reaches RUSTFLAGS). The
# separate build-script link (rustnet-host's build.rs, via libbpf-cargo ->
# libbpf-rs -> libbpf-sys -> -lelf, compiled for the host under cargo's
# resolver-v2 host/target feature+rustflags split) is fixed independently
# via patches/ - see that patch's header comment. See openwrt/packages#24375.
RUSTC_LDFLAGS+= $(if $(INTL_FULL),-L$(INTL_PREFIX)/lib -lintl)

# Toolchain asm/ptrace.h uses __u128 without defining it, which breaks the
# vendored libbpf C build on aarch64
TARGET_CFLAGS+= -D__u128=__uint128_t -D__s128=__int128_t

define Package/rustnet/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/rustnet $(1)/usr/bin
endef

$(eval $(call RustBinPackage,rustnet))
$(eval $(call BuildPackage,rustnet))
