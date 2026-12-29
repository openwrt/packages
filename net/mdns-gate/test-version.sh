#!/bin/sh
# mdns-gate has no version output by design. The generic version check
# can therefore never match PKG_VERSION in the output of the daemon.

[ "$1" = "mdns-gate" ] || exit 1

exit 0
