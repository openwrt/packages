#!/bin/sh

# The snapshot predates release tagging and identifies itself as 0.4.0.
case "$2" in
2015.09.02~37d83cbc) version=0.4.0 ;;
*)
	echo "No MAC-Telnet version mapping for $2" >&2
	exit 1
	;;
esac

case "$1" in
mac-telnet-client)
	mactelnet -v 2>&1 | grep -Fx "MAC-Telnet $version"
	;;
mac-telnet-server)
	mactelnetd -v 2>&1 | grep -Fx "MAC-Telnet Daemon $version"
	;;
mac-telnet-ping)
	macping -v 2>&1 | grep -Fx "MAC-Ping $version"
	;;
mac-telnet-discover)
	# mndp has no version mode. Inspect its banner without starting discovery.
	strings "$(command -v mndp)" | grep -Fx 'Searching for MikroTik routers... Abort with CTRL+C.'
	;;
*)
	echo "Untested package: $1" >&2
	exit 1
	;;
esac
