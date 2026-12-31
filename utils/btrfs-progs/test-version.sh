#!/bin/sh

# shellcheck shell=busybox

case "$PKG_NAME" in
btrfs-progs)
	btrfs --version | grep -F "$PKG_VERSION" || exit 1
	mkfs.btrfs --version | grep -F "$PKG_VERSION" || exit 1
	;;
*)
	echo "Untested package: $PKG_NAME" >&2
	exit 1
	;;
esac
