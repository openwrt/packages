#!/bin/sh

# shellcheck shell=busybox

case "$PKG_NAME" in
snowflake-broker|\
snowflake-probetest)
	# Go flag package without a version flag
	exit 0
	;;
*)
	# client, proxy and server report the version in their usage output
	for flag in --version -version version -v -V --help -help -?; do
		timeout --kill-after=5s 10s "$1" $flag 2>&1 | grep -F "$PKG_VERSION" && exit 0
	done
	exit 1
	;;
esac
