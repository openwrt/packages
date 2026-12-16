# hotspot-failover

Backup internet for an OpenWrt network over a Wi-Fi hotspot, for example a phone's.

Install the package on the router and on every OpenWrt access point, then
enable it on the router only. The access points join by themselves.

When the router's main uplink stops answering, the access point that hears a
listed hotspot (a source) best joins it as a client and the router sends all
traffic through that access point. When the main uplink is back, everything
returns on its own.

## Roles

- **Coordinator**: the device where it is enabled, the router with the main uplink.
  - pings the public DNS servers it resolves through over the main uplink every 10 s,
  - after 3 failures in a row it routes all traffic to the access point that has joined a source, and after 3 successes it switches back,
  - keeps the sources and their passwords,
  - LuCI page **Network → Hotspot failover**: Enable, the sources with signal badges, the current source, statistics and a throughput chart.
- **Member**: every other device with the package. It finds the coordinator as its default gateway and stays idle until the coordinator is enabled.
  - during an outage it scans on its least loaded radio, 5 GHz first and 2.4 GHz only when no source answers on 5 GHz, and reports what it hears. The coordinator chooses the member that hears an enabled source best, and only that member joins it,
  - it never scans outside an outage. A scan takes the radio off its channel, so the signal of the sources is known only during an outage,
  - when the coordinator is disabled, it removes its client interface, routes and addresses again.

Scans use the channels the radio may use in its country, without DFS, radar and no-IR channels.

## Pairing and passwords

- A member registers with the coordinator over HTTP with its dropbear ed25519 host key, from the LAN only. Its address is bound to its MAC address and key.
- Members that register within 10 minutes after the coordinator was enabled are approved automatically. Later ones show up in LuCI and are approved with one click. A member with a new key needs a new approval.
- HTTP carries no passwords. An approved member reads them over SSH with its host key, only when it is about to join a source. On the coordinator that key may run nothing but the export, with no shell, no forwarding and no pty, and only from the address it was approved for.
- Only lines tagged `hotspot-failover:<address>` in `/etc/dropbear/authorized_keys` are managed, all other keys stay as they are.

Coordinator and member talk over a transit network `10.99.<last octet of the member>.0/30` on the LAN.

## Files

Installed by this package and by `luci-app-hotspot-failover`.

| File | Purpose |
| --- | --- |
| `usr/share/hotspot-failover/daemon.uc` | coordinator and member, export over SSH |
| `etc/init.d/hotspot-failover` | service |
| `etc/config/hotspot_failover` | `enabled`, sources and registered access points |
| `www/cgi-bin/hotspot-failover` | registration and state for the members |
| `www/luci-static/resources/view/hotspot-failover.js` | LuCI page |
| `usr/share/luci/menu.d/luci-app-hotspot-failover.json` | LuCI menu |
| `usr/share/rpcd/acl.d/luci-app-hotspot-failover.json` | LuCI ACL |

## Install

Install `hotspot-failover` and `luci-app-hotspot-failover` on the router and on
every OpenWrt access point, then press Enable on the LuCI page of the router.
The access points join by themselves.

`/etc/init.d/hotspot-failover stop` removes the routes, addresses, managed keys and the Wi-Fi client again.

## Requirements

OpenWrt with ucode (`ucode-mod-uci`, `ucode-mod-ubus`, `ucode-mod-uloop`, `ucode-mod-fs`), `nftables`, `iw`,
`uclient-fetch`, uhttpd, dropbear with `dbclient`, and `wpad` with client support on the members. No extra packages.
