#!/bin/sh
# Run by OpenWrt's package CI instead of its version check. The only
# executable, the arp-scan wrapper, prints arp-scan's version, not the
# package's: check instead that it runs arp-scan and refuses -W.

wrapper=/usr/libexec/aioubus-arp-scan
"$wrapper" --version 2>&1 | grep '^arp-scan ' || exit 1
if "$wrapper" -I lo -q -x --retry=1 -W /tmp/aioubus-test 127.0.0.1 2>/dev/null; then
	exit 1
fi
[ ! -e /tmp/aioubus-test ]
