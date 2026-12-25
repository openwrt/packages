#!/bin/sh

case "$1" in
libcec8)
	exit 0
	;;
cec-client)
	cec-client --info | grep -F "$2"
	;;
*)
	echo "Untested package: $1" >&2
	exit 1
	;;
esac
