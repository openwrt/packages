#!/usr/bin/ucode -S
// mdns-gate, a directional mDNS reflector
// Copyright (c) 2026-2027 Dirk Brenken (dev@brenken.org)
// SPDX-License-Identifier: GPL-3.0-only

// Packets are forwarded without a cache and without re-encoding any records. They stay untouched,
// unless a filter is set and a response mixes wanted and unwanted services.
//   queries:   client  -> service
//   responses: service -> client

'use strict';

import * as socket from 'socket';
import { readfile, stdout } from 'fs';

const GROUP4 = '224.0.0.251', GROUP6 = 'ff02::fb', PORT = 5353;
const MAXLEN = 9000;	// RFC 6762, section 17
const EAGAIN = 11;
const MAXLABELS = 1000;	// per packet if a filter is set, more than ever fit into a regular frame
const TYPE_A = 1, TYPE_PTR = 12, TYPE_AAAA = 28, TYPE_SRV = 33;
const MAXRATE = 200;	// max. packets per second and link, limits floods and loops with other reflectors

const SCANTIME = 6;	// seconds
const MAXITEMS = 500;	// max. number of types, instances, hosts and addresses of a scan
// asked for by every scan, as not every device lists its services
const KNOWN = [
	'_airplay._tcp', '_androidtvremote2._tcp', '_esphomelib._tcp', '_googlecast._tcp', '_hap._tcp',
	'_heos-audio._tcp', '_homeconnect._tcp', '_hue._tcp', '_ipp._tcp', '_ipps._tcp', '_linkplay._tcp',
	'_matter._tcp', '_matterc._udp', '_raop._tcp', '_shelly._tcp', '_sonos._tcp', '_spotify-connect._tcp',
	'_uscan._tcp'
];

let services = {};	// the wanted service types, empty without a filter
let links = [], own4 = {}, own6 = {}, own6_read = 0;

function fail(link, what) {
	warn(`${link.dev}: ${what}: ${socket.error()}\n`);
	exit(1);
}

function open_socket(link, family, options) {
	let sock = socket.create(family, socket.SOCK_DGRAM | socket.SOCK_NONBLOCK, 0) ?? fail(link, 'socket');

	for (let opt in [
		[ socket.SOL_SOCKET, socket.SO_REUSEADDR, true ],
		[ socket.SOL_SOCKET, socket.SO_BINDTODEVICE, link.dev ],
		...options
	])
		sock.setopt(...opt) ?? fail(link, 'setsockopt');

	return sock;
}

function open4(dev) {
	let link = { dev, family: socket.AF_INET, group: { address: GROUP4, port: PORT } };

	// a connected socket reveals the source address used on this device
	let probe = open_socket(link, socket.AF_INET, []);
	let address = probe.connect(link.group) ? probe.sockname().address : null;
	let mreq = { multiaddr: GROUP4, address, ifindex: 0 };

	// without an own address, the kernel picks one of another device and refuses this option
	let usable = address && probe.setopt(socket.IPPROTO_IP, socket.IP_MULTICAST_IF, mreq);

	probe.close();

	if (!usable) {
		warn(`${dev}: no IPv4 address, IPv4 skipped\n`);
		return null;
	}

	own4[address] = true;

	link.sock = open_socket(link, socket.AF_INET, [
		[ socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, mreq ],
		[ socket.IPPROTO_IP, socket.IP_MULTICAST_IF, mreq ],
		[ socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 255 ],
		[ socket.IPPROTO_IP, socket.IP_MULTICAST_LOOP, false ]
	]);
	link.sock.bind({ address: '0.0.0.0', port: PORT }) ?? fail(link, 'bind');

	return link;
}

function open6(dev) {
	// the link-local address may show up later, only check if IPv6 is enabled at all
	if (trim(readfile(`/proc/sys/net/ipv6/conf/${dev}/disable_ipv6`) ?? '1') != '0')
		return null;

	let link = { dev, family: socket.AF_INET6, group: { address: GROUP6, port: PORT, interface: dev } };

	link.sock = open_socket(link, socket.AF_INET6, [
		[ socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, true ],
		[ socket.IPPROTO_IPV6, socket.IPV6_ADD_MEMBERSHIP, { multiaddr: GROUP6, interface: dev } ],
		[ socket.IPPROTO_IPV6, socket.IPV6_MULTICAST_IF, dev ],
		[ socket.IPPROTO_IPV6, socket.IPV6_MULTICAST_HOPS, 255 ],
		[ socket.IPPROTO_IPV6, socket.IPV6_MULTICAST_LOOP, false ]
	]);
	link.sock.bind({ address: '::', port: PORT }) ?? fail(link, 'bind');

	return link;
}

function is_own(family, address) {
	if (family == socket.AF_INET)
		return own4[address];

	// IPv6 addresses come and go, refresh them at most once per second
	if (time() != own6_read) {
		own6_read = time();
		own6 = {};

		for (let line in split(readfile('/proc/net/if_inet6') ?? '', '\n'))
			own6[substr(line, 0, 32)] = true;
	}

	return own6[join('', map(iptoarr(address), byte => sprintf('%02x', byte)))];
}

function uint16(pkt, pos) {
	return (ord(pkt, pos) << 8) | ord(pkt, pos + 1);
}

// Reads the name at an offset, returns its end and its service type, e.g. "_ipp._tcp", null if malformed.
// Names share their endings via pointers, "names" keeps all known offsets to read no part twice.
function read_name(pkt, names, pos) {
	let path = [];

	if (length(names) > MAXLABELS)
		return null;

	while (!names[pos]) {
		let len = ord(pkt, pos);

		// a valid name has less than 128 labels, this also stops loops
		if (len == null || length(path) > 128)
			return null;

		if (len >= 0xc0 && ord(pkt, pos + 1) != null) {
			push(path, { pos, end: pos + 2 });
			pos = uint16(pkt, pos) & 0x3fff;
		}
		else if (len > 63) {
			return null;
		}
		else if (len) {
			push(path, { pos, label: lc(substr(pkt, pos + 1, len)) });
			pos += len + 1;
		}
		else {
			names[pos] = { end: pos + 1, label: '', service: null };
		}
	}

	let name = names[pos];

	for (let part = pop(path); part; part = pop(path)) {
		if (part.label == null)
			name = { ...name, end: part.end };
		else
			name = {
				end: name.end,
				label: part.label,
				// "_dns-sd" is used to list the services and not a service itself
				service: name.service ?? (name.label in [ '_tcp', '_udp' ] &&
					ord(part.label) == 0x5f && part.label != '_dns-sd' ? `${part.label}.${name.label}` : null)
			};

		names[part.pos] = name;
	}

	return name;
}

// Returns the packet to forward, or null if there is nothing wanted or if it is malformed.
function filter_packet(pkt) {
	let names = {}, pos = 12, questions = uint16(pkt, 4), answers = uint16(pkt, 6);
	let records = answers + uint16(pkt, 8) + uint16(pkt, 10);
	let wanted = false, refused = false, hide = [];

	for (let i = 0; i < questions; i++) {
		let name = read_name(pkt, names, pos);

		if (!name)
			return null;

		wanted ||= !name.service || services[name.service];
		pos = name.end + 4;
	}

	// a query without a question continues the list of known answers of the previous one
	if (!(ord(pkt, 2) & 0x80))
		return wanted || !questions ? pkt : null;

	wanted = false;

	for (let i = 0; i < records; i++) {
		let name = read_name(pkt, names, pos);

		if (!name || name.end + 10 > length(pkt))
			return null;

		let header = name.end, data = header + 10;

		pos = data + uint16(pkt, header + 8);

		if (pos > length(pkt))
			return null;

		// a pointer belongs to the service it points to
		if (uint16(pkt, header) == TYPE_PTR)
			name = read_name(pkt, names, data);

		if (!name)
			return null;

		if (name.service && !services[name.service]) {
			push(hide, header + 4);
			refused ||= i < answers;
		}
		else if (name.service && i < answers) {
			wanted = true;
		}
	}

	if (!length(hide))
		return pkt;

	// an answer for a host may carry unwanted services as additional records
	if (!wanted && (refused || !answers))
		return null;

	// Hide unwanted records with a TTL of zero, clients treat them as removed services (RFC 6762, section 10.1).
	// They have to stay readable, other names may point to them.
	let parts = [], start = 0;

	for (let ttl in hide) {
		push(parts, substr(pkt, start, ttl - start), '\x00\x00\x00\x00');
		start = ttl + 4;
	}

	return join('', [ ...parts, substr(pkt, start) ]);
}

function forward(src, role, pkt) {
	if (length(services))
		pkt = filter_packet(pkt);

	if (!pkt)
		return;

	for (let dst in links)
		if (dst.dev != src.dev && dst.family == src.family && dst[role])
			dst.sock.send(pkt, 0, dst.group);
}

// a link over its limit is not read until the next second, the kernel queues or drops the packets
function is_paused(link) {
	let now = time();

	if (now != link.second) {
		link.second = now;
		link.count = 0;
	}

	return link.count >= MAXRATE;
}

function receive(src) {
	let from = {}, pkt = src.sock.recv(MAXLEN + 1, 0, from);

	if (pkt == null) {
		// the kernel has discarded the packet in the meantime, e.g. due to a wrong checksum
		if (socket.error(true) == EAGAIN)
			return;

		fail(src, 'recv');
	}

	if (++src.count == MAXRATE && time() >= src.warned + 60) {
		src.warned = time();
		warn(`${src.dev}: limit of ${MAXRATE} packets per second reached, is there another reflector?\n`);
	}

	// skip runts, oversized packets and legacy unicast queries
	if (length(pkt) < 12 || length(pkt) > MAXLEN || from.port != PORT)
		return;

	let flags = ord(pkt, 2);

	// skip packets with a non-zero opcode or response code (RFC 6762, section 18) and other local mDNS daemons
	if (flags & 0x78 || ord(pkt, 3) & 0x0f || is_own(src.family, from.address))
		return;

	if (flags & 0x80) {
		if (src.service)
			forward(src, 'client', pkt);
	}
	// queries with authority records are probes for the client's own names, keep them local
	else if (src.client && !ord(pkt, 8) && !ord(pkt, 9))
		forward(src, 'service', pkt);
}

// Returns the labels of a name in their original spelling, only for names accepted by read_name().
function read_labels(pkt, pos) {
	let labels = [];

	for (let len = ord(pkt, pos); len; len = ord(pkt, pos)) {
		if (len >= 0xc0) {
			pos = uint16(pkt, pos) & 0x3fff;
			continue;
		}

		push(labels, substr(pkt, pos + 1, len));
		pos += len + 1;
	}

	return labels;
}

// Labels may contain any byte, but older ucode versions cut a key at the first zero byte.
function get_key(dev, labels) {
	return `${dev} ${join('.', map(labels, l => hexenc(lc(l))))}`;
}

function send_queries(questions) {
	// small packets, the names are not compressed
	for (let i = 0; i < length(questions); i += 4) {
		let part = slice(questions, i, i + 4);
		let pkt = chr(0, 0, 0, 0, 0, length(part), 0, 0, 0, 0, 0, 0);

		for (let q in part)
			pkt += join('', map(q.labels, l => chr(length(l)) + l)) + chr(0, 0, q.type, 0, 1);

		for (let link in links)
			link.sock.send(pkt, 0, link.group);
	}
}

// Collects the records of a response: service types, their instances, hosts and addresses.
function collect(found, dev, pkt) {
	let names = {}, pos = 12, questions = uint16(pkt, 4);
	let records = uint16(pkt, 6) + uint16(pkt, 8) + uint16(pkt, 10);

	let item = (kind, labels, data) => {
		let key = get_key(dev, labels);

		if (!found[kind][key] && found.count++ < MAXITEMS)
			found[kind][key] = { dev, labels, asked: 0, ...(data ?? {}) };

		return found[kind][key];
	};

	for (let i = 0; i < questions; i++) {
		let name = read_name(pkt, names, pos);

		if (!name)
			return;

		pos = name.end + 4;
	}

	for (let i = 0; i < records; i++) {
		let start = pos, name = read_name(pkt, names, pos);

		if (!name || name.end + 10 > length(pkt))
			return;

		let type = uint16(pkt, name.end), size = uint16(pkt, name.end + 8), data = name.end + 10;
		let removed = substr(pkt, name.end + 4, 4) == '\x00\x00\x00\x00';

		pos = data + size;

		if (pos > length(pkt))
			return;

		if (removed)
			continue;

		if (type == TYPE_PTR) {
			let target = read_name(pkt, names, data);

			if (!target)
				return;

			if (!target.service)
				continue;

			// the list of services points to types, everything else to instances
			if (name.label == '_services')
				item('types', read_labels(pkt, data));
			else
				item('instances', read_labels(pkt, data), { service: target.service });
		}
		else if (type == TYPE_SRV && name.service) {
			if (!read_name(pkt, names, data + 6))
				return;

			let instance = item('instances', read_labels(pkt, start), { service: name.service });
			let host = item('hosts', read_labels(pkt, data + 6), { addresses: {} });

			if (instance && host) {
				instance.host = host;
				instance.port = uint16(pkt, data + 4);
			}
		}
		else if ((type == TYPE_A && size == 4) || (type == TYPE_AAAA && size == 16)) {
			let host = item('hosts', read_labels(pkt, start), { addresses: {} });
			let address = arrtoip(map(split(substr(pkt, data, size), ''), c => ord(c)));

			if (host && !host.addresses[address] && found.count++ < MAXITEMS)
				host.addresses[address] = true;
		}
	}
}

// Asks for all types and everything that is still missing. Packets get lost in wireless networks, so ask
// repeatedly. Devices may ignore a question within a second of their last answer (RFC 6762, section 6).
function next_queries(found, now) {
	let questions = [];

	let ask = (entry, ...types) => {
		if (entry.asked >= 4 || now < (entry.next ?? 0))
			return;

		entry.asked++;
		entry.next = now + 1.4;
		push(questions, ...map(types, type => ({ type, labels: entry.labels })));
	};

	for (let key, entry in found.types)
		ask(entry, TYPE_PTR);

	for (let key, entry in found.instances)
		if (!entry.host)
			ask(entry, TYPE_SRV);

	for (let key, entry in found.hosts)
		if (!length(entry.addresses))
			ask(entry, TYPE_A, TYPE_AAAA);

	return questions;
}

// Devices can use any bytes in their names, replace everything that is not valid UTF-8.
function to_text(name) {
	let text = '';

	for (let i = 0, size; i < length(name); i += size) {
		let code = ord(name, i), part;

		size = code < 0xc0 ? 1 : code < 0xe0 ? 2 : code < 0xf0 ? 3 : 4;
		part = substr(name, i, size);

		if (size > 1) {
			code &= 0x7f >> size;

			for (let k = 1; k < size; k++)
				code = (code << 6) | ((ord(part, k) ?? 0) & 0x3f);
		}

		// this also covers overlong and truncated sequences
		if ((size == 1 && code > 0x7f) || (code >= 0xd800 && code < 0xe000) || code > 0x10ffff || uchr(code) != part) {
			size = 1;
			part = '?';
		}

		text += part;
	}

	return text;
}

// Looks for services for a few seconds and prints a list of all devices.
function scan() {
	let found = { count: 0, types: {}, instances: {}, hosts: {} }, devices = {};
	let uptime = () => { let c = clock(true); return c[0] + c[1] / 1000000000.0; };
	let end = uptime() + SCANTIME;

	for (let type in [ '_services._dns-sd._udp', ...KNOWN, ...keys(services) ])
		found.types[type] = { labels: [ ...split(type, '.'), 'local' ], asked: 0 };

	for (let now = uptime(); now < end; now = uptime()) {
		send_queries(next_queries(found, now));

		for (let ev in socket.poll(200, ...map(links, l => [ l.sock, socket.POLLIN, l ]))) {
			let from = {}, pkt = ev[1] ? ev[2].sock.recv(MAXLEN + 1, 0, from) : null;

			if (length(pkt) >= 12 && length(pkt) <= MAXLEN && from.port == PORT && ord(pkt, 2) & 0x80 &&
			    !is_own(ev[2].family, from.address))
				collect(found, ev[2].dev, pkt);
		}
	}

	for (let key, instance in found.instances) {
		if (!instance.host)
			continue;

		let host = instance.host, id = get_key(host.dev, host.labels);

		devices[id] ??= {
			device: host.dev,
			host: to_text(join('.', host.labels[-1] == 'local' ? slice(host.labels, 0, -1) : host.labels)),
			addresses: sort(keys(host.addresses)),
			services: []
		};
		// the name of an instance is a single label in front of its type
		push(devices[id].services, { type: to_text(instance.service), name: to_text(instance.labels[0]), port: instance.port });
	}

	printf('%.J\n', values(devices));
}

let roles = {}, scanning = ARGV[0] == 'scan';

for (let arg in (scanning ? slice(ARGV, 1) : ARGV)) {
	let m = match(arg, /^(client|service|filter)=(.+)$/);

	if (!m || (m[1] == 'filter' && !match(m[2], /^_[A-Za-z0-9_-]{1,62}\._(tcp|udp)$/i))) {
		roles = {};
		break;
	}

	if (m[1] == 'filter') {
		services[lc(m[2])] = true;
		continue;
	}

	roles[m[2]] = { ...(roles[m[2]] ?? {}), [m[1]]: true };
}

if ((!scanning && !length(filter(values(roles), r => r.client))) || !length(filter(values(roles), r => r.service))) {
	warn('usage: mdns-gate client=<device> [...] service=<device> [...] [filter=<service type> ...]\n' +
	     '       mdns-gate scan service=<device> [...] [filter=<service type> ...]\n');
	exit(1);
}

for (let dev, role in roles)
	for (let link in [ open4(dev), open6(dev) ])
		if (link)
			push(links, { client: false, service: false, second: 0, count: 0, warned: 0, ...link, ...role });

if (!length(links)) {
	warn('neither IPv4 nor IPv6 is available\n');
	exit(1);
}

if (scanning) {
	scan();
	exit(0);
}

let devices = role => join(', ', filter(keys(roles), dev => roles[dev][role]));

printf('started, client: %s, service: %s, filter: %s\n', devices('client'), devices('service'),
       join(', ', keys(services)) || 'none');
stdout.flush();

// inside of the jail we are PID 1, which ignores signals without a handler
for (let sig in [ 'SIGTERM', 'SIGINT' ])
	signal(sig, () => exit(0));

while (true) {
	let active = filter(links, l => !is_paused(l));

	// poll() modifies the passed tuples, always build new ones
	for (let ev in socket.poll(length(active) < length(links) ? 200 : -1,
	                           ...map(active, l => [ l.sock, socket.POLLIN, l ])))
		if (ev[1])
			receive(ev[2]);
}
