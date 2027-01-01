#!/bin/sh

# shellcheck shell=busybox

case "$PKG_NAME" in
hamlib)
	rigctld --version | grep -F "$PKG_VERSION"
	;;
hamlib-sim)
	# The simulators have no version option, they run until they are killed
	exit 0
	;;
libhamlib)
	# No executables
	exit 0
	;;
*)
	echo "Untested package: $PKG_NAME" >&2
	exit 1
	;;
esac
