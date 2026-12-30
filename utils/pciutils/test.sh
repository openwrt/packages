#!/bin/sh

# shellcheck shell=busybox

case "$1" in
pciutils)
	# libpci must look for pci.ids where the pciids package installs it
	/usr/libexec/lspci-pciutils --help 2>&1 | \
		grep -F "instead of /usr/share/hwdata/pci.ids" || exit 1
	[ -f /usr/share/hwdata/pci.ids ]
	;;
esac
