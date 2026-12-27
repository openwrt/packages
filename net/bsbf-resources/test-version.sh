#!/bin/sh

# shellcheck shell=busybox

case "$PKG_NAME" in
bsbf-bonding|\
bsbf-client-web|\
bsbf-mptcp|\
bsbf-netspeed|\
bsbf-quectel-usbnet|\
bsbf-rate-limiting)
	# Only scripts and data files, none of them prints a version
	exit 0
	;;
*)
	echo "Untested package: $PKG_NAME" >&2
	exit 1
	;;
esac
