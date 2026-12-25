#!/bin/sh

case "$1" in
libudev-zero)
	# libudev.so.1 carries no version string
	exit 0
	;;
libudev-zero-hotplug)
	# uevent-rebroadcast takes no options and prints no version
	[ -x /usr/sbin/uevent-rebroadcast ]
	;;
*)
	echo "test-version.sh: unhandled sub-package '$1'" >&2
	exit 1
	;;
esac
