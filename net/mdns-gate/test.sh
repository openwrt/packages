#!/bin/sh
# compile and load with the shipped ucode, check the init script.
#

[ "$1" = "mdns-gate" ] || exit 1

mdns-gate 2>&1 | grep 'usage: mdns-gate' || exit 1

sh -n /etc/init.d/mdns-gate || exit 1
