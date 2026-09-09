#!/bin/sh
# Copyright 2016-2017 Dan Luedtke <mail@danrl.com>
# Copyright (C) 2026 Karen Khachatryan <karen0734@gmail.com>
# Licensed to the public under the Apache License 2.0.
# shellcheck disable=SC2317

AWG=/usr/bin/awg
if [ ! -x $AWG ]; then
	logger -t "amneziawg" "error: missing amneziawg-tools (${AWG})"
	exit 0
fi

[ -n "$INCLUDE_ONLY" ] || {
	. /lib/functions.sh
	. ../netifd-proto.sh
	init_proto "$@"
}

proto_amneziawg_init_config() {
	renew_handler=1
	peer_detect=1

	proto_config_add_string "private_key"
	proto_config_add_int "listen_port"
	proto_config_add_int "mtu"
	proto_config_add_string "fwmark"
	proto_config_add_string "addresses"

	# AmneziaWG specific parameters
	local awg_opt

	for awg_opt in awg_jc awg_jmin awg_jmax awg_s1 awg_s2 awg_s3 \
		awg_s4; do
		proto_config_add_int "${awg_opt}"
	done

	for awg_opt in awg_h1 awg_h2 awg_h3 awg_h4 awg_i1 awg_i2 \
		awg_i3 awg_i4 awg_i5 awg_header_protection_key awg_content_padding_addition awg_rekey_after_time \
		awg_rekey_timeout awg_reject_after_time awg_keepalive_timeout awg_max_handshake_attempts; do
		proto_config_add_string "${awg_opt}"
	done

	for awg_opt in awg_random_trailers awg_disable_cookies; do
		proto_config_add_boolean "${awg_opt}"
	done

	available=1
	no_proto_task=1
}

ensure_key_is_generated() {
	local private_key
	private_key="$(uci get network."$1".private_key)"

	if [ "$private_key" = "generate" ] || [ -z "$private_key" ]; then
		private_key="$("${AWG}" genkey)"
		uci -q set network."$1".private_key="$private_key" && \
			uci -q commit network
	fi
}

proto_amneziawg_setup() {
	local config="$1"

	local private_key listen_port mtu fwmark addresses ip6prefix nohostroute tunlink

	# AmneziaWG specific parameters
	local awg_jc awg_jmin awg_jmax awg_s1 awg_s2 \
		awg_s3 awg_s4 awg_h1 awg_h2 awg_h3 \
		awg_h4 awg_i1 awg_i2 awg_i3 awg_i4 \
		awg_i5 awg_header_protection_key awg_content_padding_addition awg_rekey_after_time awg_rekey_timeout \
		awg_reject_after_time awg_keepalive_timeout awg_max_handshake_attempts awg_random_trailers awg_disable_cookies \
		awg_opt awg_setting awg_name

	ensure_key_is_generated "${config}"

	config_load network
	config_get private_key "${config}" "private_key"
	config_get listen_port "${config}" "listen_port"
	config_get addresses "${config}" "addresses"
	config_get mtu "${config}" "mtu"
	config_get fwmark "${config}" "fwmark"
	config_get ip6prefix "${config}" "ip6prefix"
	config_get nohostroute "${config}" "nohostroute"
	config_get tunlink "${config}" "tunlink"

	# AmneziaWG specific parameters
	for awg_opt in awg_jc awg_jmin awg_jmax awg_s1 awg_s2 awg_s3 \
		awg_s4 awg_h1 awg_h2 awg_h3 awg_h4 awg_i1 \
		awg_i2 awg_i3 awg_i4 awg_i5 awg_header_protection_key awg_content_padding_addition \
		awg_rekey_after_time awg_rekey_timeout awg_reject_after_time awg_keepalive_timeout awg_max_handshake_attempts; do
		config_get "${awg_opt}" "${config}" "${awg_opt}"
	done

	for awg_opt in awg_random_trailers awg_disable_cookies; do
		config_get_bool "${awg_opt}" "${config}" "${awg_opt}" ""
	done

	# AmneziaWG specific parameters
	if [ -n "${awg_jmin}" ] && [ -n "${awg_jmax}" ] && [ "${awg_jmin}" -gt "${awg_jmax}" ]; then
		logger -t "amneziawg" "error: awg_jmin (${awg_jmin}) must not be greater than awg_jmax (${awg_jmax})"
		proto_setup_failed "${config}"
		exit 1
	fi

	local awg_padding awg_value
	if [ -n "${awg_header_protection_key}" ]; then
		for awg_padding in awg_s1 awg_s2 awg_s3 awg_s4; do
			config_get awg_value "${config}" "${awg_padding}"

			if [ -z "${awg_value}" ] || [ "${awg_value}" -lt 12 ]; then
				logger -t "amneziawg" "error: ${awg_padding} must be at least 12 when awg_header_protection_key is set"
				proto_setup_failed "${config}"
				exit 1
			fi
		done
	fi

	# Add the link only if it didn't already exist
	ip -br link show "${config}" >/dev/null 2>&1 || ip link add dev "${config}" type amneziawg

	[ -n "${mtu}" ] && ip link set mtu "${mtu}" dev "${config}"

	proto_init_update "${config}" 1

	# Build AmneziaWG configuration entirely in memory
	local awg_config="[Interface]\n"
	awg_config="${awg_config}PrivateKey=${private_key}\n"
	[ -n "${listen_port}" ]	&& awg_config="${awg_config}ListenPort=${listen_port}\n"
	[ -n "${fwmark}" ]		&& awg_config="${awg_config}FwMark=${fwmark}\n"

	# AmneziaWG specific parameters
	for awg_setting in awg_jc:Jc awg_jmin:Jmin awg_jmax:Jmax awg_s1:S1 \
		awg_s2:S2 awg_s3:S3 awg_s4:S4 awg_h1:H1 \
		awg_h2:H2 awg_h3:H3 awg_h4:H4 awg_i1:I1 \
		awg_i2:I2 awg_i3:I3 awg_i4:I4 awg_i5:I5 \
		awg_header_protection_key:HeaderProtectionKey awg_content_padding_addition:ContentPaddingAddition awg_rekey_after_time:RekeyAfterTime awg_rekey_timeout:RekeyTimeout \
		awg_reject_after_time:RejectAfterTime awg_keepalive_timeout:KeepaliveTimeout awg_max_handshake_attempts:MaxHandshakeAttempts; do
		awg_opt="${awg_setting%:*}"
		awg_name="${awg_setting#*:}"
		config_get awg_value "${config}" "${awg_opt}"

		[ -n "${awg_value}" ] && awg_config="${awg_config}${awg_name}=${awg_value}\n"
	done

	[ -n "${awg_random_trailers}" ]	&& awg_config="${awg_config}RandomTrailers=${awg_random_trailers}\n"
	[ -n "${awg_disable_cookies}" ]	&& awg_config="${awg_config}DisableCookies=${awg_disable_cookies}\n"

	# Collect peer configs into awg_config as well
	local peer_config
	peer_config=""
	proto_amneziawg_setup_peer_collect() {
		local section="$1"
		local peer_block

		config_get_bool route_allowed_ips "$section" "route_allowed_ips" 0
		config_get_bool disabled "$section" "disabled" 0
		[ "$disabled" = 1 ] && return;
		config_get peer_key "$section" "public_key"
		config_get peer_eph "$section" "endpoint_host"
		config_get peer_port "$section" "endpoint_port" "51820"
		config_get peer_a_ips "$section" "allowed_ips"
		config_get peer_p_ka "$section" "persistent_keepalive"
		config_get peer_psk "$section" "preshared_key"


		[ "${peer_eph##*:}" != "$peer_eph" ] && peer_eph="[$peer_eph]"
		peer_port=${peer_port:-51820}

		peer_block="\n[Peer]\n"
		[ -n "${peer_key}" ]	&& peer_block="${peer_block}PublicKey=${peer_key}\n"
		[ -n "${peer_psk}" ]	&& peer_block="${peer_block}PresharedKey=${peer_psk}\n"
		[ -n "${peer_eph}" ]	&& peer_block="${peer_block}Endpoint=${peer_eph}${peer_port:+:$peer_port}\n"
		[ -n "${peer_a_ips}" ]	&& peer_block="${peer_block}AllowedIPs=${peer_a_ips// /, }\n"
		[ -n "${peer_p_ka}" ]	&& peer_block="${peer_block}PersistentKeepalive=${peer_p_ka}\n"

		[ -n "$peer_key" ] && peer_config="$peer_config$peer_block\n"
		if [ $route_allowed_ips -ne 0 ]; then
			for allowed_ip in $peer_a_ips; do
				case "${allowed_ip}" in
					*:*/*) proto_add_ipv6_route "${allowed_ip%%/*}" "${allowed_ip##*/}" ;;
					*.*/*) proto_add_ipv4_route "${allowed_ip%%/*}" "${allowed_ip##*/}" ;;
					*:*) proto_add_ipv6_route "${allowed_ip%%/*}" "128" ;;
					*.*) proto_add_ipv4_route "${allowed_ip%%/*}" "32" ;;
				esac
			done
		fi

	}

	config_foreach proto_amneziawg_setup_peer_collect "amneziawg_${config}"

	# Combine interface + peer config into one variable
	awg_config="${awg_config}${peer_config}"

	# Apply configuration directly using awg syncconf via stdin
	printf "%b" "$awg_config" | ${AWG} syncconf "${config}" /dev/stdin
	local AWG_RETURN=$?

	if [ ${AWG_RETURN} -ne 0 ]; then
		echo "Could not sync AmneziaWG configuration"
		sleep 5
		proto_setup_failed "${config}"
		exit 1
	fi

	# Assign addresses
	for address in ${addresses}; do
		case "${address}" in
			*:*/*) proto_add_ipv6_address "${address%%/*}" "${address##*/}" ;;
			*.*/*) proto_add_ipv4_address "${address%%/*}" "${address##*/}" ;;
			*:*)   proto_add_ipv6_address "${address%%/*}" "128" ;;
			*.*)   proto_add_ipv4_address "${address%%/*}" "32" ;;
		esac
	done

	for prefix in ${ip6prefix}; do
		proto_add_ipv6_prefix "$prefix"
	done

	# Endpoint dependency tracking
	if [ "${nohostroute}" != "1" ]; then
		awg show "${config}" endpoints | \
		sed -E 's/\[?([0-9.:a-f]+)\]?:([0-9]+)/\1 \2/' | \
		while IFS=$'\t ' read -r key address port; do
			[ -n "${port}" ] || continue
			proto_add_host_dependency "${config}" "${address}" "${tunlink}"
		done
	fi

	proto_send_update "${config}"
}

proto_amneziawg_renew() {
	local interface="$1"
	proto_amneziawg_setup "$interface"
}

proto_amneziawg_teardown() {
	local config="$1"
	ip link del dev "${config}" >/dev/null 2>&1
}

[ -n "$INCLUDE_ONLY" ] || {
	add_protocol amneziawg
}
