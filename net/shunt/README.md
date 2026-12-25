<!-- markdownlint-disable -->

# shunt - policy based routing by mac, source, destination and domain

## Table of Contents
* [Description](#description)
* [Quick Start](#quick-start)
* [Main Features](#main-features)
* [Prerequisites](#prerequisites)
  * [Which tunnels work](#which-tunnels-work)
* [Installation and Usage](#installation-and-usage)
* [shunt CLI interface](#shunt-cli-interface)
* [shunt config options](#shunt-config-options)
* [How addresses are learned](#how-addresses-are-learned)
  * [What polling costs](#what-polling-costs)
* [Examples](#examples)
* [What it shells out to](#what-it-shells-out-to)
* [What shunt creates on the system](#what-shunt-creates-on-the-system)
* [Coexistence with pbr and mwan3](#coexistence-with-pbr-and-mwan3)
* [Troubleshooting & debug options](#troubleshooting-and-debug-options)
* [Known limitations](#known-limitations)
* [Support](#support)
* [Removal](#removal)
* [Donations](#donations)

<a id="description"></a>
## Description
shunt routes selected traffic into a policy interface - a VPN tunnel, a second uplink, a mobile connection - chosen by client address, client MAC, destination or domain. It keeps its own nftables table and one routing table per policy, so it coexists with fw4 and with other routing tools instead of competing with them.

The one thing that defines the project: **shunt is not bound to any DNS backend.** It works unchanged with dnsmasq, unbound, smartdns, AdGuard Home or anything else, because it never asks the resolver for anything and never sits in the DNS path. Domain to address mapping comes from two sources shunt owns itself, described under [How addresses are learned](#how-addresses-are-learned).

<a id="quick-start"></a>
## Quick Start
For a typical setup these few steps are enough - see the sections below for details:
1. Install the LuCI companion package: `apk update && apk add luci-app-shunt` (this pulls in the `shunt` backend as a dependency).
2. Make reverse path filtering loose and give the policy interface a masquerading firewall zone - both once, both shown under [Prerequisites](#prerequisites). Without the first, marked traffic is dropped; without the second it is marked and routed and then goes nowhere, which looks exactly like shunt not working.
3. Open LuCI under `Services -> shunt`, add a policy on the `Policies` tab: pick the `Interface`, name the clients under `Source addresses` or `Source MAC addresses`, and list the `Domains` you want routed.
4. Start and verify:

```sh
/etc/init.d/shunt enable
/etc/init.d/shunt start
shunt check
```

**Please note:** a domain policy only takes effect for a client's *next* connection to an address that has just been learned - see [Known limitations](#known-limitations).

<a id="main-features"></a>
## Main Features
* Routes by client address, client MAC, ingress device, destination CIDR, source and destination port and domain, in any combination
* Resolver independent: works with any DNS backend, and with an encrypted upstream, because it reads the plaintext leg between client and resolver
* Wildcard domains (`*.example.com`), learned passively as clients use them
* CNAME targets match as well, so a CDN pattern covers every site that resolves through that CDN
* Domain and address lists from a file - a community-maintained set of thousands of names or networks, without a single UCI entry per line
* Per-policy killswitch: reject the traffic when the interface or proxy is gone, instead of leaking it out of the normal uplink - clients fail at once rather than on a timeout
* Optional health tracking: an interface that is up but dead - a WireGuard tunnel whose peer is gone - is detected by ICMP probes through the interface itself, and its policies fall back until it answers again
* Failover per policy: list several interfaces in order, and new connections move to the next one when an interface goes down or stops answering - running connections stay where they started
* Per-policy action: `route` marks the traffic for the policy interface, `bypass` exempts it from every policy below, `tproxy` hands it to a transparent proxy on the router
* Your own networks stay reachable from a policy client, without listing them anywhere
* Port forwards and services on a second uplink keep working while a tunnel is the default route: replies leave by the interface the connection came in on
* Puts its own table back when something deletes it, `fw4 flush` included
* Own nftables table and routing tables, disjoint mark range - runs beside `pbr` and `mwan3`
* IPv4 and IPv6 throughout, with a MAC selecting a host in both at once
* Per-element counters on every set, connections per policy from conntrack, a ubus status object and a LuCI frontend
* No dependency on a specific DNS backend, no resolver configuration, no include files, no hooks into fw4's ruleset

<a id="prerequisites"></a>
## Prerequisites
* OpenWrt with fw4/nftables
* `ucode` plus `ucode-mod-fs`, `ucode-mod-socket`, `ucode-mod-uci`, `ucode-mod-uloop`, `ucode-mod-resolv`, `ucode-mod-ubus`, `ucode-mod-rtnl`, `ucode-mod-log` and `rpcd-mod-ucode` - all pulled in by the package; `ip` is not needed, routes and rules are written over rtnetlink

`kmod-nft-tproxy` only for a `tproxy` policy, unless the kernel has tproxy built in. It is not pulled in: without it a tproxy policy is reported as an issue and everything else is applied. With `fallback 'main'` the policy is skipped, with `block` its traffic is rejected as if the proxy were down.

IPv6 is optional. On a kernel without it - booted with `ipv6.disable=1` - the IPv6 routes and rules are not rendered, which costs one line in the log; the IPv4 side is applied as usual.

`ucode-mod-resolv` and `ucode-mod-ubus` are soft at runtime: without resolv, poll is skipped and the observer carries the service alone; without ubus, gateway discovery and interface events are skipped and the config's own values are used. Both cost one warning in the log, not a failed start.

<a id="which-tunnels-work"></a>
### Which tunnels work

Any of them, and there is no supported-protocols list to check against, because shunt never asks what protocol an interface speaks. It consumes two things: the device to route into, and a gateway if one is needed. Both come from netifd, and a device netifd does not manage is taken as given.

* **Point to point tunnels** - wireguard, OpenVPN `tun*`, L2TP, PPTP, Tailscale, NetBird and the like - need no gateway at all. The route is `default dev <device> table <n>`.
* **Ethernet style interfaces** - OpenVPN `tap*`, a second wired uplink, a mobile connection - use the gateway discovered from netifd, or `gw4`/`gw6` if you set them.
* **Interfaces netifd does not manage** work by name too. On OpenWrt this is the exception rather than the rule - wireguard, OpenVPN, L2TP and the rest all have netifd protocols and are managed like any other interface. It applies to a tunnel brought up outside netifd, by `wg-quick` or a script of your own; its routes follow the kernel's link messages, so they are in place as soon as the device is. If such an interface does need a gateway, discovery cannot find one and you have to set `gw4`/`gw6` yourself.

**WireGuard: `route_allowed_ips` belongs off, unless the tunnel is the default uplink.** shunt renders `default dev <device>` into the policy's own table, so it needs no route from the tunnel itself. With the option on and `allowed_ips 0.0.0.0/0` netifd installs that prefix as a route in `main` instead, and the whole box follows the tunnel - the situation policy routing exists to avoid. Turning it off is all that is required; nothing else about the peer changes. Where the tunnel is meant to carry everything and the policies carve out the exceptions, leave it on - see [Default uplink and exceptions](#default-uplink-and-exceptions).

**`AllowedIPs` is not a route, and it still applies.** `route_allowed_ips` decides only whether netifd installs routes for those prefixes - they are written to the wireguard configuration either way, and the kernel uses them as its cryptokey filter. A packet whose destination matches no peer's `AllowedIPs` is dropped inside wireguard, however correctly it was routed there. A policy meant to carry general traffic therefore needs `0.0.0.0/0` on the peer, and `::/0` if it carries IPv6; what actually enters the tunnel is decided by the policy's selectors, not by the peer. Narrowing `AllowedIPs` to a few subnets is right only when those subnets really are everything the tunnel should ever carry.

The one thing that does not work is anything that is not a routable interface. Tor is the usual example: it normally offers a SOCKS port, and sending traffic there is a redirect, not a route. shunt marks a packet and looks up a routing table; without a device to put a default route on, there is nothing for it to do.

Two kernel-side prerequisites. shunt never changes either one behind your back - the first can be handed to shunt explicitly (`rp_filter_manage`, below), the second stays with fw4:

**`rp_filter` must be loose on the policy interface.** Marked traffic takes an asymmetric path, so strict reverse path filtering drops it. The kernel decides per incoming packet using `max(net.ipv4.conf.all.rp_filter, net.ipv4.conf.<dev>.rp_filter)`, where `2` is loose - so setting the policy interface alone to `2` suffices even while `all` stays strict. Prefer this: it leaves reverse path filtering intact on every other interface.

```sh
cat > /etc/sysctl.d/99-shunt.conf <<'EOF'
net.ipv4.conf.phy0-sta0.rp_filter=2
EOF
sysctl -p /etc/sysctl.d/99-shunt.conf
```

Replace `phy0-sta0` with your policy interface's device - the `Interface` column on the overview shows it - one line per policy device.

There is a boot-order catch. A device that does not exist yet - a tunnel, or a wifi client interface brought up late - has no `conf/<dev>` entry at boot, so `sysctl -p` cannot set it and skips the line. When the device finally appears it inherits `net.ipv4.conf.default.rp_filter`, and if that is strict the device comes up strict and stays that way until the next `sysctl -p` - which for most setups means until the next reboot, i.e. never in practice. Two ways around it: set `net.ipv4.conf.default.rp_filter=2` as well, which makes every later-appearing interface inherit loose (a little broader, but far short of `all`), or let shunt handle it with the option below.

**`rp_filter_manage` (optional, off by default).** With it set, shunt itself sets `rp_filter=2` on its own policy devices - at start and again whenever one comes up, which is exactly the boot-order moment a static file misses. It only ever touches the devices shunt routes into, never `all` or `default`, and only while the service runs. It is off by default because changing a security setting should be a deliberate choice:

```sh
uci set shunt.@global[0].rp_filter_manage='1'
uci commit shunt
/etc/init.d/shunt restart
```

Whichever way you choose, the daemon checks the live per-device values - at start and again whenever a policy interface comes up - and warns, naming the device, only when a policy device exists and is still strict. A device that is not there yet carries no traffic and triggers no warning; it is checked the moment it appears. With `rp_filter_manage` on the warning therefore simply does not appear - not because the switch is set, but because the values read back are actually loose. With `all` at `2` (or `0`) nothing is ever reported. The package deliberately ships no box-wide sysctl file: `rp_filter` on `all`/`default` is a distribution default OpenWrt sets strict in `/etc/sysctl.d/10-default.conf`, and loosening it there weakens anti-spoofing on every interface, well beyond shunt's own traffic.

**Masquerading stays fw4's job.** shunt marks and routes; it does not touch the firewall's NAT. The policy interface needs a zone with `masq` enabled and forwarding from `lan`, exactly as any other uplink. If the interface is a netifd one - say a wireguard interface named `vpn`:

```sh
uci add firewall zone
uci set firewall.@zone[-1].name='vpn'
uci set firewall.@zone[-1].input='REJECT'
uci set firewall.@zone[-1].output='ACCEPT'
uci set firewall.@zone[-1].forward='REJECT'
uci set firewall.@zone[-1].masq='1'
uci set firewall.@zone[-1].mtu_fix='1'
uci add_list firewall.@zone[-1].network='vpn'

uci add firewall forwarding
uci set firewall.@forwarding[-1].src='lan'
uci set firewall.@forwarding[-1].dest='vpn'

uci commit firewall
/etc/init.d/firewall reload
```

`network` names a **logical interface**, not a device. For a device netifd does not manage - a tunnel brought up outside netifd - use `uci add_list firewall.@zone[-1].device='wg0'` instead. And if the policy interface already has a zone, because it is an ordinary second uplink, there is nothing to do here.

Symptoms of getting this wrong are worth knowing, because they do not look like a firewall problem: the prerouting counters rise, `nft list set` shows the learned address being hit, and the client's connection simply times out.

**The router's own traffic needs the masquerade as well.** A policy without client selectors also covers what the router sends itself, in the `output` chain. Such a packet gets its source address before shunt sees it, from the route `main` would take - usually the WAN address. The mark re-routes the packet into the tunnel, the address stays, and the far end drops it: a WireGuard peer accepts only sources within its `allowed_ips`, and most providers filter the same way. fw4's source NAT runs for local traffic too, so the zone's `masq` fixes this - the zone above is therefore needed even if no LAN client ever uses the policy. Measured: without it, the router's own traffic through a `route` policy is lost, including another tunnel's encapsulated packets; with it, it passes. Destinations `main` already routes into the tunnel - the tunnel's own subnet - are not affected, their source address fits from the start.

<a id="installation-and-usage"></a>
## Installation and Usage
* Update your router's apk repository (`apk update`)
* Install the LuCI companion package `luci-app-shunt`, which also installs the main `shunt` package as a dependency
* Make `rp_filter` loose and give the policy interface a masquerading firewall zone - both are one-time steps with copy-paste commands under [Prerequisites](#prerequisites)
* Configure at least one policy, either in LuCI under `Services -> shunt` or by editing `/etc/config/shunt`
* Enable and start the service, then run `shunt check` - it prints the mark, routing table and rule priority of every accepted policy, a bypass policy by name alone, and every rejected value with its reason
* Check the `Set Reporting` tab to see which addresses were learned, and the `Processing Log` tab for the service's own messages

<a id="shunt-cli-interface"></a>
## shunt CLI interface
All functions are available from the command line, and the config file can be edited directly if you prefer that to LuCI.

```sh
shunt check        # render everything, print marks and issues, change nothing
shunt run          # foreground, the procd service entry point
shunt flush        # tear down table, rules and routes
shunt refresh      # make the running daemon re-read its list files
shunt -v <cmd>     # echo every message to the terminal as well
```

`shunt check` is safe at any time, including while the service runs, because it only renders - it never touches the kernel. Run it after every config change. Note that it says nothing about whether the service is *running*; that is what `/etc/init.d/shunt status` and the LuCI overview are for.

Exit codes: 0 ok, 1 runtime failure, 2 usage or unusable config.

Logging goes to syslog under the tag `shunt`, so `logread -e shunt` shows everything - the daemon's own lines carry its pid, `shunt[1234]:`. Debug lines stay off unless `-v` is given or `option debug '1'` is set - under procd there is no command line, so a bug report needs the config switch. Expect volume: on a router running adblock roughly half of all observed answers are error replies, and debug gives each one a line.

`shunt flush` is the escape hatch if the daemon ever dies without tearing down. It is idempotent and safe on a box that never ran shunt. `/etc/init.d/shunt stop` runs it by itself when the daemon is no longer running - crashed, or given up by procd after repeated crashes; a running daemon tears down on its own way out, from the state it applied, and `stop` returns once it is done.

`shunt refresh` asks the daemon over ubus to re-read every `domain_file` and `dst_file` and reports what it found; it is the one change that does not need a restart. Without a running daemon it says so and exits 1 - nothing is lost, the next start reads the files anyway. Everything else in the config still takes `/etc/init.d/shunt restart`.

<a id="shunt-config-options"></a>
## shunt config options

### Global section

| Option | Default | Description |
| :--- | :--- | :--- |
| enabled | `1` | master switch; `0` means the service starts and exits |
| debug | `0` | log every observed answer and every set write |
| rp_filter_manage | `0` | set rp_filter=2 on shunt's own policy devices, at start and on ifup |
| poll_interval | `300` | seconds between poll cycles, at least 30 |
| entry_ttl | `1200` | ceiling for the lifetime of learned elements, at least 60 |
| learn_limit | `4096` | most addresses one learned set holds, 64 to 65536; see [How addresses are learned](#how-addresses-are-learned) |
| snoop | `1` | enable the passive DNS observer |
| snoop_device | `br-lan` | LAN devices to observe, a list, one entry per segment |
| track_ip | | addresses to probe through every policy interface, a list; none means no tracking, see [Health tracking](#health-tracking-track_ip) |

Values below the minimum are clamped, not rejected, and the clamp is logged. `entry_ttl` should stay well above `poll_interval` - a polled element is rewritten once its remaining timeout drops below half of `entry_ttl`, so the default pair refreshes comfortably within two poll cycles. Elements learned by snoop expire with the TTL of the answer instead, but not before 300 seconds, see [How addresses are learned](#how-addresses-are-learned).

### Policy sections

Each `config policy` section is one routing policy. **The section must be named, and the name must match `[A-Za-z0-9_]{1,24}`** - it becomes an nftables identifier, so a section without a name, or one with a hyphen or a dot in it, is rejected as an issue and never rendered. LuCI enforces the same pattern when a policy is added.

| Option | Description |
| :--- | :--- |
| enabled | `0` skips the section entirely |
| action | `route` (default), `bypass` or `tproxy`, see below |
| interface | netifd logical name (`wan`, `trm_wwan`) or raw netdev (`wg0`, `phy0-sta0`); a list, in order, for [failover](#failover-several-interfaces); `route` only |
| tproxy_port | port the transparent proxy listens on; `tproxy` only, required there |
| fallback | `main` (default) or `block`, see below; `route` and `tproxy` |
| keep_local | `1` (default) keeps traffic on `main` where `main` has a route for it, see below; `route` only |
| inbound | `1` sends the replies of connections that come in on the policy's interfaces back out through them, see below; `route` only, default `0` |
| gw4 / gw6 | gateway override for a single interface; normally unnecessary |
| src | client addresses or CIDRs whose traffic this policy owns |
| src_mac | client MAC addresses, ORed with `src` |
| src_dev | ingress devices (`br-guest`, `lan2`), ORed with `src` and `src_mac`, see below |
| proto | `tcp`, `udp`, or both; a port without one covers both |
| dport | destination ports, single or a range like `8000-8080` |
| sport | source ports, the same form as `dport` |
| dst | destination addresses or CIDRs |
| dst_file | files with destination addresses or CIDRs, one per line, see below |
| domain | domain patterns, see below |
| domain_file | files with domain patterns, one per line, see below |

`src`, `src_mac`, `src_dev`, `dst`, `dst_file`, `domain` and `domain_file` are lists and may repeat.

Interfaces are resolved through netifd: a logical name resolves to its `l3_device`, a raw netdev is adopted if netifd knows it, and a device netifd knows nothing about passes through as given - which on OpenWrt means a tunnel started outside netifd, since wireguard and the other tunnel types have netifd protocols of their own. Gateways are discovered from the same dump, merged across sibling entries, because netifd splits families. `gw4`/`gw6` override discovery for a policy with a single interface and always win there; on a point to point interface no gateway is needed at all. An override that is not a plain address of its family - `192.168.1.1/24`, say - is reported as an issue and leaves that family without the policy's default route, so the policy's `fallback` applies to it.

There is deliberately no list of supported tunnel protocols. shunt asks netifd for the device and the gateway and renders a default route into the policy table - `default via <gw> dev <device>` when a gateway is known, `default dev <device>` when none is needed. Wireguard, OpenVPN in both `tun` and `tap` mode, L2TP, PPTP, Tailscale, NetBird, a second physical uplink or a mobile connection all reduce to those two shapes, so none of them needs a case of its own. See [Which tunnels work](#which-tunnels-work) for the one thing that genuinely does not fit.

### Selectors are ANDed, client selectors OR each other

* `src`, `src_mac` or `src_dev` alone marks everything from those clients
* `dst`, `dst_file`, `domain`, `dport`, `sport` or `proto` alone marks that traffic from everyone - `dport '25'` by itself routes everybody's smtp
* clients plus destinations marks only those clients' traffic to those destinations

`dport`, `sport` and `proto` AND with everything else, so a policy with a client, a domain and `dport 443` covers that client's HTTPS traffic to that domain and nothing more. A port without a protocol matches **both** tcp and udp - "port 443" almost always means QUIC too, and requiring the protocol would let it slip through unnoticed. If ports of one kind or protocols were configured and none of them is usable, the policy is skipped rather than rendered without that narrowing.

`sport` selects connections by the port they are opened **from** - a client whose WireGuard or IPsec always leaves from the same port, or a service on the router that binds one. Like every selector it decides on a connection's first packet, so it does not pick out the replies of a server: those belong to a connection that came in, and the way back for that is [inbound](#inbound-connections-inbound).

This is the single most common source of "it did not work" reports: with a client and a domain both set, a generic `curl ifconfig.me` from that client correctly takes the normal uplink, because `ifconfig.me` is not in the domain list. That is the policy working, not failing.

A client MAC, a client address and an ingress device OR each other, so a host may be named either way. If client selectors were configured and **none** of them is usable - a typo in the only address, say - the policy is skipped with an issue rather than falling back to "every client", which is what an absent client selector otherwise means. The same holds for `dst`: if every destination address is unusable and no domain is left to narrow the policy, it is skipped rather than widened to every destination.

### Selecting clients by MAC

`src_mac` exists mainly for IPv6. Clients prefer rotating privacy addresses for outgoing traffic, so a single IPv6 address is not a usable selector and the LAN prefix covers every host in the segment. A MAC picks exactly one host, in both address families, and keeps doing so when the addresses change. A policy with only `src_mac` therefore needs no v6 address to route v6.

Three limits, none of them guessable:

* **Same layer 2 segment only.** Anything behind another router arrives with that router's MAC.
* **Never the router itself.** The `output` chain sees traffic the router generated, which has no ethernet sender, so MAC rules are not installed there. An address based policy does cover the router; a MAC-only one does not.
* **Phones randomise their MAC**, though usually stable per network. Use the address the client shows in your DHCP leases, not the one on the label.

<a id="selecting-clients-by-ingress-device"></a>
### Selecting clients by ingress device

`src_dev` selects everything that arrives on a device - a whole guest network, an IoT VLAN, a second LAN port - in both address families at once. That is what an address selector cannot do for IPv6 on a line with a dynamic prefix: the delegated prefix changes, and the prefix you configured stops matching the day it does. The device does not change.

```
config policy 'guest'
	option interface 'wg0'
	option fallback  'block'
	list   src_dev   'br-guest'
```

The entry is a kernel device name - `br-guest`, `lan2`, `eth0.20` - as `ip link` shows it, not a netifd interface name. It is matched by name, so a device that does not exist yet is no error: the rule matches nothing until it appears. Like `src_mac`, it exists in prerouting only, so the router's own traffic is never covered by it.

With `keep_local` at its default the devices' traffic to your other networks stays local, and traffic to the router itself - DNS, DHCP, LuCI - is delivered locally whatever the mark says. For domain policies the device has to be observed as well: add it to `snoop_device`, or names its clients ask for are learned by poll alone.

### Domain patterns

```
example.com      matches the apex only
*.example.com    matches subdomains only, at any depth, NOT the apex
```

List both to cover both. This is more typing than dnsmasq's implicit subdomain inclusion, and it is deliberate: dnsmasq's behaviour surprises people regularly, this one does not.

Precedence, in order:

1. an exact match always beats any wildcard
2. among wildcards the longest suffix wins, so `*.cdn.example.com` beats `*.example.com` regardless of which policy declared them
3. the same pattern in two policies belongs to **both**

Rule 3 is what makes one domain usable by two client groups over two different uplinks: the address is written into each policy's set, and each policy's rule matches only its own clients, so they stay apart. Rules 1 and 2 still decide specificity - a shared `*.example.com` never overrides somebody's exact `www.example.com`.

Matching is label aligned, never string suffix: `evilexample.com` does not match `*.example.com`. A bad pattern is collected as an issue, never fatal.

**CNAME targets match too.** A site's own name often points by CNAME to a name of its CDN - `www.example.com` to `e1234.cdn.example.net` - and the answer the client gets carries both. When no policy wants the name that was asked for, snoop tries the CNAME targets in the order of the chain, and the first one a policy wants decides, with the addresses at the end of the chain. So `*.cdn.example.net` routes every site that resolves through that CDN, without listing the sites. The name that was asked for always comes first: a policy that wants it wins over one that wants a CNAME target behind it. poll resolves only the names it was given and is not affected.

<a id="domain-lists-from-a-file"></a>
### Domain lists from a file

A `list domain` entry is right for a handful of names. A community-maintained list has thousands, and the place for those is a file, not UCI:

```
config policy 'vpn'
	option interface   'wg0'
	list  src          '192.168.1.0/24'
	list  domain       'my-own-exception.example'
	list  domain_file  'community.txt'
```

A bare name lives under `/tmp/shunt/`, which shunt creates at start; an absolute path is taken as given, for a list kept on a mounted drive. The default is tmpfs on purpose: a list of that size rewritten every day belongs in RAM, not on the flash the overlay sits on. The price is that after a reboot the file is not there until whatever produces it has run again, and that is handled, not worked around - see below.

A list you maintain by hand belongs in `/etc/shunt/`, named by its absolute path, e.g. `list domain_file '/etc/shunt/streaming.txt'`. The package creates the directory, it survives a reboot and is part of the sysupgrade backup. LuCI edits the files directly in it under `Services -> shunt -> List File Editor`: every file a policy names there is offered, one that does not exist yet is created with the first save, and saving runs `shunt refresh`. Files up to 64 KB can be edited that way; files in any other place are left alone.

Ready-made lists per service - Netflix, Spotify, YouTube and many more - are maintained by the community in [v2fly/domain-list-community](https://github.com/v2fly/domain-list-community/tree/master/data), one file per service. Their syntax differs: a plain name there includes its subdomains, while shunt wants `example.com` and `*.example.com`. To take one over, download the file and use `Import...` in the List File Editor with `Convert v2fly list`, or do the same on the command line:

```sh
f=/etc/shunt/netflix.txt
uclient-fetch -q -O - https://raw.githubusercontent.com/v2fly/domain-list-community/master/data/netflix |
awk '{ sub(/#.*/, "") } !NF || $1 ~ /^(regexp|keyword|include):/ { next } sub(/^full:/, "", $1) { print $1; next } { sub(/^domain:/, "", $1); print $1; print "*." $1 }' > $f.tmp &&
[ -s $f.tmp ] && mv $f.tmp $f && shunt refresh
```

Rules without a counterpart in shunt are left out: `regexp:`, `keyword:`, and `include:`, which refers to another list - import that one into a file of its own if you need it. The import only fills the editor and keeps every line shunt can't use as a comment, nothing is written before `Save`. The lists are neither part of shunt nor checked by it, so have a look at what you import.

The file holds one pattern per line in the same two shapes as `list domain` - `example.com` or `*.example.com` - with `#` starting a comment and blank lines ignored. It is read at start, validated by the same rules, and its patterns join the policy's own; `domain` and `domain_file` are additive, and a file may be named by more than one policy. A file that is not there, is unreadable or holds no usable pattern is reported as an issue against the policy and contributes nothing; the policy itself is still rendered, so with `domain_file` as its only domain selector its learned sets simply stay empty until the file arrives. Bad lines are counted and the first one is named, rather than logging every one of them.

Two things distinguish a file entry from a `list domain` one, both deliberate:

* **File entries are learned by snoop only.** poll resolves the names you typed, not the ones from a file - ten thousand names every `poll_interval` is a DNS storm, not a service. A name from a file reaches its set when a client on the observed LAN segment asks for it, which for a large list is exactly when it matters and never before. The [first-connection caveat](#known-limitations) applies to every one of them.
* **shunt reads the file, it does not fetch it.** Where the list comes from and how often it changes is a job for cron, a script or a package of its own, and whatever writes the file runs `shunt refresh` afterwards: the daemon re-reads every domain file and swaps its matcher, and nothing else moves - no restart, the nftables table, the routes and the learned addresses all stay as they are. Write the new list to a temporary name and rename it over the old one, so a half-written file is never read:

```sh
uclient-fetch -q -O /tmp/shunt/community.tmp https://example.org/domains.txt && mv /tmp/shunt/community.tmp /tmp/shunt/community.txt && shunt refresh
```

Run from cron that covers the reboot case as well: the first run after boot creates the file and the refresh loads it. That keeps shunt independent of the network, of any download tool and of the format a list publisher happens to choose - converting `hosts` or dnsmasq syntax into one pattern per line is one `sed` away and stays outside the daemon.

What a large list costs: 100k patterns take about two seconds to load and roughly 40 MB of memory on an x86 test box, so expect several seconds and a proportionally smaller footprint on a router, at start and on every refresh. A file above 4 MiB is refused outright as an issue. `shunt check` prints how many files were read and how many patterns they contributed, `shunt refresh` does the same for the running daemon, and `ubus call shunt status` shows the count under `files` together with the time of the last refresh.

<a id="address-lists-from-a-file"></a>
### Address lists from a file

`dst_file` is the same mechanism for destinations: a provider's published ranges, a country list, a set of CDN networks - thousands of prefixes that have no business in UCI.

```
config policy 'streaming'
	option interface 'wg0'
	list   src       '192.168.1.0/24'
	list   dst_file  'provider.txt'
```

The file holds one IPv4 or IPv6 address or prefix per line, both families mixed as they come, with `#` starting a comment and blank lines ignored. Name, location, size limit, issues and `shunt refresh` work exactly as for a [domain file](#domain-lists-from-a-file), and `dst` and `dst_file` are additive. Every entry is checked by the rules a `list dst` entry is checked by, so a bad line costs that line and never the ruleset.

Overlapping prefixes are fine: the sets are created with `auto-merge`, so `10.0.0.0/8` next to `10.1.0.0/16` is folded into one instead of failing the whole batch. The policy gets its static sets for both families even while the file is missing, so a later file may bring either family. `shunt refresh` flushes and refills those sets in one nftables transaction - the set is never seen half-filled - and leaves everything else in place.

Ready-made address lists are in [Loyalsoldier/geoip](https://github.com/Loyalsoldier/geoip/tree/release/text), rebuilt every week: services such as Telegram, Facebook or Netflix, and one file per country. They need no conversion. Small ones go through `Import...` in the List File Editor; those above 64 KB belong in `/tmp/shunt/` and are fetched by cron:

```sh
f=/tmp/shunt/google.txt
uclient-fetch -q -O $f.tmp https://raw.githubusercontent.com/Loyalsoldier/geoip/release/text/google.txt && mv $f.tmp $f && shunt refresh
```

They suit a service with a network of its own, above all one whose apps connect to fixed addresses without DNS, like Telegram. Cloudflare, CloudFront, Fastly and Google host countless other services on the same addresses, and a policy with one of these lists takes all of them along - for a service behind a CDN a domain list is the better choice.

A list of 100k prefixes takes about two seconds to read and roughly 40 MB of memory on an x86 test box, and nftables about two seconds to load it, at start and on every refresh; expect several times that on a router.

### Actions: route, bypass or tproxy

`action 'route'` (default) is the policy shape everything above describes: matching traffic is marked and looked up in the policy's own table.

`action 'bypass'` marks nothing. Its rule ends evaluation and the packet leaves shunt untouched, which is the equivalent of pbr's `ignore`: since a packet takes the first policy it matches, a bypass section carves an exception out of every policy **below** it. It needs no `interface`, consumes no mark, and gets no routing table or ip rule of its own - `fallback`, `keep_local` and the gateway overrides are not read.

The selectors are the same ones a routing policy uses, domains included, so an exception can be as narrow as one client's traffic to one name:

```
config policy 'no_vpn'
	option action 'bypass'
	list  src     '192.168.1.50'
	list  domain  'bank.example.com'

config policy 'vpn'
	option interface 'wg0'
	list  src        '192.168.1.50'
```

Order matters and only order: a bypass section placed after the policy it is meant to except from never sees the packet.

<a id="transparent-proxy-tproxy"></a>
### Transparent proxy: tproxy

`action 'tproxy'` hands the selected traffic to a transparent proxy running on the router - `hev-socks5-tproxy`, `sing-box` or `xray` in tproxy mode, or anything else that accepts `IP_TRANSPARENT` connections. shunt only steers: it does not start, configure or watch the proxy. It needs `kmod-nft-tproxy`, or a kernel with tproxy built in. A loaded or installed module is taken from the file system; otherwise shunt asks the kernel itself, with an `nft -c` dry run of a single tproxy rule that installs nothing.

```
config policy 'proxy'
	option action      'tproxy'
	option tproxy_port '1088'
	option fallback    'block'
	list   src         '192.168.1.0/24'
	list   domain      '*.example.com'
```

The selectors are the usual ones. tproxy carries tcp and udp only, so a tproxy policy without `proto` covers both, and the proxy must listen for every protocol the policy selects. A policy consumes a mark and gets a routing table holding a single `local default dev lo` route - that is how the selected packets reach a socket on the router without their destination being rewritten.

shunt delivers to `127.0.0.1` and `::1`. A proxy listening on loopback or on the wildcard address is found; one bound to the router's LAN address is not. The address is not left to the kernel on purpose: without one it picks the address of the incoming interface, and a proxy bound to loopback would never be found - the statement fails silently and the traffic is not proxied.

Each family needs a listener that accepts it. A proxy on `0.0.0.0` or `127.0.0.1` serves IPv4 only, so the IPv6 traffic of the policy finds no listener and follows `fallback`. Listen on `::` - which takes both families unless the proxy sets `IPV6_V6ONLY` - or on both loopback addresses.

Destinations on the router itself are never proxied, nor broadcast and multicast: DNS, DHCP, LuCI and SSH of a selected client reach the router as they would without shunt, and stay reachable with `fallback 'block'` while the proxy is down. This is tproxy's counterpart to `keep_local`, built in and not switchable. It covers the router's own addresses only - traffic to your other networks is forwarded unicast and is proxied like any other. A proxy on the router cannot reach those networks on the client's behalf in a useful way, so exempt them with a `bypass` section above the tproxy policy:

```
config policy 'no_proxy'
	option action 'bypass'
	list  dst     '192.168.0.0/16'
	list  dst     'fd00::/8'
```

`fallback` decides what a **new** flow does when no listener is found - proxy stopped, crashed, wrong port: `main` (default) lets it take the normal uplink, `block` rejects it - tcp with a reset, anything else with ICMP admin-prohibited, so the client gives up at once instead of on a timeout. A flow that was already proxied is rejected the same way once its listener is gone, whatever the fallback. Its state is in the proxy, and its conntrack entry was never NATed, so forwarding the rest of it would put the client's own address on the uplink - measured, which is why this does not follow `fallback`. A missing or invalid `tproxy_port` and a kernel without tproxy count as a proxy that is down: `block` rejects, `main` skips the policy.

Without `proto` or `dport` the policy owns every protocol its clients send, not only what a proxy can take. `fallback 'block'` therefore also rejects ICMP, ESP, GRE and the rest - while the proxy runs too, so `ping` from those clients never gets out. Router addresses, broadcast and multicast stay exempt as above, which keeps neighbour discovery and the router's own services working. With `proto` or `dport` the policy owns only what it names and `block` rejects only that; everything else the client sends - QUIC for a policy narrowed to `proto 'tcp'` - takes the normal uplink.

`interface`, `keep_local` and the gateway overrides are not read, and `keep_local '1'` set explicitly is reported - the exemption of the router's own addresses above takes its place. It would break the policy: main would forward packets the kernel has already handed to the proxy's socket, and the kernel drops those.

Only traffic passing through the router is proxied. tproxy exists in the prerouting hook alone, so the router's own traffic is not touched by a tproxy policy - which also keeps the proxy's upstream connections from looping back into it.

The proxied traffic is delivered to the router itself, so fw4 applies its **input** rules, not its forward rules. On `lan`, with input `ACCEPT`, nothing needs doing. A zone with input `REJECT` or `DROP` - a guest network, typically - drops it, and shunt cannot override that from its own table, because a drop in any base chain is final. The packet still carries its original destination port, so a rule on the proxy port does not match; match the policy's mark instead (`shunt check` prints it):

```
config rule
	option name   'Allow-guest-tproxy'
	option src    'guest'
	option mark   '0x01000000/0xff000000'
	option target 'ACCEPT'
```

**Example backend: hev-socks5-tproxy.** It turns tproxy traffic into connections to a SOCKS5 server and is packaged for OpenWrt. Its sample `/etc/hev-socks5-tproxy/main.yml` already fits the policy above - tcp and udp on `::` port 1088, the SOCKS5 server expected on `127.0.0.1:1080`:

```
socks5:
  port: 1080
  address: 127.0.0.1
  udp: 'udp'

tcp:
  port: 1088
  address: '::'

udp:
  port: 1088
  address: '::'
```

Point `socks5` at your server, then enable the service with `uci set hev-socks5-tproxy.config.enabled='1'`, `uci commit hev-socks5-tproxy` and `/etc/init.d/hev-socks5-tproxy start`. Its own connections to the SOCKS5 server start on the router, so the tproxy policy never sees them; a `route` policy can still send them through a tunnel.

**br_netfilter breaks tproxy behind a bridge.** With `kmod-br-netfilter` loaded and `net.bridge.bridge-nf-call-iptables` (or `-ip6tables`) at `1` - dockerd needs it and turns it on - bridged traffic runs through the inet hooks in the bridge's own pass. For a client on `br-lan` the tproxy statement still finds the listener, but TCP answers the client's SYN with a reset, and the connection never opens. This is the kernel's behaviour, not shunt's; it fails the same way with a hand-written tproxy rule. shunt does not change a box-wide switch that something else set, it reports it as an issue on each tproxy policy. Setting the key back to `0` makes tproxy work, at the price of whatever needed it.

<a id="local-traffic-keep_local"></a>
### Local traffic: keep_local

A policy that names only clients marks everything those clients send, and the mark decides the routing table before the destination is looked at. Without `keep_local` that includes traffic to your own networks: a marked packet to another VLAN would find only the policy table's default route and leave through the tunnel, and with `fallback 'block'` it would be rejected.

`keep_local '1'` (default) renders a second ip rule per family, on the same mark and one priority ahead of the policy rule, that consults `main` with the default route suppressed:

```
ip rule add pref 31001 fwmark 0x1000000/0xff000000 lookup main suppress_prefixlength 0
ip rule add pref 31501 fwmark 0x1000000/0xff000000 lookup 8001
```

Anything `main` has a **specific** route for - every attached subnet, every static route - keeps taking it; everything that would have used the default route falls through to the policy rule. The policy itself is unaffected, because its whole purpose is the default route it renders into its own table.

`keep_local '0'` renders the policy rule alone. That is the hermetic form: with `fallback 'block'` nothing marked can leave through another interface, at the price of the local traffic above. Set it only where a leak matters more than reaching your own networks, and expect to name the destinations you still want reachable in a `bypass` section instead.

<a id="inbound-connections-inbound"></a>
### Inbound connections: inbound

Policies select what goes out. A connection that comes in - a port forward to a server on the LAN, ssh or a WireGuard server on the router - is answered by whatever `main` says, and that is wrong as soon as the interface it came in on is not the default route. With a tunnel as the default, a request arrives on `wan` and the answer leaves through the tunnel, from an address the client never talked to; the tunnel's far end drops it or the client does. The connection never gets past its first packet.

`option inbound '1'` closes that. A connection whose first packet arrives on one of the policy's interfaces is recorded on its conntrack entry, and its replies are routed by that interface's table - from a host behind the router as well as from the router itself:

```
config policy 'isp'
	option interface 'wan'
	option inbound   '1'
```

A policy with `inbound` needs no selector of its own; without one it only does this. With selectors it also routes what they select, as any policy. Each interface of an inbound policy takes a second mark with its own table and rules, so the replies are told apart from the policy's outgoing traffic whatever interface either uses, and a connection that came in is never re-marked by a policy below: its first packet ends evaluation. With several interfaces, each one answers for what came in on it. While an interface is down, or dead with [track_ip](#health-tracking-track_ip), its replies follow the policy's [fallback](#fallback-main-or-block), the same as its outgoing traffic.

The device is matched by name, kept current on every interface event: an interface that is down at start, a PPPoE link before it has dialled, is picked up when it comes up. `rp_filter` must be loose on the interface, as for every policy interface - with the default route elsewhere, strict reverse path filtering drops the request before there is an answer to route. Measured with a tunnel as the default route and the uplink as an inbound policy: a port forward and a service on the router answer through the uplink, while the LAN's own traffic keeps the tunnel.

### Policy precedence

Section order in `/etc/config/shunt`, top to bottom. There is no `priority` option - one less value to set wrong. A packet matching two policies takes the earlier one; rule evaluation ends at the first match.

Note that domain precedence is resolved *before* this, at the matcher: the most specific pattern wins even if it sits in a later section.

### Fallback: main or block

`fallback 'main'` (default) renders no default route into the policy table, so when the policy interface is down the table is empty and marked traffic falls through to `main` - the normal uplink. Traffic keeps flowing, unpolicied.

`fallback 'block'` adds a `prohibit` default at metric 9999 to the policy table. While the interface is up its own default has the lower metric and wins; when the interface drops, the kernel withdraws that route and the prohibit route catches everything, answering it with ICMP admin-prohibited. The kernel rate-limits those ICMP errors per client, though, and a client that keeps retrying flows into the blocked policy uses up its budget, so its next connection attempt would be dropped silently and time out - measured. While every interface of the policy is down or dead, its mark chain therefore resets tcp itself, which is not rate-limited: a tcp connection fails at once, whatever else the client sends; everything else still gets the ICMP answer. That is the killswitch: traffic belonging to the policy stops rather than leaking out of the wrong interface. It stops at the destinations the policy actually owns - see [keep_local](#local-traffic-keep_local) for what a marked packet to one of your own networks does, and how to make the killswitch hermetic.

Any other value is reported as an issue and treated as `block`: a typo stops the policy's traffic at worst, it does not leak it.

<a id="health-tracking-track_ip"></a>
### Health tracking: track_ip

The fallback takes over when the policy interface goes down - and only then. An interface can be up and dead: netifd keeps a WireGuard interface up whether or not its peer answers, and a tunnel whose server is gone, or an uplink with an outage behind the modem, looks exactly like a working one. `track_ip` closes that gap. List one or more addresses that answer ICMP echo and are reachable through every policy interface - public resolvers are the usual choice:

```
config global
	list track_ip '1.1.1.1'
	list track_ip '9.9.9.9'
	list track_ip '2606:4700:4700::1111'
```

Every interface a `route` policy uses is then probed every 5 seconds, each target once per round. A round counts as answered when any target replies, so one unreachable target, or a tunnel without IPv6, does not take the interface down. Three unanswered rounds in a row make the interface dead, three answered ones bring it back - 15 to 20 seconds either way, measured. The timing has no options.

**List targets of both families.** A target only tests the path of its own family, so the list decides what "alive" means. With IPv6 targets alone an interface is judged by its IPv6 path only: a tunnel without IPv6 is never seen alive, and a dual-stack tunnel whose IPv6 lags behind after boot or fails on its own counts as dead while IPv4 works fine - the same holds the other way round with IPv4 targets alone. Whenever the policy interfaces carry both families, or differ in which ones they carry, list at least one IPv4 and one IPv6 target, as in the example above.

A dead device is handled exactly like one whose link went down: the default route leaves its policies' tables and the [fallback](#fallback-main-or-block) takes over. With `block` new connections are rejected - tcp with a reset, at once; with `main` they take the normal uplink. Connections that were running into the dead interface are moved by that too and reset by the kernel, which they would not have survived anyway. Connections opened through `main` during the outage are left unmarked, so they stay on the normal uplink when the interface comes back instead of being torn down - only new connections return to it, measured. `tproxy` and `bypass` policies are not tracked.

The probes leave from the router through the policy device itself: from a raw socket bound to the device, with a mark of its own that leads to a probe table holding the same default route as the device's policies. That table is never withdrawn, so a dead device keeps being probed and is noticed when it recovers, and the binding keeps a probe from ever leaving through another uplink and reporting the wrong interface alive. Two things follow from that path. The replies arrive on the policy device from an address the main table routes elsewhere, so `rp_filter` must be loose there - as it must for shunt anyway, see [Which tunnels work](#which-tunnels-work). And on WireGuard the targets must lie within the peer's `AllowedIPs`, which a full tunnel's `0.0.0.0/0` and `::/0` cover.

Without `track_ip` none of this exists and the ruleset is the same as without the option. `ubus call shunt status` lists each tracked interface under `track`, by its configured name with its current device, alive or not and since when, and `shunt check` prints its probe mark and table. State changes are logged:

```
shunt: track: wg0 does not answer - its policies fall back until it does
shunt: track: wg0 answers again - its policies are back on it
```

<a id="failover-several-interfaces"></a>
### Failover: several interfaces

`interface` takes a list. The interfaces are used in the order given: new connections go to the first one that works, and when it goes down - netifd reports it down, or with [track_ip](#health-tracking-track_ip) it stops answering - they go to the next one. When an earlier interface works again, new connections return to it. Only when none works does the policy's [fallback](#fallback-main-or-block) apply. An interface whose name cannot be a device name is reported as an issue and counts as down, and a policy without any interface goes straight to its fallback.

```
config policy 'streaming'
	list interface 'wg0'
	list interface 'wg1'
	list interface 'wan'
	list domain '*.example.com'
	option fallback 'block'
```

A connection stays on the interface it started on. Each interface of the policy has a mark of its own, recorded on the connection's conntrack entry, so a switch moves new connections only: those running on the backup when the first interface returns keep the backup until they end - nothing is reset by the return, measured. Those running on an interface that dies are moved by its fallback and reset, as with a single interface; they would not have survived the dead path anyway.

Without `track_ip` the switch follows netifd's interface state, at once on `ifdown` and `ifup`. That covers an interface that really goes down - a PPPoE or LTE link, a wifi uplink. A WireGuard interface stays up when its peer is gone, so for tunnels the switch needs `track_ip`.

Each interface costs one of the 255 marks, with its own routing table and rules. `gw4`/`gw6` name the gateway of one interface, so with several they are ignored with an issue, and every interface takes the gateway netifd reports for it. `shunt check` prints a line per interface, `ubus call shunt status` shows under `active` which interface each policy's new connections use, and every switch is logged:

```
shunt: policy streaming: new connections use wg1
shunt: policy streaming: no interface left - fallback block
```

There is no load balancing: an interface is used while it works and the next one only when it does not.

<a id="default-uplink-and-exceptions"></a>
### Default uplink and exceptions

shunt routes only what its policies select. Everything else follows `main`, and which uplink `main` uses is decided by the interface metrics, not by shunt. A box with a normal uplink and a tunnel can therefore be set up either way round:

**ISP as default, selected clients through the tunnel.** The uplink keeps its default route in `main`, the tunnel installs none (`route_allowed_ips '0'`). The policy names the tunnel as its `interface`:

```
config policy 'vpn'
	option interface 'wg0'
	list  src_mac    'aa:bb:cc:dd:ee:ff'
```

**Tunnel as default, selected clients through the ISP.** The tunnel carries the default route in `main` (`route_allowed_ips '1'` and a lower `metric` than the uplink), and the policy names the uplink as its `interface`:

```
config policy 'isp'
	option interface 'wan'
	list  src_mac    'aa:bb:cc:dd:ee:ff'
```

In both forms the policy's own table decides for its clients in both address families, so the metrics matter only for traffic no policy selects. Set them explicitly on both sides anyway: netifd's default `metric 0` stays 0 for IPv4, but the kernel stores an IPv6 route with metric 0 as 1024. An interface left at the default therefore wins the IPv4 default route and loses the IPv6 one against any interface with an explicit metric - unselected clients then leave through different uplinks per family.

**On a DHCPv6 uplink the `metric` of `wan6` has no effect on IPv6.** odhcp6c gives the routes from the router advertisement a metric of their own - the default route 512 at the router's medium preference, 384 at high, 640 at low, on-link prefixes 256 - and netifd applies an interface's `metric` only to routes without one. IPv4 from DHCP does take the interface metric. So the tunnel's metric has to sit on the right side of both values: for the ISP as default above the uplink's IPv4 metric and above 640, `1024` covers both; for the tunnel as default below the uplink's IPv4 metric and below 384.

In the tunnel-as-default form a port forward on the uplink, or a service on the router reached through it, needs the uplink's policy to have [inbound](#inbound-connections-inbound) set - without it the replies take the tunnel.

`fallback 'block'` covers the policy's clients only. In the tunnel-as-default form, unselected clients move to the uplink when the tunnel goes down, because netifd withdraws the tunnel's route from `main` and the uplink's is left. Preventing that is a matter of the firewall, not of shunt.

**A tunnel inside another tunnel needs no policy.** To carry WireGuard `wg1` through `wg2`, route `wg1`'s endpoint into `wg2` with a plain route in `main`. Only the destination decides, and WireGuard's own route lookup sees that route, so it picks `wg2` and its address together. A policy would mark the encapsulated packets only after that, with the WAN address already set, and need masquerade on top - see [Prerequisites](#prerequisites). netifd already pins each endpoint with a host route; `tunlink` keeps `wg2`'s on the uplink, so it cannot follow a default route through `wg1` into a loop:

```
config interface 'wg2'
	option proto 'wireguard'
	option tunlink 'wan'
	...

config route
	option interface 'wg2'
	option target '<wg1 endpoint>/32'
```

`wg2`'s peer must cover that endpoint in `allowed_ips` - `0.0.0.0/0` with `route_allowed_ips '0'` does, and keeps `wg2` usable as a policy interface for other traffic. `wg1` needs an MTU at least 80 below `wg2`'s. To send the router's own traffic through `wg1`, make it the default in `main` as above (`route_allowed_ips '1'`, lower `metric` than the uplink); shunt is then left with what it is for, the exceptions.

<a id="how-addresses-are-learned"></a>
## How addresses are learned
Two sources feed the same nftables sets, union with an element timeout. They are complementary, not alternative modes.

* **poll** resolves the configured names through whatever system resolver exists, on a fixed interval. It warms the sets before the first client packet, so first contact does not race. Wildcards are not names and cannot be polled, and names from a `domain_file` are not polled by design - see [Domain lists from a file](#domain-lists-from-a-file).
* **snoop** passively observes DNS responses on the LAN side via AF_PACKET with a BPF filter matching **UDP source port 53** - answers, not questions - including one level of VLAN tagging. Only frames the router itself sends out on the device count: that is where every answer a client gets passes, from the router's own resolver or forwarded from another one, while a frame that came in from the segment was sent by a host there. It covers CDN variance and wildcards, which poll cannot. It reads; it never writes anything back onto the wire and never sits between a client and its resolver. If it dies, DNS keeps working and only the policy stops applying.

The two sources differ in how long an element lives. A snooped element carries the TTL of the answer it came from - the shortest one, when a message mixes several - clamped to the range 300 to `entry_ttl` seconds. So an address a CDN hands out for 30 seconds is gone from the set five minutes after the last answer that named it, while a name with a day-long TTL is capped at `entry_ttl` and re-learned on its next answer. A polled element carries `entry_ttl`: the resolver interface hands back addresses without their TTL, so poll has nothing better than the ceiling. Where both sources see the same address the longer bound wins - an answer only ever extends an element, never cuts it short, and the write cache only rewrites an element when the new expiry is later by at least half of the lifetime the answer carries, so a burst of identical answers costs one write.

The floor and the one-way rule are there because the TTL a client is given is not how long it uses an address. An answer from the router's own resolver cache carries only the time left in that cache - a few seconds, if the entry is about to run out - and browsers keep a resolved address for a minute and more regardless, and open new connections to it from their pool without asking again. With the TTL taken literally, the element lapsed while the client still sent there, and every new connection in that gap took the normal uplink - measured with a video CDN that hands out four addresses of eight per answer, where a reconnecting player went to an address that had dropped out of the set two minutes before.

The kernel timeout runs a few seconds past that lifetime: the current write interval plus two seconds, so four on an ordinary box. A client asks again when the TTL runs out, and the write for the new answer reaches the set up to one write interval later; an element timed out to the second would be missing for exactly that gap, and a connection opened in it would start on the normal uplink and stay there. The slack follows the interval because the gap does - on a box where writes are expensive and the interval has grown, see [What shunt creates on the system](#what-shunt-creates-on-the-system), elements outlive their TTL by correspondingly more.

This is also the honest answer to the question every IP-based policy router gets: what about a CDN address that the domain stops using while some other site starts to? Nothing on layer 3 can tell two names apart once they share an address, shunt included. What shunt can do is keep the address no longer than the longest answer that named it, and at least as long as clients go on using it - erring towards routing a little too much through the policy rather than letting policy traffic out of the wrong interface.

<a id="what-polling-costs"></a>
### What polling costs

"Polling" invites the assumption of waste, so here is the arithmetic. One cycle is a single call asking for A and AAAA of every listed name: two lookups per name per interval, against the **local** resolver. Ten names at the default 300 seconds is 240 lookups an hour - about what a dozen web page loads cost, on a network whose own DNS traffic runs to hundreds of answers in a few minutes. There is no polling of anything else: no interface scanning, no ruleset re-rendering, no periodic writes. A polled element is only rewritten when its remaining lifetime has dropped below half.

Two costs worth knowing:

* A name that does not resolve holds the cycle until it times out (2s, one retry). The query runs in a child process of its own, so the observer and the ubus object are not held up meanwhile - measured: answers seen during such a cycle reach their sets as fast as any other. An unresolvable name is still reported by name, because it costs a cycle its timeout every time.
* For names with a TTL shorter than the interval the local cache has expired, so poll does refetch upstream rather than answering from cache.

What that means in practice:

* **Pick the device the answers cross on their way to the clients**, normally `br-lan`. Only what leaves the router on it is read, so a device on the uplink side, where answers come in, yields nothing. It must be an **Ethernet type** device - a bridge, a VLAN device, a physical port, a wireless interface. A tunnel or PPP interface has no ethernet header, so neither the packet filter nor the decoder can read it, and the failure is silent: nothing matches, nothing is logged.
* **Only the client-to-resolver leg matters, and only whether *it* is encrypted.** What the resolver does upstream is irrelevant: the usual OpenWrt setup - unbound or dnsmasq on the router, forwarding upstream over DoT or DoH
  - is fully covered, because the client asked in plain text over the LAN and the answer comes back the same way.
* **A client that speaks DoH or DoT itself is invisible**, because it bypasses the local resolver. That is the one encryption case that costs coverage.
* **One entry per layer 2 segment.** A guest or IoT VLAN on its own device never carries the answers of the main LAN, so it needs its own `snoop_device` entry. A device that cannot be opened costs one warning; the others keep running.
* **The router's own lookups are not seen.** poll's queries leave through the uplink, not the LAN device.
* Not seen either: DNS over TCP, DNS on a port other than 53, and a second stacked VLAN tag.
* **Forged answers from the segment are not learned.** A host on an observed segment can build a frame that reads as a DNS answer, but it can only send it *into* the router, and snoop reads only what the router sends out - such a frame is counted as `inbound` and dropped. Without that, the host could put addresses of its choosing into the learned set of any domain policy whose pattern it can name: into a `route` policy that sends more traffic through the tunnel, into a `bypass` policy it takes traffic out of the policies below, a killswitch included. Two ways remain, both outside the default setup: a **bridge port** as `snoop_device` - the bridge sends the frames of its other ports out through it as well - and a frame the router **forwards** from another segment, which the firewall between the zones decides on. Observe the bridge or VLAN device, not its ports, and keep a guest or IoT network from reaching the observed one; such a network is better covered by `src_dev` with addresses, ports or `dst_file` anyway. What is bounded is the damage: a learned set holds at most `learn_limit` addresses, 4096 unless configured, counted per policy and address family - so a flooded set costs a bounded amount of memory and leaves every other policy learning as before. An address beyond the limit is not learned until older ones expire, which for the policy means it takes the normal uplink; the log names the full set once per poll interval, and `ubus call shunt status` counts the addresses turned away per policy under `capped`. A policy with a very large list or several hundred polled names can come near the default honestly - if `capped` shows up without an attacker, raise the limit.

A name in a `domain` list that never resolves is reported once, by name and policy:

```
poll: www.example.com (policy vpn) has no address - the policy entry has no effect until it resolves
```

Once on the way in and once on recovery, never in between. The first cycle runs immediately at start, so a typo shows up within seconds. Wildcards cannot produce this message - nothing can tell whether `*.example.com` was ever meant to match anything.

<a id="examples"></a>
## Examples

**One client, one domain family, over a wireguard tunnel**

```
config policy 'vpn'
	option enabled   '1'
	option interface 'wg0'
	option fallback  'main'
	list  src        '192.168.1.50'
	list  domain     'example.com'
	list  domain     '*.example.com'
```

**A whole IoT VLAN over a mobile uplink, killswitch on**

The client is named by MAC, so it is covered in both address families without listing a rotating IPv6 address:

```
config global
	list  snoop_device 'br-lan'
	list  snoop_device 'br-iot'

config policy 'iot'
	option enabled   '1'
	option interface 'trm_wwan'
	option fallback  'block'
	list  src_mac    'aa:bb:cc:dd:ee:ff'
	list  domain     '*.vendor-cloud.com'
```

**The same domain for two client groups over two uplinks**

Both policies claim `www.example.com`; each routes only its own clients:

```
config policy 'wwan'
	option interface 'trm_wwan'
	list  src        '10.168.30.70'
	list  domain     'www.example.com'

config policy 'vpn'
	option interface 'wg0'
	list  src        '10.168.1.20'
	list  domain     'www.example.com'
```

**An exception for one client, over a policy that covers the whole subnet**

The bypass section comes first, so the packets it matches never reach the policy below it. Everything else from the subnet goes into the tunnel:

```
config policy 'no_vpn'
	option action 'bypass'
	list  src     '192.168.1.50'
	list  domain  'bank.example.com'
	list  domain  '*.bank.example.com'

config policy 'subnet'
	option interface 'wg0'
	list  src        '192.168.1.0/24'
```

**A whole guest network into the tunnel**

`br-guest` is the device, not the netifd interface. It covers the guest network's IPv4 and IPv6 alike, whatever prefix the provider hands out:

```
config policy 'guest'
	option interface 'wg0'
	option fallback  'block'
	list   src_dev   'br-guest'
```

**One port for everybody**

No client, no destination - every smtp connection leaves through the second uplink:

```
config policy 'smtp'
	option interface 'wan2'
	list   dport     '25'
```

**A destination range without any domain**

```
config policy 'office'
	option interface 'wg0'
	list  src        '192.168.1.0/24'
	list  dst        '10.0.0.0/8'
```

<a id="what-it-shells-out-to"></a>
### What it shells out to

Almost nothing. The daemon and the rpcd backend work through ucode's native bindings - `fs`, `socket` for the AF_PACKET observer, `uci`, `uloop`, `ubus`, `resolv`, `rtnl` and `log` - and rpcd carries the LuCI side, so there is no shell glue, no `awk`, no temporary state files. Logging goes to syslog through the binding, not through a `logger` process per line.

One external command remains:

| Command | Why |
| :--- | :--- |
| `nft` | the ruleset is applied and read as one atomic batch; ucode has no nftables binding |

Routes and rules go over rtnetlink through `ucode-mod-rtnl`, the same binding the rpcd backend reads them with, so there is no `ip` process per command and no `ip` dependency. A route on a device that does not exist yet is reported by the kernel's own reason rather than an exit code, and `rp_filter_manage` writes the `/proc/sys` value directly instead of calling `sysctl`.

Nothing is ever handed to a shell for parsing: the daemon starts `nft -f -` and its table check `nft list tables` from argument arrays without any shell, the rpcd backend checks the table the same way, and the two remaining command lines - the tproxy probe `nft -c -f -` and `nft -j list` in the rpcd backend, both for their stderr redirection - are built from constants and set names nft itself reported, so no configuration value or captured data reaches a command line.

<a id="what-shunt-creates-on-the-system"></a>
## What shunt creates on the system

```
table inet shunt                     own table, see below
  chain prerouting                   filter hook prerouting, priority mangle
  chain output                       route hook output, priority mangle
  set d4_<policy> / d6_<policy>      learned, flags timeout, per-element counter
  set s4_<policy> / s6_<policy>      static dst and dst_file, flags interval, auto-merge, counter
  set c4_<policy> / c6_<policy>      client src selectors, interval, auto-merge, counter
  set m_<policy>                     client MACs, no family digit, counter
  set i_<policy>                     client ingress devices, no family digit, counter
  set n<j>_<policy>                  devices of an inbound policy's interface j, refilled on interface events

fwmark                               <index> << 24, mask 0xff000000, one index per policy interface,
                                     a second one per interface with inbound
                                     with track_ip: 0xff000000 counting down, one per tracked interface
ct mark                              same bits, set on a flow's first packet
ip rule pref                         30000 + <n> a tracked interface's probes, with track_ip
                                     31000 + <index> keep_local's main lookup
                                     31500 + <index> the policy table
routing table                        8000 + <index>, for tproxy: local default dev lo
                                     with fallback 'block': prohibit default metric 9999
                                     8500 + <n>, a tracked interface's probe table
chain mk_<policy>                    the mark statement of the interface in use, for a policy
                                     with several interfaces, with fallback 'block' (plus a tcp
                                     reset while all are dead), or with track_ip and fallback 'main'
/var/run/shunt.learned               learned addresses across a restart or reload, deleted on start
```

A `bypass` policy is only a rule in the prerouting and output chains: no mark, no table, no ip rule, and it does not count against the 255. A `tproxy` policy has rules in prerouting only, and no keep_local rule. The mark mask is fixed at `0xff000000`, which allows 255 policy interfaces - a policy with several interfaces takes one for each, `inbound` one more for each; with `track_ip` each tracked interface takes one more for its probes. The `output` chain is `type route` so the router's own marked traffic is re-routed after the mark is set.

Every set carries per-element counters, so "is this element ever hit" is one look at `nft list set inet shunt <set>` rather than a tcpdump session. The two kinds count different things: nftables tests a rule left to right, so a **client** set counts every packet that matched the selector, whether or not the destination matched afterwards; a **learned** set is the last lookup in the rule, so a hit there means the packet really was marked. A busy client beside learned addresses at zero is a client that has not visited any of the routed domains, not a fault.

**The table can be deleted from outside, and comes back.** `fw4 reload` and `fw4 restart` touch only `table inet fw4`, so shunt's table survives both. `fw4 flush` does not: it walks `nft list tables` and deletes every table it finds, shunt's included - and that is exactly what `/etc/init.d/firewall stop` runs. Nothing in the kernel reports the loss, so the daemon checks that its table is still there once per poll cycle, and immediately whenever a write into a learned set fails. If it is gone, the ruleset is re-applied and every learned address the daemon still has on record goes back into its set with the time it has left, on the next write - two seconds at most on an ordinary box. The kernel lost the elements, the daemon did not:

```
shunt: ruleset gone from the kernel - re-applying; `fw4 flush`, as run by `/etc/init.d/firewall stop`, deletes every nftables table
shunt: ruleset re-applied - 42 learned address(es) queued to be written back
```

The routes and ip rules are not affected by any of this - they are re-asserted every poll cycle anyway. Until the check runs, marked traffic simply is not marked, so it takes the normal uplink; with `fallback 'block'` that means the killswitch is not in force either. `ubus call shunt status` counts the recoveries as `reapplied`.

**Writes are batched, and the interval adapts.** `nft -f` reads the entire ruleset from the kernel before it resolves a single name, so on a box that also runs a tool with very large sets - banIP with 238k elements, measured - one `add element` costs seconds of CPU, and `nft --check` alone costs the same. That is a known bug in nftables (netfilter bugzilla #1735, open since 2024), not something shunt can fix, so observed addresses are collected and applied together by a timer.

The interval follows what the last write actually cost, between 2 and 60 seconds: on an ordinary box a write takes milliseconds and the interval stays at its floor. Where it is expensive the interval grows until nftables takes a bounded share of the machine instead of all of it, at the price of a learned address reaching its set later. Both numbers show up under `debug`.

The timer only carries refreshes of addresses already in a set. While the interval is at its floor, an address the sets do not have yet - never seen, or lapsed - is written right after the answer that brought it, together with whatever else is queued, at most once a second; a new address that hits that limit goes out one second later. A client typically opens several connections after one lookup, and without this every one of them in the first two seconds would miss the element. Once the interval has grown, new addresses wait for the timer like everything else, because the write itself is what costs seconds there.

**A reload keeps learned state.** Applying the configuration destroys and re-creates the table atomically, and a reload is a restart of the daemon, so on its way out the daemon writes the learned addresses it holds to `/var/run/shunt.learned` and the next start writes them back with the time they have left. An address comes back only into its own policy, and only if that policy's `domain` and `domain_file` entries are unchanged - the file names, not the file contents, the same as `shunt refresh` - so a policy that now names other domains starts empty instead of inheriting the old ones. The file is read once and deleted, and only a restart or reload uses it: `/etc/init.d/shunt stop` followed by `start` begins empty, which is also the way to drop learned addresses on purpose. It lives in tmpfs, so after a reboot, or when the daemon crashed instead of stopping, the sets start empty too and poll and snoop refill them. The log says how many addresses came over and how many were dropped with a changed or removed policy.

**A flow is routed once, on its first packet.** The mark a `route` policy sets is also written to the flow's conntrack entry, and every later packet of the flow in the original direction takes its mark from there and never reaches the set lookups; flows that got no mark, or a `bypass`, stay settled the same way. That is what makes a set change safe for connections already running: the kernel kills a masqueraded conntrack entry whose output interface changes, so re-marking a live flow would reset it - measured, not assumed. The same rule holds across a reload. Conntrack survives it, so a connection keeps the decision it started with, including the policy index encoded in its mark; if a reload reorders the policies, that index may now belong to a different policy. Existing connections are not re-evaluated against the new configuration, new connections follow it. Reboot, or restart the client's connections, if that matters after a reorder.

<a id="coexistence-with-pbr-and-mwan3"></a>
## Coexistence with pbr and mwan3
shunt is an independent implementation, not a fork of `pbr`. It covers what pbr policies select by - client address, MAC, ingress device, destination, ports and domain - with a configuration of its own. [pbr2shunt](https://github.com/dibdot/pbr2shunt) translates an existing `/etc/config/pbr` and reports what it could not carry over: negation, protocols other than tcp and udp, hostnames as clients and pbr's chain selector.

Running both at once during a migration is safe by construction:

| | pbr | mwan3 | shunt |
| :--- | :--- | :--- | :--- |
| fwmark and ct mark mask | `0x00ff0000` | `0x00003f00` | `0xff000000` |
| ip rule pref | 30000 counting down | ~1001-3250 | 31000 and 31500 counting up, 30001 up with `track_ip` |
| routing tables | dynamic from ~256 | 1-250 | 8000+n, 8500+n with `track_ip` |
| nft | chains in fw4's table | | own `inet shunt` table |

The mark bits are disjoint and all three mask their writes. Where pbr and shunt both match, pbr's lower rule priority wins, deterministically. So move policies over one at a time and retire pbr once its config is empty.

Anything shunt cannot see is worth knowing about: marks set via `SO_MARK` on a daemon socket (OpenVPN's `--mark`) or by an eBPF program are invisible to any inspection. If a box uses those, check the mark ranges by hand.

<a id="troubleshooting-and-debug-options"></a>
## Troubleshooting & debug options

### Did the policy actually match?

The authoritative check needs no route lookups at all:

```sh
nft reset counters table inet shunt
# generate traffic from the client
nft list chain inet shunt prerouting        # rule counters moved?
tcpdump -ni <policy-interface> host <addr>  # the flow leaves where it should
```

The wire capture is ground truth - but capture a **learned address**, not everything: on a router whose policy interface is also a normal uplink, an unfiltered capture shows traffic that has nothing to do with shunt. An IP echo service is a convenient confirmation, but it only discriminates uplinks that actually have different exits.

The route lookup variant asks the kernel directly:

```sh
ip route get <addr> mark 0x1000000
ip route get <addr>
```

The first answer must name the policy table, the second the normal uplink. With `keep_local` on - the default - pick a destination **outside** your own networks for this: an address in an attached subnet or behind a static route deliberately answers with `main` in both lines, and that is the feature working, not the policy failing.

**The first line needs iproute2's `ip`**, because BusyBox's `route get` does not understand `mark` - one build rejects it outright, the OpenWrt one sends an incomplete netlink request that the kernel answers with `EINVAL`. shunt itself no longer depends on `ip`, so install `ip-tiny` for this check: `route` and `rule` are complete there, the tiny build only strips exotic objects. The second line, without a mark, works with BusyBox too.

Adding `from <client> iif br-lan` makes the lookup more precise, with one further catch worth a confused test session: **`iif` is not optional** there. Without it, `from` a non-local address makes the kernel validate a locally originated lookup and answer `ENETUNREACH` regardless of any table's content, which reads like broken routing and is not.

### What the observer discards, and why

Most DNS answers on a network are of no use to a routing policy, so snoop counts what it discarded and why. `ubus call shunt status` reports those counters, and the LuCI overview shows them with readable labels.

The set counters are no measure of traffic: the ruleset hands an established connection its mark from conntrack and returns before any set lookup, so an element counts only the packets that open a connection to it - a running download or video stream adds nothing. What a policy carries right now is in the `Connections` column of the LuCI overview, `connections` per mark in `ubus call luci.shunt status`: the open entries of the conntrack table whose mark is that of the policy and interface, closing ones left out, counted at most every ten seconds. A connection stays there after its address has dropped out of the learned set - it keeps the mark it started with.

| Verdict | Meaning |
| :--- | :--- |
| inbound | the frame came in from the segment instead of leaving the router - not an answer any client got |
| frame:E_* | the packet did not decode, e.g. `E_FRAG` for a fragment |
| dns:E_* | the message did not parse, e.g. `E_RCODE` for NXDOMAIN |
| qtype | the question was not for an address at all |
| nomatch | neither the name nor a CNAME target in the answer belongs to a policy |
| noaddr | a policy's name was asked for an address, the answer carried none |

`qtype` is usually the largest category and that is expected: current browsers and operating systems ask for **HTTPS records (type 65)** alongside every A and AAAA. `noaddr` is the other half of that distinction: the question *was* A or AAAA for a name a policy wants, the reply is well formed, and the answer section still holds no address - NODATA.

The checks run in order and the **first** one wins, so these are "first reason to discard" rather than independent counters: a PTR query for a name you route counts as `qtype`, never as `nomatch`. The header and the question are checked first; past the CNAME targets the answer section is read only for a name a policy wants, so an answer for any other name counts as `nomatch` even when its answer section would not have parsed, and `noaddr` never counts names no policy wants.

A high discard count is therefore not a fault. The one number that says whether the observer is doing its job is the matched count next to them.

### When the whole ruleset is gone

`/etc/init.d/firewall stop` runs `fw4 flush`, which deletes **every** nftables table on the box, shunt's among them - `fw4 restart` and `fw4 reload` do not. Nothing is marked from that moment, so all policy traffic takes the normal uplink and a `fallback 'block'` killswitch is not in force either.

The daemon notices this within one `poll_interval`, or immediately if a learned address is written in the meantime, and re-applies its ruleset; the log says so twice, once for the loss and once for the recovery. `nft list table inet shunt` and the LuCI overview both show whether the table is there now, and `ubus call shunt status` counts how often it had to come back:

```sh
ubus call shunt status | grep reapplied
```

A number that keeps climbing means something on the box flushes nftables repeatedly. Look for a service that calls `fw4 flush` or `nft flush ruleset` in an init or hotplug script - shunt only puts its own table back, it cannot stop whatever removes it.

### When a policy stops applying after a reconnect

The kernel removes routes from a policy table when the interface goes down, after which the fwmark rule falls through to `main` while every counter keeps counting. shunt handles this on two levels: a ubus listener on `network.interface` rebuilds the route half on ifup/ifdown, and every poll tick replays the route commands as a keeper. Learned sets survive both. The rebuild is applied on top of what is there - a rule that exists stays, a route is replaced in place, and only the default route of an interface that is down now is taken out - so an interface event, whichever interface it is about, opens no gap in which marked traffic would take the main table. A device netifd does not manage - a tunnel from `wg-quick` or a script - raises no interface event; for those shunt listens to the kernel's link messages, so a policy device that appears, changes or goes away rebuilds the routes within a second as well. If neither is available, only the keeper remains, so recovery takes up to one `poll_interval`.

### Debug logging

```sh
uci set shunt.@global[0].debug='1'
uci commit shunt
/etc/init.d/shunt restart
logread -e shunt
```

Set it back to `0` afterwards. Every observed answer and every set write gets a line, which on a busy network is a lot.

<a id="known-limitations"></a>
## Known limitations
These are consequences of the design, stated rather than worked around:

* **Clients that speak DoH or DoT themselves are invisible to snoop.** poll still covers the names you list explicitly; wildcards do not work for those clients. A *resolver* forwarding upstream over DoT or DoH changes nothing.
* **Wildcards require snoop.** poll can only resolve names it was given, and `*.example.com` is not a name.
* **One CDN address serves many domains.** If a policy routes `example.com` and the address behind it also serves a thousand other sites, those sites follow the same policy. This is unsolvable at layer 3 by anything that routes on addresses.
* **The first connection to a newly seen address starts on the old path, and is then moved.** snoop learns from the response the client is reading at that moment, so the client's SYN is usually out before the element reaches the set - a new address is written right away, but that still takes an `nft` run, and a client connects within milliseconds of its answer. Holding the answer back until the set is written would put shunt between client and resolver, which is exactly what snoop avoids. A flow's route is decided on its first packet and kept on the conntrack entry, so that connection would stay on the normal uplink for as long as it runs - a video stream for minutes, measured. So once the element is written, shunt deletes the conntrack entries of the new address, by writing it to `/proc/net/nf_conntrack` (an OpenWrt kernel patch, the same banIP uses after a ban). The connection's next packet starts a new entry that takes the policy; the server resets the connection, and the client opens it again through the policy interface. Connections of other clients to the same address are cut once too and reconnect their own way. Only addresses learned by snoop are flushed, not those from poll or carried over a restart. Listing the entry point explicitly still avoids the gap altogether, because poll warms it before any client asks.
* **What snoop learns is only as trustworthy as what the router sends onto the observed device.** A forged answer from the segment itself is dropped; one the router passes on - from a bridge port or forwarded from another segment - is learned like a real one, see [How addresses are learned](#how-addresses-are-learned); each learned set is capped at `learn_limit` addresses.
* **DNS over TCP is not observed.** Port 53 over TCP needs reassembly, which is out of scope; answers large enough to force TCP are rare in the traffic shunt cares about.
* **Route and rule application is best effort.** At boot a tunnel interface may not exist yet, so its default route cannot be added and the policy's `fallback` applies: with `main` the rule falls through to the main table, with `block` it hits the prohibit route, which needs no interface. The missing routes follow on the interface's ifup event, no restart needed, and the log says so in one info line naming the interfaces. A route that fails for any other reason - or through an interface netifd does not know at all - is a warning, one line per distinct reason.
* **Poll before the uplink.** At boot the first poll cycle usually runs before `wan` is up, so every name comes back without an address and the log warns for each. As long as the last cycle left a name unresolved or failed outright, every `ifup` polls again right after the route rebuild, so the names resolve as soon as an uplink is there instead of one `poll_interval` later. A name that never resolves - a typo, a dead domain - is polled again on each `ifup` as well; that is one query per event and nothing more.
* **An outside flush of nftables is repaired, not prevented.** Any tool may delete shunt's table - `fw4 flush` does. shunt re-applies it within one poll interval, or sooner, and until then nothing is marked.

**Out of scope permanently:** resolver-integrated set population (dnsmasq `nftset`, AdGuard Home etc.). Being independent of the DNS backend is the entire point of the project, so adopting a backend-specific mechanism would give up the one property that distinguishes it. Also out: DSCP tagging and user include files.

<a id="support"></a>
## Support
Please report issues with as much detail as possible - the output of `shunt check`, the relevant part of `logread -e shunt` with `debug` enabled, your `/etc/config/shunt`, and the OpenWrt version of the device. Please join the shunt discussion in this [forum thread](https://forum.openwrt.org/t/shunt-policy-based-routing-for-any-dns-backend/252748) or contact me by mail <dev@brenken.org>.

<a id="removal"></a>
## Removal
Stop the service with `/etc/init.d/shunt stop`, which also tears down the nftables table, the routing tables and the ip rules, then remove the `shunt` and `luci-app-shunt` packages if necessary. `shunt flush` does the teardown alone, should anything be left behind.

<a id="donations"></a>
## Donations
You like this project - is there a way to donate? Generally speaking "No" - I have a well-paying full-time job and my OpenWrt projects are just a hobby of mine in my spare time.

If you still insist to donate some bucks ...
* I would be happy if you put your money in kind into other, social projects in your area, e.g. a children's hospice
* Let's meet and invite me for a coffee if you are in my area, the “Markgräfler Land” in southern Germany or in Switzerland (Basel)
* Send your money to my [PayPal account](https://www.paypal.me/DirkBrenken) and I will collect your donations over the year to support various social projects in my area

No matter what you decide - thank you very much for your support!

Have fun!  
Dirk
