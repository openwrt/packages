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
