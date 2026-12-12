#!/bin/sh

# shellcheck shell=busybox

# crun re-executes itself via a memory file descriptor on startup
# (CVE-2019-5736 protection), which QEMU user-mode emulation cannot
# execute, so `crun --version` fails on emulated targets and prints
# no version. Match the version string compiled into the binary
# instead, as sudo's test-version.sh already does for the same reason.
case "$1" in
crun)
	grep -aqF "$2" /usr/bin/crun
	;;
*)
	echo "Untested package: $1" >&2
	exit 1
	;;
esac
