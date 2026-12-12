#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu

# The daemon is a service entry point, so inspect its installed package
# version without starting it or changing router configuration.
apk info --who-owns /usr/sbin/profiletimed | grep -F "profiletime-${PKG_VERSION}-r"
