#!/bin/sh
# check of the shipped scripts
#

[ "$1" = "banip" ] || exit 1

for file in /etc/init.d/banip /usr/bin/banip-service.sh /usr/lib/banip-functions.sh /www/cgi-bin/banip; do
	sh -n "${file}" || exit 1
done
