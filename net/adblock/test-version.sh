#!/bin/sh
# adblock has no version output by design: the runtime version comes from
# rpc-sys packagelist via ubus, which is not available in the CI container.
# The generic version check would run adblock.sh with the test flags.

[ "$1" = "adblock" ] || exit 1

exit 0
