#!/bin/sh
# banIP has no version output by design: the runtime version comes from
# rpc-sys packagelist via ubus, which is not available in the CI container.
# The generic version check would run banip-service.sh with the test flags.

[ "$1" = "banip" ] || exit 1

exit 0
