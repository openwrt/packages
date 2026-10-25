#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# shellcheck shell=busybox

case "$PKG_NAME" in
veracrypt)
	veracrypt --text --test
	;;
*)
	echo "Untested package: $PKG_NAME" >&2
	exit 1
	;;
esac
