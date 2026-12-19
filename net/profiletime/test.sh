#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu

# Discover devices even on a firmware image without the LuCI RPC module.
profiletimectl devices | ucode -e '
	import { stdin } from "fs";
	let result = json(stdin.read("all"));
	if (type(result.devices) !== "object")
		exit(1);
	for (let mac in result.devices)
		if (result.devices[mac].mac !== mac)
			exit(1);
	print("ProfileTime device discovery returned a valid device list\n");
'

# The generic OpenWrt CI container lacks CAP_NET_ADMIN. Capture the transaction
# from the installed engine against an isolated UCI config and state directory.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/profiletime" <<'UCI'
config globals 'main'
	option enabled '1'
	list monitored_device 'wan0'

config profile 'test'
	option name 'Test'
	option enabled '1'
	option blocked '1'
	list device '02:11:22:33:44:55'
UCI
cat > "$work/nft" <<'SH'
#!/bin/sh
set -eu
case "$1" in
	-f) cp "$2" "$PROFILETIME_TEST_POLICY" ;;
	destroy)
		[ "$*" = 'destroy table inet profiletime' ]
		rm -f "$PROFILETIME_TEST_POLICY"
		;;
	*) exit 1 ;;
esac
SH
chmod +x "$work/nft"
export UCI_CONFIG_DIR="$work"
export PROFILETIME_STATE_DIR="$work/state"
export PROFILETIME_PERSIST_DIR="$work/persist"
export PROFILETIME_LOCK_DIR="$work/lock"
export PROFILETIME_NFT_BIN="$work/nft"
export PROFILETIME_TEST_POLICY="$work/policy"

profiletimectl activate
profiletimectl apply
grep -F 'profiletime-block:manual:02:11:22:33:44:55' "$PROFILETIME_TEST_POLICY"
profiletimectl deactivate
test ! -e "$PROFILETIME_TEST_POLICY"
profiletimectl apply
test ! -e "$PROFILETIME_TEST_POLICY"
profiletimectl deactivate
echo 'ProfileTime policy generation and idempotent cleanup passed'
