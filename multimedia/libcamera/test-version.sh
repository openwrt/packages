#!/bin/sh

# shellcheck shell=busybox

case "$PKG_NAME" in
libcamera-cam)
	# cam reports the version in its usage output
	for flag in --version -version version -v -V --help -help -?; do
		cam $flag 2>&1 | grep -F "$PKG_VERSION" && exit 0
	done
	exit 1
	;;
libcamera|\
libcamera-gst|\
libcamera-v4l2|\
libcamera-ipa-*)
	# no version reporting executable
	exit 0
	;;
*)
	echo "Untested package: $PKG_NAME" >&2
	exit 1
	;;
esac
