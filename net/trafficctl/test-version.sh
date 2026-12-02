#!/bin/sh

# shellcheck shell=busybox

case "$PKG_NAME" in
trafficctl)
	trafficctl --version | grep -F "$PKG_VERSION"
	;;
trafficctl-telegram | trafficctl-shaper | trafficctl-wifi | trafficctl-full)
	# No executable of their own: the bot runs from its init script.
	exit 0
	;;
*)
	echo "Untested package: $PKG_NAME" >&2
	exit 1
	;;
esac
