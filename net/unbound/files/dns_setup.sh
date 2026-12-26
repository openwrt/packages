#!/bin/sh
#
# Copyright (c) 2026 Daniel Bergløv, License: MIT
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#
#
#    Native records ────┐
#                       │
#    Legacy records ────│── Combined record inventory
#                       │               │
#    Router records ────┘       Validate records
#                                       │
#                              Determine ownership
#                                       │
#                           ┌───────────────────────┐
#                           │                       │
#                     Inside auth-zone       Outside auth-zone
#                           │                       │
#                       Zone file               local-data
#                           │                       │
#                           └───────────────────────┘
#                                       │
#                              Determine RPZ needs
#                                       │
#                             Generate configuration
#
#
# Unbound runtime testing
# =======================================
#
# Testing was performed by LLM using Unbound 1.26.2 and 1.26.3
# on Debian x86-64, OpenWrt x86-64 QEMU and physical OpenWrt
# 25.12.6 (custom leasetrigger) hardware.
#
# Testing included isolated resolver instances, controlled upstream
# responses, a locally signed DNSSEC hierarchy, simulated DHCP
# leases, live DHCPv4 lease events and procd service management.
#
# The purpose of these tests was to establish how Unbound handles
# locally managed DNS records, authoritative zones, CNAME resolution,
# wildcards, RPZ, DNSSEC and rebinding protection.
#
# Authoritative zone processing
# ------------------------------
# - for-downstream: yes / for-upstream: no
#   Provides authoritative responses but can return incomplete
#   CNAME chains across zone boundaries.
#
# - for-downstream: yes / for-upstream: yes
#   Retains several of the same CNAME limitations.
#
# - for-downstream: no / for-upstream: yes
#   Successfully resolves all tested CNAME chains with the necessary
#   supplementary RPZ records. Preserves original CNAME relationships
#   and individual TTLs.
#
# CNAME and RPZ
# -------------
# - Same-zone and cross-zone CNAME chains resolve natively using
#   upstream-only authoritative processing.
# - Standalone CNAMEs use RPZ policies.
# - Standalone address targets require supplementary RPZ address
#   records in the tested CNAME scenarios.
# - CNAME flattening works around some limitations but changes DNS
#   relationships and potentially TTL semantics.
#
# Wildcards and nested zones
# ---------------------------
# - Unbound handles authoritative wildcard expansion natively.
# - CNAME references to wildcard addresses and aliases resolve correctly.
# - The most specific authoritative zone retains ownership.
# - Parent wildcards and explicit records do not override child zones.
#
# Forwarding and local zones
# ---------------------------
# - Authoritative zones take precedence over equally specific or
#   less-specific forward zones.
# - More-specific forward zones take precedence within their namespace.
# - Static local-zones can shadow authoritative zones.
# - Transparent child exceptions restore access beneath static parents.
# - Existing local-data can override authoritative record lookup.
#
# DNSSEC
# ------
# - Unsigned local overrides of signed domains can produce SERVFAIL.
# - Explicit domain-insecure exceptions restore resolution.
# - Exceptions also affect forwarded descendants.
#
# Rebinding protection
# ---------------------
# - Locally configured private IPv4 and IPv6 addresses resolve correctly
#   with default rebinding protection enabled.
# - External private address responses remain filtered.
# - private-domain exceptions also permit forwarded descendants.
#
# Negative responses and caching
# -------------------------------
# - NXDOMAIN and NODATA behaviour is preserved.
# - Positive and negative TTLs are cached correctly.
# - Reload and restart invalidate tested stale answers.
# - Changing zone files alone does not activate changes.
#
# Authoritative compatibility
# ----------------------------
# - Upstream-only processing does not set the AA flag.
# - Uncached non-recursive queries are refused.
# - Ordinary recursive client queries resolve correctly.
#
# TXT serialization
# -----------------
# - DNS decimal byte escaping works for both zone files and local-data.
# - Single-quoted local-data directives preserve DNS TXT quoting.
# - All 36 raw wire comparisons passed, including UTF-8, control
#   characters, literal escapes and 255-byte values.
#
# RPZ root domain
# ---------------
# - An empty owner inherits the preceding record owner.
# - A literal dot does not correctly establish a root policy.
# - @ correctly represents the root RPZ owner.
#
# Local zone policies
# -------------------
# - Authoritative zones and local zones can coexist at the same
#   domain and maintain independent longest-suffix hierarchies.
# - Local zone policies are evaluated before upstream authoritative
#   resolution and can shadow authoritative content.
# - The ipset policy is accepted by the parser but prevents startup
#   when Unbound is built without the required support.
# - Redirect and inform_redirect permit local-data only at the
#   policy apex. Descendant local-data can prevent startup.
# - Authoritative records below redirect policies remain valid.
# - Native redirect apex CNAMEs resolve complete chains.
# - Authoritative CNAME resolution can bypass local policies
#   applicable to the target.
#
# Authoritative zone fragments
# ----------------------------
# - Authoritative zone files support relative $INCLUDE directives
#   and independently maintained record fragments.
# - Empty include files are supported.
# - auth_zone_reload rereads included files without requiring an
#   SOA serial increment.
# - Static records remain intact when included records change.
# - Removing explicit records restores applicable wildcard answers.
# - Missing or malformed include files can produce SERVFAIL.
# - Failed reloads do not necessarily preserve the previous zone.
# - Reload failures in one zone do not invalidate unrelated zones.
#
# Record conflicts
# ----------------
# - Identical records with different TTLs can be deduplicated.
# - Unbound accepts mixed-TTL RRsets without consistently normalizing
#   their TTLs.
# - Authoritative CNAMEs can coexist with conflicting address records
#   without producing a configuration or reload error.
# - Such conflicts produce inconsistent answers depending on query
#   type and cache state.
# - Successful configuration validation and zone loading do not
#   guarantee valid DNS content.
#
# Runtime cache invalidation
# --------------------------
# - auth_zone_reload does not invalidate all cached responses.
# - Targeted record invalidation is insufficient when changes affect
#   wildcards, empty non-terminals or negative responses.
# - Removing records can affect cached responses of unrelated types
#   at the same owner.
# - Cross-zone CNAME dependencies can retain stale answers after
#   targeted invalidation.
# - Reload followed by flush_zone restored correct answers in all
#   tested authoritative update scenarios.
#
# Runtime failure recovery
# ------------------------
# - Atomic fragment replacement preserves file integrity but does
#   not guarantee successful runtime zone loading.
# - Restoring a previous fragment requires another zone reload
#   and cache flush to restore resolver state.
# - Cached answers can temporarily conceal failed zone reloads.
# - Failed cache invalidation after a successful reload can produce
#   mixed old and new responses.
# - Retrying cache invalidation restores consistent responses.
# - unbound-checkconf can report zone parsing and missing include
#   errors while still returning exit status zero.
#
# Remote control operations
# -------------------------
# - local_datas_remove supports removal of individual complete
#   resource records without removing unrelated records at the
#   same owner.
# - Identical local-data records do not maintain independent
#   ownership or reference counts.
# - local_datas can partially apply a batch despite returning
#   a failure status.
# - list_local_data exposes active local records but does not
#   expose authoritative zone content or record ownership.
#
# DNS64 and RPZ interaction
# ------------------------
# - Combining respip, DNS64 and dns64-ignore-aaaa: "." can produce
#   duplicate CNAME records in AAAA responses.
# - Both explicit and wildcard CNAMEs are affected.
# - Duplicate CNAME references are present in the message cache.
# - Queries with the CD flag avoid the observed duplication.
# - The issue was reproduced with Unbound 1.26.2 and 1.26.3.


###
# One LF-terminated row per item, with ASCII US between fields.
#   zones:   source, section, absolute name, configured default TTL, type, policy
#   records: source, section, absolute name, type, value, TTL, priority, weight, port
#
# Empty fields retain their position. Escapes use exactly three octal digits or a doubled backslash.
#
UB_DNS_SEP=$'\037'
UB_DNS_CR=$'\r'
UB_DNS_NL=$'\n'

# ==================================================
# DNS data collection
# - - - - - - - - - - - - - - - - - - - - - - - - -

###
# -
#
unbound_dns_row() {
    local field
    local row=""
    local sep=""

    for field in "$@"; do
        field=${field//\\/\\\\}
        field=${field//"$UB_DNS_SEP"/\\037}
        field=${field//"$UB_DNS_CR"/\\015}
        field=${field//"$UB_DNS_NL"/\\012}

        row="${row}${sep}${field}"
        sep="$UB_DNS_SEP"
    done

    printf '%s\n' "$row" || collection_error=1
}

###
# -
#
unbound_dns_name() {
    [ -n "$1" ] || return 0
    printf '%s.' "${1%.}" | LC_ALL=C tr A-Z a-z
}

###
# UCI section names cannot contain a hyphen.
# Each list item gets its own ID.
#
unbound_dns_collect_zone_name() {
    zone_index=$((zone_index + 1))
    unbound_dns_row zone "${2}-${zone_index}" "$(unbound_dns_name "$1")" "$3" "$4" "$5"
}

###
# -
#
unbound_dns_collect_zone_names() {
    local owner
    local cfg="$1"
    local ttl="$2"
    local kind="$3"
    local policy="$4"
    local zone_index=0

    config_list_foreach "$cfg" zone_name unbound_dns_collect_zone_name "$cfg" "$ttl" "$kind" "$policy"

    if [ "$zone_index" -eq 0 ]; then
        config_get owner "$cfg" zone_name
        unbound_dns_row zone "$cfg" "$(unbound_dns_name "$owner")" "$ttl" "$kind" "$policy"
    fi
}

###
# -
#
unbound_dns_collect_zone() {
    local enabled authoritative policy ttl
    local cfg="$1"

    config_get_bool enabled "$cfg" enabled 0

    [ "$enabled" = 1 ] || return 0

    config_get_bool authoritative "$cfg" authoritative 0
    config_get policy "$cfg" policy
    config_get ttl "$cfg" ttl

    if [ "$authoritative" = 1 ]; then
        unbound_dns_collect_zone_names "$cfg" "$ttl" local_auth_zone ""
    fi

    if [ -n "$policy" ]; then
        unbound_dns_collect_zone_names "$cfg" "$ttl" local_zone "$policy"

    elif [ "$authoritative" = 0 ]; then
        logger -t unbound -p 4 -s "Missing authoritative flag or policy in local zone $cfg"
    fi
}

###
# -
#
unbound_dns_collect_record() {
    local owner rrtype value ttl
    local cfg="$1"
    local priority=""
    local weight=""
    local port=""

    config_get owner "$cfg" name
    config_get rrtype "$cfg" type
    config_get value "$cfg" value
    config_get ttl "$cfg" ttl

    # We use a sentinel dot to avoid malformed input becoming valid
    # because a new line was stripped during normalization.
    rrtype=$(printf '%s.' "$rrtype" | LC_ALL=C tr a-z A-Z)
    rrtype=${rrtype%.}

    case "$rrtype" in
        MX)
            config_get priority "$cfg" priority
        ;;

        SRV)
            config_get priority "$cfg" priority
            config_get weight "$cfg" weight
            config_get port "$cfg" port
        ;;
    esac

    case "$rrtype" in
        CNAME|MX|SRV|PTR)
            value=$(unbound_dns_name "$value")
        ;;
    esac

    unbound_dns_row record "$cfg" "$(unbound_dns_name "$owner")" \
        "$rrtype" "$value" "$ttl" "$priority" "$weight" "$port"
}

###
# -
#
unbound_dns_collect_legacy_record() {
    local kind owner rrtype value dns
    local cfg="$1"
    local reverse=""
    local priority=""
    local weight=""
    local port=""

    config_get kind "$cfg" TYPE

    case "$kind" in
        domain|host)
            config_get owner "$cfg" name
            config_get value "$cfg" ip

            if [ "$kind" = host ]; then
                config_get dns "$cfg" dns 0

                [ "$dns" = 1 ] || return 0

                case "$owner" in
                    ""|*.*) ;;
                    *)
                        owner="$owner.$UB_TXT_DOMAIN"
                    ;;
                esac
            fi

            case "$value" in
                fe[89ab][0-9a-f]:*|169.254.*)
                    [ "$kind" = host ] || return 0
                ;;
            esac

            case "$value" in
                *:*)
                    rrtype=AAAA
                    reverse=$(host_ptr_ip6 "$value")
                ;;

                *)
                    rrtype=A
                    reverse=$(host_ptr_ip4 "$value")
                ;;
            esac
        ;;

        mxhost)
            rrtype=MX

            config_get owner "$cfg" domain
            config_get value "$cfg" relay
            config_get priority "$cfg" pref
        ;;

        srvhost)
            rrtype=SRV

            config_get owner "$cfg" srv
            config_get value "$cfg" target
            config_get priority "$cfg" class
            config_get weight "$cfg" weight
            config_get port "$cfg" port
        ;;

        cname)
            rrtype=CNAME

            config_get owner "$cfg" cname
            config_get value "$cfg" target
        ;;
    esac

    owner=$(unbound_dns_name "$owner")

    case "$rrtype" in
        MX|SRV|CNAME)
            value=$(unbound_dns_name "$value")
        ;;
    esac

    unbound_dns_row legacy "$cfg" "$owner" "$rrtype" "$value" "" "$priority" "$weight" "$port"

    if [ -n "$reverse" ]; then
        unbound_dns_row legacy "$cfg" "$(unbound_dns_name "$reverse")" PTR "$owner" "" "" "" ""
    fi
}

###
# Collect the aliases and preferred PTR target for one interface address.
#
unbound_dns_collect_router_record() {
    local address device names target reverse rrtype name
    local subnet="$1" level="$2" ula="$3"
    local host="${UB_TXT_HOSTNAME%.}.${UB_TXT_DOMAIN%.}"

    device=${subnet%@*}
    address=${subnet#*@}
    address=${address%/*}

    case "$level" in
        4) names="$device.$host $host $UB_TXT_HOSTNAME" ;;
        3) names="$host $UB_TXT_HOSTNAME" ;;
        *) names="$UB_TXT_HOSTNAME" ;;
    esac

    target=$(unbound_dns_name "${names%% *}")
    reverse=$(host_ptr_any "$address")

    if [ -n "$reverse" ]; then
        unbound_dns_row router "$device" "$reverse." PTR "$target" 300 "" "" ""
    fi

    case "$address" in
        *:*)
            if [ "$level" -eq 1 ]; then
                [ -n "$ula" ] && [ "${address#"$ula"}" != "$address" ] || return 0
            fi

            rrtype=AAAA
        ;;

        *) rrtype=A ;;
    esac

    for name in $names; do
        unbound_dns_row router "$device" "$(unbound_dns_name "$name")" "$rrtype" "$address" 300 "" "" ""
    done
}

###
# -
#
unbound_dns_collect() (
    local subnet ula
    local dir="${1:?DNS working directory required}"
    local collection_error=0

    umask 077

    config_load unbound || return 1
    config_foreach unbound_dns_collect_zone local_zone > "$dir/zones" || return 1
    config_foreach unbound_dns_collect_record record > "$dir/records" || return 1

    if [ "$UB_D_DHCP_LINK" != dnsmasq ] && [ "$UB_D_EXTRA_DNS" -gt 0 ]; then
        config_load dhcp || return 1
        {
            config_foreach unbound_dns_collect_legacy_record domain
            config_foreach unbound_dns_collect_legacy_record host

            if [ "$UB_D_EXTRA_DNS" -gt 1 ]; then
                config_foreach unbound_dns_collect_legacy_record srvhost
                config_foreach unbound_dns_collect_legacy_record mxhost
            fi

            if [ "$UB_D_EXTRA_DNS" -gt 2 ]; then
                config_foreach unbound_dns_collect_legacy_record cname
            fi

        } >> "$dir/records" || return 1
    fi

    if [ "$UB_D_DHCP_LINK" != dnsmasq ] && [ -n "$UB_TXT_DOMAIN" ] &&
        { [ "$UB_D_LAN_FQDN" -gt 0 ] || [ "$UB_D_WAN_FQDN" -gt 0 ]; }; then

            ula=$(uci_get network.@globals[0].ula_prefix) || ula=""
            ula=${ula%%:/*}

            {
                if [ "$UB_D_LAN_FQDN" -gt 0 ]; then
                    for subnet in $UB_LIST_NETW_LAN; do
                        unbound_dns_collect_router_record "$subnet" "$UB_D_LAN_FQDN" "$ula"
                    done
                fi

                if [ "$UB_D_WAN_FQDN" -gt 0 ]; then
                    for subnet in $UB_LIST_NETW_WAN; do
                        unbound_dns_collect_router_record "$subnet" "$UB_D_WAN_FQDN" "$ula"
                    done
                fi

            } >> "$dir/records" || return 1
    fi

    return "$collection_error"
)


# ==================================================
# DNS data validation
# - - - - - - - - - - - - - - - - - - - - - - - - -

###
# -
#
unbound_dns_valid_number() case "$1" in
    ""|*[!0-9]*) return 1 ;;

    *)
        [ "$1" -le "$2" ] 2>/dev/null
    ;;
esac

###
# DNS limits a fully qualified domain name to 255 bytes in its wire representation.
#
#   - [3]www[7]example[3]com[0]
#
# Each label has a length byte, and the root is represented by a terminating zero byte.
#
#   | Representation                    | Maximum length |
#   | --------------------------------- | -------------- |
#   | DNS wire format                   |      255 bytes |
#   | Absolute name with trailing dot   |      254 bytes |
#   | Name without trailing dot         |      253 bytes |
#   | Individual label                  |       63 bytes |
#
# The collector stores normalized absolute domain names with a trailing dot
#
unbound_dns_valid_name() {
    local label
    local name="$1"

    [ "$name" = "." ] && return 0
    [ "${#name}" -le 254 ] || return 1

    case "$name" in
        ""|.*|*..*|*[!a-z0-9_.-]*|*[!.]) return 1 ;;
    esac

    while [ -n "$name" ]; do
        label="${name%%.*}"

        [ "${#label}" -le 63 ] || return 1

        case "$label" in
            -*|*-) return 1 ;;
        esac

        name="${name#*.}"
    done
}

###
# -
#
unbound_dns_valid_ipv4() {
    local octet
    local IFS=.

    case "$1" in
        *[!0-9.]*|*.) return 1 ;;
    esac

    set -- $1

    [ "$#" -eq 4 ] || return 1

    for octet in "$@"; do
        case "$octet" in
            ""|0?*|????*) return 1 ;;
        esac

        [ "$octet" -le 255 ] || return 1
    done
}

###
# -
#
unbound_dns_valid_ipv6() {
    local group
    local compressed=0
    local address="$1"
    local IFS=:

    # An embedded IPv4 suffix occupies two 16-bit groups.
    case "$address" in
        *:*.*)
            unbound_dns_valid_ipv4 "${address##*:}" || return 1
            address="${address%:*}:0:0"
        ;;
    esac

    case "$address" in
        *[!0-9a-fA-F:]*|*:::*|*::*::*|:[!:]*|*[!:]:) return 1 ;;
        *::*)
            compressed=1
            address="${address/::/:}"
            address="${address#:}"
            address="${address%:}"
        ;;
    esac

    set -- $address

    for group in "$@"; do
        [ "${#group}" -le 4 ] || return 1
    done

    if [ "$compressed" = 1 ]; then
        [ "$#" -lt 8 ]
    else
        [ "$#" -eq 8 ]
    fi
}

###
# TXT supports one or more strings, each supporting
# 255 bytes of content. Currently the implemention is strickly
# single-string until decitions on how to handle multi-string TXT
# is in place.
#
unbound_dns_valid_record() {
    local owner="$1"
    local rrtype="$2"
    local value="$3"
    local priority="$4"
    local weight="$5"
    local port="$6"

    case "$owner" in
        \*.) ;;
        \*..*) return 1 ;;
        \*.*)
            [ "${#owner}" -le 254 ] || return 1
            unbound_dns_valid_name "${owner#*.}" || return 1
        ;;

        *)
            unbound_dns_valid_name "$owner" || return 1
        ;;
    esac

    case "$rrtype" in
        A)
            unbound_dns_valid_ipv4 "$value"
        ;;

        AAAA)
            unbound_dns_valid_ipv6 "$value"
        ;;

        CNAME|PTR)
            unbound_dns_valid_name "$value"
        ;;

        MX|SRV)
            unbound_dns_valid_name "$value" || return 1
            unbound_dns_valid_number "${priority:-0}" 65535 || return 1

            if [ "$rrtype" = SRV ]; then
                unbound_dns_valid_number "${weight:-0}" 65535 &&
                    unbound_dns_valid_number "$port" 65535
            fi
        ;;

        TXT)
            # Count each encoded byte once, protecting literal backslashes first.
            value=${value//\\\\/x}
            value=${value//\\0??/x}

            [ "${#value}" -gt 0 ] && [ "${#value}" -le 255 ]
        ;;

        *) return 1 ;;
    esac
}

###
# -
#
unbound_dns_validate() (
    local dataset row ttl
    local dir="${1:?DNS working directory required}"
    local IFS="$UB_DNS_SEP"

    export LC_ALL=C
    umask 077
    set -f

    for dataset in zones records; do
        while IFS= read -r row; do
            # Split only on US. Appending a separator preserves the last empty field.
            set -- ${row}${UB_DNS_SEP}

            if [ "$dataset" = zones ]; then
                ttl="$4"

                case "$5" in
                    local_auth_zone) ;;
                    local_zone)
                        case "$6" in
                            static|deny|refuse|redirect|transparent|typetransparent|nodefault|noview|\
                            inform|inform_deny|inform_redirect|block_a|block_aaaa|block_a_wdata|block_aaaa_wdata|\
                            always_transparent|always_refuse|always_nxdomain|always_nodata|always_deny|always_null) ;;
                            *)
                                logger -t unbound -p 4 -s "Invalid local zone policy in $1 $2"
                                continue
                            ;;
                        esac
                    ;;

                    *)
                        logger -t unbound -p 4 -s "Invalid zone type in $1 $2"
                        continue
                    ;;
                esac

                if ! unbound_dns_valid_name "$3"; then
                    logger -t unbound -p 4 -s "Invalid zone name in $1 $2"
                    continue
                fi

            else
                ttl="$6"

                if ! unbound_dns_valid_record "$3" "$4" "$5" "$7" "$8" "$9"; then
                    logger -t unbound -p 4 -s "Invalid DNS record in $1 $2"
                    continue
                fi
            fi

            if [ -n "$ttl" ] && ! unbound_dns_valid_number "$ttl" 2147483647; then
                logger -t unbound -p 4 -s "Invalid TTL in $1 $2"
                continue
            fi

            printf '%s\n' "$row" || return 1

        done < "$dir/$dataset" > "$dir/$dataset.valid" || return 1
    done
)


# ==================================================
# DNS data ownership and precedence
# - - - - - - - - - - - - - - - - - - - - - - - - -

###
# The function establishes:
#
#   - Which zones and policies are accepted.
#   - Which zone owns each record.
#   - Which records take precedence when native and legacy configurations conflict.
#   - Which duplicate records should be discarded.
#   - Which records are incompatible with their authoritative zone.
#   - Which records can coexist at the same domain name.
#
#   >   AWK scripting was made with assistance from LLM.
#       It helps by retaining lookup tables throughout processing
#       without additional temporary files, repeated grep calls or
#       subprocesses for individual records thanks to it's associative arrays.
#
unbound_dns_accept() (
    local counts zone_count record_count
    local dir="${1:?DNS working directory required}"

    export LC_ALL=C
    umask 077

    : > "$dir/zones.accepted" || return 1
    : > "$dir/records.accepted" || return 1

    export zone_file="$dir/zones.accepted" record_file="$dir/records.accepted"
    counts=$(awk -F "$UB_DNS_SEP" '
        BEGIN {
            logger = "logger -t unbound -p 4 -s"
        }

        function accept_zone() {
            if (seen_zone[$5, $3]++) {
                print "Duplicate zone " $3 " in section " $2 | logger
                return
            }

            if ($5 == "local_auth_zone")
                zones[$3] = $2
            else if ($6 != "nodefault")
                policies[$3] = $6
            print $0 > ENVIRON["zone_file"]
            zone_count++
        }

        function find_zone(name, table) {
            while (!(name in table)) {
                if (name == ".")
                    return ""
                sub(/^[^.]*\./, "", name)
                if (name == "")
                    name = "."
            }
            return name
        }

        # Apply the same defaults as output planning without changing the row.
        function record_key(    priority, weight, port) {
            if ($4 == "MX") {
                priority = ($7 == "" ? 10 : $7 + 0)
            } else if ($4 == "SRV") {
                priority = ($7 == "" ? ($1 == "legacy" ? 10 : 0) : $7 + 0)
                weight = ($8 == "" ? ($1 == "legacy" ? 10 : 0) : $8 + 0)
                port = $9 + 0
            }

            return $3 FS $4 FS $5 FS priority FS weight FS port
        }

        function accept_record(    zone, key, domain, policy, suppressed) {
            zone = zones[find_zone($3, zones)]
            domain = find_zone($3, policies)
            policy = policies[domain]

            if (zone == "" && policy ~ /^(inform_)?redirect$/ && $3 != domain) {
                print "Invalid local-data below " policy " zone " domain " for " $3 | logger
                return
            }

            if (zone == "" && $3 ~ /^\*\./) {
                print "Wildcard outside an authoritative zone in " $1 " " $2 | logger
                return
            }

            if ($4 == "CNAME" && ($3 in zones)) {
                print "CNAME at zone apex " $3 " in " $1 " " $2 | logger
                return
            }

            key = record_key()
            if (key in seen)
                return

            if (($3 in owners) && ($4 == "CNAME" || owners[$3] == "CNAME")) {
                print "Conflicting CNAME for " $3 " in " $1 " " $2 | logger
                return
            }

            seen[key] = 1
            owners[$3] = $4
            if (zone == "")
                suppressed = policy ~ /^(always_(refuse|deny|nxdomain|nodata|transparent)|block_a|block_aaaa)$/
            else
                suppressed = (policy ~ /^(static|deny|inform_deny|refuse|redirect|inform_redirect|always_(refuse|deny|nxdomain|nodata|null))$/ ||
                              (policy ~ /^block_a(_wdata)?$/ && $4 == "A") ||
                              (policy ~ /^block_aaaa(_wdata)?$/ && $4 == "AAAA"))

            if (suppressed)
                print $4 " record " $3 " suppressed by " policy " at " domain | logger

            print $0 FS zone FS domain > ENVIRON["record_file"]
            record_count++
        }

        END {
            close(logger)
            print zone_count + 0, record_count + 0
        }

        stage == "zones"                    { accept_zone() }
        stage == "native" && $1 == "record" { accept_record() }
        stage == "legacy" && $1 == "legacy" { accept_record() }
        stage == "router" && $1 == "router" { accept_record() }
    ' \
        stage=zones "$dir/zones.valid" \
        stage=native "$dir/records.valid" \
        stage=legacy "$dir/records.valid" \
        stage=router "$dir/records.valid") || return 1

    # BusyBox awk can return success after a buffered write fails.
    zone_count=$(wc -l < "$zone_file") || return 1
    record_count=$(wc -l < "$record_file") || return 1

    [ "$counts" = "$zone_count $record_count" ]
)


# ==================================================
# Data dependency processing and output planning
# - - - - - - - - - - - - - - - - - - - - - - - - -

###
# -
#
unbound_dns_plan_zones() {
    local source section name ttl kind policy
    local dir="$1"
    local default_ttl="${2:-300}"
    local sep="$UB_DNS_SEP"

    while IFS="$sep" read -r source section name ttl kind policy; do
        printf '%s\n' "${section}${sep}${name}${sep}${ttl:-$default_ttl}${sep}${kind}${sep}${policy}" || return 1

    done < "$dir/zones.accepted" > "$dir/zones.plan"
}

###
# This function provides:
#
#   - Circular CNAME rejection
#   - Zone TTL lookup
#   - Supplementary RPZ requirements
#
#   >   AWK scripting was made with assistance from LLM.
#
unbound_dns_plan_dependencies() (
    local count
    local dir="$1"

    export annotated="$dir/records.annotated"

    : > "$annotated" || return 1

    count=$(awk -F "$UB_DNS_SEP" '
        function find_zone(name, table) {
            while (!(name in table)) {
                if (name == ".")
                    return ""
                sub(/^[^.]*\./, "", name)
                if (name == "")
                    name = "."
            }
            return table[name]
        }

        function build_names(    i, name, zone) {
            delete exists
            delete aliases

            for (name in zones)
                exists[zones[name], name] = 1

            for (i = 1; i <= records; i++) {
                if (i in rejected)
                    continue

                name = owners[i]
                if (i in cnames)
                    aliases[name] = i

                zone = ownership[i]
                if (zone == "")
                    continue

                # Register empty non-terminals up to the first known ancestor.
                while (!((zone, name) in exists)) {
                    exists[zone, name] = 1
                    if (name == ".")
                        break
                    sub(/^[^.]*\./, "", name)
                    if (name == "")
                        name = "."
                }
            }
        }

        function find_alias(name,    zone, wildcard) {
            if (name in aliases)
                return aliases[name]

            zone = find_zone(name, zones)
            if (zone == "" || (zone, name) in exists)
                return 0

            do {
                sub(/^[^.]*\./, "", name)
                if (name == "")
                    name = "."
            } while (!((zone, name) in exists))

            wildcard = (name == "." ? "*." : "*." name)
            if (wildcard in aliases && ownership[aliases[wildcard]] == zone)
                return aliases[wildcard]

            return 0
        }

        function trace_aliases(    start, node, depth, alias_id) {
            delete visited
            delete circular
            delete native

            for (start in cnames) {
                if (start in rejected || start in visited)
                    continue

                depth = 0
                node = start
                while (node && !(node in visited)) {
                    visited[node] = start
                    path[++depth] = node
                    node = find_alias(cnames[node])
                }

                # Only a revisit within this walk closes a cycle.
                if (node && visited[node] == start) {
                    while (path[depth] != node)
                        circular[path[depth--]] = 1
                    circular[node] = 1
                }

                # RPZ follows targets internally, bypassing their local policies.
                while (depth) {
                    alias_id = path[depth--]
                    native[alias_id] = restricted[alias_id] || native[node]
                    node = alias_id
                }
            }
        }

        function analyse_dependencies(    i, changed, logger) {
            logger = "logger -t unbound -p 4 -s"
            do {
                build_names()
                trace_aliases()

                # Remove the whole batch before reevaluating wildcard matches.
                changed = 0
                for (i in circular) {
                    rejected[i] = 1
                    changed = 1
                    print "Circular CNAME for " owners[i] | logger
                }
            } while (changed)
            for (i in cnames) {
                if (i in rejected)
                    continue
                if (native[i] && ownership[i] != "" && !restricted_zone[domains[i]])
                    print "Authoritative CNAME " owners[i] " may bypass target local policy" | logger
                if (!native[i] && cnames[i] in addresses)
                    supplementary[cnames[i]] = 1
            }
            close(logger)
        }

        stage == "zones" {
            if ($4 == "local_zone") {
                if ($5 != "nodefault")
                    restricted_zone[$2] = ($5 !~ /^(transparent|typetransparent|inform|noview)$/)
                local_ttl[$2] = $3
            } else {
                zones[$2] = $1
                zone_ttl[$1] = $3
            }
        }

        stage == "load" {
            records = FNR
            owners[FNR] = $3
            ownership[FNR] = $10

            if ($4 == "CNAME") {
                cnames[FNR] = $5
                domains[FNR] = $11
                restricted[FNR] = restricted_zone[$11] || find_zone($5, restricted_zone)
                have_aliases = 1
            } else if ($10 == "" && ($4 == "A" || $4 == "AAAA"))
                addresses[$3] = 1
        }

        stage == "emit" {
            if (FNR == 1 && have_aliases)
                analyse_dependencies()
            if (FNR in rejected)
                next

            ttl = ($10 == "" ? local_ttl[$11] : zone_ttl[$10])
            extra = (($4 == "A" || $4 == "AAAA") && $3 in supplementary)
            print $0 FS ttl FS extra FS (native[FNR] + 0) > ENVIRON["annotated"]
            emitted++
        }

        END { print emitted + 0 }
    ' \
        stage=zones "$dir/zones.plan" \
        stage=load "$dir/records.accepted" \
        stage=emit "$dir/records.accepted") || return 1

    # BusyBox awk can return success after a buffered write fails.
    [ "$(wc -l < "$annotated")" -eq "$count" ]
)

###
# -
#
unbound_dns_plan_records() {
    local source section name rrtype value ttl priority weight supplementary
    local destination srv_default data port zone domain zone_ttl native
    local dir="$1"
    local default_ttl="${2:-300}"
    local sep="$UB_DNS_SEP"

    while IFS="$sep" read -r source section name rrtype value ttl priority weight port zone domain zone_ttl supplementary native; do
        srv_default=0

        if [ "$source" = legacy ]; then
            ttl="${ttl:-300}"
            srv_default=10
        fi

        ttl="${ttl:-${zone_ttl:-$default_ttl}}"

        case "$rrtype" in
            MX)
                priority="${priority:-10}"
            ;;

            SRV)
                priority="${priority:-$srv_default}"
                weight="${weight:-$srv_default}"
            ;;
        esac

        if [ -n "$zone" ]; then
            destination=zone

        elif [ "$rrtype" = CNAME ] && [ "$native" != 1 ]; then
            destination=rpz

        else
            destination=local
        fi

        data="${name}${sep}${rrtype}${sep}${value}${sep}${ttl}"
        data="${data}${sep}${priority}${sep}${weight}${sep}${port}"

        printf '%s\n' "${destination}${sep}${zone}${sep}${data}" || return 1

        if [ "$supplementary" = 1 ]; then
            printf '%s\n' "rpz${sep}${sep}${data}" || return 1
        fi

    done < "$dir/records.annotated" > "$dir/records.preliminary"
}

###
# -
#
unbound_dns_plan_rrsets() {
    local dir="$1"
    local input="$dir/records.preliminary"
    local output="$dir/records.plan"

    awk -F "$UB_DNS_SEP" '
        BEGIN { OFS = FS }
        {
            key = $1 FS $2 FS $3 FS $4

            if (stage == "load") {
                if (!(key in minimum) || $6 + 0 < minimum[key] + 0)
                    minimum[key] = $6

            } else {
                $6 = minimum[key]
                print
            }
        }
    ' stage=load "$input" stage=emit "$input" > "$output" || return 1

    [ "$(wc -l < "$input")" -eq "$(wc -l < "$output")" ]
}

###
# -
#
unbound_dns_plan() (
    local dir="${1:?DNS working directory required}"
    local default_ttl=300

    export LC_ALL=C
    umask 077

    unbound_dns_plan_zones "$dir" "$default_ttl" || return 1
    unbound_dns_plan_dependencies "$dir" || return 1
    unbound_dns_plan_records "$dir" "$default_ttl" || return 1
    unbound_dns_plan_rrsets "$dir"
)


# ==================================================
# Configuration generation
# - - - - - - - - - - - - - - - - - - - - - - - - -

###
# -
#
unbound_dns_generate_zonefile() {
    local file="$1"
    local origin="$2"
    local ttl="$3"

    printf '; Generated by UCI\n$ORIGIN %s\n$TTL %s\n\n@ %s\n@ %s\n\n' \
        "$origin" "$ttl" "${UB_XSOA:?missing SOA}" "${UB_XNS:?missing NS}" > "$file"
}

###
# -
#
unbound_dns_generate_zones() {
    local section name ttl kind policy file
    local dir="$1"

    while IFS="$UB_DNS_SEP" read -r section name ttl kind policy; do
        printf '%s %s %s%s\n' "$name" "$kind" "$section" "${policy:+ $policy}" >&3 || return 1

        if [ "$kind" = local_zone ]; then
            printf '    local-zone: %s %s\n' "$name" "$policy" >&4 || return 1
            continue
        fi

        file="dns_auth__${section}.zone"

        unbound_dns_generate_zonefile "$dir/generated/$file" "$name" "$ttl" || return 1

        if [ "$UB_D_DHCP_LINK" = odhcpd ]; then
            printf '$INCLUDE dhcp_auth__%s.zone\n' "$section" >> "$dir/generated/$file" || return 1
        fi

        printf '%s\n' \
            'auth-zone:' \
            "    name: \"$name\"" \
            "    zonefile: \"$file\"" \
            '    for-downstream: no' \
            '    for-upstream: yes' \
            '    fallback-enabled: no' \
            '' || return 1

    done < "$dir/zones.plan" > "$dir/generated/dns_zones.conf" 3> "$dir/generated/dns_static.zones" 4> "$dir/generated/dns_records.conf"
}

###
# -
#
#   >   AWK scripting was made with assistance from LLM.
#
unbound_dns_generate_txt() {
    printf '%s' "$1" | LC_ALL=C awk '
        BEGIN {
            for (i = 1; i <= 255; i++)
                byte[sprintf("%c", i)] = i

            escape["012"] = 10
            escape["015"] = 13
            escape["037"] = 31
        }
        {
            printf "\""
            for (i = 1; i <= length($0); i++) {
                c = substr($0, i, 1)
                n = byte[c]
                if (c == "\\") {
                    i++
                    if (substr($0, i, 1) != "\\") {
                        code = substr($0, i, 3)
                        if (!(code in escape))
                            exit 1
                        n = escape[code]
                        i += 2
                    }
                }

                if (n < 32 || n > 126 || n == 34 || n == 39 || n == 92)
                    printf "\\%03d", n
                else
                    printf "%s", c
            }
            print "\""
        }
    '
}

###
# -
#
unbound_dns_generate_records() {
    local destination zone name rrtype value ttl priority weight port file origin
    local dir="$1"
    local output="$1/generated"

    while IFS="$UB_DNS_SEP" read -r destination zone name rrtype value ttl priority weight port; do
        case "$rrtype" in
            MX)
                value="${priority} ${value}"
            ;;

            SRV)
                value="${priority} ${weight} ${port} ${value}"
            ;;

            TXT)
                value=$(unbound_dns_generate_txt "$value") || return 1
            ;;
        esac

        # Supplementary RPZ rows repeat the primary record.
        if [ "$destination" != rpz ] || [ "$rrtype" = CNAME ]; then
            printf '%s %s IN %s %s\n' "$name" "$ttl" "$rrtype" "$value" >&3 || return 1
        fi

        case "$destination" in
            zone)
                file="$output/dns_auth__${zone}.zone"
                [ -f "$file" ] || return 1
            ;;

            local)
                printf "    local-data: '%s %s IN %s %s'\n" "$name" "$ttl" "$rrtype" "$value" || return 1
                continue
            ;;

            rpz)
                file="$output/dns_records.rpz"

                if [ ! -f "$file" ]; then
                    origin="records.rpz.localhost."

                    unbound_dns_generate_zonefile "$file" "$origin" 300 || return 1

                    printf 'rpz:\n    name: "%s"\n    zonefile: "%s"\n\n' \
                        "$origin" "${file##*/}" >> "$output/dns_zones.conf" || return 1
                fi

                # The root QNAME maps to the RPZ origin. A blank owner repeats the previous one.
                case "$name" in
                    ".") name="@" ;;
                    *)   name="${name%.}" ;;
                esac
            ;;

            *) return 1 ;;
        esac

        printf '%s %s IN %s %s\n' "$name" "$ttl" "$rrtype" "$value" >> "$file" || return 1

    done < "$dir/records.plan" >> "$output/dns_records.conf" 3> "$output/dns_static.records"
}

###
# -
#
unbound_dns_generate() (
    local dir="${1:?DNS working directory required}"
    local output="$dir/generated"

    umask 077

    [ -r "$dir/zones.plan" ] && [ -r "$dir/records.plan" ] || return 1

    mkdir -p "$output" || return 1
    set +f
    rm -f "$output"/dns_auth__*.zone "$output/dns_records.rpz" || return 1

    unbound_dns_generate_zones "$dir" || return 1
    unbound_dns_generate_records "$dir"
)


# ==================================================
# Configuration installation
# - - - - - - - - - - - - - - - - - - - - - - - - -

###
# -
#
unbound_dns_rollback() {
    local file name backup
    local target="$1"
    local stage="$2"
    local previous="$stage/previous"
    local status=0

    [ -d "$previous" ] || return 1

    for file in "$target"/dns_auth__*.zone "$target/dns_records.rpz" \
        "$target/dns_records.conf" "$target/dns_zones.conf" \
        "$target/dns_static.records" "$target/dns_static.zones"; do

            [ -e "$file" ] || continue

            name="${file##*/}"

            [ -f "$previous/$name" ] && continue

            rm -f "$file" || status=1
    done

    # Restore through fresh links so a failed rollback leaves every backup intact.
    for backup in "$previous"/*; do
        [ -f "$backup" ] || continue

        name="${backup##*/}"
        file="$target/$name"

        [ "$file" -ef "$backup" ] && continue

        if ! ln "$backup" "$stage/$name" || ! mv -f "$stage/$name" "$file"; then
            status=1
        fi
    done

    return "$status"
}

###
# -
#
unbound_dns_install() (
    local stage new previous file name
    local dir="${1:?DNS working directory required}"
    local target="${UB_VARDIR:?Unbound working directory required}"
    local output="$dir/generated"
    local status=0

    umask 077
    set +f

    [ -d "$target" ] && [ ! -L "$target" ] || return 1
    [ -d "$output" ] && [ ! -L "$output" ] || return 1
    [ -f "$output/dns_records.conf" ] && [ -f "$output/dns_zones.conf" ] || return 1

    [ -f "$output/dns_static.records" ] && [ -f "$output/dns_static.zones" ] || return 1

    stage=$(mktemp -d "$target/.dns.XXXXXX") || return 1
    new="$stage/new"
    previous="$stage/previous"

    trap 'rm -rf "$stage" || logger -t unbound -p 4 -s "Failed to clean up $stage"' EXIT
    mkdir "$new" "$previous" || return 1

    for file in "$output"/dns_auth__*.zone "$output/dns_records.rpz" \
        "$output/dns_records.conf" "$output/dns_zones.conf" \
        "$output/dns_static.records" "$output/dns_static.zones"; do

            [ ! -L "$file" ] || return 1
            [ -e "$file" ] || continue
            [ -f "$file" ] || return 1

            cp "$file" "$new/" || return 1
    done

    chown unbound:unbound "$new"/* || return 1
    chmod 0644 "$new"/* || return 1

    for file in "$target"/dns_auth__*.zone "$target/dns_records.rpz" \
        "$target/dns_records.conf" "$target/dns_zones.conf" \
        "$target/dns_static.records" "$target/dns_static.zones"; do

            [ ! -L "$file" ] || return 1
            [ -e "$file" ] || continue
            [ -f "$file" ] || return 1

            ln "$file" "$previous/" || return 1
    done

    # Keep recovery files on interruption from the first rename onwards.
    trap - EXIT
    for file in "$new"/dns_auth__*.zone "$new/dns_records.rpz" \
        "$new/dns_records.conf" "$new/dns_zones.conf" \
        "$new/dns_static.records" "$new/dns_static.zones"; do

            [ -f "$file" ] || continue

            if ! mv -f "$file" "$target/${file##*/}"; then
                status=1
                break
            fi
    done

    if [ "$status" = 0 ]; then
        for file in "$previous"/*; do
            [ -f "$file" ] || continue

            name="${file##*/}"

            [ -f "$output/$name" ] && continue

            if ! rm -f "$target/$name"; then
                status=1
                break
            fi
        done
    fi

    if [ "$status" != 0 ] && ! unbound_dns_rollback "$target" "$stage"; then
        logger -t unbound -p 3 -s "DNS configuration rollback failed. Backups retained in $previous"
        return 1
    fi

    rm -rf "$stage" || logger -t unbound -p 4 -s "Failed to clean up $stage"

    return "$status"
)


# ==================================================
# DNS data cleanup
# - - - - - - - - - - - - - - - - - - - - - - - - -

###
# Remove only pipeline files, including partial output from failed stages.
#
unbound_dns_cleanup() (
    local dir="${1:?DNS working directory required}"
    local output="$dir/generated"
    local status=0

    [ ! -L "$dir" ] && [ ! -L "$output" ] || return 1
    [ -e "$dir" ] || return 0
    [ -d "$dir" ] || return 1

    rm -f "$dir/zones" "$dir/records" \
        "$dir/zones.valid" "$dir/records.valid" \
        "$dir/zones.accepted" "$dir/records.accepted" \
        "$dir/records.annotated" "$dir/records.preliminary" \
        "$dir/zones.plan" "$dir/records.plan" || status=1

    if [ -d "$output" ]; then
        set +f

        rm -f "$output/dns_records.conf" "$output/dns_zones.conf" \
            "$output/dns_static.records" "$output/dns_static.zones" \
            "$output"/dns_auth__*.zone "$output/dns_records.rpz" || status=1

        rmdir "$output" || status=1
    fi

    rmdir "$dir" || status=1

    return "$status"
)


# ==================================================
# DNS setup
# - - - - - - - - - - - - - - - - - - - - - - - - -

unbound_dns_setup() (
    local workdir

    umask 077
    workdir=$(mktemp -d "${TMPDIR:-/tmp}/unbound-dns.XXXXXX") || return 1
    trap 'unbound_dns_cleanup "$workdir" || logger -t unbound -p 4 -s "Failed to clean up $workdir"' EXIT

    unbound_dns_collect "$workdir" || return $?
    unbound_dns_validate "$workdir" || return $?
    unbound_dns_accept "$workdir" || return $?
    unbound_dns_plan "$workdir" || return $?
    unbound_dns_generate "$workdir" || return $?
    unbound_dns_install "$workdir"
)
