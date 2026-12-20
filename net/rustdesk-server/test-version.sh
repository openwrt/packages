#!/bin/sh

# shellcheck shell=busybox

case "$1" in
rustdesk-server)
	exit 0
	;;
rustdesk-server-hbbs)
	hbbs --version | grep -F "$2"
	;;
rustdesk-server-hbbr)
	hbbr --version | grep -F "$2"
	;;
rustdesk-server-utils)
	echo "rustdesk-utils has no version flag"
	;;
*)
	echo "Untested package: $1" >&2
	exit 1
	;;
esac
