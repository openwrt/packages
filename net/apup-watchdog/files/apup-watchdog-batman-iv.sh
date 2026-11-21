#!/bin/sh
#
# Some Rights Reserved. 2026 Federico Pietro Briata
#
# Licensed under the GNU General Public License (GPL) version 2 or later
# and the 3-Clause BSD License.

MESH_IF=bat0
# WDS interfaces share the AP MAC address, but batman-adv needs a unique one on every hard interface
PRIMARY_IF=primary0

# hostapd names the peer interfaces <ap>.staN, or <prefix>N for an apup_peer_ifname_prefix of the wireless config
peer_parent() {  # $1 = interface: sets PEER_NUM and PEER_PARENT, fails if it is not a peer interface
    PEER_NUM=${1##*[!0-9]}
    [ -n "$PEER_NUM" ] || return 1
    PEER_PARENT=${1%"$PEER_NUM"}
    case "$PEER_PARENT" in
        *.sta) PEER_PARENT=${PEER_PARENT%.sta} ;;
        *) case " $PREFIXES " in *" $PEER_PARENT "*) ;; *) return 1 ;; esac ;;
    esac
    [ -n "$PEER_PARENT" ]
}

logger -t apup-watchdog "Watcher started: waiting for APuP peer interfaces..."
while true; do
    # Added first so it stays the primary: the originator address no longer depends on which peer shows up first
    if ! batctl meshif "$MESH_IF" if | awk -v iface="$PRIMARY_IF:" '$1 == iface {found=1} END {exit !found}'; then
        AP_IF=$(iw dev | awk '$1 == "Interface" {i = $2} $1 == "type" && $2 == "AP" {print i}' | sort | head -n 1)
        if [ -n "$AP_IF" ]; then
            PHY_MAC=$(cat "/sys/class/net/$AP_IF/address")
            if ! ip link show dev "$PRIMARY_IF" >/dev/null 2>&1; then
                ip link add name "$PRIMARY_IF" type dummy
            fi
            ip link set "$PRIMARY_IF" address "46:${PHY_MAC#*:}"
            ip link set "$PRIMARY_IF" up
            batctl meshif "$MESH_IF" if add "$PRIMARY_IF"
        fi
    fi
    PREFIXES=$(uci -q show wireless | sed -n "s/^wireless\.[^.]*\.apup_peer_ifname_prefix='\(.*\)'\$/\1/p")
    for sta_path in /sys/class/net/*.sta* $(for p in $PREFIXES; do echo "/sys/class/net/$p"*; done); do
        [ -e "$sta_path" ] || continue
        sta_if=${sta_path##*/}
        peer_parent "$sta_if" || continue
        # The AID is allocated per BSS: without the parent interface phy0-ap0.sta1 and phy1-ap0.sta1 would both be mv1
        PARENT_ID=$(printf '%s' "$PEER_PARENT" | tr -cd 'a-zA-Z0-9' | cut -c1-8)
        MV_IF="mv${PARENT_ID}_${PEER_NUM}"
        if batctl meshif "$MESH_IF" if | awk -v iface="$MV_IF:" '$1 == iface {found=1} END {exit !found}'; then
            continue
        fi
        # Peer MAC on this WDS link; empty until hostapd has moved the station here, so retry on the next pass
        PEER_MAC=$(iw dev "$sta_if" station dump 2>/dev/null | awk '/^Station/ {print $2; exit}')
        [ -n "$PEER_MAC" ] || continue
        PHY_MAC=$(cat "$sta_path/address")
        # 02 (locally administered) + our MAC bytes 4-6 + peer MAC bytes 5-6: unique per peer, stable across reboots
        MV_MAC="02:$(printf '%s\n' "$PHY_MAC" | cut -d: -f4-6):$(printf '%s\n' "$PEER_MAC" | cut -d: -f5-6)"
        if ! ip link show dev "$MV_IF" >/dev/null 2>&1; then
            logger -t apup-watchdog "Creating $MV_IF on $sta_if with MAC $MV_MAC"
            ip link add link "$sta_if" name "$MV_IF" address "$MV_MAC" type macvlan mode bridge || continue
        fi
        ip link set dev "$MV_IF" up || continue
        batctl meshif "$MESH_IF" if add "$MV_IF"
    done
    sleep 2
done
