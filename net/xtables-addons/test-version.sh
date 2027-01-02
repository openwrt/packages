#!/bin/sh

# shellcheck shell=busybox

case "$PKG_NAME" in
iptaccount)
	# iptaccount reports the separate ACCOUNT library version.
	output=$(iptaccount) || exit 1
	printf '%s\n' "$output" | grep '^libxt_ACCOUNT_cl userspace accounting tool v[0-9]'
	;;
iptgeoip)
	# xt_geoip_query has no version option. Read one IPv4 range instead.
	dir=$(mktemp -d) || exit 1
	trap 'rm -r "$dir"' EXIT
	printf '\300\000\002\001\300\000\002\002' > "$dir/ZZ.iv4" || exit 1
	range=$(xt_geoip_query -D "$dir" -4 ZZ) || exit 1
	[ "$range" = "192.0.2.1-192.0.2.2" ]
	;;
iptasn|iptables-mod-account|iptables-mod-asn|iptables-mod-chaos|\
iptables-mod-condition|iptables-mod-delude|iptables-mod-dhcpmac|\
iptables-mod-dnetmap|iptables-mod-fuzzy|iptables-mod-geoip|\
iptables-mod-iface|iptables-mod-ipmark|iptables-mod-ipp2p|\
iptables-mod-ipv4options|iptables-mod-length2|iptables-mod-logmark|\
iptables-mod-lscan|iptables-mod-lua|iptables-mod-proto|iptables-mod-psd|\
iptables-mod-quota2|iptables-mod-sysrq|iptables-mod-tarpit)
	# These packages only install helper scripts or shared objects.
	exit 0
	;;
*)
	echo "Untested package: $PKG_NAME" >&2
	exit 1
	;;
esac
