#!/bin/sh

case "$1" in
	bluez-daemon)
		# obexd does not implement --version; just verify it is present
		[ -x /usr/bin/obexd ] || exit 1
		;;
	bluez-utils)
		# these tools do not implement --version; verify they are present
		for bin in bdaddr ciptool hciattach hciconfig l2ping l2test rctest; do
			[ -x "/usr/bin/$bin" ] || exit 1
		done
		;;
	bluez-utils-extra)
		# btgatt-client has no --version, so only check that it is there
		[ -x /usr/bin/btgatt-client ] || exit 1
		;;
esac
