#
# Copyright (C) 2006-2017 OpenWrt.org
#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=node
PKG_VERSION:=22.24.0
PKG_RELEASE:=2
NODE_MODULE_VERSION:=127

NODEJS_HOST_OS:=$(if $(findstring Darwin,$(HOST_OS)),darwin,linux)
NODEJS_HOST_ARCH:=$(if $(filter aarch64 arm64,$(HOST_ARCH)),arm64,$(if $(filter x86_64,$(HOST_ARCH)),x64,))
NODEJS_HOST_LIBC:=$(lastword $(subst -, ,$(GNU_HOST_NAME)))

NODEJS_BIN_SUM_DARWIN_ARM64:=f9ae3f7a1f6b2824904a30a5c9bb0b9cd9ef0d8fbc1f1c9545adaa5bc8f071b8
NODEJS_BIN_SUM_DARWIN_X64:=69056ebc84cffca68420333923a49f5add99040b42d3245d72d55f21b0f09322
NODEJS_BIN_SUM_LINUX_ARM64:=2c80687029b236cb3db838be270e061391b6cee0bf32ac9aa303a3f15c405152
NODEJS_BIN_SUM_LINUX_ARM64_MUSL:=8a8dafdc42b6ee3b2a550c21baa6d350a65c8d8d831edd7c8ca66124964f5e52
NODEJS_BIN_SUM_LINUX_X64:=d97f6cf3dcda8aac8401ffc168b0e6b6debb387a10816752e40e4bc88de33fa2
NODEJS_BIN_SUM_LINUX_X64_MUSL:=c2f57509e3fc2d1582f2a5ce59c8bac8fbc09668ca1527e8568ecbcb7e32ee49

# Set from the environment or the make command line to disable prebuilt
# binaries and build Node.js from source instead.
#
# NOTE: NODE_USE_PREBUILT_BINARIES is a runtime flag, but HOST_BUILD_DEPENDS
# (below) is evaluated at metadata-scan time and baked into
# tmp/info/.packageinfo as Build-Depends/host. Flipping this flag does not by
# itself update the build order; touch lang/node/Makefile and run
# 'make prepare-tmpinfo' afterwards to refresh the package metadata. This is
# only a wart in practice: node's configure finds python3 via the
# $(STAGING_DIR_HOST)/bin symlink that prereq-build.mk installs regardless of
# whether python3/host is in the build order.
NODE_USE_PREBUILT_BINARIES ?= y
HOST_PREPARED_DEPENDS:=NODE_USE_PREBUILT_BINARIES

NODEJS_BIN_SUM:=$(NODEJS_BIN_SUM_$(call toupper,$(NODEJS_HOST_OS)_$(NODEJS_HOST_ARCH)$(if $(filter musl,$(NODEJS_HOST_LIBC)),_MUSL)))
ifneq ($(NODE_USE_PREBUILT_BINARIES),y)
  NODEJS_BIN_SUM:=
else
  $(if $(NODEJS_BIN_SUM),,$(warning node: No prebuilt binary for HOST_OS='$(NODEJS_HOST_OS)' HOST_ARCH='$(NODEJS_HOST_ARCH)' HOST_LIBC='$(NODEJS_HOST_LIBC)', falling back to source build))
endif

ifneq ($(NODEJS_BIN_SUM),)
  ifeq ($(NODEJS_HOST_LIBC),musl)
    PKG_SOURCE:=node-v$(PKG_VERSION)-$(NODEJS_HOST_OS)-$(NODEJS_HOST_ARCH)-musl.tar.xz
  else
    PKG_SOURCE:=node-v$(PKG_VERSION)-$(NODEJS_HOST_OS)-$(NODEJS_HOST_ARCH).tar.xz
  endif
  ifeq ($(NODEJS_HOST_ARCH)-$(NODEJS_HOST_LIBC),arm64-musl)
    PKG_SOURCE_URL:=https://unofficial-builds.nodejs.org/download/release/v$(PKG_VERSION)/
  else
    PKG_SOURCE_URL:=https://nodejs.org/download/release/v$(PKG_VERSION)/
  endif
  PKG_HASH:=$(NODEJS_BIN_SUM)
else
  PKG_SOURCE:=$(PKG_NAME)-v$(PKG_VERSION).tar.xz
  PKG_SOURCE_URL:=https://nodejs.org/dist/v$(PKG_VERSION)
  PKG_HASH:=96126a642227a60dc2c2b30d8ded771141da9e126903618e6ce2a6ac6d452102
endif

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-v$(PKG_VERSION)
HOST_BUILD_DIR:=$(BUILD_DIR_HOST)/$(PKG_NAME)-v$(PKG_VERSION)

PKG_MAINTAINER:=Hirokazu MORIKAWA <morikw2@gmail.com>, Adrian Panella <ianchi74@outlook.com>
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE
PKG_CPE_ID:=cpe:/a:nodejs:node.js

HOST_BUILD_DEPENDS:=$(if $(NODEJS_BIN_SUM),,python3/host)
HOST_BUILD_PARALLEL:=1
PKG_HOST_ONLY:=1

include $(INCLUDE_DIR)/host-build.mk
include $(INCLUDE_DIR)/package.mk

define Package/node
  SECTION:=lang
  CATEGORY:=Languages
  SUBMENU:=Node.js
  TITLE:=Node.js is a platform built on Chrome's JavaScript runtime
  URL:=https://nodejs.org/
  ABI_VERSION:=$(NODE_MODULE_VERSION)
  BUILDONLY:=1
endef

define Package/node/description
  Node.js® is a JavaScript runtime built on Chrome's V8 JavaScript engine. Node.js uses
  an event-driven, non-blocking I/O model that makes it lightweight and efficient. Node.js'
  package ecosystem, npm, is the largest ecosystem of open source libraries in the world.
endef

define Host/Install/Clean
	-rm -f \
		$(1)/bin/npm \
		$(1)/bin/npx \
		$(1)/bin/corepack
	-rm -rf \
		$(1)/lib/node_modules/npm \
		$(1)/lib/node_modules/corepack
endef

ifneq ($(NODEJS_BIN_SUM),)

HOST_UNPACK:=$(HOST_TAR) -C "$(HOST_BUILD_DIR)" --strip-components=1 -xf "$(DL_DIR)/$(PKG_SOURCE)"

define Host/Patch
	@:
endef

define Host/Configure
	@:
endef

define Host/Compile
	@:
endef

define Host/Install
	$(call Host/Install/Clean,$(1))
	$(INSTALL_DIR) $(1)
	$(CP) $(HOST_BUILD_DIR)/* $(1)/
	mv $(1)/CHANGELOG.md $(1)/LICENSE $(1)/README.md $(1)/lib/node_modules/
endef

else

HOST_MAKE_VARS+=NO_LOAD='cctest.target.mk embedtest.target.mk overlapped-checker.target.mk'

HOST_CONFIGURE_VARS:=
HOST_CONFIGURE_ARGS:= \
	--dest-os=$(if $(findstring Darwin,$(HOST_OS)),mac,linux) \
	--with-intl=small-icu \
	--prefix=$(STAGING_DIR_HOSTPKG)

define Host/Install
	$(call Host/Install/Clean,$(1))
	$(call Host/Install/Default)
endef
endif

$(eval $(call HostBuild))
$(eval $(call BuildPackage,node))
