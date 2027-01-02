<!-- markdownlint-disable -->

# mdns-gate, a directional mDNS reflector

## Table of Contents
* [Description](#description)
* [Main Features](#main-features)
* [Prerequisites](#prerequisites)
* [Installation and Usage](#installation-and-usage)
* [Config options](#config-options)
* [Filter](#filter)
* [Devices](#devices)
* [Firewall](#firewall)
* [Security](#security)
* [Coming from Avahi or mdns-repeater](#coming-from-avahi-or-mdns-repeater)
* [Limitations](#limitations)
* [Troubleshooting](#troubleshooting)
* [Support](#support)
* [Donations](#donations)

<a id="description"></a>
## Description
Speakers, printers, TVs and many other devices are discovered via multicast DNS (mDNS). mDNS is link-local and never routed, so these devices are not found as soon as they live in their own network, e.g. in an IoT VLAN.

mdns-gate forwards mDNS packets between networks, but only in the direction you need. Every network has a role:

* **client** networks look for services, e.g. LAN with your phones and notebooks
* **service** networks offer them, e.g. IoT with your speakers and printers

| Packet                     | client → service | service → client |
| :------------------------- | :--------------: | :--------------: |
| Query                      | forwarded        | dropped          |
| Response, announcement     | dropped          | forwarded        |
| Probe for a new host name  | dropped          | dropped          |

IoT devices can therefore neither look for services in your LAN nor see what is announced there. Nothing is forwarded between two client networks or between two service networks.

<a id="main-features"></a>
## Main Features
* Directional forwarding with client and service networks
* IPv4 and IPv6, no option required. IPv6 is skipped on networks where it is disabled
* Packets are forwarded verbatim. There is no cache and no record is re-encoded, so clients get exactly what the device has sent
* Optional filter to forward certain services only, e.g. Spotify Connect and AirPlay
* List of all devices and their services in the service networks, in LuCI and on the command line
* Uses OpenWrt network names, the service follows interface changes automatically
* Optional firewall rules for mDNS, active only while the service is running
* Small ucode daemon, runs as dedicated user `mdns-gate` without any capabilities
* Runs in a read-only jail which only contains the daemon and its libraries, if `procd-ujail` is installed
* Rate limit of 200 packets per second and interface, contains floods and loops with other reflectors

<a id="prerequisites"></a>
## Prerequisites
* [OpenWrt](https://openwrt.org) with `ucode`, `ucode-mod-fs` and `ucode-mod-socket` (installed as dependencies)
* At least two networks which are both configured on the router
* No other active mDNS reflector on these networks

<a id="installation-and-usage"></a>
## Installation and Usage
Install the package, then set your networks and enable the service in `/etc/config/mdns-gate`. A setup with LAN and guest network as clients of an IoT network:

```
config mdns-gate 'global'
	option enabled '1'
	list client 'lan'
	list client 'guest'
	list service 'iot'
```

Check the [firewall](#firewall) and start the service:

```sh
/etc/init.d/mdns-gate restart
```

The process list should show the resolved device of every network, e.g. `client=br-lan.10 client=br-lan.20 service=br-lan.30`:

```sh
ps w | grep '[c]lient='
```

<a id="config-options"></a>
## Config options

| Option   | Type   | Default | Description                                                        |
| :------- | :----- | :------ | :----------------------------------------------------------------- |
| enabled  | option | 0       | enable the mdns-gate service                                       |
| firewall | option | 0       | accept mDNS from the firewall zones of all networks listed below   |
| client   | list   | lan     | networks which look for services                                   |
| service  | list   | iot     | networks which offer services                                      |
| filter   | list   | -       | service types to forward, all services if empty                    |

Use the network names from `/etc/config/network`, not device names. This applies to VLANs as well: use the network on top of the VLAN, e.g. `iot` for the device `br-lan.30`. A network can be listed as client and service at the same time. If all networks have both roles, everything except probes is forwarded in all directions.

<a id="filter"></a>
## Filter
By default, every service is forwarded. To forward certain services only, list their types:

```
	list filter '_spotify-connect._tcp'
	list filter '_airplay._tcp'
	list filter '_raop._tcp'
```

A service type always has the form `_name._tcp` or `_name._udp`, a trailing `.local` is accepted. Upper and lower case don't matter. The service doesn't start with an invalid entry. The [device list](#devices) shows the types in your network.

* **Queries** are forwarded unless they only ask for other services
* **Responses** are forwarded if they announce at least one of the listed services, or if they don't announce any service at all, e.g. the address of a host
* Devices often announce several services in one packet. In this case mdns-gate sets the lifetime (TTL) of the unwanted records to zero, clients treat them as removed services. Nothing else in the packet is changed

Many apps need more than one type, AirPlay speakers for example use `_airplay._tcp` and `_raop._tcp`. If a device disappears, remove the filter first and add the types one by one.

Clients keep known services in their cache. After changing the filter, unwanted services may still be listed for up to 75 minutes. Reconnecting the client to the network usually clears its cache.

The filter keeps the device lists of your clients tidy, it's not a security feature. A malicious device can announce anything as one of the listed services, and the filter doesn't block the connection to a device.

<a id="devices"></a>
## Devices
To see which devices and services exist in your service networks, use the "Device Scanner" in LuCI or run:

```
/etc/init.d/mdns-gate scan
```

The result is a JSON list with the addresses, service types, instance names and ports of every device. Use `jsonfilter` to get certain values only, e.g. the names of all devices or all service types:

```sh
/etc/init.d/mdns-gate scan | jsonfilter -e '@[*].host'
/etc/init.d/mdns-gate scan | jsonfilter -e '@[*].services[*].type' | sort -u
```

The scan takes about six seconds and ignores the filter, so it also finds services which are not forwarded. It asks for the service types of every device, for the most common types and for the types of your filter. Sleeping devices may be missing, just try again.

In LuCI, the button "+" adds a service type to the [filter](#filter). Save and apply the changes afterwards.

The scan runs as the unprivileged user `mdns-gate` and needs the same [firewall rule](#firewall) for mDNS as the service itself. With `option firewall '1'` the service has to be running. All names are announced by the devices themselves and not verified.

<a id="firewall"></a>
## Firewall
mdns-gate only takes care of the discovery. The firewall has to permit two things:

**1. mDNS to the router.** Needed for every zone that rejects input, typically guest and IoT. Set `option firewall '1'` and mdns-gate accepts UDP port 5353 from the zones of its client and service networks. Nothing is written to `/etc/config/firewall`, the rules disappear when the service is stopped. The firewall places them before your own rules, so they also win over a rule that rejects mDNS in one of these zones. Upstream networks, i.e. networks with a default route, are excluded. Restart mdns-gate after moving a network to another zone.

If you prefer to manage it yourself, leave the option disabled and add a rule for every zone:

```
config rule
	option name 'Allow-mDNS-iot'
	option src 'iot'
	option proto 'udp'
	option dest_port '5353'
	option target 'ACCEPT'
```

Both variants cover IPv4 and IPv6. A zone or rule with `option family 'ipv4'` keeps IPv6 responses away from mdns-gate, discovery then works via IPv4 only.

**2. The connection to the device itself.** After the discovery, clients talk directly to the device. mdns-gate never opens this path on its own:

```
config forwarding
	option src 'lan'
	option dest 'iot'
```

Some apps additionally expect connections from the device back to the client, e.g. for status updates. If devices are found but controls don't respond properly, look for rejected connections from the service to the client network and allow them for these devices only.

<a id="security"></a>
## Security
mdns-gate can't be used as a proxy from a service network into a client network:

* Only mDNS responses are forwarded in this direction, no queries. This doesn't apply if a network has both roles
* They are always sent to the fixed mDNS multicast address on port 5353, the sender can't choose a host or a port
* mdns-gate never permits connections between the networks, this is up to your [firewall](#firewall)
* The daemon runs as an unprivileged user and limits the packets per second. Install `procd-ujail` to run it in a jail as well

What remains is the nature of mDNS, it has no authentication. mdns-gate doesn't verify the content of responses, so a malicious device in a service network can announce any name or service to the clients, e.g. pretend to be your printer. It also sees the forwarded queries of the clients. Only list networks as service whose devices you want to be visible.

<a id="coming-from-avahi-or-mdns-repeater"></a>
## Coming from Avahi or mdns-repeater
**Avahi:** Set `enable-reflector=no` in `/etc/avahi/avahi-daemon.conf` and restart Avahi. It can keep running next to mdns-gate to announce services of the router itself. As of version 0.9-rc5, the Avahi reflector has two problems that mdns-gate avoids by design:
* NSEC records are reflected with invalid compression pointers, some clients then discard the whole response, see [avahi/avahi#934](https://github.com/avahi/avahi/pull/934)
* Repeated queries are answered from the cache without address and port of the service, clients relying on these records don't find the device

**mdns-repeater:** It also forwards packets verbatim, but always between all interfaces and in both directions. If that is what you want, it does the job well.

<a id="limitations"></a>
## Limitations
* No translation between IPv4 and IPv6, a query received via IPv4 is only forwarded via IPv4
* Addresses are not modified. Link-local addresses (`fe80::/10`) in a response are forwarded as well, although they can't be reached from other networks. Clients use the other addresses of the device instead
* Legacy unicast queries (source port other than 5353, see RFC 6762, section 6.7) are not supported
* mDNS only, other discovery protocols like SSDP/UPnP are not forwarded
* No filter for single devices

<a id="troubleshooting"></a>
## Troubleshooting
Look for messages of the service first:

```sh
logread -e mdns-gate
```

* **`network 'xyz' is not available, skipped`**: the network is down or doesn't exist. The service restarts by itself as soon as the network comes up
* **`network 'xyz' has no firewall zone, no rule added`**: `option firewall` is enabled, but the network is not part of any zone
* **`network 'xyz' is an upstream network, no rule added`**: the network has a default route. If this is really intended, e.g. behind another router, add your own rule
* **`'xyz' is not a valid service type`**: fix or remove this entry of the [filter](#filter), the service doesn't start until then
* **`no IPv4 address, IPv4 skipped`**: the device has no usable IPv4 address, only IPv6 is forwarded there
* **`limit of 200 packets per second reached, is there another reflector?`**: usually a loop, disable the other reflector. Otherwise a device in this network floods mDNS. The message is logged at most once per minute

If a device is not found, open the app on the client and watch both sides. The query has to show up in the service network, the response of the device in the client network. In both cases the sender is the router:

```sh
tcpdump -ni br-lan.30 udp port 5353    # service network
tcpdump -ni br-lan.10 udp port 5353    # client network
```

If the device answers in the service network, but nothing arrives in the client network, the firewall rule for the service zone is missing in most cases. tcpdump sees packets before the firewall drops them.

<a id="support"></a>
## Support
Please join the mdns-gate discussion in this [forum thread](https://forum.openwrt.org/t/mdns-gate-support-thread/256835) or contact me by mail <dev@brenken.org>.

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
