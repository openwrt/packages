#!/bin/sh

# shellcheck shell=busybox

case "$PKG_NAME" in
gst1-rtsp-launch)
	# gst-rtsp-launch (glib GOptionContext) does not provide a version flag
	exit 0
	;;
gst1-mod-rtspclientsink)
	# the version string is embedded in the plugin library
	grep -aoF "$PKG_VERSION" /usr/lib/gstreamer-1.0/libgstrtspclientsink.so && exit 0
	exit 1
	;;
libgst1rtspserver)
	# library only, no versioned executable
	exit 0
	;;
*)
	echo "Untested package: $PKG_NAME" >&2
	exit 1
	;;
esac
