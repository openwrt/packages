#!/bin/sh
#
# Version check override for the split linux-utils package.
#
# Turbostat does not expose a version flag or include its upstream version in
# normal output, while cpupower reports the package's kernel version.

case "$PKG_NAME" in
cpupower)
	cpupower --version 2>&1 | grep -F "$PKG_VERSION"
	;;
turbostat)
	# turbostat has no version-reporting interface
	exit 0
	;;
*)
	echo "Untested package: $PKG_NAME" >&2
	exit 1
	;;
esac
