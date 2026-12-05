#!/bin/sh

# shellcheck shell=busybox

case "$1" in
trafficctl)
	out=$(trafficctl no-such-command)
	rc=$?
	echo "$out"
	[ "$rc" = 2 ] && echo "$out" | grep -F '"usage: trafficctl <'
	;;
trafficctl-telegram)
	ls -l /usr/libexec/trafficctl/trafficctl-telegram.uc /usr/share/ucode/trafficctl/telegram.uc /etc/init.d/trafficctl-telegram
	;;
esac
