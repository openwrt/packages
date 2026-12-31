#!/bin/sh

# shellcheck shell=busybox

case "$PKG_NAME" in
mpc)
	mpc help | grep -F "mpc version: $PKG_VERSION"
	;;

*)
	echo "Untested package: $PKG_NAME" >&2
	exit 1
	;;
esac
