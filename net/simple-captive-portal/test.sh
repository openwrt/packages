#!/bin/sh

set -e

sh -n /etc/init.d/simple-captive-portal
uci show simple-captive-portal

# uhttpd-mod-ucode runs handlers in template mode, hence -T.
ucode -c -T -o /dev/null /usr/share/simple-captive-portal/redirect.uc
ucode -c -T -o /dev/null /usr/share/simple-captive-portal/portal.uc
