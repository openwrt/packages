#!/bin/sh
# check of the shipped scripts
#

[ "$1" = "adblock" ] || exit 1

for file in /etc/init.d/adblock /usr/bin/adblock.sh /etc/adblock/adblock.mail /www/cgi-bin/adblock; do
	sh -n "${file}" || exit 1
done
