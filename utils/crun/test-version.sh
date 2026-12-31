#!/bin/sh

# shellcheck shell=busybox

# crun re-executes itself from a memfd before it parses its options, which
# fails under qemu-user ("Failed to re-execute libcrun via memory file
# descriptor"), so the binary cannot be asked for its version on the
# emulated CI targets. Match the version string compiled into it instead.
case "$1" in
crun)
	grep -aqF "$2" /usr/bin/crun
	;;
*)
	echo "Untested package: $1" >&2
	exit 1
	;;
esac
