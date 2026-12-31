# banIP shared function library/include - ban incoming and outgoing IPs via named nftables Sets
# Copyright (c) 2018-2026 Dirk Brenken (dev@brenken.org)
# This is free software, licensed under the GNU General Public License v3.

# (s)hellcheck exceptions
# shellcheck disable=all

# environment
#
export LC_ALL=C
export PATH="/usr/sbin:/usr/bin:/sbin:/bin"
export GAWK_GNU_MATCHERS=1

# initial defaults
#
ban_basedir="/tmp"
ban_backupdir="/tmp/banIP-backup"
ban_reportdir="/tmp/banIP-report"
ban_errordir="/tmp/banIP-error"
ban_rundir="/var/run/banIP"
ban_feedfile="/etc/banip/banip.feeds"
ban_countryfile="/etc/banip/banip.countries"
ban_customfeedfile="/etc/banip/banip.custom.feeds"
ban_allowlist="/etc/banip/banip.allowlist"
ban_blocklist="/etc/banip/banip.blocklist"
ban_mailtemplate="/etc/banip/banip.tpl"
ban_pidfile="${ban_rundir}/banIP.pid"
ban_rtfile="${ban_rundir}/banIP.runtime.json"
ban_rdapfile="${ban_rundir}/banIP.rdap.json"
ban_monfile="${ban_rundir}/banIP.monitor"
ban_lock="${ban_rundir}/banIP.lock"
ban_etaglock="${ban_rundir}/banIP.etag.lock"
ban_deduplock="${ban_rundir}/banIP.deduplicate.lock"
ban_rdapurl="https://rdap.db.ripe.net/ip/"
ban_geourl="http://ip-api.com/batch"
ban_errorlog="/dev/null"
ban_logreadfile=""
ban_logreadcmd=""
ban_mailsender="no-reply@banIP"
ban_mailreceiver=""
ban_mailtopic="banIP notification"
ban_mailprofile="ban_notify"
ban_mailnotification="0"
ban_remotelog="0"
ban_remotetoken=""
ban_nftloglevel="warn"
ban_nftpriority="-100"
ban_nftpolicy="memory"
ban_nftexpiry=""
ban_nftretry="3"
ban_nftcount="0"
ban_map="0"
ban_bcp38="0"
ban_icmplimit="25"
ban_synlimit="10"
ban_udplimit="100"
ban_icmpburstlimit="5"
ban_synburstlimit="5"
ban_udpburstlimit="5"
ban_loglimit="100"
ban_logratelimit="10"
ban_logburstlimit="5"
ban_logcount="1"
ban_logterm=""
ban_logterm_map=""
ban_region=""
ban_country=""
ban_countrysplit="0"
ban_asn=""
ban_asnsplit="0"
ban_logprerouting="0"
ban_loginbound="0"
ban_logoutbound="0"
ban_allowurl=""
ban_allowflag=""
ban_allowlistonly="0"
ban_monitorallowed="0"
ban_autoallowlist="1"
ban_autoallowuplink="subnet"
ban_autoblocklist="1"
ban_autoblocksubnet="0"
ban_deduplicate="1"
ban_splitsize="0"
ban_autodetect="1"
ban_feed=""
ban_feedin=""
ban_feedout=""
ban_feedinout=""
ban_feedreset=""
ban_blockpolicy="drop"
ban_protov4="0"
ban_protov6="0"
ban_ifv4=""
ban_ifv6=""
ban_dev=""
ban_vlanallow=""
ban_vlanblock=""
ban_uplink=""
ban_uplink_add=""
ban_uplink_del=""
ban_devup=""
ban_fetchcmd=""
ban_fetchparm=""
ban_fetchinsecure=""
ban_authkey=""
ban_fetchretry="5"
ban_rdapparm=""
ban_etagparm=""
ban_geoparm=""
ban_cores=""
ban_srtmem="8"
ban_srtopts=""
ban_packages=""
ban_trigger=""
ban_resolver=""
ban_enabled="0"
ban_confload="0"
ban_debug="0"

# command selector
#
f_cmd() {
	local cmd pri_cmd="${1}" sec_cmd="${2}"

	# check primary command,
	# if not found check secondary command if provided, otherwise log error
	#
	cmd="$(command -v "${pri_cmd}" 2>/dev/null)"
	if [ -z "${cmd}" ]; then
		if [ -n "${sec_cmd}" ]; then
			[ "${sec_cmd}" = "optional" ] && return
			cmd="$(command -v "${sec_cmd}" 2>>"${ban_errorlog}")"
		fi
		if [ -n "${cmd}" ]; then
			printf '%s' "${cmd}"
		else
			f_log "emerg" "command '${pri_cmd:-"-"}'/'${sec_cmd:-"-"}' not found"
		fi
	else
		printf '%s' "${cmd}"
	fi
}

# determine available system memory (MemAvailable) in MB
# mode "float" returns MiB with two decimals, default is integer MiB
#
f_mem() {
	local mem mode="${1}"

	if [ "${mode}" = "float" ]; then
		mem="$("${ban_awkcmd}" '/^MemAvailable/{printf "%.2f", $2/1024}' "/proc/meminfo" 2>>"${ban_errorlog}")"
	else
		mem="$("${ban_awkcmd}" '/^MemAvailable/{printf "%s", int($2/1024)}' "/proc/meminfo" 2>>"${ban_errorlog}")"
	fi
	printf '%s' "${mem:-"0"}"
}

# gather system information
#
f_system() {
	local free_mem mem_cores

	ban_debug="$(uci_get banip global ban_debug "0")"
	ban_cores="$(uci_get banip global ban_cores)"
	ban_basedir="$(uci_get banip global ban_basedir "/tmp")"

	# set debug log file
	#
	if [ "${ban_debug}" = "1" ] && [ -d "${ban_basedir}" ]; then
		ban_errorlog="${ban_basedir}/ban_error.log"
	else
		ban_errorlog="/dev/null"
	fi

	# create runtime directory
	#
	f_mkdir "${ban_rundir}"

	# get banIP version and system information
	#
	ban_packages="$("${ban_ubuscmd}" -S call rpc-sys packagelist '{ "all": true }' 2>>"${ban_errorlog}")"
	ban_bver="$(printf '%s' "${ban_packages}" | "${ban_jsoncmd}" -ql1 -e '@.packages.banip')"
	ban_fver="$(printf '%s' "${ban_packages}" | "${ban_jsoncmd}" -ql1 -e '@.packages["luci-app-banip"]')"
	ban_sysver="$("${ban_ubuscmd}" -S call system board 2>>"${ban_errorlog}" | "${ban_jsoncmd}" -ql1 -e '@.model' -e '@.release.target' -e '@.release.distribution' -e '@.release.version' -e '@.release.revision' |
		"${ban_awkcmd}" 'BEGIN{RS="";FS="\n"}{printf "%s, %s, %s %s (%s)",$1,$2,$3,$4,$5}')"

	# detect cpu cores and available memory for memory-aware parallel processing
	# 'mem_cores' is only calculated for auto-detected cores, a manually set 'ban_cores' is never capped
	#
	free_mem="$(f_mem)"
	if [ -z "${ban_cores}" ]; then
		ban_cores="$("${ban_grepcmd}" -cm16 '^processor' /proc/cpuinfo 2>>"${ban_errorlog}")"
		mem_cores="$((free_mem / 48))"
		[ "${mem_cores}" -lt "1" ] && mem_cores="1"
	fi
	case "${ban_cores}" in "" | 0 | *[!0-9]*) ban_cores="1" ;; esac
	[ -n "${mem_cores}" ] && [ "${mem_cores}" -lt "${ban_cores}" ] && ban_cores="${mem_cores}"

	# derive the GNU sort buffer from available memory (>= 8 MiB per core);
	# only applied when a coreutils sort is present (busybox sort has no --buffer-size)
	#
	ban_srtmem="$((free_mem / 2 / ban_cores))"
	[ "${ban_srtmem}" -lt "8" ] && ban_srtmem="8"
	if "${ban_sortcmd}" --version 2>/dev/null | "${ban_grepcmd}" -q "coreutils"; then
		ban_srtopts="--buffer-size=${ban_srtmem}M"
	fi
}

# create directories
#
f_mkdir() {
	local dir="${1}"

	if [ ! -d "${dir}" ]; then
		"${ban_rmcmd}" -f "${dir}"
		mkdir -p "${dir}"
		f_log "debug" "f_mkdir   ::: directory: ${dir}"
	fi
}

# create files
#
f_mkfile() {
	local file="${1}"

	if [ ! -f "${file}" ]; then
		: >"${file}"
		f_log "debug" "f_mkfile    ::: file: ${file}"
	elif [ -s "${file}" ] && [ -n "$("${ban_tailcmd}" -c 1 "${file}" 2>>"${ban_errorlog}")" ]; then
		printf '\n' >>"${file}"
		f_log "debug" "f_mkfile    ::: file: ${file}, missing newline added"
	fi
}

# create temporary files and directories
#
f_tmp() {
	f_mkdir "${ban_basedir}"
	ban_tmpdir="$(mktemp -p "${ban_basedir}" -d)"
	ban_tmpfile="$(mktemp -p "${ban_tmpdir}" -tu)"
	[ "${ban_debug}" = "1" ] && : >"${ban_errorlog}"

	f_log "debug" "f_tmp     ::: base_dir: ${ban_basedir:-"-"}, tmp_dir: ${ban_tmpdir:-"-"}"
}

# remove directories
#
f_rmdir() {
	local dir="${1}"

	if [ -d "${dir}" ]; then
		"${ban_rmcmd}" -rf "${dir}"
		f_log "debug" "f_rmdir   ::: directory: ${dir}"
	fi
}

# trim strings
#
f_trim() {
	local string="${1}"

	string="${string#"${string%%[![:space:]]*}"}"
	string="${string%"${string##*[![:space:]]}"}"
	printf '%s' "${string}"
}

# remove log monitor
#
f_rmpid() {
	local ppid pid pids_next pids_all childs newchilds

	ppid="$("${ban_catcmd}" "${ban_pidfile}" 2>>"${ban_errorlog}")"
	: >"${ban_pidfile}"
	if [ -n "${ppid}" ]; then
		pids_next="$("${ban_pgrepcmd}" -P "${ppid}" 2>>"${ban_errorlog}")"
		pids_all=""
		while [ -n "${pids_next}" ]; do
			for pid in ${pids_next}; do
				case " ${pids_all} " in
				*" ${pid} "*) ;;

				*)
					pids_all="${pids_all} ${pid}"
					;;
				esac
			done
			newchilds=""
			for pid in ${pids_next}; do
				childs="$("${ban_pgrepcmd}" -P "${pid}" 2>>"${ban_errorlog}")"
				[ -n "${childs}" ] && newchilds="${newchilds} ${childs}"
			done
			pids_next="$(f_trim "${newchilds}")"
		done
		for pid in ${pids_all}; do
			kill -INT "${pid}" >/dev/null 2>&1
		done
	fi
}

# write log messages
#
f_log() {
	local class="${1}" log_msg="${2}"

	if [ -n "${log_msg}" ] && { [ "${class}" != "debug" ] || [ "${ban_debug}" = "1" ]; }; then
		if [ -x "${ban_logcmd}" ]; then
			"${ban_logcmd}" -p "${class}" -t "banIP-${ban_bver:-"-"}[${$}]" "${log_msg::512}"
		else
			printf '%s %s %s\n' "${class}" "banIP-${ban_bver:-"-"}[${$}]" "${log_msg::512}" >&2
		fi
	fi
	if [ "${class}" = "err" ] || [ "${class}" = "emerg" ]; then
		if [ "${class}" = "err" ]; then
			"${ban_nftcmd}" delete table inet banIP >/dev/null 2>&1
			if [ "$(uci_get banip global ban_enabled)" = "1" ]; then
				[ -s "${ban_rtfile}" ] && f_genstatus "error"
				[ "${ban_mailnotification}" = "1" ] && [ -n "${ban_mailreceiver}" ] && [ -x "${ban_mailcmd}" ] && f_mail
			else
				[ -s "${ban_rtfile}" ] && f_genstatus "disabled"
			fi
		fi
		f_rmdir "${ban_tmpdir}"
		f_rmpid
		"${ban_rmcmd}" -rf "${ban_lock}"
		exit 1
	fi
}

# validate a single value
#
f_chkval() {
	local type="${1}" value="${2}"

	case "${type}" in
	"dev")
		case "${value}" in
		"" | -* | *[!A-Za-z0-9._@-]*)
			return 1
			;;
		esac
		;;
	"feed")
		case "${value}" in
		"" | *[!a-z0-9_]*)
			return 1
			;;
		esac
		;;
	"country")
		case "${value}" in
		[a-z][a-z]) ;;

		*)
			return 1
			;;
		esac
		;;
	"asn" | "uint")
		case "${value}" in
		"" | 0?* | *[!0-9]*)
			return 1
			;;
		esac
		[ "${#value}" -le "10" ] || return 1
		;;
	"sint")
		case "${value#-}" in
		"" | 0?* | *[!0-9]*)
			return 1
			;;
		esac
		[ "${#value}" -le "6" ] || return 1
		;;
	"loglevel")
		case "${value}" in
		"emerg" | "alert" | "crit" | "err" | "warn" | "notice" | "info" | "debug") ;;

		*)
			return 1
			;;
		esac
		;;
	"setpolicy")
		case "${value}" in
		"memory" | "performance") ;;

		*)
			return 1
			;;
		esac
		;;
	"blockpolicy")
		case "${value}" in
		"drop" | "reject") ;;

		*)
			return 1
			;;
		esac
		;;
	*)
		return 1
		;;
	esac
	return 0
}

# validate options, invalid values are removed (lists) or reset to the default (single values),
# logged only by the main service run, not by the init script and the log monitor instance
#
f_chkopt() {
	local option value values result log="0" default="${1}" type="${2}"

	shift 2
	[ -n "${ban_action}" ] && [ "${ban_action}" != "monitor" ] && log="1"
	for option in "${@}"; do
		eval "values=\"\${${option}}\""
		if [ "${default}" = "list" ]; then
			result=""
			set -f
			for value in ${values}; do
				if f_chkval "${type}" "${value}"; then
					result="${result}${value} "
				else
					[ "${log}" = "1" ] && f_log "info" "invalid value '${value}' in option '${option}' removed"
				fi
			done
			set +f
		else
			result="${values}"
			if ! f_chkval "${type}" "${values}"; then
				[ "${log}" = "1" ] && f_log "info" "invalid value '${values}' in option '${option}' reset to '${default}'"
				result="${default}"
			fi
		fi
		eval "${option}=\"\${result}\""
	done
}

# load config
#
f_conf() {
	local rir ccode region country option value ban_options

	[ "${ban_confload}" = "1" ] && return 0

	# documented UCI options, all other option names are ignored
	#
	ban_options=" ban_allowflag ban_allowlistonly ban_allowurl ban_asn ban_asnsplit ban_authkey ban_autoallowlist
		ban_autoallowuplink ban_autoblocklist ban_autoblocksubnet ban_autodetect ban_backupdir ban_basedir ban_bcp38
		ban_blockpolicy ban_cores ban_country ban_countrysplit ban_debug ban_deduplicate ban_dev ban_enabled
		ban_errordir ban_feed ban_feedin ban_feedinout ban_feedout ban_feedreset ban_fetchcmd ban_fetchinsecure
		ban_fetchretry ban_icmpburstlimit ban_icmplimit ban_ifv4 ban_ifv6 ban_logburstlimit
		ban_logcount ban_loginbound ban_loglimit ban_logoutbound ban_logprerouting ban_logratelimit ban_logreadfile
		ban_logterm ban_mailnotification ban_mailprofile ban_mailreceiver ban_mailsender ban_mailtopic ban_map
		ban_monitorallowed ban_nftcount ban_nftexpiry ban_nftloglevel ban_nftpolicy ban_nftpriority ban_nftretry
		ban_protov4 ban_protov6 ban_region ban_remotelog ban_remotetoken ban_reportdir ban_resolver ban_splitsize
		ban_synburstlimit ban_synlimit ban_trigger ban_triggerdelay ban_udpburstlimit ban_udplimit ban_vlanallow
		ban_vlanblock "
	set -- ${ban_options}
	ban_options="${*}"

	config_cb() {
		option_cb() {
			local option="${1}"

			case " ${ban_options} " in
			*" ${option} "*)
				[ -n "${2}" ] && eval "${option}=\"\${2}\""
				;;
			esac
		}
		list_cb() {
			local anchor pat option="${1}"

			case " ${ban_options} " in
			*" ${option} "*) ;;

			*)
				return 0
				;;
			esac

			case "${option}" in
			"ban_logterm")
				case "${2}" in
				first:*)
					anchor="first"
					pat="${2#first:}"
					;;
				last:*)
					anchor="last"
					pat="${2#last:}"
					;;
				*)
					anchor="last"
					pat="${2}"
					;;
				esac
				ban_logterm="${ban_logterm:+${ban_logterm}\\|}${pat}"
				ban_logterm_map="${ban_logterm_map}${anchor}$(printf '\037')${pat}$(printf '\036')"
				;;
			*)
				eval "${option}=\"\${${option}}\${2} \""
				;;
			esac
		}
	}
	config_load banip
	ban_confload="1"

	# set default burst limits for ICMP, SYN and UDP if not set or invalid
	#
	for option in ban_icmpburstlimit ban_synburstlimit ban_udpburstlimit; do
		eval "value=\"\${${option}}\""
		case "${value}" in
		"" | 0* | *[!0-9]*)
			eval "${option}=\"5\""
			;;
		esac
	done

	# validate options that are used in the nft ruleset
	#
	f_chkopt "list" "dev" ban_dev ban_vlanallow ban_vlanblock
	f_chkopt "list" "feed" ban_feed ban_feedin ban_feedout ban_feedinout ban_feedreset
	f_chkopt "list" "country" ban_country
	f_chkopt "list" "asn" ban_asn
	f_chkopt "-100" "sint" ban_nftpriority
	f_chkopt "warn" "loglevel" ban_nftloglevel
	f_chkopt "memory" "setpolicy" ban_nftpolicy
	f_chkopt "drop" "blockpolicy" ban_blockpolicy
	f_chkopt "10" "uint" ban_logratelimit
	f_chkopt "5" "uint" ban_logburstlimit
	f_chkopt "25" "uint" ban_icmplimit
	f_chkopt "10" "uint" ban_synlimit
	f_chkopt "100" "uint" ban_udplimit

	# set default log daemon
	#
	if [ -f "${ban_logreadfile}" ]; then
		ban_logreadcmd="$(command -v tail)"
	else
		ban_logreadcmd="$(command -v logread)"
	fi

	# derive country codes from region codes
	#
	for rir in ${ban_region}; do
		while read -r ccode region country; do
			if [ "${rir}" = "${region}" ]; then
				case " ${ban_country} " in
				*" ${ccode} "*) ;;

				*)
					ban_country="${ban_country} ${ccode}"
					;;
				esac
			fi
		done <"${ban_countryfile}"
	done
}

# shared awk functions for the IPv4/IPv6 validation
#
ban_awkvalid='
	function valid4(a, n, i, O) {
		n = split(a, O, ".")
		if (n != 4) return 0
		for (i = 1; i <= 4; i++) {
			if (O[i] !~ /^(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])$/) return 0
		}
		return 1
	}
	function valid6(a, dc, l, r, nl, nr, L, R, i) {
		if (a !~ /^[0-9a-f:]+$/ || a ~ /:::/) return 0
		dc = gsub(/::/, "&", a)
		if (dc > 1) return 0
		if (dc == 0) {
			if (split(a, L, ":") != 8) return 0
			for (i = 1; i <= 8; i++) {
				if (L[i] !~ /^[0-9a-f]{1,4}$/) return 0
			}
			return 1
		}
		l = substr(a, 1, index(a, "::") - 1)
		r = substr(a, index(a, "::") + 2)
		nl = (l == "") ? 0 : split(l, L, ":")
		nr = (r == "") ? 0 : split(r, R, ":")
		if (nl + nr > 7) return 0
		for (i = 1; i <= nl; i++) {
			if (L[i] !~ /^[0-9a-f]{1,4}$/) return 0
		}
		for (i = 1; i <= nr; i++) {
			if (R[i] !~ /^[0-9a-f]{1,4}$/) return 0
		}
		return 1
	}
'

# MAC/IPv4 and MAC/IPv6 validation for the local allow- and blocklist,
# format: 'MAC[/mask] [IP[/mask]] [# comment]', a missing IP defaults to 0.0.0.0/0 or ::/0
#
f_chkmac() {
	local ipv="${1}" file="${2}"

	"${ban_awkcmd}" -v ipv="${ipv}" "${ban_awkvalid}"'
	{
		gsub(/\r/, "")
		sub(/[[:space:]]*#.*$/, "")
		$0 = $0
		if (NF < 1 || NF > 2) next
		mac = tolower($1)
		if (mac !~ /^([0-9a-f]{2}:){5}[0-9a-f]{2}(\/([0-9]|[1-3][0-9]|4[0-8]))?$/) next
		if (NF == 1) {
			ip = (ipv == "4") ? "0.0.0.0/0" : "::/0"
		} else {
			ip = (ipv == "4") ? $2 : tolower($2)
			n = split(ip, C, "/")
			if (n > 2) next
			if (n == 2 && (C[2] !~ /^[0-9]+$/ || C[2] + 0 > ((ipv == "4") ? 32 : 128))) next
			if (ipv == "4" && !valid4(C[1])) next
			if (ipv == "6" && !valid6(C[1])) next
		}
		if (!seen[mac]++) printf "%s . %s, ", mac, ip
	}' "${file}"
}

# IPv4/IPv6 validation
#
f_chkip() {
	local ipv type prefix separator col1 col2 feed="${feed}"

	ipv="${1}"
	type="${2}"
	case "${type}" in
	"feed" | "local")
		case "${3}" in
		[0-9][0-9])
			prefix=""
			col1="${3:0:1}"
			col2="${3:1:1}"
			separator="${4:-[[:space:]]+}"
			;;
		[0-9])
			prefix=""
			col1="${3}"
			col2=""
			separator="${4:-[[:space:]]+}"
			;;
		*)
			prefix="${3}"
			col1="${4}"
			col2=""
			separator="${5:-[[:space:]]+}"
			;;
		esac
		;;
	"suricata")
		prefix=""
		col1="${3}"
		col2=""
		separator="${4:-[[:space:]]+}"
		;;
	esac
	"${ban_awkcmd}" -v ipv="${ipv}" -v type="${type}" -v pre="${prefix}" -v col1="${col1}" -v col2="${col2}" -F "${separator}" "${ban_awkvalid}"'
	{
		# suricata pre-processing
		if (type == "suricata") {
			delete M
			if (ipv == "4") {
				match($0, /content:"(([0-9]{1,3}\.){3}[0-9]{1,3})"/, M)
			} else if (ipv == "6") {
				match($0, /content:"(([A-Fa-f0-9]{0,4}:){2,7}[A-Fa-f0-9]{0,4})"/, M)
			}
			if (M[1] == "") next
			$col1 = M[1]
		}
		# prefix filter
		if (pre != "" && index($0, pre) != 1) next
		ip = $col1
		gsub(/\r|^[[:space:]]+|[[:space:]]+$/, "", ip)
		# skip empty lines or comments
		if (ip == "" || ip ~ /^#/) next
		# reject invalid lengths
		len = length(ip)
		if (len < 3 || len > 43) next
		# IPv4 fast path: octets 0-255 without leading zeros, optional numeric mask up to 32
		if (ipv == "4") {
			if (col2 != "") ip = ip "/" $col2
			if (ip !~ /^(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])(\.(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])){3}(\/[0-9]+)?$/) next
			slash = index(ip, "/")
			if (slash) {
				if (substr(ip, slash + 1) + 0 > 32) next
				base = substr(ip, 1, slash - 1)
			} else {
				base = ip
			}
			# reject loopback and unspecified addresses
			if (base ~ /^127\./ || base == "0.0.0.0") next
			print ip ", "
			next
		}
		# reject MAC addresses when ipv=6
		if (ipv == "6" && ip ~ /^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/) next
		# reject IPv4 when ipv=6
		if (ipv == "6" && ip ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/) next
		# reject IPv4-mapped IPv6 addresses
		if (ipv == "6" && tolower(ip) ~ /^::ffff:/) next
		# reject IPv6 when ipv=4
		if (ipv == "4" && ip ~ /:/) next
		# apply mask
		if (col2 != "") {
			mask = $col2
			lowip = (ipv == "4") ? ip "/" mask : tolower(ip "/" mask)
		} else {
			lowip = (ipv == "4") ? ip : tolower(ip)
		}
		# CIDR check
		if (lowip ~ /\//) {
			if (split(lowip, C, "/") != 2) next
			base = C[1]
			mask = C[2]
			if (mask !~ /^[0-9]+$/) next
			# IPv4 CIDR
			if (ipv == "4") {
				if (base ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/) {
					if (mask > 32) next
					n = split(base, A, ".")
					# reject loopback and unspecified addresses
					if (A[1] == 127 || base == "0.0.0.0") next
					# reject leading zeros and octets > 255
					for (i=1; i<=4; i++) {
						if (length(A[i]) > 1 && substr(A[i], 1, 1) == "0") next
						if (A[i] > 255) next
					}
					print lowip ", "
					next
				}
			}
			# IPv6 CIDR
			if (ipv == "6") {
				if (valid6(base)) {
					if (mask > 128) next
					if (base == "::1" || base == "::") next
					if (base ~ /^fe80:/) next
					print lowip ", "
					next
				}
			}
		}
		# IPv4 check
		if (ipv == "4") {
			if (lowip ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/) {
				n = split(lowip, A, ".")
				# reject loopback and unspecified addresses
				if (A[1] == 127 || lowip == "0.0.0.0") next
				# reject leading zeros and octets > 255
				for (i=1; i<=4; i++) {
					if (length(A[i]) > 1 && substr(A[i], 1, 1) == "0") next
					if (A[i] > 255) next
				}
				print lowip ", "
				next
			}
		}
		# IPv6 check
		if (ipv == "6") {
			if (valid6(lowip)) {
				# reject loopback and unspecified addresses
				if (lowip == "::1" || lowip == "::") next
				# reject link-local addresses
				if (lowip ~ /^fe80:/) next
				print lowip ", "
				next
			}
		}
	}'

	f_log "debug" "f_chkip   ::: feed: ${feed}, ipver: ${ipv}, type: ${type}, prefix: ${prefix:-"-"}, col1: ${col1:-"-"}, col2: ${col2:-"-"}, separator: ${separator:-"-"}"
}

# get nft/monitor actuals
#
f_actual() {
	local nft monitor pid ppid

	f_conf

	# a chain lookup avoids the element fetch of a full table listing
	#
	if "${ban_nftcmd}" -t list chain inet banIP _reject >/dev/null 2>&1; then
		nft="✔"
	else
		nft="✘"
	fi

	# the log monitor counts as active if the log reader of its procd instance is running
	#
	monitor="✘"
	pid="$("${ban_ubuscmd}" -S call service list '{"name":"banip"}' 2>>"${ban_errorlog}" | "${ban_jsoncmd}" -ql1 -e '@.banip.instances["banip-monitor"].pid')"
	if [ -n "${pid}" ]; then
		for ppid in ${pid} $("${ban_pgrepcmd}" -P "${pid}" 2>>"${ban_errorlog}"); do
			if "${ban_pgrepcmd}" -f "${ban_logreadcmd##*/}" -P "${ppid}" >/dev/null 2>&1; then
				monitor="✔"
				break
			fi
		done
	fi
	printf '%s' "nft: ${nft}, monitor: ${monitor}"
}

# get fetch utility
#
f_getdl() {
	local fetch fetch_list insecure update="0"

	# check if the configured fetch utility is available and has SSL support,
	# if not try to find an alternative with SSL support or log an error if not found
	#
	case "${ban_fetchcmd}" in
	"" | "curl" | "wget" | "uclient-fetch") ;;

	*)
		f_log "info" "unsupported download utility '${ban_fetchcmd}', falling back to auto-detection"
		ban_fetchcmd=""
		;;
	esac
	[ -n "${ban_fetchcmd}" ] && ban_fetchcmd="$(command -v "${ban_fetchcmd}" 2>/dev/null)"
	if [ -z "${ban_fetchcmd}" ]; then
		fetch_list="curl wget-ssl libustream-openssl libustream-wolfssl libustream-mbedtls"
		for fetch in ${fetch_list}; do
			case "${ban_packages}" in *"\"${fetch}\""*)
				case "${fetch}" in
				"wget-ssl")
					fetch="wget"
					;;
				"libustream-openssl" | "libustream-wolfssl" | "libustream-mbedtls")
					fetch="uclient-fetch"
					;;
				esac
				ban_fetchcmd="$(command -v "${fetch}" 2>/dev/null)"
				if [ -n "${ban_fetchcmd}" ]; then
					update="1"
					uci_set banip global ban_fetchcmd "${fetch}"
					uci_commit "banip"
					break
				fi
				;;
			esac
		done
	fi

	[ -z "${ban_fetchcmd}" ] && f_log "err" "download utility with SSL support not found, please set 'ban_fetchcmd' manually"

	# check the fetch retry value
	#
	case "${ban_fetchretry}" in
	0* | *[!0-9]*)
		ban_fetchretry="5"
		;;
	esac

	# set fetch parameters based on the fetch utility and check if insecure fetching is enabled
	#
	case "${ban_fetchcmd##*/}" in
	"curl")
		[ "${ban_fetchinsecure}" = "1" ] && insecure="--insecure"
		ban_fetchparm="${insecure} --connect-timeout 20 --speed-time 20 --retry-delay 10 --retry $((ban_fetchretry - 1)) --retry-connrefused --fail --silent --globoff --show-error --location -o"
		ban_rdapparm="${insecure} --connect-timeout 5 --max-time 20 --fail --silent --globoff --show-error --location -o"
		ban_etagparm="${insecure} --connect-timeout 5 --max-time 10 --fail --silent --globoff --location --head"
		ban_geoparm="${insecure} --connect-timeout 5 --max-time 10 --fail --silent --globoff --show-error --location --data"
		;;
	"wget")
		[ "${ban_fetchinsecure}" = "1" ] && insecure="--no-check-certificate"
		ban_fetchparm="${insecure} --no-cache --no-cookies --timeout=20 --waitretry=10 --tries=${ban_fetchretry} --retry-connrefused -O"
		ban_rdapparm="${insecure} --tries=1 --timeout=5 --no-verbose -O"
		ban_etagparm="${insecure} --tries=1 --timeout=5 --spider --server-response"
		ban_geoparm="${insecure} --tries=1 --timeout=5 --quiet -O- --post-data"
		;;
	"uclient-fetch")
		[ "${ban_fetchinsecure}" = "1" ] && insecure="--no-check-certificate"
		ban_fetchparm="${insecure} --timeout=20 -O"
		ban_rdapparm="${insecure} --timeout=5 -O"
		ban_geoparm="${insecure} --timeout=5 --quiet -O- --post-data"
		;;
	esac

	f_log "debug" "f_getdl   ::: auto/update: ${ban_autodetect}/${update}, cmd: ${ban_fetchcmd:-"-"}, parm: ${ban_fetchparm:-"-"}, rdapparm: ${ban_rdapparm:-"-"}, etagparm: ${ban_etagparm:-"-"}, geoparm: ${ban_geoparm:-"-"}"
}

# get wan interfaces
#
f_getif() {
	local iface iface_del update="0"

	if [ "${ban_autodetect}" = "1" ]; then
		network_flush_cache
		network_find_wan iface
		if [ -n "${iface}" ] && [ "${iface}" != "$(f_trim "${ban_ifv4}")" ] && "${ban_ubuscmd}" -t 10 wait_for network.interface."${iface}" >/dev/null 2>&1; then
			for iface_del in ${ban_ifv4}; do
				uci_remove_list banip global ban_ifv4 "${iface_del}"
				f_log "info" "remove IPv4 interface '${iface_del}' from config"
			done
			ban_protov4="1"
			ban_ifv4="${iface}"
			uci_set banip global ban_protov4 "1"
			uci_add_list banip global ban_ifv4 "${iface}"
			f_log "info" "add IPv4 interface '${iface}' to config"
		fi
		network_find_wan6 iface
		if [ -n "${iface}" ] && [ "${iface}" != "$(f_trim "${ban_ifv6}")" ] && "${ban_ubuscmd}" -t 10 wait_for network.interface."${iface}" >/dev/null 2>&1; then
			for iface_del in ${ban_ifv6}; do
				uci_remove_list banip global ban_ifv6 "${iface_del}"
				f_log "info" "remove IPv6 interface '${iface_del}' from config"
			done
			ban_protov6="1"
			ban_ifv6="${iface}"
			uci_set banip global ban_protov6 "1"
			uci_add_list banip global ban_ifv6 "${iface}"
			f_log "info" "add IPv6 interface '${iface}' to config"
		fi
	fi
	if [ -n "$(uci -q changes "banip")" ]; then
		update="1"
		uci_commit "banip"
	else
		for iface in ${ban_ifv4} ${ban_ifv6}; do
			if ! "${ban_ubuscmd}" -t 10 wait_for network.interface."${iface}" >/dev/null 2>&1; then
				f_log "err" "no wan interface '${iface}'"
			fi
		done
	fi
	ban_ifv4="$(f_trim "${ban_ifv4}")"
	ban_ifv6="$(f_trim "${ban_ifv6}")"
	[ -z "${ban_ifv4}" ] && [ -z "${ban_ifv6}" ] && f_log "err" "no wan interfaces"

	f_log "debug" "f_getif   ::: auto/update: ${ban_autodetect}/${update}, interfaces (4/6): ${ban_ifv4}/${ban_ifv6}, protocols (4/6): ${ban_protov4}/${ban_protov6}"
}

# get wan devices
#
f_getdev() {
	local dev dev_cur iface update="0"

	if [ "${ban_autodetect}" = "1" ]; then
		network_flush_cache
		for iface in ${ban_ifv4} ${ban_ifv6}; do
			network_get_device dev "${iface}"
			if [ -n "${dev}" ]; then
				case " ${dev_cur} " in
				*" ${dev} "*) ;;

				*)
					dev_cur="${dev_cur}${dev} "
					;;
				esac
			fi
		done
		for dev in ${dev_cur}; do
			case " ${ban_dev} " in
			*" ${dev} "*) ;;

			*)
				uci_add_list banip global ban_dev "${dev}"
				f_log "info" "add device '${dev}' to config"
				;;
			esac
		done
		for dev in ${ban_dev}; do
			case " ${dev_cur} " in
			*" ${dev} "*) ;;

			*)
				uci_remove_list banip global ban_dev "${dev}"
				f_log "info" "remove device '${dev}' from config"
				;;
			esac
		done
		ban_dev="${dev_cur}"
	fi
	if [ -n "$(uci -q changes "banip")" ]; then
		update="1"
		uci_commit "banip"
	fi
	ban_dev="$(f_trim "${ban_dev}")"
	[ -z "${ban_dev}" ] && f_log "err" "no wan devices"

	f_log "debug" "f_getdev  ::: auto/update: ${ban_autodetect}/${update}, wan_devices: ${ban_dev}"
}

# get local uplink
#
f_getup() {
	local uplink dev iface timestamp ip old

	ban_uplink=""
	ban_uplink_add=""
	ban_uplink_del=""
	ban_devup=""

	# single pass over the wan interfaces, collects the current
	# devices and uplink addresses
	#
	network_flush_cache
	for iface in ${ban_ifv4} ${ban_ifv6}; do
		network_get_device dev "${iface}"
		if [ -n "${dev}" ]; then
			case " ${ban_devup} " in
			*" ${dev} "*) ;;

			*)
				ban_devup="${ban_devup}${dev} "
				;;
			esac
		fi
		[ "${ban_autoallowlist}" = "1" ] && [ "${ban_autoallowuplink}" != "disable" ] || continue
		if [ "${ban_autoallowuplink}" = "subnet" ]; then
			network_get_subnet uplink "${iface}"
		elif [ "${ban_autoallowuplink}" = "ip" ]; then
			network_get_ipaddr uplink "${iface}"
		fi
		if [ -n "${uplink}" ]; then
			case " ${ban_uplink} " in
			*" ${uplink} "*) ;;

			*)
				ban_uplink="${ban_uplink}${uplink} "
				;;
			esac
		fi
		if [ "${ban_autoallowuplink}" = "subnet" ]; then
			network_get_subnet6 uplink "${iface}"
		elif [ "${ban_autoallowuplink}" = "ip" ]; then
			network_get_ipaddr6 uplink "${iface}"
		fi
		if [ -n "${uplink%fe80::*}" ]; then
			case " ${ban_uplink} " in
			*" ${uplink} "*) ;;

			*)
				ban_uplink="${ban_uplink}${uplink} "
				;;
			esac
		fi
	done
	ban_uplink="$(f_trim "${ban_uplink}")"

	if [ "${ban_autoallowlist}" = "1" ] && [ "${ban_autoallowuplink}" != "disable" ]; then
		# compare the detected uplink with the local allowlist and
		# track the differences for an in-place refresh (see f_refresh)
		#
		if [ -n "${ban_uplink}" ]; then
			for ip in $("${ban_sedcmd}" -n "/# uplink added on /s/[[:space:]].*$//p" "${ban_allowlist}" 2>/dev/null); do
				old="${old}${ip} "
			done
			for ip in ${old}; do
				case " ${ban_uplink} " in
				*" ${ip} "*) ;;

				*)
					ban_uplink_del="${ban_uplink_del}${ip} "
					;;
				esac
			done
			for ip in ${ban_uplink}; do
				case " ${old} " in
				*" ${ip} "*) ;;

				*)
					ban_uplink_add="${ban_uplink_add}${ip} "
					;;
				esac
			done
			if [ -n "${ban_uplink_add}" ] || [ -n "${ban_uplink_del}" ]; then
				"${ban_sedcmd}" -i "/# uplink added on /d" "${ban_allowlist}"
				timestamp="$(date "+%Y-%m-%d %H:%M:%S")"
				for ip in ${ban_uplink}; do
					printf '%-45s%s\n' "${ip}" "# uplink added on ${timestamp}" >>"${ban_allowlist}"
				done
				for ip in ${ban_uplink_add}; do
					f_log "info" "add uplink '${ip}' to local allowlist"
				done
				for ip in ${ban_uplink_del}; do
					f_log "info" "remove uplink '${ip}' from local allowlist"
				done
			fi
		fi
	elif [ "${ban_autoallowlist}" = "1" ] && [ "${ban_autoallowuplink}" = "disable" ]; then
		if "${ban_grepcmd}" -q "# uplink added on " "${ban_allowlist}"; then
			"${ban_sedcmd}" -i "/# uplink added on /d" "${ban_allowlist}"
		fi
	fi

	f_log "debug" "f_getup   ::: auto-allow/auto-uplink: ${ban_autoallowlist}/${ban_autoallowuplink}, devices: ${ban_devup:-"-"}, uplink: ${ban_uplink:-"-"}, add/remove: ${ban_uplink_add:-"-"}/${ban_uplink_del:-"-"}"
}

# refresh the wan state in place, triggered by an interface event
# return 0 if handled, 1 to escalate to a full service run
#
f_refresh() {
	local dev ip addv4 addv6 delv4 delv6 set_list set_name

	# require an initialized nft namespace
	#
	"${ban_nftcmd}" list chain inet banIP pre-routing >/dev/null 2>&1 || return 1

	f_getup

	# escalate on new or renamed wan devices, the rulesets match on
	# ban_dev - a device that is merely gone means the interface is
	# currently down, that is handled by the uplink diff below
	#
	for dev in ${ban_devup}; do
		case " ${ban_dev} " in
		*" ${dev} "*) ;;

		*)
			return 1
			;;
		esac
	done
	[ -z "${ban_uplink_add}" ] && [ -z "${ban_uplink_del}" ] && return 0

	# update the allowlist Sets in a single atomic transaction,
	# a rejected batch escalates to a full run
	#
	for ip in ${ban_uplink_del}; do
		if [ "${ip##*:}" = "${ip}" ]; then
			delv4="${delv4}${ip}, "
		else
			delv6="${delv6}${ip}, "
		fi
	done
	for ip in ${ban_uplink_add}; do
		if [ "${ip##*:}" = "${ip}" ]; then
			addv4="${addv4}${ip}, "
		else
			addv6="${addv6}${ip}, "
		fi
	done
	set_list="allowlist"
	if [ "${ban_allowlistonly}" = "1" ] && [ "${ban_monitorallowed}" = "1" ]; then
		set_list="${set_list} allowlist.local"
	fi
	if ! {
		for set_name in ${set_list}; do
			[ -n "${delv4}" ] && printf 'delete element inet banIP %s.v4 { %s }\n' "${set_name}" "${delv4%, }"
			[ -n "${delv6}" ] && printf 'delete element inet banIP %s.v6 { %s }\n' "${set_name}" "${delv6%, }"
			[ -n "${addv4}" ] && printf 'add element inet banIP %s.v4 { %s }\n' "${set_name}" "${addv4%, }"
			[ -n "${addv6}" ] && printf 'add element inet banIP %s.v6 { %s }\n' "${set_name}" "${addv6%, }"
		done
	} | "${ban_nftcmd}" -f - >/dev/null 2>&1; then
		return 1
	fi

	# the log monitor caches the allowlist Sets, let it reload them
	#
	f_monrefresh

	f_log "debug" "f_refresh ::: devices: ${ban_devup}, uplink: ${ban_uplink}"
	return 0
}

# get feed information
#
f_getfeed() {
	local feedlist quiet="${1}"

	json_init
	if [ -s "${ban_customfeedfile}" ]; then
		if json_load_file "${ban_customfeedfile}" >/dev/null 2>&1; then
			json_get_keys feedlist
			if [ -n "${feedlist}" ]; then
				[ -z "${quiet}" ] && f_log "info" "banIP custom feed file loaded successfully"
				return
			fi
		fi
	fi
	if [ -s "${ban_feedfile}" ] && json_load_file "${ban_feedfile}" >/dev/null 2>&1; then
		[ -z "${quiet}" ] && f_log "info" "banIP default feed file loaded successfully"
		return
	else
		f_log "err" "can't load banIP feed file"
	fi
}

# get Set elements
#
f_getelements() {
	local file="${1}"

	[ -s "${file}" ] && printf '%s' "elements={ $("${ban_catcmd}" "${file}" 2>>"${ban_errorlog}") };"
}

# count the elements of a Set,
#
f_setcnt() {
	local set="${1}"

	"${ban_nftcmd}" list set inet banIP "${set}" 2>>"${ban_errorlog}" |
		"${ban_awkcmd}" '/elements = \{/{f=1;e++}f{n+=gsub(/,/,"")}f&&/\}/{f=0}END{printf "%d",n+e}'
}

# list the Set elements with packet hits
#
f_sethits() {
	local set="${1}"

	"${ban_nftcmd}" list set inet banIP "${set}" 2>>"${ban_errorlog}" |
		"${ban_awkcmd}" '
		function js(v, a) {
			if (index(v, "-")) { split(v, a, "-"); return "{ \"range\": [ \"" a[1] "\", \"" a[2] "\" ] }" }
			if (index(v, "/")) { split(v, a, "/"); return "{ \"prefix\": { \"addr\": \"" a[1] "\", \"len\": " a[2] " } }" }
			return "\"" v "\""
		}
		/elements = \{/ { f = 1; sub(/.*elements = \{/, "") }
		f {
			e = sub(/\}.*/, "")
			n = split($0, item, ",")
			for (i = 1; i <= n; i++) {
				m = split(item[i], w, " ")
				pk = 0
				for (j = 2; j < m; j++) if (w[j] == "packets") { pk = w[j + 1]; break }
				if (pk + 0 <= 0) continue
				if (w[2] == ".") val = "{ \"concat\": [ \"" w[1] "\", " js(w[3]) " ] }"
				else if (index(w[1], "-") || index(w[1], "/")) val = js(w[1])
				else val = w[1]
				print pk "\t" val
			}
			if (e) f = 0
		}'
}

# resolve the chain direction of a feed,
# an explicitly configured direction always wins over the feed default
#
f_direction() {
	local feed_name="${1}" feed_chain="${2}"

	if [ "${feed_chain}" = "none" ]; then
		printf '%s' "none"
		return 0
	fi
	case " ${ban_feedin} " in
	*" ${feed_name} "*)
		printf '%s' "inbound"
		return 0
		;;
	esac
	case " ${ban_feedout} " in
	*" ${feed_name} "*)
		printf '%s' "outbound"
		return 0
		;;
	esac
	case " ${ban_feedinout} " in
	*" ${feed_name} "*)
		printf '%s' "inbound outbound"
		return 0
		;;
	esac
	case "${feed_chain}" in
	"in")
		printf '%s' "inbound"
		;;
	"out")
		printf '%s' "outbound"
		;;
	"inout")
		printf '%s' "inbound outbound"
		;;
	*)
		printf '%s' "inbound"
		;;
	esac
}

# check whether an external feed is redundant in allowlist-only mode
#
f_skipfeed() {
	local direction allow_direction feed_direction="${1}"

	[ "${ban_allowlistonly}" != "1" ] && return 1
	allow_direction="$(f_direction "allowlist" "inout")"
	for direction in ${feed_direction}; do
		case " ${allow_direction} " in
		*" ${direction} "*) ;;

		*)
			return 1
			;;
		esac
	done
	return 0
}

# build a feed url from a template (country, asn, authkey)
#
f_feedurl() {
	local url="${1}" key="${2}" value="${3}"

	case "${url}" in
	*"{${key}}"*)
		printf '%s%s%s' "${url%%"{${key}}"*}" "${value}" "${url#*"{${key}}"}"
		;;
	*)
		case "${key}" in
		"country") printf '%s%s-aggregated.zone' "${url}" "${value}" ;;
		"asn") printf '%sAS%s' "${url}" "${value}" ;;
		*) printf '%s' "${url}" ;;
		esac
		;;
	esac
}

# remember hosts with network-level download failures (per run, shared between the parallel download jobs)
#
f_hoststat() {
	local action="${1}" host="${2#*://}" fetch_rc="${3}"

	host="${host%%/*}"
	case "${action}" in
	"check")
		if [ -s "${ban_tmpdir}/banIP.hostfail" ] && "${ban_grepcmd}" -qxF "${host}" "${ban_tmpdir}/banIP.hostfail" 2>/dev/null; then
			return 1
		fi
		return 0
		;;
	"fail")
		case "${ban_fetchcmd##*/}:${fetch_rc}" in
		"curl:6" | "curl:7" | "curl:28" | "wget:4" | "uclient-fetch:4")
			printf '%s\n' "${host}" >>"${ban_tmpdir}/banIP.hostfail"
			f_log "info" "host '${host}' is not reachable, skip further downloads from this host"
			return 1
			;;
		esac
		return 0
		;;
	esac
}

# handle etag http header
#
f_etag() {
	local http_head http_code etag_id etag_cnt etag_match result out_rc="4" feed="${1}" feed_url="${2}" feed_suffix="${3}" feed_cnt="${4:-"1"}"

	if [ -n "${ban_etagparm}" ] && f_hoststat "check" "${feed_url}"; then

		# ensure etag file exists
		#
		[ ! -f "${ban_backupdir}/banIP.etag" ] && : >"${ban_backupdir}/banIP.etag"

		# fetch http headers and extract http code and etag/last-modified header
		#
		http_head="$("${ban_fetchcmd}" ${ban_etagparm} "${feed_url}" 2>&1)"
		http_code="$(printf '%s' "${http_head}" | "${ban_awkcmd}" 'tolower($0)~/^[[:space:]]*http\/[0123\.]+ /{sub(/\r$/,"");code=$2} END{printf "%s",code}')"
		etag_id="$(printf '%s' "${http_head}" | "${ban_awkcmd}" 'tolower($0)~/^[[:space:]]*etag: /{gsub(/[\r"]/,"");id=$2} END{printf "%s",id}')"

		# if etag header is not present, try to use last-modified header as fallback for change detection
		#
		if [ -z "${etag_id}" ]; then
			etag_id="$(printf '%s' "${http_head}" | "${ban_awkcmd}" 'tolower($0)~/^[[:space:]]*last-modified: /{gsub(/[Ll]ast-[Mm]odified:|[[:space:]]|,|:/,"");lm=$1} END{printf "%s",lm}')"
		fi

		# a missing country/asn item (404) gets a placeholder id, so that it doesn't invalidate the whole combined feed on every reload
		#
		if [ -z "${etag_id}" ] && [ "${http_code}" = "404" ] && [ -n "${feed_suffix}" ]; then
			etag_id="404"
		fi

		# acquire exclusive lock on etag file to serialize concurrent read-modify-write from parallel feeds
		#
		exec 9>"${ban_etaglock}"
		"${ban_flockcmd}" -x 9

		# compare http code and etag id with stored values, update etag file and return code accordingly
		#
		result="$("${ban_awkcmd}" -v f="${feed}" -v s="${feed_suffix}" -v e="${etag_id}" '
			BEGIN { p = f " " s "\t"; pl = length(p); m = 1 }
			$1 == f { n++ }
			index($0, p) == 1 {
				rest = substr($0, pl + 1)
				if (rest == e) m = 0
			}
			END { print n+0, m }' "${ban_backupdir}/banIP.etag")"
		etag_cnt="${result% *}"
		etag_match="${result#* }"

		if { [ "${http_code}" = "200" ] || [ "${etag_id}" = "404" ]; } && [ "${etag_cnt}" = "${feed_cnt}" ] && [ -n "${etag_id}" ] && [ "${etag_match}" = "0" ]; then
			out_rc="0"
		elif [ -n "${etag_id}" ]; then

			# if feed count is less than etag count, it means the feed source has been removed or disabled, so remove all entries for this feed,
			# otherwise only remove the entry with the matching feed suffix (feed url) to allow multiple sources for the same feed
			#
			if [ "${feed_cnt}" -lt "${etag_cnt}" ]; then
				"${ban_awkcmd}" -v f="${feed}" '$1 != f' \
					"${ban_backupdir}/banIP.etag" >"${ban_backupdir}/banIP.etag.new"
			else
				"${ban_awkcmd}" -v f="${feed}" -v s="${feed_suffix}" '
					BEGIN { p = f " " s "\t" }
					index($0, p) != 1' "${ban_backupdir}/banIP.etag" >"${ban_backupdir}/banIP.etag.new"
			fi
			"${ban_mvcmd}" -f "${ban_backupdir}/banIP.etag.new" "${ban_backupdir}/banIP.etag"
			printf '%s\t%s\n' "${feed} ${feed_suffix}" "${etag_id}" >>"${ban_backupdir}/banIP.etag"
			out_rc="2"
		fi

		# release lock
		#
		exec 9>&-
	fi

	f_log "debug" "f_etag    ::: feed: ${feed}, suffix: ${feed_suffix:-"-"}, http_code: ${http_code:-"-"}, feed/etag: ${feed_cnt}/${etag_cnt:-"0"}, rc: ${out_rc}"
	return "${out_rc}"
}

# remove the stored etag ids after a failed download, so that the next reload tries again,
# the placeholder ids of missing country/asn items (404) are kept
#
f_etagdrop() {
	local feed="${1}" feed_suffix="${2}"

	if [ -n "${ban_etagparm}" ] && [ -s "${ban_backupdir}/banIP.etag" ]; then
		{
			"${ban_flockcmd}" -x 9
			"${ban_awkcmd}" -v f="${feed}" -v s="${feed_suffix}" '$1 != f || $NF == "404" || (s != "" && $2 != s)' \
				"${ban_backupdir}/banIP.etag" >"${ban_backupdir}/banIP.etag.new"
			"${ban_mvcmd}" -f "${ban_backupdir}/banIP.etag.new" "${ban_backupdir}/banIP.etag"
		} 9>"${ban_etaglock}"
	fi
}

# load file in nftset
#
f_nftload() {
	local cnt="1" max_cnt="${ban_nftretry:-"3"}" load_rc="4" nft_err file="${1}" errmsg="${2}"

	while [ "${load_rc}" != "0" ]; do
		nft_err="$("${ban_nftcmd}" -f "${file}" 2>&1 >/dev/null)"
		load_rc="${?}"
		if [ "${load_rc}" = "0" ]; then
			break
		fi

		# a syntax or element error can't be solved by a retry
		#
		case "${nft_err}" in
		*"syntax error"* | *"Could not resolve"*)
			cnt="${max_cnt}"
			;;
		esac
		if [ "${cnt}" -ge "${max_cnt}" ]; then
			[ ! -d "${ban_errordir}" ] && f_mkdir "${ban_errordir}"
			"${ban_catcmd}" "${file}" 2>>"${ban_errorlog}" >"${ban_errordir}/err.${file##*/}"
			f_log "info" "${errmsg} (${nft_err%%[[:cntrl:]]*})"
			break
		fi
		cnt="$((cnt + 1))"
	done

	f_log "debug" "f_nftload ::: file: ${file##*/}, load_rc: ${load_rc}, cnt/max_cnt: ${cnt}/${max_cnt}"
	return "${load_rc}"
}

# build initial nft file with base table, chains and rules
#
f_nftinit() {
	local wan_dev vlan_allow vlan_block log_ct log_icmp log_syn log_udp log_tcp nft_cnt flag tmp_proto tmp_port allow_dport feed_rc="0" file="${1}"

	# format wan devices, allowed and blocked vlans as nft sets
	#
	wan_dev="$(printf '%s' "${ban_dev}" | "${ban_sedcmd}" 's/^/\"/;s/$/\"/;s/ /\", \"/g')"
	[ -n "${ban_vlanallow}" ] && vlan_allow="$(printf '%s' "${ban_vlanallow%%?}" | "${ban_sedcmd}" 's/^/\"/;s/$/\"/;s/ /\", \"/g')"
	[ -n "${ban_vlanblock}" ] && vlan_block="$(printf '%s' "${ban_vlanblock%%?}" | "${ban_sedcmd}" 's/^/\"/;s/$/\"/;s/ /\", \"/g')"

	# set nft counter flag
	#
	if [ "${ban_nftcount}" = "1" ]; then
		nft_cnt="counter"
	fi

	# format allowed protocols and ports
	#
	for flag in ${ban_allowflag}; do
		case "${flag}" in
		"tcp" | "udp")
			if [ -z "${tmp_proto}" ]; then
				tmp_proto="${flag}"
			else
				case ", ${tmp_proto}, " in
				*", ${flag}, "*) ;;

				*)
					tmp_proto="${tmp_proto}, ${flag}"
					;;
				esac
			fi
			;;
		"${flag//[![:digit:]-]/}")
			if [ -z "${tmp_port}" ]; then
				tmp_port="${flag}"
			else
				case ", ${tmp_port}, " in
				*", ${flag}, "*) ;;

				*)
					tmp_port="${tmp_port}, ${flag}"
					;;
				esac
			fi
			;;
		esac
	done
	if [ -n "${tmp_proto}" ] && [ -n "${tmp_port}" ]; then
		allow_dport="meta l4proto { ${tmp_proto} } th dport { ${tmp_port} }"
	fi

	# build log rules for pre-routing chains if enabled, with dynamic log level and prefix
	#
	if [ "${ban_logprerouting}" = "1" ]; then
		if [ "${ban_logratelimit}" = "0" ]; then
			log_icmp="log level ${ban_nftloglevel} prefix \"banIP/pre-icmp/drop: \""
			log_syn="log level ${ban_nftloglevel} prefix \"banIP/pre-syn/drop: \""
			log_udp="log level ${ban_nftloglevel} prefix \"banIP/pre-udp/drop: \""
			log_tcp="log level ${ban_nftloglevel} prefix \"banIP/pre-tcp/drop: \""
			log_ct="log level ${ban_nftloglevel} prefix \"banIP/pre-ct/drop: \""
		else
			log_icmp="limit name \"loglimit\" log level ${ban_nftloglevel} prefix \"banIP/pre-icmp/drop: \""
			log_syn="limit name \"loglimit\" log level ${ban_nftloglevel} prefix \"banIP/pre-syn/drop: \""
			log_udp="limit name \"loglimit\" log level ${ban_nftloglevel} prefix \"banIP/pre-udp/drop: \""
			log_tcp="limit name \"loglimit\" log level ${ban_nftloglevel} prefix \"banIP/pre-tcp/drop: \""
			log_ct="limit name \"loglimit\" log level ${ban_nftloglevel} prefix \"banIP/pre-ct/drop: \""
		fi
	fi

	{
		# nft header, optional table cleanup, base table, chains, counters and default rules
		#
		printf '%s\n' "#!${ban_nftcmd} -f" ""
		"${ban_nftcmd}" -t list table inet banIP >/dev/null 2>&1 && printf '%s\n' "delete table inet banIP"
		printf '%s\n' "add table inet banIP"
		[ "${ban_logratelimit}" != "0" ] && printf '%s\n' "add limit inet banIP loglimit { rate ${ban_logratelimit}/second burst ${ban_logburstlimit} packets }"
		printf '%s\n' \
			"add chain inet banIP pre-routing { type filter hook prerouting priority -175; policy accept; }" \
			"add chain inet banIP wan-input { type filter hook input priority ${ban_nftpriority}; policy accept; }" \
			"add chain inet banIP wan-forward { type filter hook forward priority ${ban_nftpriority}; policy accept; }" \
			"add chain inet banIP lan-forward { type filter hook forward priority ${ban_nftpriority}; policy accept; }" \
			"add chain inet banIP _inbound" \
			"add chain inet banIP _outbound" \
			"add chain inet banIP _reject" \
			"add counter inet banIP cnt_icmpflood" \
			"add counter inet banIP cnt_udpflood" \
			"add counter inet banIP cnt_synflood" \
			"add counter inet banIP cnt_tcpinvalid" \
			"add counter inet banIP cnt_ctinvalid" \
			"add counter inet banIP cnt_bcp38" \
			"add rule inet banIP _reject iifname != { ${wan_dev} } meta l4proto tcp reject with tcp reset" \
			"add rule inet banIP _reject reject with icmpx host-unreachable" \
			"add rule inet banIP pre-routing iifname != { ${wan_dev} } ${nft_cnt} accept"

		# ct state invalid
		#
		[ "${ban_logprerouting}" = "1" ] &&
			printf '%s\n' "add rule inet banIP pre-routing ct state invalid ${log_ct}"
		printf '%s\n' "add rule inet banIP pre-routing ct state invalid counter name cnt_ctinvalid drop"

		# ICMP Flood
		#
		if [ "${ban_icmplimit}" -gt "0" ]; then
			[ "${ban_logprerouting}" = "1" ] &&
				printf '%s\n' "add rule inet banIP pre-routing meta nfproto . meta l4proto { ipv4 . icmp , ipv6 . icmpv6 } limit rate over ${ban_icmplimit}/second burst ${ban_icmpburstlimit} packets ${log_icmp}"
			printf '%s\n' "add rule inet banIP pre-routing meta nfproto . meta l4proto { ipv4 . icmp , ipv6 . icmpv6 } limit rate over ${ban_icmplimit}/second burst ${ban_icmpburstlimit} packets counter name cnt_icmpflood drop"
		fi

		# UDP Flood
		#
		if [ "${ban_udplimit}" -gt "0" ]; then
			[ "${ban_logprerouting}" = "1" ] &&
				printf '%s\n' "add rule inet banIP pre-routing meta l4proto udp ct state new limit rate over ${ban_udplimit}/second burst ${ban_udpburstlimit} packets ${log_udp}"
			printf '%s\n' "add rule inet banIP pre-routing meta l4proto udp ct state new limit rate over ${ban_udplimit}/second burst ${ban_udpburstlimit} packets counter name cnt_udpflood drop"
		fi

		# SYN Flood
		#
		if [ "${ban_synlimit}" -gt "0" ]; then
			[ "${ban_logprerouting}" = "1" ] &&
				printf '%s\n' "add rule inet banIP pre-routing tcp flags & (fin|syn|rst|ack) == syn limit rate over ${ban_synlimit}/second burst ${ban_synburstlimit} packets ${log_syn}"
			printf '%s\n' "add rule inet banIP pre-routing tcp flags & (fin|syn|rst|ack) == syn limit rate over ${ban_synlimit}/second burst ${ban_synburstlimit} packets counter name cnt_synflood drop"
		fi

		# TCP Invalid
		#
		if [ "${ban_logprerouting}" = "1" ]; then
			printf '%s\n' \
				"add rule inet banIP pre-routing tcp flags & (fin|syn) == (fin|syn) ${log_tcp}" \
				"add rule inet banIP pre-routing tcp flags & (syn|rst) == (syn|rst) ${log_tcp}" \
				"add rule inet banIP pre-routing tcp flags & (fin|syn|rst|psh|ack|urg) < (fin) ${log_tcp}" \
				"add rule inet banIP pre-routing tcp flags & (fin|syn|rst|psh|ack|urg) == (fin|psh|urg) ${log_tcp}"
		fi
		printf '%s\n' \
			"add rule inet banIP pre-routing tcp flags & (fin|syn) == (fin|syn) counter name cnt_tcpinvalid drop" \
			"add rule inet banIP pre-routing tcp flags & (syn|rst) == (syn|rst) counter name cnt_tcpinvalid drop" \
			"add rule inet banIP pre-routing tcp flags & (fin|syn|rst|psh|ack|urg) < (fin) counter name cnt_tcpinvalid drop" \
			"add rule inet banIP pre-routing tcp flags & (fin|syn|rst|psh|ack|urg) == (fin|psh|urg) counter name cnt_tcpinvalid drop"

		# default wan-input rules
		#
		printf '%s\n' \
			"add rule inet banIP wan-input ct state established,related ${nft_cnt} accept" \
			"add rule inet banIP wan-input iifname != { ${wan_dev} } ${nft_cnt} accept" \
			"add rule inet banIP wan-input meta nfproto ipv4 udp sport 67-68 udp dport 67-68 ${nft_cnt} accept" \
			"add rule inet banIP wan-input meta nfproto ipv6 udp sport 547 udp dport 546 ${nft_cnt} accept" \
			"add rule inet banIP wan-input meta nfproto ipv6 icmpv6 type { nd-neighbor-solicit, nd-neighbor-advert, nd-router-advert } ip6 hoplimit 255 ${nft_cnt} accept"
		[ -n "${allow_dport}" ] &&
			printf '%s\n' "add rule inet banIP wan-input ${allow_dport} ${nft_cnt} accept"
		[ "${ban_bcp38}" = "1" ] &&
			printf '%s\n' "add rule inet banIP wan-input fib saddr . iif oif missing counter name cnt_bcp38 drop"
		if [ "${ban_loginbound}" = "1" ]; then
			printf '%s\n' "add rule inet banIP wan-input meta mark set 1 ${nft_cnt} jump _inbound"
		else
			printf '%s\n' "add rule inet banIP wan-input ${nft_cnt} jump _inbound"
		fi

		# default wan-forward rules
		#
		printf '%s\n' \
			"add rule inet banIP wan-forward iifname != { ${wan_dev} } ${nft_cnt} accept" \
			"add rule inet banIP wan-forward ct state established,related ${nft_cnt} accept"
		[ -n "${allow_dport}" ] &&
			printf '%s\n' "add rule inet banIP wan-forward ${allow_dport} ${nft_cnt} accept"
		[ "${ban_bcp38}" = "1" ] &&
			printf '%s\n' "add rule inet banIP wan-forward fib saddr . iif oif missing counter name cnt_bcp38 drop"
		if [ "${ban_loginbound}" = "1" ]; then
			printf '%s\n' "add rule inet banIP wan-forward meta mark set 2 ${nft_cnt} jump _inbound"
		else
			printf '%s\n' "add rule inet banIP wan-forward ${nft_cnt} jump _inbound"
		fi

		# default lan-forward rules
		#
		printf '%s\n' \
			"add rule inet banIP lan-forward ct state established,related ${nft_cnt} accept" \
			"add rule inet banIP lan-forward oifname != { ${wan_dev} } ${nft_cnt} accept"
		[ -n "${vlan_allow}" ] &&
			printf '%s\n' "add rule inet banIP lan-forward iifname { ${vlan_allow} } ${nft_cnt} accept"
		[ -n "${vlan_block}" ] &&
			printf '%s\n' "add rule inet banIP lan-forward iifname { ${vlan_block} } ${nft_cnt} goto _reject"
		[ "${ban_bcp38}" = "1" ] &&
			printf '%s\n' "add rule inet banIP lan-forward fib saddr . iif oif missing counter name cnt_bcp38 drop"
		printf '%s\n' "add rule inet banIP lan-forward ${nft_cnt} jump _outbound"
	} >"${file}"

	# load initial banIP table/rules to nftset
	#
	f_nftload "${file}" "can't initialize banIP nftables namespace"
	feed_rc="${?}"
	[ "${feed_rc}" = "0" ] && f_log "info" "initialize banIP nftables namespace"

	f_log "debug" "f_nftinit ::: wan_dev: ${wan_dev}, vlan_allow: ${vlan_allow:-"-"}, vlan_block: ${vlan_block:-"-"}, allowed_dports: ${allow_dport:-"-"}, priority: ${ban_nftpriority}, policy: ${ban_nftpolicy}, icmp_limit: ${ban_icmplimit}/${ban_icmpburstlimit}, syn_limit: ${ban_synlimit}/${ban_synburstlimit}, udp_limit: ${ban_udplimit}/${ban_udpburstlimit}, loglevel: ${ban_nftloglevel}, rc: ${feed_rc:-"-"}"
	: >"${file}"
	return "${feed_rc}"
}

# handle downloads
#
f_down() {
	local log_inbound log_outbound start_ts end_ts tmp_raw tmp_load tmp_file split_file chain_json handles handle etag_rc etag_cnt nft_cnt nft_setcnt tmp_allow feed_name
	local expr cnt_set cnt_dl restore_rc remote_rc allow_url allow_err allow_miss feed_direction feed_policy feed_rc feed_comp feed_target feed_dport chain flag tmp_flush tmp_nft dedup_key dedup_file
	local tmp_split tmp_proto tmp_port asn country url fetch_rc feed="${1}" feed_ipv="${2}" feed_url="${3}" feed_rule="${4}" feed_chain="${5}" feed_flag="${6}"

	# get feed start timestamp and prepare temporary file names based on feed name and type
	#
	read -r start_ts _ <"/proc/uptime"
	start_ts="${start_ts%%.*}"
	feed="${feed}.v${feed_ipv}"
	tmp_load="${ban_tmpfile}.${feed}.load"
	tmp_raw="${ban_tmpfile}.${feed}.raw"
	tmp_split="${ban_tmpfile}.${feed}.split"
	tmp_file="${ban_tmpfile}.${feed}.file"
	tmp_flush="${ban_tmpfile}.${feed}.flush"
	tmp_nft="${ban_tmpfile}.${feed}.nft"
	tmp_allow="${ban_tmpfile}.${feed%.*}"

	# set log target
	#
	if [ "${ban_logratelimit}" = "0" ]; then
		[ "${ban_loginbound}" = "1" ] && log_inbound="log level ${ban_nftloglevel} prefix \"banIP/inbound/${ban_blockpolicy}/${feed}: \""
		[ "${ban_logoutbound}" = "1" ] && log_outbound="log level ${ban_nftloglevel} prefix \"banIP/outbound/reject/${feed}: \""
	else
		[ "${ban_loginbound}" = "1" ] && log_inbound="limit name \"loglimit\" log level ${ban_nftloglevel} prefix \"banIP/inbound/${ban_blockpolicy}/${feed}: \""
		[ "${ban_logoutbound}" = "1" ] && log_outbound="limit name \"loglimit\" log level ${ban_nftloglevel} prefix \"banIP/outbound/reject/${feed}: \""
	fi

	# set feed target
	#
	if [ "${ban_blockpolicy}" = "reject" ]; then
		feed_target="goto _reject"
	else
		feed_target="drop"
	fi

	# set nft counter flags
	#
	nft_cnt="counter"
	if [ "${ban_nftcount}" = "1" ]; then
		nft_setcnt="; counter"
	fi

	# set feed direction
	#
	feed_name="${feed%%.*}"
	feed_direction="$(f_direction "${feed_name}" "${feed_chain}")"
	case "${feed_direction}" in
	"inbound")
		feed_policy="in"
		;;
	"outbound")
		feed_policy="out"
		;;
	"inbound outbound")
		feed_policy="inout"
		;;
	*)
		feed_policy="${feed_direction}"
		;;
	esac

	# skip external feeds which are already covered by the allowlist in allowlist-only mode
	#
	case "${feed_name}" in
	"allowlist" | "blocklist") ;;

	*)
		if f_skipfeed "${feed_direction}"; then
			f_log "info" "skip feed '${feed}' in allowlistonly mode"
			return 0
		fi
		;;
	esac

	# prepare feed flags
	#
	for flag in ${feed_flag}; do
		case "${flag}" in
		"gz")
			feed_comp="${flag}"
			;;
		"tcp" | "udp")
			if [ -z "${tmp_proto}" ]; then
				tmp_proto="${flag}"
			else
				case ", ${tmp_proto}, " in
				*", ${flag}, "*) ;;

				*)
					tmp_proto="${tmp_proto}, ${flag}"
					;;
				esac
			fi
			;;
		"${flag//[![:digit:]-]/}")
			if [ -z "${tmp_port}" ]; then
				tmp_port="${flag}"
			else
				case ", ${tmp_port}, " in
				*", ${flag}, "*) ;;

				*)
					tmp_port="${tmp_port}, ${flag}"
					;;
				esac
			fi
			;;
		esac
	done

	case " ${ban_feedreset} " in
	*" ${feed%%.*} "*) ;;

	*)
		if [ -n "${tmp_proto}" ] && [ -n "${tmp_port}" ]; then
			feed_dport="meta l4proto { ${tmp_proto} } th dport { ${tmp_port} }"
		fi
		;;
	esac

	# chain/rule maintenance
	#
	# set and chain listings instead of set/table listings, the latter fetch all Set elements
	#
	if [ "${ban_action}" = "reload" ] && [ -n "$("${ban_nftcmd}" -tj list sets inet 2>/dev/null |
		"${ban_jsoncmd}" -q -e "@.nftables[@.set.table=\"banIP\" && @.set.name=\"${feed}\"].set.name")" ]; then
		{
			for chain in _inbound _outbound; do
				chain_json="$("${ban_nftcmd}" -tja list chain inet banIP "${chain}" 2>>"${ban_errorlog}")"
				for expr in 0 1 2; do
					handles="$(printf '%s\n' "${chain_json}" | "${ban_jsoncmd}" -q -e "@.nftables[@.rule.chain=\"${chain}\"][@.expr[${expr}].match.right=\"@${feed}\"].handle" | "${ban_xargscmd}")"
					for handle in ${handles}; do
						printf '%s\n' "delete rule inet banIP ${chain} handle ${handle}"
					done
				done
			done
			printf '%s\n' "flush set inet banIP ${feed}"
			printf '%s\n\n' "delete set inet banIP ${feed}"
		} >"${tmp_flush}"
	fi

	# restore local backups, the remote allowlist part is handled separately below
	#
	if [ "${feed%%.*}" != "blocklist" ] && [ "${feed%%.*}" != "allowlist" ]; then
		if [ -n "${ban_etagparm}" ] && [ "${ban_action}" = "reload" ] && [ "${feed_url}" != "local" ]; then
			etag_rc="0"
			case "${feed%%.*}" in
			"country")
				if [ "${ban_countrysplit}" = "1" ]; then
					country="${feed%.*}"
					country="${country#*.}"
					f_etag "${feed}" "$(f_feedurl "${feed_url}" "country" "${country}")" ".${country}"
					etag_rc="${?}"
				else
					etag_rc="0"
					etag_cnt="$(printf '%s' "${ban_country}" | "${ban_wccmd}" -w)"
					for country in ${ban_country}; do
						if ! f_etag "${feed}" "$(f_feedurl "${feed_url}" "country" "${country}")" ".${country}" "${etag_cnt}"; then
							etag_rc="$((etag_rc + 1))"
						fi
					done
				fi
				;;
			"asn")
				if [ "${ban_asnsplit}" = "1" ]; then
					asn="${feed%.*}"
					asn="${asn#*.}"
					f_etag "${feed}" "$(f_feedurl "${feed_url}" "asn" "${asn}")" ".${asn}"
					etag_rc="${?}"
				else
					etag_rc="0"
					etag_cnt="$(printf '%s' "${ban_asn}" | "${ban_wccmd}" -w)"
					for asn in ${ban_asn}; do
						if ! f_etag "${feed}" "$(f_feedurl "${feed_url}" "asn" "${asn}")" ".${asn}" "${etag_cnt}"; then
							etag_rc="$((etag_rc + 1))"
						fi
					done
				fi
				;;
			*)
				f_etag "${feed}" "${feed_url}"
				etag_rc="${?}"
				;;
			esac
		fi
		if [ "${etag_rc}" = "0" ] || [ "${ban_action}" != "reload" ] || [ "${feed_url}" = "local" ]; then
			f_restore "${feed}" "${feed_url}" "${tmp_load}" "${etag_rc}"
			restore_rc="${?}"
			feed_rc="${restore_rc}"
		fi
	fi

	# prepare the monitor-only allowlist, local entries only
	#
	if [ "${feed%.*}" = "allowlist.local" ] && [ ! -f "${tmp_allow}" ]; then
		"${ban_catcmd}" "${ban_allowlist}" 2>>"${ban_errorlog}" >"${tmp_allow}"
		feed_rc="${?}"
	fi

	# prepare local/remote allowlist
	# the local allowlist is always read as is, only the remote part is backed up and restored
	#
	if [ "${feed%.*}" = "allowlist" ] && [ ! -f "${tmp_allow}" ]; then
		"${ban_awkcmd}" '1' "${ban_allowlist}" 2>>"${ban_errorlog}" >"${tmp_allow}"
		feed_rc="${?}"
		"${ban_rmcmd}" -f "${ban_backupdir}/banIP.allowlist.gz"
		if [ -n "${ban_allowurl}" ]; then
			if [ "${ban_action}" = "reload" ] || ! f_restore "allowlist.remote" "-" "${tmp_allow}.remote"; then
				remote_rc="0"
				allow_miss=""
				: >"${tmp_allow}.remote"
				for allow_url in ${ban_allowurl}; do
					if allow_err="$("${ban_fetchcmd}" ${ban_fetchparm} "${tmp_load}" "${allow_url}" 2>&1)"; then
						if f_chkhtml "${tmp_load}"; then
							f_log "info" "download for remote allowlist '${allow_url}' returned an html page"
							remote_rc="4"
						elif [ -s "${tmp_load}" ]; then
							"${ban_awkcmd}" '1' "${tmp_load}" 2>>"${ban_errorlog}" >>"${tmp_allow}.remote"
						fi
						continue
					fi
					[ -n "${allow_err}" ] && printf '%s\n' "${allow_err}" >>"${ban_errorlog}"

					# skip only a missing list (404), any other error invalidates the whole remote part,
					# the exit codes don't include the http status, therefore check the messages of curl, wget and uclient-fetch
					#
					case "${allow_err}" in
					*"error: 404"* | *"ERROR 404"* | *"HTTP error 404"*)
						f_log "info" "remote allowlist '${allow_url}' not found, skip this list"
						allow_miss="1"
						;;
					*)
						f_log "info" "download for remote allowlist '${allow_url}' failed"
						remote_rc="4"
						break
						;;
					esac
				done

				# keep the last backup if nothing is left
				#
				[ -n "${allow_miss}" ] && [ ! -s "${tmp_allow}.remote" ] && remote_rc="4"
				if [ "${remote_rc}" = "0" ]; then
					f_backup "allowlist.remote" "${tmp_allow}.remote" ||
						"${ban_rmcmd}" -f "${ban_backupdir}/banIP.allowlist.remote.gz"
				else
					f_restore "allowlist.remote" "-" "${tmp_allow}.remote" "${remote_rc}"
				fi
			fi
			"${ban_catcmd}" "${tmp_allow}.remote" 2>>"${ban_errorlog}" >>"${tmp_allow}"
			"${ban_rmcmd}" -f "${tmp_allow}.remote" "${tmp_load}"
		else
			"${ban_rmcmd}" -f "${ban_backupdir}/banIP.allowlist.remote.gz"
		fi
	fi

	# handle local feeds,
	# the allowlist accept rules are inserted at the top of the chain to keep their precedence during and after a reload
	#
	if [ "${feed%%.*}" = "allowlist" ]; then
		{
			printf '%s\n\n' "#!${ban_nftcmd} -f"
			[ -s "${tmp_flush}" ] && "${ban_catcmd}" "${tmp_flush}"
			case "${feed_ipv}" in
			"4MAC")
				f_chkmac "4" "${tmp_allow}" >"${tmp_file}"
				printf '%s\n' "add set inet banIP ${feed} { type ether_addr . ipv4_addr; flags interval; auto-merge; policy ${ban_nftpolicy}${nft_setcnt}; $(f_getelements "${tmp_file}") }"
				[ -z "${feed_direction##*outbound*}" ] && printf '%s\n' "insert rule inet banIP _outbound ether saddr . ip saddr @${feed} ${nft_cnt} accept"
				;;
			"6MAC")
				f_chkmac "6" "${tmp_allow}" >"${tmp_file}"
				printf '%s\n' "add set inet banIP ${feed} { type ether_addr . ipv6_addr; flags interval; auto-merge; policy ${ban_nftpolicy}${nft_setcnt}; $(f_getelements "${tmp_file}") }"
				[ -z "${feed_direction##*outbound*}" ] && printf '%s\n' "insert rule inet banIP _outbound ether saddr . ip6 saddr @${feed} ${nft_cnt} accept"
				;;
			"4")
				f_chkip ${feed_ipv} local 1 <"${tmp_allow}" >"${tmp_file}"
				printf '%s\n' "add set inet banIP ${feed} { type ipv4_addr; flags interval; auto-merge; policy ${ban_nftpolicy}${nft_setcnt}; $(f_getelements "${tmp_file}") }"
				if [ -z "${feed_direction##*inbound*}" ]; then
					if [ "${ban_allowlistonly}" = "1" ]; then
						if [ "${ban_loginbound}" = "1" ]; then
							printf '%s\n' "add rule inet banIP _inbound ip saddr != @${feed} ${log_inbound}"
						fi
						printf '%s\n' "add rule inet banIP _inbound ip saddr != @${feed} ${nft_cnt} ${feed_target}"
					else
						printf '%s\n' "insert rule inet banIP _inbound ip saddr @${feed} ${nft_cnt} accept"
					fi
				fi
				if [ -z "${feed_direction##*outbound*}" ]; then
					if [ "${ban_allowlistonly}" = "1" ]; then
						if [ "${ban_logoutbound}" = "1" ]; then
							printf '%s\n' "add rule inet banIP _outbound ip daddr != @${feed} ${log_outbound}"
						fi
						printf '%s\n' "add rule inet banIP _outbound ip daddr != @${feed} ${nft_cnt} goto _reject"
					else
						printf '%s\n' "insert rule inet banIP _outbound ip daddr @${feed} ${nft_cnt} accept"
					fi
				fi
				;;
			"6")
				f_chkip ${feed_ipv} local 1 <"${tmp_allow}" >"${tmp_file}"
				printf '%s\n' "add set inet banIP ${feed} { type ipv6_addr; flags interval; auto-merge; policy ${ban_nftpolicy}${nft_setcnt}; $(f_getelements "${tmp_file}") }"
				if [ -z "${feed_direction##*inbound*}" ]; then
					if [ "${ban_allowlistonly}" = "1" ]; then
						if [ "${ban_loginbound}" = "1" ]; then
							printf '%s\n' "add rule inet banIP _inbound ip6 saddr != @${feed} ${log_inbound}"
						fi
						printf '%s\n' "add rule inet banIP _inbound ip6 saddr != @${feed} ${nft_cnt} ${feed_target}"
					else
						printf '%s\n' "insert rule inet banIP _inbound ip6 saddr @${feed} ${nft_cnt} accept"
					fi
				fi
				if [ -z "${feed_direction##*outbound*}" ]; then
					if [ "${ban_allowlistonly}" = "1" ]; then
						if [ "${ban_logoutbound}" = "1" ]; then
							printf '%s\n' "add rule inet banIP _outbound ip6 daddr != @${feed} ${log_outbound}"
						fi
						printf '%s\n' "add rule inet banIP _outbound ip6 daddr != @${feed} ${nft_cnt} goto _reject"
					else
						printf '%s\n' "insert rule inet banIP _outbound ip6 daddr @${feed} ${nft_cnt} accept"
					fi
				fi
				;;
			esac
		} >"${tmp_nft}"
		: >"${tmp_flush}" >"${tmp_raw}" >"${tmp_file}"
		feed_rc="0"
	elif [ "${feed%%.*}" = "blocklist" ]; then
		{
			printf '%s\n\n' "#!${ban_nftcmd} -f"
			[ -s "${tmp_flush}" ] && "${ban_catcmd}" "${tmp_flush}"
			case "${feed_ipv}" in
			"4MAC")
				f_chkmac "4" "${ban_blocklist}" >"${tmp_file}"
				printf '%s\n' "add set inet banIP ${feed} { type ether_addr . ipv4_addr; flags interval; auto-merge; policy ${ban_nftpolicy}${nft_setcnt}; $(f_getelements "${tmp_file}") }"
				if [ -z "${feed_direction##*outbound*}" ]; then
					if [ "${ban_logoutbound}" = "1" ]; then
						printf '%s\n' "add rule inet banIP _outbound ether saddr . ip saddr @${feed} ${log_outbound}"
					fi
					printf '%s\n' "add rule inet banIP _outbound ether saddr . ip saddr @${feed} ${nft_cnt} goto _reject"
				fi
				;;
			"6MAC")
				f_chkmac "6" "${ban_blocklist}" >"${tmp_file}"
				printf '%s\n' "add set inet banIP ${feed} { type ether_addr . ipv6_addr; flags interval; auto-merge; policy ${ban_nftpolicy}${nft_setcnt}; $(f_getelements "${tmp_file}") }"
				if [ -z "${feed_direction##*outbound*}" ]; then
					if [ "${ban_logoutbound}" = "1" ]; then
						printf '%s\n' "add rule inet banIP _outbound ether saddr . ip6 saddr @${feed} ${log_outbound}"
					fi
					printf '%s\n' "add rule inet banIP _outbound ether saddr . ip6 saddr @${feed} ${nft_cnt} goto _reject"
				fi
				;;
			"4")
				f_chkip ${feed_ipv} local 1 <"${ban_blocklist}" >"${tmp_file}"
				printf '%s\n' "add set inet banIP ${feed} { type ipv4_addr; flags interval, timeout; auto-merge; policy ${ban_nftpolicy}${nft_setcnt}; $(f_getelements "${tmp_file}") }"
				if [ -z "${feed_direction##*inbound*}" ]; then
					if [ "${ban_loginbound}" = "1" ]; then
						printf '%s\n' "add rule inet banIP _inbound ip saddr @${feed} ${log_inbound}"
					fi
					printf '%s\n' "add rule inet banIP _inbound ip saddr @${feed} ${nft_cnt} ${feed_target}"
				fi
				if [ -z "${feed_direction##*outbound*}" ]; then
					if [ "${ban_logoutbound}" = "1" ]; then
						printf '%s\n' "add rule inet banIP _outbound ip daddr @${feed} ${log_outbound}"
					fi
					printf '%s\n' "add rule inet banIP _outbound ip daddr @${feed} ${nft_cnt} goto _reject"
				fi
				;;
			"6")
				f_chkip ${feed_ipv} local 1 <"${ban_blocklist}" >"${tmp_file}"
				printf '%s\n' "add set inet banIP ${feed} { type ipv6_addr; flags interval, timeout; auto-merge; policy ${ban_nftpolicy}${nft_setcnt}; $(f_getelements "${tmp_file}") }"
				if [ -z "${feed_direction##*inbound*}" ]; then
					if [ "${ban_loginbound}" = "1" ]; then
						printf '%s\n' "add rule inet banIP _inbound ip6 saddr @${feed} ${log_inbound}"
					fi
					printf '%s\n' "add rule inet banIP _inbound ip6 saddr @${feed} ${nft_cnt} ${feed_target}"
				fi
				if [ -z "${feed_direction##*outbound*}" ]; then
					if [ "${ban_logoutbound}" = "1" ]; then
						printf '%s\n' "add rule inet banIP _outbound ip6 daddr @${feed} ${log_outbound}"
					fi
					printf '%s\n' "add rule inet banIP _outbound ip6 daddr @${feed} ${nft_cnt} goto _reject"
				fi
				;;
			esac
		} >"${tmp_nft}"
		: >"${tmp_flush}" >"${tmp_raw}" >"${tmp_file}"
		feed_rc="0"

	# handle external feeds
	#
	elif [ "${restore_rc}" != "0" ] && [ "${feed_url}" != "local" ]; then

		# handle country downloads
		#
		if [ "${feed%%.*}" = "country" ]; then
			if [ "${ban_countrysplit}" = "0" ]; then
				for country in ${ban_country}; do
					url="$(f_feedurl "${feed_url}" "country" "${country}")"
					fetch_rc=""
					if f_hoststat "check" "${url}"; then
						"${ban_fetchcmd}" ${ban_fetchparm} "${tmp_raw}" "${url}" 2>>"${ban_errorlog}"
						fetch_rc="${?}"
					fi
					if [ "${fetch_rc}" = "0" ]; then
						if [ -s "${tmp_raw}" ]; then
							"${ban_awkcmd}" '1' "${tmp_raw}" 2>>"${ban_errorlog}" >>"${tmp_load}"
							feed_rc="${?}"
						fi
					elif [ -n "${fetch_rc}" ] && f_hoststat "fail" "${url}" "${fetch_rc}"; then
						f_log "info" "download for feed '${feed}/${country}' failed, rc: ${fetch_rc}, skip this country"
						f_etagdrop "${feed}" ".${country}"
					else
						f_log "info" "download for feed '${feed}/${country}' failed, skip the remaining downloads of this feed"
						feed_rc="4"
						break
					fi
				done
				: >"${tmp_raw}"
			else
				country="${feed%.*}"
				country="${country#*.}"
				url="$(f_feedurl "${feed_url}" "country" "${country}")"
				feed_rc="4"
				if f_hoststat "check" "${url}"; then
					if "${ban_fetchcmd}" ${ban_fetchparm} "${tmp_load}" "${url}" 2>>"${ban_errorlog}"; then
						feed_rc="0"
					else
						fetch_rc="${?}"
						if f_hoststat "fail" "${url}" "${fetch_rc}"; then
							f_log "info" "download for feed '${feed}' failed, rc: ${fetch_rc}"
						fi
					fi
				fi
			fi

		# handle asn downloads
		#
		elif [ "${feed%%.*}" = "asn" ]; then
			if [ "${ban_asnsplit}" = "0" ]; then
				for asn in ${ban_asn}; do
					url="$(f_feedurl "${feed_url}" "asn" "${asn}")"
					fetch_rc=""
					if f_hoststat "check" "${url}"; then
						"${ban_fetchcmd}" ${ban_fetchparm} "${tmp_raw}" "${url}" 2>>"${ban_errorlog}"
						fetch_rc="${?}"
					fi
					if [ "${fetch_rc}" = "0" ]; then
						if [ -s "${tmp_raw}" ]; then
							"${ban_awkcmd}" '1' "${tmp_raw}" 2>>"${ban_errorlog}" >>"${tmp_load}"
							feed_rc="${?}"
						fi
					elif [ -n "${fetch_rc}" ] && f_hoststat "fail" "${url}" "${fetch_rc}"; then
						f_log "info" "download for feed '${feed}/${asn}' failed, rc: ${fetch_rc}, skip this asn"
						f_etagdrop "${feed}" ".${asn}"
					else
						f_log "info" "download for feed '${feed}/${asn}' failed, skip the remaining downloads of this feed"
						feed_rc="4"
						break
					fi
				done
				: >"${tmp_raw}"
			else
				asn="${feed%.*}"
				asn="${asn#*.}"
				url="$(f_feedurl "${feed_url}" "asn" "${asn}")"
				feed_rc="4"
				if f_hoststat "check" "${url}"; then
					if "${ban_fetchcmd}" ${ban_fetchparm} "${tmp_load}" "${url}" 2>>"${ban_errorlog}"; then
						feed_rc="0"
					else
						fetch_rc="${?}"
						if f_hoststat "fail" "${url}" "${fetch_rc}"; then
							f_log "info" "download for feed '${feed}' failed, rc: ${fetch_rc}"
						fi
					fi
				fi
			fi

		# handle compressed downloads
		#
		elif [ "${feed_comp}" = "gz" ]; then
			if "${ban_fetchcmd}" ${ban_fetchparm} "${tmp_raw}" "${feed_url}" 2>>"${ban_errorlog}"; then
				if [ -s "${tmp_raw}" ]; then
					"${ban_zcatcmd}" "${tmp_raw}" 2>>"${ban_errorlog}" >"${tmp_load}"
					feed_rc="${?}"
				fi
			else
				feed_rc="4"
			fi
			: >"${tmp_raw}"

		# handle normal downloads
		#
		else
			if "${ban_fetchcmd}" ${ban_fetchparm} "${tmp_load}" "${feed_url}" 2>>"${ban_errorlog}"; then
				feed_rc="${?}"
			else
				feed_rc="4"
			fi
		fi

		# handle an html page like a failed download, to preserve the last valid backup
		#
		if [ "${feed_rc}" = "0" ] && f_chkhtml "${tmp_load}"; then
			f_log "info" "download for feed '${feed}' returned an html page"
			feed_rc="4"
		fi
	fi

	# backup/restore
	#
	if [ "${restore_rc}" != "0" ] && [ "${feed_rc}" = "0" ] && [ "${feed_url}" != "local" ] && [ ! -s "${tmp_nft}" ]; then
		f_backup "${feed}" "${tmp_load}"
		feed_rc="${?}"
	elif [ -z "${restore_rc}" ] && [ "${feed_rc}" != "0" ] && [ "${feed_url}" != "local" ] && [ ! -s "${tmp_nft}" ]; then
		f_etagdrop "${feed}"
		f_restore "${feed}" "${feed_url}" "${tmp_load}" "${feed_rc}"
		feed_rc="${?}"
	fi
	[ "${feed_rc}" != "0" ] && f_log "info" "processing for feed '${feed}' failed, rc: ${feed_rc:-"-"}"

	# final file & Set preparation for regular downloads
	#
	if [ "${feed_rc}" = "0" ] && [ ! -s "${tmp_nft}" ]; then

		# deduplicate Sets, only across feeds with the same direction and port limitation
		#
		if [ "${ban_deduplicate}" = "1" ] && [ "${feed_url}" != "local" ]; then
			dedup_key="${feed_policy}${feed_dport:+".${feed_dport//[^[:alnum:]-]/_}"}"
			dedup_file="${ban_tmpfile}.deduplicate.${dedup_key}"
			f_chkip ${feed_ipv} ${feed_rule} <"${tmp_load}" >"${tmp_raw}"
			{
				"${ban_flockcmd}" -x 8
				[ ! -f "${dedup_file}" ] && printf '\n' >"${dedup_file}"
				"${ban_awkcmd}" 'NR==FNR{member[$0];next}!($0 in member)' "${dedup_file}" "${tmp_raw}" 2>>"${ban_errorlog}" >"${tmp_split}"
				feed_rc="${?}"
			} 8>"${ban_deduplock}"
		else
			f_chkip ${feed_ipv} ${feed_rule} <"${tmp_load}" >"${tmp_split}"
			feed_rc="${?}"
		fi
		: >"${tmp_raw}" >"${tmp_load}"

		# split Sets
		#
		if [ "${feed_rc}" = "0" ]; then
			if [ -n "${ban_splitsize//[![:digit:]]/}" ] && [ "${ban_splitsize//[![:digit:]]/}" -ge "512" ]; then
				if ! "${ban_awkcmd}" "NR%${ban_splitsize//[![:digit:]]/}==1{file=\"${tmp_file}.\"++i;}{ORS=\" \";print > file}" "${tmp_split}" 2>>"${ban_errorlog}"; then
					feed_rc="${?}"
					"${ban_rmcmd}" -f "${tmp_file}".*
					f_log "info" "can't split nfset '${feed}' to size '${ban_splitsize//[![:digit:]]/}'"
				fi
			else
				"${ban_awkcmd}" '{ORS=" ";print}' "${tmp_split}" 2>>"${ban_errorlog}" >"${tmp_file}.1"
				feed_rc="${?}"
			fi
		fi

		# build nft file
		#
		if [ "${feed_rc}" = "0" ] && [ -s "${tmp_file}.1" ]; then
			if [ "${feed_ipv}" = "4" ]; then
				{
					# nft header (IPv4 Set) incl. inbound and outbound rules
					#
					printf '%s\n\n' "#!${ban_nftcmd} -f"
					[ -s "${tmp_flush}" ] && "${ban_catcmd}" "${tmp_flush}"
					printf '%s\n' "add set inet banIP ${feed} { type ipv4_addr; flags interval; auto-merge; policy ${ban_nftpolicy}${nft_setcnt}; $(f_getelements "${tmp_file}.1") }"
					if [ -z "${feed_direction##*inbound*}" ]; then
						if [ "${ban_loginbound}" = "1" ]; then
							printf '%s\n' "add rule inet banIP _inbound ${feed_dport} ip saddr @${feed} ${log_inbound}"
						fi
						printf '%s\n' "add rule inet banIP _inbound ${feed_dport} ip saddr @${feed} ${nft_cnt} ${feed_target}"
					fi
					if [ -z "${feed_direction##*outbound*}" ]; then
						if [ "${ban_logoutbound}" = "1" ]; then
							printf '%s\n' "add rule inet banIP _outbound ${feed_dport} ip daddr @${feed} ${log_outbound}"
						fi
						printf '%s\n' "add rule inet banIP _outbound ${feed_dport} ip daddr @${feed} ${nft_cnt} goto _reject"
					fi
				} >"${tmp_nft}"
			elif [ "${feed_ipv}" = "6" ]; then
				{
					# nft header (IPv6 Set) incl. inbound and outbound rules
					#
					printf '%s\n\n' "#!${ban_nftcmd} -f"
					[ -s "${tmp_flush}" ] && "${ban_catcmd}" "${tmp_flush}"
					printf '%s\n' "add set inet banIP ${feed} { type ipv6_addr; flags interval; auto-merge; policy ${ban_nftpolicy}${nft_setcnt}; $(f_getelements "${tmp_file}.1") }"
					if [ -z "${feed_direction##*inbound*}" ]; then
						if [ "${ban_loginbound}" = "1" ]; then
							printf '%s\n' "add rule inet banIP _inbound ${feed_dport} ip6 saddr @${feed} ${log_inbound}"
						fi
						printf '%s\n' "add rule inet banIP _inbound ${feed_dport} ip6 saddr @${feed} ${nft_cnt} ${feed_target}"
					fi
					if [ -z "${feed_direction##*outbound*}" ]; then
						if [ "${ban_logoutbound}" = "1" ]; then
							printf '%s\n' "add rule inet banIP _outbound ${feed_dport} ip6 daddr @${feed} ${log_outbound}"
						fi
						printf '%s\n' "add rule inet banIP _outbound ${feed_dport} ip6 daddr @${feed} ${nft_cnt} goto _reject"
					fi
				} >"${tmp_nft}"
			fi
		fi
		: >"${tmp_file}.1"
	fi

	# load generated nft file in banIP table
	#
	if [ "${feed_rc}" = "0" ]; then
		if [ "${feed%%.*}" = "allowlist" ]; then
			cnt_dl="$("${ban_awkcmd}" 'END{printf "%d",NR}' "${tmp_allow}" 2>>"${ban_errorlog}")"
		elif [ "${feed%%.*}" = "blocklist" ]; then
			cnt_dl="$("${ban_awkcmd}" 'END{printf "%d",NR}' "${ban_blocklist}" 2>>"${ban_errorlog}")"
		else
			cnt_dl="$("${ban_awkcmd}" 'END{printf "%d",NR}' "${tmp_split}" 2>>"${ban_errorlog}")"
		fi
		if [ "${cnt_dl:-"0"}" -gt "0" ] || [ "${feed%%.*}" = "allowlist" ] || [ "${feed%%.*}" = "blocklist" ]; then

			# load initial file to nftset
			#
			f_nftload "${tmp_nft}" "can't load initial file to nfset '${feed}'"
			feed_rc="${?}"

			# load additional split files
			#
			if [ "${feed_rc}" = "0" ]; then
				for split_file in "${tmp_file}".*; do
					if [ -s "${split_file}" ]; then
						"${ban_sedcmd}" -i "1 i #!${ban_nftcmd} -f\nadd element inet banIP ${feed} { " "${split_file}"
						printf '%s\n' "}" >>"${split_file}"

						# load split file to nftset
						#
						f_nftload "${split_file}" "can't load split file '${split_file##*.}' to nfset '${feed}'"
						feed_rc="${?}"
						: >"${split_file}"
					fi
				done

				# add the loaded IPs to the deduplication file, only after a successful load
				#
				if [ "${feed_rc}" = "0" ] && [ -n "${dedup_file}" ]; then
					{
						"${ban_flockcmd}" -x 8
						"${ban_catcmd}" "${tmp_split}" >>"${dedup_file}"
					} 8>"${ban_deduplock}"
				fi

				# element count for the debug log only, a full Set listing is expensive with large Sets
				#
				if [ "${ban_debug}" = "1" ]; then
					cnt_set="$(f_setcnt "${feed}")"
				fi
			fi
		else
			f_log "info" "skip empty feed '${feed}'"

			# remove the outdated Set of a former run
			#
			if [ -s "${tmp_flush}" ]; then
				f_nftload "${tmp_flush}" "can't remove outdated nfset '${feed}'"
				feed_rc="${?}"
			fi
		fi
	fi
	: >"${tmp_nft}" >"${tmp_split}" >"${tmp_flush}"
	read -r end_ts _ <"/proc/uptime"
	end_ts="${end_ts%%.*}"

	f_log "debug" "f_down    ::: feed: ${feed}, policy: ${feed_policy}, dedup: ${dedup_key:-"-"}, cnt_dl: ${cnt_dl:-"-"}, cnt_set: ${cnt_set:-"-"}, split_size: ${ban_splitsize:-"-"}, time: $((end_ts - start_ts)), rc: ${feed_rc:-"-"}"
}

# check if a download contains an html page instead of the expected content
#
f_chkhtml() {
	[ -s "${1}" ] && "${ban_grepcmd}" -qiE '^[[:space:]]*<(!doctype|html)' "${1}" 2>>"${ban_errorlog}"
}

# backup feeds
#
f_backup() {
	local backup_rc="4" feed="${1}" feed_file="${2}"

	if [ -s "${feed_file}" ]; then
		"${ban_gzipcmd}" -cf "${feed_file}" >"${ban_backupdir}/banIP.${feed}.gz"
		backup_rc="${?}"
	fi

	f_log "debug" "f_backup  ::: feed: ${feed}, file: banIP.${feed}.gz, rc: ${backup_rc}"
	return "${backup_rc}"
}

# restore feeds
#
f_restore() {
	local tmp_feed restore_rc="4" feed="${1}" feed_url="${2}" feed_file="${3}" in_rc="${4}"

	[ "${feed_url}" = "local" ] && tmp_feed="${feed%.*}.v4" || tmp_feed="${feed}"
	if [ -s "${ban_backupdir}/banIP.${tmp_feed}.gz" ]; then
		"${ban_zcatcmd}" "${ban_backupdir}/banIP.${tmp_feed}.gz" 2>>"${ban_errorlog}" >"${feed_file}"
		restore_rc="${?}"
	fi

	f_log "debug" "f_restore ::: feed: ${feed}, file: banIP.${tmp_feed}.gz, in_rc: ${in_rc:-"-"}, rc: ${restore_rc}"
	return "${restore_rc}"
}

# remove staled Sets
#
f_rmset() {
	local feedlist tmp_del table_json feed country asn table_sets handles handle expr del_set chain feed_chain feed_covered feed_rc

	f_getfeed "quiet"
	json_get_keys feedlist
	tmp_del="${ban_tmpfile}.final.delete"
	table_json="$("${ban_nftcmd}" -tj list table inet banIP 2>>"${ban_errorlog}")"
	table_sets="$(printf '%s\n' "${table_json}" | "${ban_jsoncmd}" -qe '@.nftables[@.set.family="inet"].set.name')"
	{
		printf '%s\n\n' "#!${ban_nftcmd} -f"
		for feed in ${table_sets}; do
			if [ "${feed%.*}" = "allowlist.local" ]; then
				if [ "${ban_allowlistonly}" = "1" ] && [ "${ban_monitorallowed}" = "1" ]; then
					continue
				fi
			fi
			feed_covered="0"
			if [ "${ban_allowlistonly}" = "1" ]; then
				case "${feed%%.*}" in
				"allowlist" | "blocklist") ;;

				*)
					feed_chain=""
					if json_select "${feed%%.*}" >/dev/null 2>&1; then
						json_get_var feed_chain "chain" >/dev/null 2>&1
						json_select ".." >/dev/null 2>&1
					fi
					f_skipfeed "$(f_direction "${feed%%.*}" "${feed_chain:-"in"}")" && feed_covered="1"
					;;
				esac
			fi

			# keep: active country split sets
			#
			if [ "${feed_covered}" = "0" ] && [ "${feed%%.*}" = "country" ] && [ "${ban_countrysplit}" = "1" ]; then
				country="${feed%.*}"
				country="${country#*.}"
				case " ${ban_feed} " in
				*" country "*)
					case " ${ban_country} " in
					*" ${country} "*) continue ;;
					esac
					;;
				esac
			fi

			# keep: active asn split sets
			#
			if [ "${feed_covered}" = "0" ] && [ "${feed%%.*}" = "asn" ] && [ "${ban_asnsplit}" = "1" ]; then
				asn="${feed%.*}"
				asn="${asn#*.}"
				case " ${ban_feed} " in
				*" asn "*)
					case " ${ban_asn} " in
					*" ${asn} "*) continue ;;
					esac
					;;
				esac
			fi

			# keep: set is active in config and feed file, respecting split/allowlistonly exclusions
			#
			case " allowlist blocklist ${ban_feed} " in
			*" ${feed%.*} "*)
				case " allowlist blocklist ${feedlist} " in
				*" ${feed%.*} "*)
					if [ "${feed%.*}" != "country" ] || [ "${ban_countrysplit}" != "1" ]; then
						if [ "${feed%.*}" != "asn" ] || [ "${ban_asnsplit}" != "1" ]; then
							if [ "${feed_covered}" = "0" ]; then
								continue
							fi
						fi
					fi
					;;
				esac
				;;
			esac

			# delete: set is stale or no longer active
			#
			[ -z "${del_set}" ] && del_set="${feed}" || del_set="${del_set}, ${feed}"
			"${ban_rmcmd}" -f "${ban_backupdir}/banIP.${feed}.gz"
			for chain in _inbound _outbound; do
				for expr in 0 1 2; do
					handles="$(printf '%s\n' "${table_json}" | "${ban_jsoncmd}" -q -e "@.nftables[@.rule.chain=\"${chain}\"][@.expr[${expr}].match.right=\"@${feed}\"].handle" | "${ban_xargscmd}")"
					for handle in ${handles}; do
						printf '%s\n' "delete rule inet banIP ${chain} handle ${handle}"
					done
				done
			done
			printf '%s\n' "flush set inet banIP ${feed}"
			printf '%s\n\n' "delete set inet banIP ${feed}"
		done
	} >"${tmp_del}"

	if [ -n "${del_set}" ]; then
		if "${ban_nftcmd}" -f "${tmp_del}" >/dev/null 2>&1; then
			feed_rc="${?}"
		else
			feed_rc="4"
		fi
	fi
	: >"${tmp_del}"

	f_log "debug" "f_rmset   ::: feed: ${del_set:-"-"}, rc: ${feed_rc:-"-"}"
}

# generate status information
#
f_genstatus() {
	local s_auto s_v4 s_v6 s_bcp s_lpre s_lin s_lout s_cnt s_dedup s_split s_cf s_allow s_dbg runtime
	local mem_free nft_ver chain_cnt set_cnt rule_cnt object end_time duration table table_sets element_cnt="0" custom_feed="0" split="0" status="${1}"

	# memory and nftables version information
	#
	mem_free="$(f_mem float)"
	nft_ver="$(printf '%s' "${ban_packages}" | "${ban_jsoncmd}" -ql1 -e '@.packages["nftables-json"]')"

	# read config information if not already available
	#
	[ -z "${ban_dev}" ] && f_conf

	# only gather detailed information if banIP is active
	#
	if [ "${status}" = "active" ]; then
		table="$("${ban_nftcmd}" -tj list table inet banIP 2>>"${ban_errorlog}")"
		table_sets="$(printf '%s' "${table}" | "${ban_jsoncmd}" -qe '@.nftables[@.set.family="inet"].set.name')"
		for object in ${table_sets}; do
			element_cnt="$((element_cnt + $(f_setcnt "${object}")))"
		done
		chain_cnt="$(printf '%s' "${table}" | "${ban_jsoncmd}" -qe '@.nftables[*].chain.name' | "${ban_wccmd}" -l 2>>"${ban_errorlog}")"
		set_cnt="$(printf '%s' "${table}" | "${ban_jsoncmd}" -qe '@.nftables[*].set.name' | "${ban_wccmd}" -l 2>>"${ban_errorlog}")"
		rule_cnt="$(printf '%s' "${table}" | "${ban_jsoncmd}" -qe '@.nftables[*].rule' | "${ban_wccmd}" -l 2>>"${ban_errorlog}")"
		element_cnt="$("${ban_awkcmd}" -v cnt="${element_cnt}" 'BEGIN{res="";pos=0;for(i=length(cnt);i>0;i--){res=substr(cnt,i,1)res;pos++;if(pos==3&&i>1){res=" "res;pos=0;}}; printf"%s",res}')"
		if [ -n "${ban_starttime}" ]; then
			read -r end_time _ <"/proc/uptime"
			end_time="${end_time%%.*}"
			duration="$(((end_time - ban_starttime) / 60))m $(((end_time - ban_starttime) % 60))s"
		fi
		runtime="mode: ${ban_action}, date / time: $(date "+%Y-%m-%d %H:%M:%S"), duration: ${duration:-"-"}, memory: ${mem_free} MB available"
	fi
	[ -s "${ban_customfeedfile}" ] && custom_feed="1"
	[ "${ban_splitsize:-"0"}" -gt "0" ] && split="1"

	# map flag values to status characters
	#
	case "${ban_autodetect}" in 1) s_auto="✔" ;; *) s_auto="✘" ;; esac
	case "${ban_protov4}" in 1) s_v4="✔" ;; *) s_v4="✘" ;; esac
	case "${ban_protov6}" in 1) s_v6="✔" ;; *) s_v6="✘" ;; esac
	case "${ban_bcp38}" in 1) s_bcp="✔" ;; *) s_bcp="✘" ;; esac
	case "${ban_logprerouting}" in 1) s_lpre="✔" ;; *) s_lpre="✘" ;; esac
	case "${ban_loginbound}" in 1) s_lin="✔" ;; *) s_lin="✘" ;; esac
	case "${ban_logoutbound}" in 1) s_lout="✔" ;; *) s_lout="✘" ;; esac
	case "${ban_nftcount}" in 1) s_cnt="✔" ;; *) s_cnt="✘" ;; esac
	case "${ban_deduplicate}" in 1) s_dedup="✔" ;; *) s_dedup="✘" ;; esac
	case "${split}" in 1) s_split="✔" ;; *) s_split="✘" ;; esac
	case "${custom_feed}" in 1) s_cf="✔" ;; *) s_cf="✘" ;; esac
	case "${ban_allowlistonly}" in 1) s_allow="✔" ;; *) s_allow="✘" ;; esac
	case "${ban_debug}" in 1) s_dbg="✔" ;; *) s_dbg="✘" ;; esac

	# generate JSON status file
	#
	: >"${ban_rtfile}"
	json_init
	json_add_string "status" "${status}"
	json_add_string "frontend_ver" "${ban_fver}"
	json_add_string "backend_ver" "${ban_bver}"
	json_add_string "element_count" "${element_cnt} (chains: ${chain_cnt:-"0"}, sets: ${set_cnt:-"0"}, rules: ${rule_cnt:-"0"})"
	json_add_array "active_feeds"
	for object in ${table_sets:-"-"}; do
		json_add_string "${object}" "${object}"
	done
	json_close_array
	json_add_array "trigger_interfaces"
	for object in ${ban_trigger:-"-"}; do
		json_add_string "${object}" "${object}"
	done
	json_close_array
	json_add_array "wan_devices"
	for object in ${ban_dev:-"-"}; do
		json_add_string "${object}" "${object}"
	done
	json_close_array
	json_add_array "wan_interfaces"
	for object in ${ban_ifv4:-"-"} ${ban_ifv6:-"-"}; do
		json_add_string "${object}" "${object}"
	done
	json_close_array
	json_add_array "vlan_allow"
	for object in ${ban_vlanallow:-"-"}; do
		json_add_string "${object}" "${object}"
	done
	json_close_array
	json_add_array "vlan_block"
	for object in ${ban_vlanblock:-"-"}; do
		json_add_string "${object}" "${object}"
	done
	json_close_array
	json_add_array "active_uplink"
	for object in ${ban_uplink:-"-"}; do
		json_add_string "${object}" "${object}"
	done
	json_close_array
	json_add_string "nft_info" "ver: ${nft_ver:-"-"}, priority: ${ban_nftpriority}, policy: ${ban_nftpolicy}, loglevel: ${ban_nftloglevel}, expiry: ${ban_nftexpiry:-"-"}, limit (icmp/syn/udp): ${ban_icmplimit}/${ban_synlimit}/${ban_udplimit}, burst (icmp/syn/udp): ${ban_icmpburstlimit}/${ban_synburstlimit}/${ban_udpburstlimit}, loglimit (rate/burst): ${ban_logratelimit}/${ban_logburstlimit}"
	json_add_string "run_info" "base: ${ban_basedir}, backup: ${ban_backupdir}, report: ${ban_reportdir}, error: ${ban_errordir}"
	json_add_string "run_flags" "auto: ${s_auto}, proto (4/6): ${s_v4}/${s_v6}, bcp38: ${s_bcp}, log (pre/in/out): ${s_lpre}/${s_lin}/${s_lout}, count: ${s_cnt}, dedup: ${s_dedup}, split: ${s_split}, custom feed: ${s_cf}, allowed only: ${s_allow}, debug: ${s_dbg}"
	json_add_string "last_run" "${runtime:-"-"}"
	json_add_string "system_info" "cores: ${ban_cores}, log: ${ban_logreadcmd##*/}, fetch: ${ban_fetchcmd##*/}, ${ban_sysver}"
	json_dump >"${ban_rtfile}"
}

# get status information
#
f_getstatus() {
	local key keylist value values

	[ -z "${ban_dev}" ] && f_conf
	json_load_file "${ban_rtfile}" >/dev/null 2>&1
	if json_get_keys keylist; then
		printf '%s\n' "::: banIP runtime information"
		for key in ${keylist}; do
			if [ "${key}" = "active_feeds" ] || [ "${key}" = "active_uplink" ]; then
				json_get_values values "${key}" >/dev/null 2>&1
				value="${values// /, }"
			elif [ "${key}" = "wan_devices" ]; then
				json_get_values values "trigger_interfaces" >/dev/null 2>&1
				value="trigger: ${values// /, } / "
				json_get_values values "${key}" >/dev/null 2>&1
				value="${value}wan: ${values// /, } / "
				json_get_values values "wan_interfaces" >/dev/null 2>&1
				value="${value}wan-if: ${values// /, } / "
				json_get_values values "vlan_allow" >/dev/null 2>&1
				value="${value}vlan-allow: ${values// /, } / "
				json_get_values values "vlan_block" >/dev/null 2>&1
				value="${value}vlan-block: ${values// /, }"
				key="active_devices"
			else
				json_get_var value "${key}" >/dev/null 2>&1
				if [ "${key}" = "status" ]; then
					[ "${value}" = "active" ] && value="${value} ($(f_actual))"
				fi
			fi
			if [ "${key}" != "trigger_interfaces" ] && [ "${key}" != "wan_interfaces" ] && [ "${key}" != "vlan_allow" ] && [ "${key}" != "vlan_block" ]; then
				printf '  + %-17s : %s\n' "${key}" "${value:-"-"}"
			fi
		done
	else
		printf '%s\n' "::: no banIP runtime information available"
	fi
}

# domain lookup
#
f_lookup() {
	local cnt list domain lookup ip dom ts proto elementsv4 elementsv6 start_time end_time duration cnt_domain="0" cnt_ip="0" feed="${1}"
	local record_file tmp_dir target_file auto_flag set_list set_name

	# measure runtime of lookup function for performance insights
	#
	read -r start_time _ <"/proc/uptime"
	start_time="${start_time%%.*}"

	# prepare list of domains to lookup, target file for auto-adding new entries and auto-add flag based on feed type
	#
	if [ "${feed}" = "allowlist" ]; then
		list="$("${ban_awkcmd}" '{gsub(/\r/,"")}/^([[:alnum:]_-]{1,63}\.)+[[:alpha:]]+([[:space:]]|$)/{printf "%s ",tolower($1)}' "${ban_allowlist}" 2>>"${ban_errorlog}")"
		target_file="${ban_allowlist}"
		auto_flag="${ban_autoallowlist}"
	elif [ "${feed}" = "blocklist" ]; then
		list="$("${ban_awkcmd}" '{gsub(/\r/,"")}/^([[:alnum:]_-]{1,63}\.)+[[:alpha:]]+([[:space:]]|$)/{printf "%s ",tolower($1)}' "${ban_blocklist}" 2>>"${ban_errorlog}")"
		target_file="${ban_blocklist}"
		auto_flag="${ban_autoblocklist}"
	fi

	# prepare temporary directory for parallel lookups
	#
	tmp_dir="${ban_tmpfile}.lookup.${feed}"
	f_mkdir "${tmp_dir}"

	# parallel DNS lookups: one record file per domain, network-bound work runs concurrently
	#
	cnt="1"
	for domain in ${list}; do
		(
			lookup="$("${ban_lookupcmd}" "${domain}" ${ban_resolver} 2>>"${ban_errorlog}" | "${ban_awkcmd}" '/^Address[ 0-9]*: /{if(!seen[$NF]++)printf "%s ",$NF}' 2>>"${ban_errorlog}")"
			[ -z "${lookup}" ] && exit 0
			ts="$(date "+%Y-%m-%d %H:%M:%S")"
			for ip in ${lookup}; do
				if [ "${ip%%.*}" = "127" ] || [ "${ip%%.*}" = "0" ] || [ -z "${ip%%::*}" ]; then
					continue
				fi
				if [ "${ip##*:}" = "${ip}" ]; then
					printf 'v4 %s %s %s\n' "${ip}" "${domain}" "${ts}"
				else
					printf 'v6 %s %s %s\n' "${ip}" "${domain}" "${ts}"
				fi
			done >"${tmp_dir}/${cnt}"
		) &
		[ "${cnt}" -ge "${ban_cores}" ] && wait -n
		cnt_domain="${cnt}"
		cnt="$((cnt + 1))"
	done
	wait

	# collect results: aggregate IPs, persist new entries serially (no append race)
	#
	for record_file in "${tmp_dir}"/*; do
		[ -s "${record_file}" ] || continue
		while read -r proto ip dom ts; do
			cnt_ip="$((cnt_ip + 1))"
			if [ "${proto}" = "v4" ]; then
				elementsv4="${elementsv4} ${ip},"
			else
				elementsv6="${elementsv6} ${ip},"
			fi
			if [ "${auto_flag}" = "1" ] && ! "${ban_grepcmd}" -q "^${ip}[[:space:]]*#" "${target_file}"; then
				printf "%-45s%s\n" "${ip}" "# '${dom}' added on ${ts}" >>"${target_file}"
			fi
		done <"${record_file}"
	done
	f_rmdir "${tmp_dir}"

	# add resolved IPs to nftables Sets
	#
	set_list="${feed}"
	if [ "${feed}" = "allowlist" ] && [ "${ban_allowlistonly}" = "1" ] && [ "${ban_monitorallowed}" = "1" ]; then
		set_list="${set_list} allowlist.local"
	fi
	for set_name in ${set_list}; do
		if [ -n "${elementsv4}" ]; then
			if ! "${ban_nftcmd}" add element inet banIP "${set_name}.v4" { ${elementsv4} } 2>>"${ban_errorlog}"; then
				f_log "info" "can't add lookup file to nfset '${set_name}.v4'"
			fi
		fi
		if [ -n "${elementsv6}" ]; then
			if ! "${ban_nftcmd}" add element inet banIP "${set_name}.v6" { ${elementsv6} } 2>>"${ban_errorlog}"; then
				f_log "info" "can't add lookup file to nfset '${set_name}.v6'"
			fi
		fi
	done

	# measure end time and log performance insights
	#
	read -r end_time _ <"/proc/uptime"
	end_time="${end_time%%.*}"
	duration="$(((end_time - start_time) / 60))m $(((end_time - start_time) % 60))s"

	f_log "debug" "f_lookup  ::: feed: ${feed}, domains: ${cnt_domain}, IPs: ${cnt_ip}, duration: ${duration}"
}

# table statistics
#
f_report() {
	local report_jsn report_txt tmp_val table_json item sep table_sets set_cnt set_inbound set_outbound set_cntinbound set_cntoutbound set_proto set_dport set_details
	local cnt ip expr detail jsnval timestamp autoadd_allow autoadd_block sum_sets sum_setinbound sum_setoutbound sum_cntelements sum_cntinbound sum_cntoutbound
	local jsn table_jsn map_jsn map_ts map_lookup geo_ts geo_now geo_skip chunk_no chunk_skip rsp_no chain set_elements uplink_ip sum_setelements sum_synflood sum_udpflood sum_icmpflood sum_ctinvalid sum_tcpinvalid sum_setports sum_bcp38 output="${1}"

	f_conf
	f_mkdir "${ban_reportdir}"
	report_jsn="${ban_reportdir}/ban_report.jsn"
	report_txt="${ban_reportdir}/ban_report.txt"
	map_jsn="${ban_reportdir}/ban_map.jsn"
	map_ts="${ban_reportdir}/ban_map.ts"

	if [ "${output}" != "json" ]; then

		# json output preparation
		#
		: >"${report_txt}" >"${report_jsn}"
		read -r geo_now _ <"/proc/uptime"
		geo_now="${geo_now%%.*}"
		geo_ts=""
		[ -s "${map_ts}" ] && read -r geo_ts <"${map_ts}"
		case "${geo_ts}" in
		"" | *[!0-9]*) ;;
		*) [ "${geo_ts}" -le "${geo_now}" ] && [ "$((geo_now - geo_ts))" -lt "60" ] && geo_skip="1" ;;
		esac
		[ "${geo_skip}" = "1" ] || : >"${map_jsn}"
		[ "${output}" = "gen" ] && printf '%s\n' "0" >"${ban_rundir}/banIP.report"
		table_jsn="${ban_rundir}/report.table.jsn"
		"${ban_nftcmd}" -tj list table inet banIP 2>>"${ban_errorlog}" >"${table_jsn}"
		table_sets="$("${ban_jsoncmd}" -i "${table_jsn}" -qe '@.nftables[@.set.family="inet"].set.name')"
		sum_sets="0"
		sum_cntelements="0"
		sum_setinbound="0"
		sum_setoutbound="0"
		sum_cntinbound="0"
		sum_cntoutbound="0"
		sum_setports="0"
		sum_setelements="0"
		sum_synflood="$("${ban_jsoncmd}" -i "${table_jsn}" -qe '@.nftables[@.counter.name="cnt_synflood"].*.packets')"
		sum_udpflood="$("${ban_jsoncmd}" -i "${table_jsn}" -qe '@.nftables[@.counter.name="cnt_udpflood"].*.packets')"
		sum_icmpflood="$("${ban_jsoncmd}" -i "${table_jsn}" -qe '@.nftables[@.counter.name="cnt_icmpflood"].*.packets')"
		sum_ctinvalid="$("${ban_jsoncmd}" -i "${table_jsn}" -qe '@.nftables[@.counter.name="cnt_ctinvalid"].*.packets')"
		sum_tcpinvalid="$("${ban_jsoncmd}" -i "${table_jsn}" -qe '@.nftables[@.counter.name="cnt_tcpinvalid"].*.packets')"
		sum_bcp38="$("${ban_jsoncmd}" -i "${table_jsn}" -qe '@.nftables[@.counter.name="cnt_bcp38"].*.packets')"
		timestamp="$(date "+%Y-%m-%d %H:%M:%S")"

		cnt="1"
		for item in ${table_sets}; do
			(
				set_cnt="$(f_setcnt "${item}")"
				set_cntinbound=""
				set_cntoutbound=""
				set_inbound=""
				set_outbound=""
				set_proto=""
				set_dport=""
				set_elements=""
				for chain in _inbound _outbound; do
					for expr in 0 1 2; do
						if [ "${chain}" = "_inbound" ] && [ -z "${set_cntinbound}" ]; then
							set_cntinbound="$("${ban_jsoncmd}" -i "${table_jsn}" -ql1 -e "@.nftables[@.rule.chain=\"${chain}\"][@.expr[${expr}].match.right=\"@${item}\"].expr[*].counter.packets")"
						elif [ "${chain}" = "_outbound" ] && [ -z "${set_cntoutbound}" ]; then
							set_cntoutbound="$("${ban_jsoncmd}" -i "${table_jsn}" -ql1 -e "@.nftables[@.rule.chain=\"${chain}\"][@.expr[${expr}].match.right=\"@${item}\"].expr[*].counter.packets")"
						fi
						[ -z "${set_proto}" ] && set_proto="$("${ban_jsoncmd}" -i "${table_jsn}" -ql1 -e "@.nftables[@.rule.chain=\"${chain}\"][@.expr[2].match.right=\"@${item}\"].expr[0].match.right.set")"
						[ -z "${set_proto}" ] && set_proto="$("${ban_jsoncmd}" -i "${table_jsn}" -ql1 -e "@.nftables[@.rule.chain=\"${chain}\"][@.expr[1].match.right=\"@${item}\"].expr[0].match.left.payload.protocol")"
						[ -z "${set_dport}" ] && set_dport="$("${ban_jsoncmd}" -i "${table_jsn}" -ql1 -e "@.nftables[@.rule.chain=\"${chain}\"][@.expr[2].match.right=\"@${item}\"].expr[1].match.right.set")"
						[ -z "${set_dport}" ] && set_dport="$("${ban_jsoncmd}" -i "${table_jsn}" -ql1 -e "@.nftables[@.rule.chain=\"${chain}\"][@.expr[2].match.right=\"@${item}\"].expr[1].match.right")"
						[ -z "${set_dport}" ] && set_dport="$("${ban_jsoncmd}" -i "${table_jsn}" -ql1 -e "@.nftables[@.rule.chain=\"${chain}\"][@.expr[1].match.right=\"@${item}\"].expr[0].match.right.set")"
						[ -z "${set_dport}" ] && set_dport="$("${ban_jsoncmd}" -i "${table_jsn}" -ql1 -e "@.nftables[@.rule.chain=\"${chain}\"][@.expr[1].match.right=\"@${item}\"].expr[0].match.right")"
					done
					[ -n "${set_cntinbound}" ] && [ -n "${set_cntoutbound}" ] && [ -n "${set_proto}" ] && [ -n "${set_dport}" ] && break
				done
				if [ -n "${set_proto}" ] && [ -n "${set_dport}" ]; then
					set_proto="${set_proto//[\{\}\":]/}"
					set_proto="${set_proto#\[ *}"
					set_proto="${set_proto%* \]}"
					set_dport="${set_dport//[\{\}\":]/}"
					set_dport="${set_dport#\[ *}"
					set_dport="${set_dport%* \]}"
					set_dport="${set_proto}: $(f_trim "${set_dport}")"
				fi
				if [ "${ban_nftcount}" = "1" ]; then
					set_elements="$(f_sethits "${item}" |
						"${ban_sortcmd}" -k1,1nr ${ban_srtopts} |
						"${ban_awkcmd}" -F '\t' 'NR<=50{split($2,a,/[ ,]/);ORS=" ";if(a[2]=="\"range\":"||a[2]=="\"concat\":")printf"%s, ",a[4];else if(a[2]=="\"prefix\":")printf"%s, ",a[5];else printf"\"%s\", ",a[1]}')"
				fi
				if [ -n "${set_cntinbound}" ]; then
					set_inbound="ON"
				else
					set_inbound="-"
					set_cntinbound=""
				fi
				if [ -n "${set_cntoutbound}" ]; then
					set_outbound="ON"
				else
					set_outbound="-"
					set_cntoutbound=""
				fi
				printf '%s\n' "\"${item}\":{ \"cnt_elements\": \"${set_cnt}\", \
					\"cnt_inbound\": \"${set_cntinbound}\", \
					\"inbound\": \"${set_inbound}\", \
					\"cnt_outbound\": \"${set_cntoutbound}\", \
					\"outbound\": \"${set_outbound}\", \
					\"port\": \"${set_dport:-"-"}\", \
					\"set_elements\": [ ${set_elements%%??} ] \
				}" >"${report_jsn}.${item}"
			) &
			[ "${cnt}" -ge "${ban_cores}" ] && wait -n
			cnt="$((cnt + 1))"
		done
		wait
		"${ban_rmcmd}" -f "${table_jsn}"

		# assemble JSON from per-set fragments
		#
		printf '%s' "{ \"sets\":{ " >"${report_jsn}"
		sep=""
		for item in ${table_sets}; do
			if [ -s "${report_jsn}.${item}" ]; then
				printf '%s' "${sep}" >>"${report_jsn}"
				"${ban_catcmd}" "${report_jsn}.${item}" >>"${report_jsn}"
				sep=", "
			fi
			"${ban_rmcmd}" -f "${report_jsn}.${item}"
		done
		printf '\n%s\n' "} }" >>"${report_jsn}"

		# add sum statistics
		#
		json_init
		if json_load_file "${report_jsn}" >/dev/null 2>&1; then
			json_select "sets" >/dev/null 2>&1
			json_get_keys table_sets >/dev/null 2>&1
			if [ -n "${table_sets}" ]; then
				for item in ${table_sets}; do
					sum_sets="$((sum_sets + 1))"
					json_select "${item}"
					json_get_keys set_details
					for detail in ${set_details}; do
						case "${detail}" in
						"cnt_elements")
							json_get_var jsnval "${detail}" >/dev/null 2>&1
							sum_cntelements="$((sum_cntelements + jsnval))"
							;;
						"set_elements")
							json_get_values jsnval "${detail}" >/dev/null 2>&1
							if [ -n "${jsnval}" ]; then
								jsnval="$(printf '%s' "${jsnval}" | "${ban_wccmd}" -w)"
								sum_setelements="$((sum_setelements + jsnval))"
							fi
							;;
						"inbound")
							json_get_var jsnval "${detail}" >/dev/null 2>&1
							if [ "${jsnval}" = "ON" ]; then
								sum_setinbound="$((sum_setinbound + 1))"
							fi
							;;
						"outbound")
							json_get_var jsnval "${detail}" >/dev/null 2>&1
							if [ "${jsnval}" = "ON" ]; then
								sum_setoutbound="$((sum_setoutbound + 1))"
							fi
							;;
						"cnt_inbound")
							json_get_var jsnval "${detail}" >/dev/null 2>&1
							if [ -n "${jsnval}" ]; then
								sum_cntinbound="$((sum_cntinbound + jsnval))"
							fi
							;;
						"cnt_outbound")
							json_get_var jsnval "${detail}" >/dev/null 2>&1
							if [ -n "${jsnval}" ]; then
								sum_cntoutbound="$((sum_cntoutbound + jsnval))"
							fi
							;;
						"port")
							json_get_var jsnval "${detail}" >/dev/null 2>&1
							if [ "${jsnval}" != "-" ]; then
								jsnval="${jsnval//[^0-9 ]/}"
								jsnval="$(printf '%s' "${jsnval}" | "${ban_wccmd}" -w)"
								sum_setports="$((sum_setports + jsnval))"
							fi
							;;
						esac
					done
					json_select ".."
				done
				"${ban_sedcmd}" -i '$d' "${report_jsn}"
				printf '%s\n' "}, \
					\"timestamp\": \"${timestamp}\", \
					\"autoadd_allow\": \"$("${ban_grepcmd}" -c "added on ${timestamp% *}" "${ban_allowlist}")\", \
					\"autoadd_block\": \"$("${ban_grepcmd}" -c "added on ${timestamp% *}" "${ban_blocklist}")\", \
					\"sum_synflood\": \"${sum_synflood}\", \
					\"sum_udpflood\": \"${sum_udpflood}\", \
					\"sum_icmpflood\": \"${sum_icmpflood}\", \
					\"sum_ctinvalid\": \"${sum_ctinvalid}\", \
					\"sum_tcpinvalid\": \"${sum_tcpinvalid}\", \
					\"sum_bcp38\": \"${sum_bcp38}\", \
					\"sum_sets\": \"${sum_sets}\", \
					\"sum_setinbound\": \"${sum_setinbound}\", \
					\"sum_setoutbound\": \"${sum_setoutbound}\", \
					\"sum_cntelements\": \"${sum_cntelements}\", \
					\"sum_cntinbound\": \"${sum_cntinbound}\", \
					\"sum_cntoutbound\": \"${sum_cntoutbound}\", \
					\"sum_setports\": \"${sum_setports}\", \
					\"sum_setelements\": \"${sum_setelements}\" \
				}" >>"${report_jsn}"
			fi
		fi

		# retrieve/prepare map data
		#
		if [ "${ban_nftcount}" = "1" ] && [ "${ban_map}" = "1" ] && [ -s "${report_jsn}" ] && [ "${geo_skip}" != "1" ]; then
			f_getdl
			map_lookup="${ban_rundir}/report.map.lookup"
			: >"${map_lookup}"

			# collect the uplink IPs
			#
			json_init
			if json_load_file "${ban_rtfile}" >/dev/null 2>&1; then
				json_get_values jsnval "active_uplink" >/dev/null 2>&1
				for uplink_ip in ${jsnval}; do
					uplink_ip="${uplink_ip%%/*}"
					if [ -n "${uplink_ip}" ] && [ "${uplink_ip}" != "-" ]; then
						printf '%s\t%s\n' "${uplink_ip}" "homeIP" >>"${map_lookup}"
					fi
				done
			fi

			# collect the top listed IPs of all relevant Sets
			#
			json_init
			if json_load_file "${report_jsn}" >/dev/null 2>&1; then
				json_select "sets" >/dev/null 2>&1
				json_get_keys table_sets >/dev/null 2>&1
				for item in ${table_sets}; do
					[ "${item%%_*}" = "allowlist" ] && continue
					json_select "${item}"
					jsnval=""
					json_get_values jsnval "set_elements" >/dev/null 2>&1
					for ip in ${jsnval}; do
						printf '%s\t%s\n' "${ip}" "${item//_/.}" >>"${map_lookup}"
					done
					json_select ".."
				done
			fi

			# split the deduplicated IPs into batch requests of 100 IPs each,
			# the maximum the geo service accepts, capped at 15 requests per run
			#
			if [ -s "${map_lookup}" ]; then
				"${ban_awkcmd}" -F '\t' -v file="${map_jsn}" -v size="100" -v max="15" \
					'!seen[$1]++{if(cnt>=size*max){skip++;next};no=int(cnt++/size)+1;printf "%s\"%s\"",(chunk[no]++?", ":""),$1 >(file ".req." no)}END{for(i=1;i<=no;i++)close(file ".req." i);printf "%s %s\n",no+0,skip+0 >(file ".num")}' "${map_lookup}"
				chunk_no="$("${ban_catcmd}" "${map_jsn}.num" 2>>"${ban_errorlog}")"
				chunk_skip="${chunk_no#* }"
				chunk_no="${chunk_no%% *}"
				[ "${chunk_skip:-0}" -gt "0" ] && f_log "info" "geo lookup capped at 15 requests, ${chunk_skip} IPs left out of the map"
				cnt="1"
				while [ "${cnt}" -le "${chunk_no:-0}" ]; do
					(
						"${ban_fetchcmd}" ${ban_geoparm} "[ $("${ban_catcmd}" "${map_jsn}.req.${cnt}") ]" "${ban_geourl}" 2>>"${ban_errorlog}" |
							"${ban_jsoncmd}" -qe '@[*&&@.status="success"]' |
							"${ban_awkcmd}" -F '\t' 'NR==FNR{if(!($1 in feed))feed[$1]=$2;next}
								match($0,/"query"[ \t]*:[ \t]*"[^"]+"/){query=substr($0,RSTART,RLENGTH);sub(/^"query"[ \t]*:[ \t]*"/,"",query);sub(/"$/,"",query);if(query in feed)printf ",{\"%s\": %s}\n",feed[query],$0}' \
								"${map_lookup}" - >"${map_jsn}.rsp.${cnt}"
					) &
					[ "${cnt}" -ge "${ban_cores}" ] && wait -n
					cnt="$((cnt + 1))"
				done
				wait
				read -r geo_now _ <"/proc/uptime"
				printf '%s\n' "${geo_now%%.*}" >"${map_ts}"

				# assemble map data from the batch fragments
				#
				cnt="1"
				rsp_no="0"
				while [ "${cnt}" -le "${chunk_no:-0}" ]; do
					if [ -s "${map_jsn}.rsp.${cnt}" ]; then
						rsp_no="$((rsp_no + 1))"
						[ -s "${map_jsn}" ] || printf '%s' ",[{}" >>"${map_jsn}"
						"${ban_catcmd}" "${map_jsn}.rsp.${cnt}" >>"${map_jsn}"
					fi
					cnt="$((cnt + 1))"
				done
				[ "${rsp_no}" -lt "${chunk_no:-0}" ] && f_log "info" "$((chunk_no - rsp_no)) of ${chunk_no} geo requests returned no data"
				f_log "debug" "f_report  ::: geo requests: ${chunk_no:-0}, skipped IPs: ${chunk_skip:-0}, map data: $([ -s "${map_jsn}" ] && printf '%s' "yes" || printf '%s' "no")"
			fi
			"${ban_rmcmd}" -f "${map_lookup}" "${map_jsn}".req.* "${map_jsn}".rsp.* "${map_jsn}.num"
		elif [ "${ban_map}" = "1" ] && [ "${geo_skip}" = "1" ]; then
			f_log "debug" "f_report  ::: geo requests: 0, map data: reused"
		fi

		# text output preparation
		#
		if [ "${output}" != "json" ] && [ -s "${report_jsn}" ]; then
			json_init
			if json_load_file "${report_jsn}" >/dev/null 2>&1; then
				json_get_var timestamp "timestamp" >/dev/null 2>&1
				json_get_var autoadd_allow "autoadd_allow" >/dev/null 2>&1
				json_get_var autoadd_block "autoadd_block" >/dev/null 2>&1
				json_get_var sum_synflood "sum_synflood" >/dev/null 2>&1
				json_get_var sum_udpflood "sum_udpflood" >/dev/null 2>&1
				json_get_var sum_icmpflood "sum_icmpflood" >/dev/null 2>&1
				json_get_var sum_ctinvalid "sum_ctinvalid" >/dev/null 2>&1
				json_get_var sum_tcpinvalid "sum_tcpinvalid" >/dev/null 2>&1
				json_get_var sum_bcp38 "sum_bcp38" >/dev/null 2>&1
				json_get_var sum_sets "sum_sets" >/dev/null 2>&1
				json_get_var sum_setinbound "sum_setinbound" >/dev/null 2>&1
				json_get_var sum_setoutbound "sum_setoutbound" >/dev/null 2>&1
				json_get_var sum_cntelements "sum_cntelements" >/dev/null 2>&1
				json_get_var sum_cntinbound "sum_cntinbound" >/dev/null 2>&1
				json_get_var sum_cntoutbound "sum_cntoutbound" >/dev/null 2>&1
				json_get_var sum_setports "sum_setports" >/dev/null 2>&1
				json_get_var sum_setelements "sum_setelements" >/dev/null 2>&1
				{
					printf '%s\n%s\n%s\n' ":::" "::: banIP Set Statistics" ":::"
					printf '%s\n' "    Timestamp: ${timestamp}"
					printf '%s\n' "    ------------------------------"
					printf '%s\n' "    blocked syn-flood packets  : ${sum_synflood}"
					printf '%s\n' "    blocked udp-flood packets  : ${sum_udpflood}"
					printf '%s\n' "    blocked icmp-flood packets : ${sum_icmpflood}"
					printf '%s\n' "    blocked invalid ct packets : ${sum_ctinvalid}"
					printf '%s\n' "    blocked invalid tcp packets: ${sum_tcpinvalid}"
					printf '%s\n' "    blocked bcp38 packets      : ${sum_bcp38}"
					printf '%s\n' "    ---"
					printf '%s\n' "    auto-added IPs to allowlist: ${autoadd_allow}"
					printf '%s\n\n' "    auto-added IPs to blocklist: ${autoadd_block}"
					json_select "sets" >/dev/null 2>&1
					json_get_keys table_sets >/dev/null 2>&1
					table_sets="$(printf '%s\n' ${table_sets} | "${ban_sortcmd}")"
					if [ -n "${table_sets}" ]; then
						printf '%-25s%-15s%-24s%-24s%-28s%-24s\n' "    Set" "| Count   " "| Inbound (packets)" "| Outbound (packets)" "| Port/Protocol      " "| Elements (max. 50) "
						printf '%s\n' "    ---------------------+--------------+-----------------------+-----------------------+---------------------------+------------------------"
						for item in ${table_sets}; do
							printf '    %-21s' "${item//_/.}"
							json_select "${item}"
							json_get_keys set_details
							for detail in ${set_details}; do
								case "${detail}" in
								"cnt_elements")
									json_get_var jsnval "${detail}" >/dev/null 2>&1
									printf '%-15s' "| ${jsnval}"
									;;
								"cnt_inbound" | "cnt_outbound")
									json_get_var jsnval "${detail}" >/dev/null 2>&1
									[ -n "${jsnval}" ] && tmp_val=": ${jsnval}"
									;;
								"port")
									json_get_var jsnval "${detail}" >/dev/null 2>&1
									printf '%-28s' "| ${jsnval}"
									;;
								"set_elements")
									json_get_values jsnval "${detail}" >/dev/null 2>&1
									jsnval="${jsnval// /, }"
									printf '%-24s' "| ${jsnval:0:24}"
									jsnval="${jsnval:24}"
									while [ -n "${jsnval}" ]; do
										printf '\n%-25s%-15s%-24s%-24s%-28s%-24s' "" "|" "|" "|" "|" "| ${jsnval:0:24}"
										jsnval="${jsnval:24}"
									done
									;;
								*)
									json_get_var jsnval "${detail}" >/dev/null 2>&1
									printf '%-24s' "| ${jsnval}${tmp_val}"
									tmp_val=""
									;;
								esac
							done
							printf '\n'
							json_select ".."
						done
						printf '%s\n' "    ---------------------+--------------+-----------------------+-----------------------+---------------------------+------------------------"
						printf '%-25s%-15s%-24s%-24s%-28s%-24s\n' "    ${sum_sets}" "| ${sum_cntelements}" "| ${sum_setinbound} (${sum_cntinbound})" "| ${sum_setoutbound} (${sum_cntoutbound})" "| ${sum_setports}" "| ${sum_setelements}"
					fi
				} >>"${report_txt}"
			fi
		fi
	fi

	# output channel (text|json|mail)
	#
	case "${output}" in
	"text")
		[ -s "${report_txt}" ] && "${ban_catcmd}" "${report_txt}"
		;;
	"json")
		if [ "${ban_nftcount}" = "1" ] && [ "${ban_map}" = "1" ] && [ -s "${report_jsn}" ] && [ -s "${map_jsn}" ]; then
			jsn="$("${ban_catcmd}" "${report_jsn}" "${map_jsn}" 2>>"${ban_errorlog}")"
			[ -n "${jsn}" ] && printf '[%s]]\n' "${jsn}"
		else
			jsn="$("${ban_catcmd}" "${report_jsn}" 2>>"${ban_errorlog}")"
			[ -n "${jsn}" ] && printf '[%s]\n' "${jsn}"
		fi
		;;
	"mail")
		[ -n "${ban_mailreceiver}" ] && [ -x "${ban_mailcmd}" ] && f_mail
		;;
	"gen")
		printf '%s\n' "1" >"${ban_rundir}/banIP.report"
		;;
	esac
	: >"${report_txt}"
}

f_search() {
	local item table_sets ip proto cnt tmp_result result res input="${1}"

	# prepare result file
	#
	tmp_result="${ban_rundir}/banIP.search.tmp"
	result="${ban_rundir}/banIP.search"

	# validate input
	#
	case "${input}" in
	'' | *[!0-9A-Fa-f:/.]*)
		printf '%s\n%s\n%s\n' ":::" "::: no valid search input" ":::"
		printf '%s\n%s\n%s\n' ":::" "::: no valid search input" ":::" >"${result}"
		return
		;;
	esac

	# determine protocol via awk
	#
	res="$(printf '%s' "${input}" | "${ban_awkcmd}" '
	{
		if (match($0,/(([0-9]|[1-9][0-9]|1[0-9][0-9]|2[0-4][0-9]|25[0-5])\.){3}([0-9]|[1-9][0-9]|1[0-9][0-9]|2[0-4][0-9]|25[0-5])(\/([0-9]|[12][0-9]|3[012]))?[[:space:]]*$/)) {
			printf "v4 %s",substr($0,RSTART,RLENGTH)
		} else if (match($0,/(([0-9A-Fa-f]{0,4}:){1,7}[0-9A-Fa-f]{0,4}:?(\/([0-9]|[1-9][0-9]|1[01][0-9]|12[0-8]))?)/)) {
			printf "v6 %s",substr($0,RSTART,RLENGTH)
		}
	}')"
	proto="${res%% *}"
	ip="${res#* }"
	[ "${proto}" != "v4" ] && [ "${proto}" != "v6" ] && proto="" && ip=""

	# get relevant Sets
	#
	if [ -n "${proto}" ]; then
		table_sets="$("${ban_nftcmd}" -tj list sets inet 2>>"${ban_errorlog}" |
			"${ban_jsoncmd}" -qe "@.nftables[@.set.table=\"banIP\" && @.set.type=\"ip${proto}_addr\"].set.name")"
	else
		printf '%s\n%s\n%s\n' ":::" "::: no valid search input" ":::"
		printf '%s\n%s\n%s\n' ":::" "::: no valid search input" ":::" >"${result}"
		return
	fi

	# initial output
	#
	{
		printf '%s\n%s\n%s\n' ":::" "::: banIP Search" ":::"
		printf '    %s\n' "Looking for IP '${ip}' on $(date "+%Y-%m-%d %H:%M:%S")"
		printf '    %s\n' "---"
	} >"${tmp_result}"

	# search for IP in Sets
	#
	cnt="1"
	for item in ${table_sets}; do
		case "${item}" in
		*[!a-zA-Z0-9_.]*)
			continue
			;;
		esac
		(
			if "${ban_nftcmd}" get element inet banIP "${item}" "{ ${ip} }" >/dev/null 2>&1; then
				printf '    %s\n' "IP found in Set '${item}'" >"${tmp_result}.${item}"
			fi
		) &
		[ "${cnt}" -ge "${ban_cores}" ] && wait -n
		cnt="$((cnt + 1))"
	done
	wait

	# assemble search results from per-set fragments
	#
	for item in ${table_sets}; do
		if [ -s "${tmp_result}.${item}" ]; then
			"${ban_catcmd}" "${tmp_result}.${item}" >>"${tmp_result}"
			"${ban_rmcmd}" -f "${tmp_result}.${item}"
		fi
	done

	# output result
	#
	if ! "${ban_grepcmd}" -qm1 "found" "${tmp_result}"; then
		printf '    %s\n' "IP not found" >>"${tmp_result}"
	fi
	"${ban_mvcmd}" -f "${tmp_result}" "${result}"
	"${ban_catcmd}" "${result}"
}

# Set content
#
f_content() {
	local set_raw set_elements input="${1}" filter="${2}"

	# load config if not already done
	#
	[ -z "${ban_dev}" ] && f_conf

	# validate input
	#
	case "${input}" in
	"" | *[!a-zA-Z0-9_.]*)
		printf '%s\n%s\n%s\n' ":::" "::: no valid Set input" ":::"
		return
		;;
	esac

	case "${filter}" in
	"" | "false")
		filter="false"
		;;
	"true")
		filter="true"
		;;
	*)
		printf '%s\n%s\n%s\n' ":::" "::: no valid filter input" ":::"
		return
		;;
	esac

	# check if Set exists
	#
	if ! "${ban_nftcmd}" -t list set inet banIP "${input}" >/dev/null 2>&1; then
		printf '%s\n%s\n%s\n' ":::" "::: Set '${input}' not found" ":::"
		return
	fi

	# get Set content
	#
	set_raw="$("${ban_nftcmd}" -j list set inet banIP "${input}" 2>>"${ban_errorlog}")"
	if [ "${ban_nftcount}" = "1" ]; then
		if [ "${filter}" = "true" ]; then
			set_elements="$(printf '%s' "${set_raw}" | "${ban_jsoncmd}" -qe '@.nftables[*].set.elem[*][@.counter.packets>0].*' |
				"${ban_awkcmd}" 'NR%2==1{ip=$0;next}BEGIN{FS="[:,{}\"]+"}{print ip ", packets: "$4 }')"
		else
			set_elements="$(printf '%s' "${set_raw}" | "${ban_jsoncmd}" -qe '@.nftables[*].set.elem[*].elem["val","counter"]' |
				"${ban_awkcmd}" 'NR%2==1{ip=$0;next}BEGIN{FS="[:,{}\"]+"}{print ip ", packets: "$4 }')"
		fi
	else
		set_elements="$(printf '%s' "${set_raw}" | "${ban_jsoncmd}" -qe '@.nftables[*].set.elem[*]')"
	fi

	# output result
	#
	printf '%s\n%s\n%s\n' ":::" "::: banIP Set Content" ":::"
	printf '    %s\n' "List elements of the Set '${input}' on $(date "+%Y-%m-%d %H:%M:%S")"
	printf '    %s\n' "---"
	[ -n "${set_elements}" ] && printf '%s\n' "${set_elements}" || printf '    %s\n' "no elements in Set"
}

# escape html special characters, the output ends with a newline
#
f_html() {
	printf '%s\n' "${1}" | "${ban_sedcmd}" 's/&/\&amp;/g;s/</\&lt;/g;s/>/\&gt;/g'
}

# send status mail
#
f_mail() {
	local msmtp_debug

	# load mail template
	#
	if [ -r "${ban_mailtemplate}" ]; then
		. "${ban_mailtemplate}"
	else
		f_log "info" "no mail template"
	fi
	[ -z "${mail_text}" ] && f_log "info" "no mail content"
	[ "${ban_debug}" = "1" ] && msmtp_debug="--debug"

	# send mail
	#
	ban_mailhead="From: ${ban_mailsender}\nTo: ${ban_mailreceiver}\nSubject: ${ban_mailtopic}\nReply-to: ${ban_mailsender}\nMime-Version: 1.0\nContent-Type: text/html;charset=utf-8\nContent-Disposition: inline\n\n"
	{
		printf '%b' "${ban_mailhead}"
		printf '%s\n' "${mail_text}"
	} | "${ban_mailcmd}" --timeout=10 ${msmtp_debug} -a "${ban_mailprofile}" -- "${ban_mailreceiver}" >/dev/null 2>&1

	f_log "debug" "f_mail    ::: notification: ${ban_mailnotification}, template: ${ban_mailtemplate}, profile: ${ban_mailprofile}, receiver: ${ban_mailreceiver}, rc: ${?}"
}

# handle unexpected service exits
#
f_exit() {
	trap - EXIT
	if [ "$("${ban_catcmd}" "${ban_pidfile}" 2>/dev/null)" = "${$}" ]; then
		f_log "err" "banIP service terminated unexpectedly"
	fi
}

# trigger a Set cache refresh of the log monitor (separate procd instance)
#
f_monrefresh() {
	local stamp

	read -r stamp _ <"/proc/uptime"
	printf '%s\n' "${stamp}" 2>/dev/null >"${ban_monfile}"
}

# prepare the log monitor instance (called by start_service of the init script),
# returns 0 if the instance should be registered, otherwise an existing instance is removed
#
f_monprep() {
	local log_type rs us term_map term_rec term_pat term_cnt term_err term_rc

	# determine log reader type
	#
	if [ -f "${ban_logreadfile}" ] && [ -x "${ban_logreadcmd}" ] && [ "${ban_logreadcmd##*/}" = "tail" ]; then
		log_type="tail"
	elif [ -x "${ban_logreadcmd}" ] && [ "${ban_logreadcmd##*/}" = "logread" ]; then
		log_type="logread"
	fi

	# validate the log terms, 'logread -e' silently drops its filter if the combined regex can't be compiled,
	# terms matching an empty line (e.g. '.*' or 'a\|') would pass every log line, back-references get renumbered in the combined regex
	#
	if [ -n "${ban_logterm_map}" ]; then
		rs="$(printf '\036')"
		us="$(printf '\037')"
		term_map="${ban_logterm_map}"
		term_cnt="0"
		ban_logterm=""
		ban_logterm_map=""
		while [ -n "${term_map}" ]; do
			term_rec="${term_map%%"${rs}"*}"
			term_map="${term_map#*"${rs}"}"
			term_pat="${term_rec#*"${us}"}"
			term_cnt="$((term_cnt + 1))"
			term_err="$(printf '\n' | "${ban_grepcmd}" -q -e "${term_pat}" 2>&1)"
			term_rc="${?}"
			if [ -n "${term_err}" ]; then
				f_log "info" "skip invalid log term #${term_cnt} '${term_pat}'"
				continue
			elif [ "${term_rc}" = "0" ]; then
				f_log "info" "skip log term #${term_cnt} '${term_pat}', it matches an empty line"
				continue
			fi
			if printf '%s' "${term_pat}" | "${ban_grepcmd}" -qE '(^|[^\\])(\\\\)*\\[1-9]'; then
				f_log "info" "skip log term #${term_cnt} '${term_pat}', back-references are not supported"
				continue
			fi
			ban_logterm="${ban_logterm:+${ban_logterm}\\|}${term_pat}"
			ban_logterm_map="${ban_logterm_map}${term_rec}${rs}"
		done
	fi

	# the log monitor needs a valid log reader and at least one valid log term
	#
	if [ "${ban_enabled}" = "1" ] && [ -n "${log_type}" ] && [ -n "${ban_logterm}" ] && [ "${ban_loglimit}" != "0" ]; then
		return 0
	else
		if [ "${ban_enabled}" = "1" ] && [ "${ban_loglimit}" != "0" ]; then
			f_log "info" "no valid log reader or log terms, banIP log service not started"
		fi
		if "${ban_ubuscmd}" -S call service list '{"name":"banip"}' 2>/dev/null | "${ban_jsoncmd}" -ql1 -e '@.banip.instances["banip-monitor"]' >/dev/null; then
			"${ban_ubuscmd}" -S call service delete '{"name":"banip","instance":"banip-monitor"}' >/dev/null 2>&1
		fi
		return 1
	fi
}

# log monitor (sub-command 'monitor' of the service script, separate procd instance 'banip-monitor'),
# the log terms are validated by f_monprep and passed via the instance environment
#
f_monitor() {
	local nft_expiry ip proto rdap_log rdap_rc rdap_start rdap_end rdap_range rdap_regex rdap_country rdap_nic rdap_info log_type allow_v4 allow_v6 block_v4 block_v6
	local file cache_ts date_stamp time_now time_elapsed cache_interval rdap_interval rdap_tsfile rdap_lock rdap_jobs
	local rdap_ts block_cache block_cache_limit block_cache_cnt monitor_set mon_stamp cache_stamp pid

	# intervals for periodic cache refresh and RDAP queries
	#
	cache_interval=300
	rdap_interval=2
	rdap_tsfile="${ban_rundir}/banIP_rdap_ts"
	printf '%s' "0" >"${rdap_tsfile}"

	# determine the allowlist Set used by the monitor
	#
	if [ "${ban_allowlistonly}" = "1" ] && [ "${ban_monitorallowed}" = "1" ]; then
		monitor_set="allowlist.local"
	else
		monitor_set="allowlist"
	fi

	# determine log reader type
	#
	if [ -f "${ban_logreadfile}" ] && [ -x "${ban_logreadcmd}" ] && [ "${ban_logreadcmd##*/}" = "tail" ]; then
		log_type="tail"
	elif [ -x "${ban_logreadcmd}" ] && [ "${ban_logreadcmd##*/}" = "logread" ]; then
		log_type="logread"
	fi

	# validated log terms (f_monprep)
	#
	ban_logterm="${ban_monterm}"
	ban_logterm_map="${ban_montermmap}"

	# start log monitoring
	#
	if [ -n "${log_type}" ] && [ -n "${ban_logterm}" ]; then

		# wait for the banIP Sets, they are set up by the banIP service run
		#
		while ! "${ban_nftcmd}" -t list chain inet banIP _reject >/dev/null 2>&1 || {
			pid=""
			read -r pid 2>/dev/null <"${ban_pidfile}"
			[ -n "${pid}" ] && [ -d "/proc/${pid}" ]
		}; do
			sleep 1
		done
		f_log "info" "start banIP log service (${ban_logreadcmd})"

		# determine nft timeout expression and cache interval
		#
		if printf '%s' "${ban_nftexpiry}" | "${ban_grepcmd}" -qE '^([1-9][0-9]*(ms|s|m|h|d))+$'; then
			nft_expiry="timeout ${ban_nftexpiry}"
			cache_interval="$(printf '%s' "${ban_nftexpiry}" | "${ban_awkcmd}" '{
				s = 0
				str = $0
				while (match(str, /([0-9]+)(ms|s|m|h|d)/, a)) {
					if      (a[2] == "ms") s += a[1] / 1000
					else if (a[2] == "s")  s += a[1]
					else if (a[2] == "m")  s += a[1] * 60
					else if (a[2] == "h")  s += a[1] * 3600
					else if (a[2] == "d")  s += a[1] * 86400
					str = substr(str, RSTART + RLENGTH)
				}
				interval = int(s / 2)
				if (interval < 30) interval = 30
				if (interval > 300) interval = 300
				printf "%d", interval
			}')"
		fi

		# helper function to extract space-padded bare IPs/CIDRs from nft set listing
		#
		nft_cache() {
			"${ban_nftcmd}" list set inet banIP "${1}" 2>/dev/null |
				"${ban_awkcmd}" '{gsub(/[,{}]/, " "); for(i=1;i<=NF;i++) if($i~/^[0-9A-Fa-f].*[.:]/) printf " %s ",$i}'
		}

		# retrieve/cache current allowlist/blocklist content
		#
		allow_v4="$(nft_cache "${monitor_set}.v4")"
		allow_v6="$(nft_cache "${monitor_set}.v6")"
		block_v4="$(nft_cache blocklist.v4)"
		block_v6="$(nft_cache blocklist.v6)"

		# initial cache timestamps and datestamp
		#
		cache_stamp=""
		read -r cache_stamp 2>/dev/null <"${ban_monfile}"
		read -r cache_ts _ <"/proc/uptime"
		cache_ts="${cache_ts%%.*}"
		date_stamp="$(date "+%Y-%m-%d %H:%M:%S")"
		block_cache=""
		block_cache_limit="500"
		block_cache_cnt="0"

		# clean up stale RDAP lock/done markers from previous runs
		#
		"${ban_rmcmd}" -f "${ban_rdapfile}".*

		# log monitoring loop
		# awk handles IP extraction, counting and threshold detection internally,
		# only IPs reaching ban_logcount are emitted as "BLOCK ip proto" to the shell loop
		#
		{
			case "${log_type}" in
			tail)
				"${ban_logreadcmd}" -qf "${ban_logreadfile}" 2>/dev/null |
					"${ban_grepcmd}" -e "${ban_logterm}" 2>/dev/null
				;;
			logread)
				"${ban_logreadcmd}" -fe "${ban_logterm}" 2>/dev/null
				;;
			esac
		} | ban_logterm_map="${ban_logterm_map}" "${ban_awkcmd}" -v threshold="${ban_logcount}" -v limit=5000 "${ban_awkvalid}"'
			function valid_ip(c) {
				return (c ~ /\./) ? valid4(c) : valid6(tolower(c))
			}
			function pick_ip(s, mode, m, res, c, pre, post, last) {
				res = ""
				last = " "
				while (match(s, /([0-9]{1,3}\.){3}[0-9]{1,3}|([A-Fa-f0-9]{0,4}:){2,7}[A-Fa-f0-9]{0,4}/, m)) {
					c = m[0]
					pre = (RSTART > 1) ? substr(s, RSTART - 1, 1) : last
					last = substr(c, length(c), 1)
					post = substr(s, RSTART + RLENGTH, 2)
					s = substr(s, RSTART + RLENGTH)
					if (c ~ /^:[^:]/) {
						c = substr(c, 2)
						pre = ":"
					}
					if (c ~ /[^:]:$/) c = substr(c, 1, length(c) - 1)
					if (pre ~ /[A-Za-z0-9_]/ || post ~ /^[A-Za-z0-9_]/ || (c ~ /\./ && post ~ /^\.[0-9]/) || !valid_ip(c)) continue
					res = c
					if (mode == "first") break
				}
				return res
			}
			function anchor_for(line, k) { for (k = 1; k <= nterm; k++) if (line ~ pat[k]) return anc[k]; return "last" }
			# translate a log term (POSIX BRE incl. the \| \+ \? extensions, as used by logread/grep -e)
			# into a gawk ERE, returns "" for back-references and unterminated bracket expressions,
			# both are already rejected by the log term validation
			#
			function bre2ere(b, e, i, j, k, n, c, d, st) {
				e = ""
				n = length(b)
				i = 1
				st = 1
				while (i <= n) {
					c = substr(b, i, 1)
					if (c == "[") {
						j = i + 1
						if (substr(b, j, 1) == "^") j++
						if (substr(b, j, 1) == "]") j++
						while (j <= n && substr(b, j, 1) != "]") {
							d = substr(b, j + 1, 1)
							if (substr(b, j, 1) == "[" && d != "" && index(":.=", d)) {
								k = index(substr(b, j + 2), d "]")
								j = k ? j + k + 3 : n + 1
							} else {
								j++
							}
						}
						if (j > n) return ""
						d = substr(b, i, j - i + 1)
						gsub(/\\/, "\\\\", d)
						e = e d
						i = j + 1
						st = 0
						continue
					}
					if (c == "\\") {
						d = substr(b, i + 1, 1)
						if (d == "" || d ~ /[1-9]/) return ""
						if (index("(){}|+?", d)) {
							e = e d
							st = (d == "(" || d == "|")
						} else {
							e = e c d
							st = 0
						}
						i += 2
						continue
					}
					if (c == "^") {
						e = e (st ? "^" : "\\^")
						i++
						continue
					}
					if (c == "*" && st) {
						e = e "\\*"
					} else if (c == "$") {
						d = substr(b, i + 1, 2)
						e = e ((i == n || d == "\\)" || d == "\\|") ? "$" : "\\$")
					} else if (index("+?|{}()", c)) {
						e = e "\\" c
					} else {
						e = e c
					}
					st = 0
					i++
				}
				return e
			}
			BEGIN {
				unique = 0
				map = ENVIRON["ban_logterm_map"]
				n = split(map, recs, "\036")
				nterm = 0
				all_last = 1
				for (i = 1; i <= n; i++) {
					if (recs[i] == "") continue
					split(recs[i], f, "\037")
					ere = bre2ere(f[2])
					if (ere == "") continue
					nterm++
					anc[nterm] = f[1]
					pat[nterm] = ere
					if (f[1] != "last") all_last = 0
				}
			}
			{
				pos = all_last ? "last" : anchor_for($0)
				$0 = gensub(/(^|[^A-Fa-f0-9:])::[Ff]{4}:(([0-9]{1,3}\.){3}[0-9]{1,3})/, "\\1\\2", "g", $0)
				$0 = gensub(/\[AF_INET6?\]([^ ]+):[0-9]+/, " \\1", "g", $0)
				sub(/\]:[0-9]+/, "]", $0)
				gsub(/[<>[\]]/, "", $0)
				ip = ""
				proto = ""
				cand = pick_ip($0, pos)
				if (cand ~ /\./) {
					if (cand !~ /^127\./ && cand !~ /^0\./) {
						ip = cand
						proto = ".v4"
					}
				} else if (cand ~ /:/) {
					if (cand !~ /^[0:]*(:0*1)?$/) {
						ip = cand
						proto = ".v6"
					}
				}
				if (!ip) {
					next
				}
				cnt[ip]++
				if (cnt[ip] == 1) {
					unique++
					if (unique >= limit) {
						delete cnt
						unique = 0
						print "RESET"
						fflush()
					}
				}
				if (cnt[ip] == threshold) {
					print "BLOCK " ip " " proto
					fflush()
					delete cnt[ip]
					unique--
				}
			}' | while read -r action ip proto; do

			# process only BLOCK/RESET actions emitted by awk
			#
			case "${action}" in
			BLOCK)
				f_log "debug" "f_monitor ::: block request for IP '${ip}' (protocol: IP${proto})"

				# refresh all caches after a banIP run or an uplink change (f_monrefresh),
				# periodic refresh of the blocklist cache (only on BLOCK events to reduce /proc/uptime reads)
				#
				mon_stamp=""
				read -r mon_stamp 2>/dev/null <"${ban_monfile}"
				read -r time_now _ <"/proc/uptime"
				time_now="${time_now%%.*}"
				if [ "${mon_stamp}" != "${cache_stamp}" ]; then
					allow_v4="$(nft_cache "${monitor_set}.v4")"
					allow_v6="$(nft_cache "${monitor_set}.v6")"
					block_v4="$(nft_cache blocklist.v4)"
					block_v6="$(nft_cache blocklist.v6)"
					date_stamp="$(date "+%Y-%m-%d %H:%M:%S")"
					cache_stamp="${mon_stamp}"
					cache_ts="${time_now}"
					block_cache=""
					block_cache_cnt="0"
					"${ban_rmcmd}" -f "${ban_rdapfile}".*.done
					f_log "debug" "f_monitor ::: refreshed all monitor caches at ${date_stamp}"
				elif [ "$((time_now - cache_ts))" -ge "${cache_interval}" ]; then
					block_v4="$(nft_cache blocklist.v4)"
					block_v6="$(nft_cache blocklist.v6)"
					date_stamp="$(date "+%Y-%m-%d %H:%M:%S")"
					cache_ts="${time_now}"
					block_cache=""
					block_cache_cnt="0"
					"${ban_rmcmd}" -f "${ban_rdapfile}".*.done
					f_log "debug" "f_monitor ::: refreshed monitor cache at ${date_stamp}"
				fi

				# fast exact string match against cached Set content
				#
				case "${proto}" in
				.v4)
					case "${allow_v4} ${block_v4} ${block_cache}" in
					*" ${ip} "*)
						f_log "debug" "f_monitor ::: skip IP '${ip}', found in cached IP${proto} Sets"
						continue
						;;
					esac
					;;
				.v6)
					case "${allow_v6} ${block_v6} ${block_cache}" in
					*" ${ip} "*)
						f_log "debug" "f_monitor ::: skip IP '${ip}', found in cached IP${proto} Sets"
						continue
						;;
					esac
					;;
				esac

				# CIDR-aware allowlist lookup (only at block-time, not every IP)
				#
				if "${ban_nftcmd}" get element inet banIP "${monitor_set}${proto}" { ${ip} } >/dev/null 2>&1; then
					block_cache_cnt="$((block_cache_cnt + 1))"
					if [ "${block_cache_cnt}" -ge "${block_cache_limit}" ]; then
						block_cache=""
						block_cache_cnt="1"
						f_log "debug" "f_monitor ::: refreshed local monitor cache at ${date_stamp}"
					fi
					block_cache="${block_cache} ${ip} "
					f_log "debug" "f_monitor ::: skip IP '${ip}', found via ${monitor_set}${proto} CIDR lookup"
					continue
				fi

				# try to add IP to the blocklist Set with appropriate expiry
				#
				if "${ban_nftcmd}" add element inet banIP "blocklist${proto}" { ${ip} ${nft_expiry} } >/dev/null 2>&1; then
					block_cache_cnt="$((block_cache_cnt + 1))"
					if [ "${block_cache_cnt}" -ge "${block_cache_limit}" ]; then
						block_cache=""
						block_cache_cnt="1"
						f_log "debug" "f_monitor ::: refreshed local monitor cache at ${date_stamp}"
					fi
					block_cache="${block_cache} ${ip} "

					# flush the conntrack entries of this IP, the established/related shortcut keeps running sessions alive otherwise.
					#
					case "${ip}" in
					*.* | *:*)
						printf '%s\n' "${ip}" 2>/dev/null >"/proc/net/nf_conntrack"
						;;
					esac
					f_log "info" "add IP '${ip}' (cnt: ${ban_logcount}, expiry: ${ban_nftexpiry:-"0"}) to blocklist${proto} Set"
				else
					f_log "info" "failed to add IP '${ip}' to blocklist${proto} Set with rc '${?}'"
					continue
				fi

				# RDAP subnet lookup with rate limiting (background, non-blocking)
				#
				if [ "${ban_autoblocksubnet}" = "1" ]; then

					# per-IP dedup — skip if already in-flight or completed
					#
					rdap_lock="${ban_rdapfile}.${ip}.lock"
					if [ ! -f "${rdap_lock}" ] && [ ! -f "${ban_rdapfile}.${ip}.done" ]; then

						# global job limit — max. concurrent RDAP subshells (ban_cores),
						# to avoid excessive load and potential DoS against RDAP service when multiple IPs are blocked in a short time frame
						#
						rdap_jobs=0
						for file in "${ban_rdapfile}".*.lock; do
							[ -e "${file}" ] || continue
							rdap_jobs="$((rdap_jobs + 1))"
						done

						# only spawn new RDAP subshell if current number of in-flight RDAP lookups is below ban_cores limit
						#
						if [ "${rdap_jobs}" -lt "${ban_cores}" ]; then
							: >"${rdap_lock}"
							( 
								# rate limiting via shared timestamp file
								#
								(
									"${ban_flockcmd}" -x 9
									read -r rdap_ts <"${rdap_tsfile}" 2>/dev/null
									rdap_ts="${rdap_ts:-0}"
									read -r time_now _ <"/proc/uptime"
									time_now="${time_now%%.*}"
									time_elapsed=$((time_now - rdap_ts))
									if [ "${time_elapsed}" -lt "${rdap_interval}" ]; then
										sleep "$((rdap_interval - time_elapsed))"
									fi
									read -r rdap_ts _ <"/proc/uptime"
									rdap_ts="${rdap_ts%%.*}"
									printf '%s' "${rdap_ts}" >"${rdap_tsfile}"
								) 9>"${rdap_tsfile}.lock"
								: >"${ban_rdapfile}.${ip}"
								rdap_log="$("${ban_fetchcmd}" ${ban_rdapparm} "${ban_rdapfile}.${ip}" "${ban_rdapurl}${ip}" 2>&1)"
								rdap_rc="${?}"

								# process RDAP response if valid JSON with expected content, otherwise log error
								#
								if [ "${rdap_rc}" = "0" ] && [ -s "${ban_rdapfile}.${ip}" ]; then
									rdap_start="$("${ban_jsoncmd}" -i "${ban_rdapfile}.${ip}" -qe '@.startAddress')"
									rdap_end="$("${ban_jsoncmd}" -i "${ban_rdapfile}.${ip}" -qe '@.endAddress')"
									rdap_country="$("${ban_jsoncmd}" -i "${ban_rdapfile}.${ip}" -qe '@.country')"
									[ -z "${rdap_country}" ] && rdap_country="$("${ban_jsoncmd}" -l1 -i "${ban_rdapfile}.${ip}" -qe '@.entities[@.roles[*]="registrant"].vcardArray[1][@[0]="adr"][3][6]')"
									case "${rdap_country}" in
									[A-Z][A-Z]) ;;
									*)
										[ -z "${rdap_country}" ] && rdap_country="$("${ban_jsoncmd}" -l1 -i "${ban_rdapfile}.${ip}" -qe '@.entities[@.roles[*]="registrant"].vcardArray[1][@[0]="adr"][1].label')"
										rdap_country="$("${ban_awkcmd}" -F'\t' -v n="${rdap_country}" 'BEGIN{c=split(n,a,"\n");n=tolower(a[c])}n!=""&&tolower($3)==n{printf "%s",toupper($1);exit}' "${ban_countryfile}" 2>/dev/null)"
										;;
									esac
									rdap_nic="$("${ban_jsoncmd}" -i "${ban_rdapfile}.${ip}" -qe '@.port43')"
									rdap_nic="${rdap_nic#whois.}"
									rdap_info="${rdap_country:-"-"}, ${rdap_nic:-"-"}"

									# if RDAP response contains a valid address range (RFC 9083 startAddress/endAddress),
									# add the entire range as a single interval element to blocklist set with same expiry as individual IP
									#
									rdap_range=""
									rdap_regex=""
									case "${rdap_start}-${rdap_end}" in
									"-"* | "::"* | "127."* | "0."* | "fe80:"* | *[!0-9A-Fa-f.:-]*) ;;
									*)
										if [ "${proto}" = ".v4" ]; then
											rdap_regex='^[0-9]{1,3}(\.[0-9]{1,3}){3}-[0-9]{1,3}(\.[0-9]{1,3}){3}$'
										elif [ "${proto}" = ".v6" ]; then
											rdap_regex='^[0-9A-Fa-f:]*:[0-9A-Fa-f:]*-[0-9A-Fa-f:]*:[0-9A-Fa-f:]*$'
										fi
										if [ -n "${rdap_regex}" ]; then
											printf '%s' "${rdap_start}-${rdap_end}" | "${ban_grepcmd}" -qE "${rdap_regex}" && rdap_range="${rdap_start}-${rdap_end}"
										fi
										;;
									esac
									# the range must contain the IP and is limited to one /24 (IPv4) resp. /48 (IPv6),
									# larger ranges fall back to the /24 resp. /64 of the IP
									#
									if [ -n "${rdap_range}" ]; then
										rdap_range="$(printf '%s %s %s %s\n' "${ip}" "${rdap_start}" "${rdap_end}" "${proto}" | "${ban_awkcmd}" '
											function k4(a, o, i) {
												if (split(a, o, ".") != 4) return ""
												for (i = 1; i <= 4; i++) if (o[i] !~ /^[0-9]{1,3}$/ || o[i] > 255) return ""
												return sprintf("%03d%03d%03d%03d", o[1], o[2], o[3], o[4])
											}
											function k6(a, h, n, i, l, r, nl, nr, L, R, out) {
												a = tolower(a)
												if (gsub(/::/, "&", a) > 1 || a ~ /:::/) return ""
												if (index(a, "::")) {
													l = substr(a, 1, index(a, "::") - 1)
													r = substr(a, index(a, "::") + 2)
													nl = (l == "") ? 0 : split(l, L, ":")
													nr = (r == "") ? 0 : split(r, R, ":")
													if (nl + nr > 7) return ""
													n = 0
													for (i = 1; i <= nl; i++) h[++n] = L[i]
													for (i = 1; i <= 8 - nl - nr; i++) h[++n] = "0"
													for (i = 1; i <= nr; i++) h[++n] = R[i]
												} else if (split(a, h, ":") != 8) {
													return ""
												}
												out = ""
												for (i = 1; i <= 8; i++) {
													if (h[i] !~ /^[0-9a-f]{1,4}$/) return ""
													out = out sprintf("%4s", h[i])
												}
												gsub(/ /, "0", out)
												return out
											}
											{
												if ($4 == ".v4") {
													ki = k4($1); ks = k4($2); ke = k4($3); pl = 9
												} else {
													ki = k6($1); ks = k6($2); ke = k6($3); pl = 12
												}
												if (ki == "" || ks == "" || ke == "" || ks > ke || ki < ks || ki > ke) exit
												if (substr(ks, 1, pl) == substr(ke, 1, pl)) {
													print $2 "-" $3
												} else if ($4 == ".v4") {
													split($1, o, ".")
													print o[1] "." o[2] "." o[3] ".0/24"
												} else {
													n = 0
													for (i = 0; i < 4; i++) {
														g = substr(ki, i * 4 + 1, 4)
														sub(/^0+/, "", g)
														G[++n] = (g == "" ? "0" : g)
													}
													while (n > 0 && G[n] == "0") n--
													for (i = 1; i <= n; i++) net = net G[i] ":"
													print (n ? net ":/64" : "::/64")
												}
											}')"
									fi
									if [ -n "${rdap_range}" ]; then
										case "${rdap_range}" in
										*/*) rdap_info="${rdap_info:-"n/a"}, capped from '${rdap_start}-${rdap_end}'" ;;
										esac
										if "${ban_nftcmd}" add element inet banIP "blocklist${proto}" { ${rdap_range} ${nft_expiry} } >/dev/null 2>&1; then
											f_log "info" "add IP range '${rdap_range}' (source: ${rdap_info:-"n/a"} ::: expiry: ${ban_nftexpiry:-"-"}) to blocklist${proto} set"
										else
											f_log "info" "failed to add IP range '${rdap_range}' to blocklist${proto} set with rc '${?}'"
										fi
									else
										rdap_start="${rdap_start%%[!0-9A-Fa-f.:]*}"
										rdap_end="${rdap_end%%[!0-9A-Fa-f.:]*}"
										f_log "info" "no valid rdap range (start: ${rdap_start:-"-"}/end: ${rdap_end:-"-"}) for IP '${ip}'"
									fi
								else
									f_log "info" "rdap request failed (rc: ${rdap_rc:-"-"}/log: ${rdap_log:-"-"}) for IP '${ip}'"
								fi
								: >"${ban_rdapfile}.${ip}.done"
								"${ban_rmcmd}" -f "${ban_rdapfile}.${ip}" "${rdap_lock}"
							) &
						fi
					fi
				fi

				# persist to local blocklist file if no expiry
				#
				if [ -z "${ban_nftexpiry}" ] && [ "${ban_autoblocklist}" = "1" ] && ! "${ban_grepcmd}" -q "^${ip}[[:space:]]" "${ban_blocklist}"; then
					printf '%-45s%s\n' "${ip}" "# added on ${date_stamp}" >>"${ban_blocklist}"
					f_log "info" "add IP '${ip}' to local blocklist"
				fi
				;;
			RESET)
				f_log "debug" "monitor counter limit reached (5000 unique IPs), awk reset"
				;;
			esac
		done
	else
		f_log "info" "no valid log reader or log terms, banIP log service not started"
		return 1
	fi
}

# reference required system utilities
#
ban_awkcmd="$(f_cmd gawk)"
ban_catcmd="$(f_cmd cat)"
ban_grepcmd="$(f_cmd grep)"
ban_jsoncmd="$(f_cmd jsonfilter)"
ban_logcmd="$(f_cmd logger)"
ban_lookupcmd="$(f_cmd nslookup)"
ban_mailcmd="$(f_cmd msmtp optional)"
ban_nftcmd="$(f_cmd nft)"
ban_pgrepcmd="$(f_cmd pgrep)"
ban_xargscmd="$(f_cmd xargs)"
ban_flockcmd="$(f_cmd flock)"
ban_sedcmd="$(f_cmd sed)"
ban_tailcmd="$(f_cmd tail)"
ban_ubuscmd="$(f_cmd ubus)"
ban_zcatcmd="$(f_cmd zcat)"
ban_gzipcmd="$(f_cmd gzip)"
ban_sortcmd="$(f_cmd sort)"
ban_wccmd="$(f_cmd wc)"
ban_mvcmd="$(f_cmd mv)"
ban_rmcmd="$(f_cmd rm)"

# initial sourcing
#
if [ -r "/lib/functions.sh" ] && [ -r "/lib/functions/network.sh" ] && [ -r "/usr/share/libubox/jshn.sh" ]; then
	. "/lib/functions.sh"
	. "/lib/functions/network.sh"
	. "/usr/share/libubox/jshn.sh"
else
	f_log "emerg" "system libraries not found"
fi

# initial system check
#
[ -S "/var/run/ubus/ubus.sock" ] && f_system

if [ -n "${ban_action}" ] && [ "${ban_action}" != "stop" ]; then
	[ ! -d "/etc/banip" ] && f_log "err" "no banIP config directory"
	[ ! -r "/etc/config/banip" ] && f_log "err" "no banIP config"
	if [ "$(uci_get banip global ban_enabled)" = "0" ]; then
		"${ban_nftcmd}" delete table inet banIP >/dev/null 2>&1
		[ -s "${ban_rtfile}" ] && f_genstatus "disabled"
		f_log "info" "banIP is currently disabled, please set the config option 'ban_enabled' to '1' to use this service"
		f_rmdir "${ban_tmpdir}"
		f_rmpid
		"${ban_rmcmd}" -rf "${ban_lock}"
		exit 0
	fi
fi
