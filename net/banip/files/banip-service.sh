#!/bin/sh
# banIP main service script - ban incoming and outgoing IPs via named nftables Sets
# Copyright (c) 2018-2026 Dirk Brenken (dev@brenken.org)
# This is free software, licensed under the GNU General Public License v3.

# (s)hellcheck exceptions
# shellcheck disable=all

ban_action="${1}"
read -r ban_starttime _ <"/proc/uptime"
ban_starttime="${ban_starttime%%.*}"
ban_funlib="/usr/lib/banip-functions.sh"
[ -z "${ban_bver}" ] && . "${ban_funlib}"

# log monitor (separate procd instance 'banip-monitor' of the init script),
# restart the log reader if it terminates (e.g. logd/ubusd unavailable or the reader crashed), exit without valid log reader/terms
#
if [ "${ban_action}" = "monitor" ]; then
	f_conf
	[ "${ban_autoblocksubnet}" = "1" ] && f_getdl
	while :; do
		f_monitor || exit 1
		sleep 5
		f_log "info" "log reader terminated, restart banIP log service"
	done
fi
trap 'f_exit' EXIT

# load config and set banIP environment
#
[ "${ban_action}" = "boot" ] && sleep "$(uci_get banip global ban_triggerdelay "20")"
f_conf
f_log "info" "start banIP processing (${ban_action}, ${ban_bver:-"n/a"})"
f_genstatus "processing"
f_tmp
f_getdl
f_getif
f_getdev
f_mkfile "${ban_allowlist}"
f_mkfile "${ban_blocklist}"
f_getup
f_mkdir "${ban_backupdir}"
"${ban_rmcmd}" -f "${ban_errordir}"/err.tmp.*

# firewall/fw4 pre-check
#
if ! /etc/init.d/firewall status >/dev/null 2>&1; then
	f_log "info" "the main firewall is not running"
fi

# init banIP nftables namespace
#
if [ "${ban_action}" != "reload" ] || ! "${ban_nftcmd}" list chain inet banIP pre-routing >/dev/null 2>&1; then
	f_nftinit "${ban_tmpfile}".init.nft
fi

# start banIP processing
#
f_log "info" "start banIP download processes"
f_getfeed

# handle allowlistonly mode
#
if [ "${ban_allowlistonly}" = "1" ] && [ "${ban_monitorallowed}" = "1" ]; then
	ban_monitorfeed="allowlist.local"
fi

# handle downloads
#
cnt="1"
for feed in allowlist ${ban_monitorfeed} ${ban_feed} blocklist; do

	# local feeds (sequential processing)
	#
	if [ "${feed%%.*}" = "allowlist" ] || [ "${feed}" = "blocklist" ]; then
		for proto in 4MAC 6MAC 4 6; do
			chain="inout"
			if [ "${feed}" = "allowlist.local" ]; then
				case "${proto}" in *MAC) continue ;; esac
				chain="none"
			fi
			f_down "${feed}" "${proto}" "-" "-" "${chain}"
		done
		continue
	fi

	# external feeds (parallel processing on multicore hardware)
	#
	if ! json_select "${feed}" >/dev/null 2>&1; then
		f_log "info" "remove unknown feed '${feed}'"
		uci_remove_list banip global ban_feed "${feed}"
		uci_commit "banip"
		continue
	fi
	json_objects="url_4 url_6 rule chain flag"
	for object in ${json_objects}; do
		json_get_var "feed_${object}" "${object}" >/dev/null 2>&1
	done
	json_select ..

	# resolve the auth-key placeholder, skip the feed without a valid key
	#
	case "${feed_url_4}${feed_url_6}" in
	*"{authkey}"*)
		case "${ban_authkey}" in
		"" | *[!A-Za-z0-9_-]*)
			f_log "info" "skip feed '${feed}', no valid auth-key set"
			continue
			;;
		esac
		feed_url_4="$(f_feedurl "${feed_url_4}" "authkey" "${ban_authkey}")"
		feed_url_6="$(f_feedurl "${feed_url_6}" "authkey" "${ban_authkey}")"
		;;
	esac

	# skip incomplete feeds
	#
	if { [ -z "${feed_url_4}" ] && [ -z "${feed_url_6}" ]; } ||
		{ { [ -n "${feed_url_4}" ] || [ -n "${feed_url_6}" ]; } && [ -z "${feed_rule}" ]; }; then
		f_log "info" "skip incomplete feed '${feed}'"
		continue
	fi

	# handle IPv4 feeds
	#
	if [ "${ban_protov4}" = "1" ] && [ -n "${feed_url_4}" ] && [ -n "${feed_rule}" ]; then
		feed_ipv="4"
		if [ "${feed}" = "country" ] && [ "${ban_countrysplit}" = "1" ]; then
			if [ "${feed_url_4}" = "${feed_url_6}" ]; then
				feed_url_6="local"
				for country in ${ban_country}; do
					f_down "${feed}.${country}" "${feed_ipv}" "${feed_url_4}" "${feed_rule}" "${feed_chain:-"in"}" "${feed_flag}"
				done
			else
				for country in ${ban_country}; do
					(f_down "${feed}.${country}" "${feed_ipv}" "${feed_url_4}" "${feed_rule}" "${feed_chain:-"in"}" "${feed_flag}") &
					[ "${cnt}" -ge "${ban_cores}" ] && wait -n
					cnt="$((cnt + 1))"
				done
			fi
		elif [ "${feed}" = "asn" ] && [ "${ban_asnsplit}" = "1" ]; then
			if [ "${feed_url_4}" = "${feed_url_6}" ]; then
				feed_url_6="local"
				for asn in ${ban_asn}; do
					f_down "${feed}.${asn}" "${feed_ipv}" "${feed_url_4}" "${feed_rule}" "${feed_chain:-"in"}" "${feed_flag}"
				done
			else
				for asn in ${ban_asn}; do
					(f_down "${feed}.${asn}" "${feed_ipv}" "${feed_url_4}" "${feed_rule}" "${feed_chain:-"in"}" "${feed_flag}") &
					[ "${cnt}" -ge "${ban_cores}" ] && wait -n
					cnt="$((cnt + 1))"
				done
			fi
		else
			if [ "${feed_url_4}" = "${feed_url_6}" ]; then
				feed_url_6="local"
				f_down "${feed}" "${feed_ipv}" "${feed_url_4}" "${feed_rule}" "${feed_chain:-"in"}" "${feed_flag}"
			else
				(f_down "${feed}" "${feed_ipv}" "${feed_url_4}" "${feed_rule}" "${feed_chain:-"in"}" "${feed_flag}") &
				[ "${cnt}" -ge "${ban_cores}" ] && wait -n
				cnt="$((cnt + 1))"
			fi
		fi
	fi

	# handle IPv6 feeds
	#
	if [ "${ban_protov6}" = "1" ] && [ -n "${feed_url_6}" ] && [ -n "${feed_rule}" ]; then
		feed_ipv="6"
		if [ "${feed}" = "country" ] && [ "${ban_countrysplit}" = "1" ]; then
			for country in ${ban_country}; do
				(f_down "${feed}.${country}" "${feed_ipv}" "${feed_url_6}" "${feed_rule}" "${feed_chain:-"in"}" "${feed_flag}") &
				[ "${cnt}" -ge "${ban_cores}" ] && wait -n
				cnt="$((cnt + 1))"
			done
		elif [ "${feed}" = "asn" ] && [ "${ban_asnsplit}" = "1" ]; then
			for asn in ${ban_asn}; do
				(f_down "${feed}.${asn}" "${feed_ipv}" "${feed_url_6}" "${feed_rule}" "${feed_chain:-"in"}" "${feed_flag}") &
				[ "${cnt}" -ge "${ban_cores}" ] && wait -n
				cnt="$((cnt + 1))"
			done
		else
			(f_down "${feed}" "${feed_ipv}" "${feed_url_6}" "${feed_rule}" "${feed_chain:-"in"}" "${feed_flag}") &
			[ "${cnt}" -ge "${ban_cores}" ] && wait -n
			cnt="$((cnt + 1))"
		fi
	fi
done
wait

# mask the auth-key in the debug error log (download utilities may print the full url)
#
case "${ban_authkey}" in
"" | *[!A-Za-z0-9_-]*) ;;
*)
	[ -s "${ban_errorlog}" ] && "${ban_sedcmd}" -i "s/${ban_authkey}/<authkey>/g" "${ban_errorlog}"
	;;
esac
f_rmset
f_genstatus "active"

# start domain lookup
#
f_log "info" "start banIP domain lookup"
cnt="1"
for list in allowlist blocklist; do
	(f_lookup "${list}") &
	[ "${cnt}" -ge "${ban_cores}" ] && wait -n
	cnt="$((cnt + 1))"
done
wait

# end processing
#
f_log "info" "finish banIP processing"
if [ "${ban_mailnotification}" = "1" ] && [ -n "${ban_mailreceiver}" ] && [ -x "${ban_mailcmd}" ]; then
	f_mail
fi
json_cleanup
f_rmdir "${ban_tmpdir}"

# let the log monitor (separate procd instance) reload its Set caches
#
f_monrefresh

# regular end of the service run, clear the pidfile (the EXIT trap reports unexpected terminations only)
#
: >"${ban_pidfile}"
rm -rf "${ban_lock}"
