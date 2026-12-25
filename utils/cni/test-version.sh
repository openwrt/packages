#!/bin/sh

# shellcheck shell=busybox

case "$PKG_NAME" in
cni)
	# cnitool (cobra) does not implement a version flag
	exit 0
	;;
*)
	echo "Untested package: $PKG_NAME" >&2
	exit 1
	;;
esac
