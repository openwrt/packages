#!/bin/sh
#
# Some Rights Reserved. 2026 Federico Pietro Briata
#
# Licensed under the GNU General Public License (GPL) version 2 or later
# and the 3-Clause BSD License.

MESH_IF=bat0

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
# netifd creates bat0 with the routing_algo of /etc/config/network, which cannot change while bat0 exists
ALGO=$(batctl ra 2>/dev/null | awk -v iface="$MESH_IF:" '$1 == "*" && $2 == iface {print $3}')
[ "$ALGO" = BATMAN_V ] || logger -t apup-watchdog "WARNING: $MESH_IF runs ${ALGO:-no routing algorithm}, not BATMAN_V: set routing_algo in /etc/config/network"
while true; do
    PREFIXES=$(uci -q show wireless | sed -n "s/^wireless\.[^.]*\.apup_peer_ifname_prefix='\(.*\)'\$/\1/p")
    for sta_path in /sys/class/net/*.sta* $(for p in $PREFIXES; do echo "/sys/class/net/$p"*; done); do
        [ -e "$sta_path" ] || continue
        sta_if=${sta_path##*/}
        peer_parent "$sta_if" || continue
        if batctl meshif "$MESH_IF" if | awk -v iface="$sta_if:" '$1 == iface {found=1} END {exit !found}'; then
            continue
        fi
        logger -t apup-watchdog "Adding $sta_if"
        batctl meshif "$MESH_IF" if add "$sta_if"
    done
    sleep 2
done
