#!/bin/sh

case "$PKG_NAME" in
arp-scan)
	# git snapshots report the upstream release, not PKG_VERSION
	arp-scan --version 2>&1 | grep -F "arp-scan "
	;;
arp-scan-database)
	test -s /usr/share/arp-scan/ieee-oui.txt
	;;
*)
	echo "Untested package: $PKG_NAME" >&2
	exit 1
	;;
esac
