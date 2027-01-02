#!/usr/bin/ucode
'use strict';

// Members ask here whether the coordinator needs a source, and report what
// they hear. A member registers itself on its first request with its SSH host
// key. It is approved at once while the pairing window is open, otherwise it
// waits for approval in LuCI. Passwords are never sent here: approved members
// read them over SSH.

import { cursor } from 'uci';
import { connect } from 'ubus';
import { open, readfile, writefile, unlink, mkdir } from 'fs';

const STATE = '/tmp/hotspot-failover';

function reply(status, body) {
	print(`Status: ${status}\r\nContent-Type: application/json\r\nCache-Control: no-store\r\n\r\n`);
	printf('%J\n', body);
	exit(0);
}

function param(name, limit) {
	for (let pair in split(getenv('QUERY_STRING') ?? '', '&')) {
		const kv = split(pair, '=', 2);
		if (kv[0] == name)
			return substr(replace(replace(kv[1] ?? '', /\+/g, ' '), /%([0-9A-Fa-f]{2})/g, (m, h) => chr(hex(h))), 0, limit ?? 256);
	}
	return null;
}

function number(address) {
	const o = map(split(address, '.'), int);
	return (o[0] << 24) | (o[1] << 16) | (o[2] << 8) | o[3];
}

function on_lan(peer) {
	const bus = connect();
	const lan = bus?.call('network.interface.lan', 'status');
	bus?.disconnect();
	for (let item in lan?.['ipv4-address'] ?? []) {
		const mask = item.mask > 0 ? (0xffffffff << (32 - item.mask)) & 0xffffffff : 0;
		if (peer != item.address && (number(peer) & mask) == (number(item.address) & mask))
			return true;
	}
	return false;
}

function mac_of(peer) {
	const arp = open('/proc/net/arp');
	let mac = null;
	for (let line = arp?.read('line'); line; line = arp.read('line')) {
		const fields = split(trim(line), /\s+/);
		if (fields[0] == peer && (int(fields[2], 16) & 2))
			mac = uc(fields[3]);
	}
	arp?.close();
	return mac;
}

const c = cursor();
if (c.get('hotspot_failover', 'settings', 'enabled') != '1')
	reply('200 OK', { enabled: false });

const peer = getenv('REMOTE_ADDR') ?? '';
if (!match(peer, /^[0-9]{1,3}(\.[0-9]{1,3}){3}$/) || !on_lan(peer))
	reply('403 Forbidden', { error: 'not on the LAN' });
const mac = mac_of(peer);
if (!mac)
	reply('403 Forbidden', { error: 'unknown device' });
const key = param('key');
if (!match(key ?? '', /^AAAAC3NzaC1lZDI1NTE5AAAAI[A-Za-z0-9+\/]{43}=?$/))
	reply('400 Bad Request', { error: 'no ed25519 host key' });
const host = substr(param('host') ?? '', 0, 64);

// Register, or check the device against its registration.
const pairing = int(trim(readfile(`${STATE}/pairing`) ?? '0')) > time();
let section = null, entry = null;
c.foreach('hotspot_failover', 'access_point', s => {
	if (s.address == peer) {
		section = s['.name'];
		entry = s;
	}
});
if (entry && entry.mac != mac)
	reply('403 Forbidden', { error: 'address registered to another device' });
// The transit network and the state files use the last octet of the address,
// so on a LAN wider than /24 it has to be unique among the access points.
const last_octet = split(peer, '.')[3];
let taken = null;
c.foreach('hotspot_failover', 'access_point', s => {
	if (s.address != peer && split(s.address ?? '', '.')[3] == last_octet)
		taken = s.address;
});
if (taken) {
	system([ 'logger', '-t', 'hotspot-failover', `access point ${peer} refused, last octet already used by ${taken}` ]);
	reply('409 Conflict', { error: `last octet already used by ${taken}` });
}
let changed = false;
if (!entry) {
	section = c.add('hotspot_failover', 'access_point');
	c.set('hotspot_failover', section, 'address', peer);
	c.set('hotspot_failover', section, 'mac', mac);
	c.set('hotspot_failover', section, 'key', key);
	c.set('hotspot_failover', section, 'host', host);
	c.set('hotspot_failover', section, 'approved', pairing ? '1' : '0');
	changed = true;
	system([ 'logger', '-t', 'hotspot-failover', `access point ${host} ${peer} (${mac}) ${pairing ? 'approved' : 'waits for approval'}` ]);
}
else {
	// A new key needs a new approval, unless the pairing window is open.
	if (entry.key != key) {
		c.set('hotspot_failover', section, 'key', key);
		c.set('hotspot_failover', section, 'approved', pairing ? '1' : '0');
		changed = true;
		system([ 'logger', '-t', 'hotspot-failover', `access point ${peer} has a new key, ${pairing ? 'approved' : 'waits for approval'}` ]);
	}
	else if (entry.approved != '1' && pairing) {
		c.set('hotspot_failover', section, 'approved', '1');
		changed = true;
	}
	if (host && entry.host != host) {
		c.set('hotspot_failover', section, 'host', host);
		changed = true;
	}
}
if (changed)
	c.commit('hotspot_failover');
const approved = c.get('hotspot_failover', section, 'approved') == '1';
if (!approved)
	reply('200 OK', { enabled: true, approved: false });

const ap = int(split(peer, '.')[3]);
let prefix = c.get('hotspot_failover', 'settings', 'transit') ?? '10.99';
if (!match(prefix, /^[0-9]{1,3}\.[0-9]{1,3}$/))
	prefix = '10.99';

mkdir(STATE);
// What the member heard in its last scan, for the signal indicators.
let heard = null;
try {
	// 16 entries with 32 byte SSIDs fit, the list is cut to 16 below.
	heard = json(param('seen', 2048) ?? 'null');
}
catch (e) {}
if (type(heard) == 'array')
	writefile(`${STATE}/seen-${ap}`, sprintf('%J', {
		time: time(), host,
		// when the member made the scan, by its own count of seconds since then
		scanned: int(param('age') ?? -1) >= 0 ? time() - int(param('age')) : 0,
		list: map(filter(slice(heard, 0, 16), item => type(item?.[0]) == 'string' && type(item?.[1]) in [ 'int', 'double' ]),
			item => [ substr(item[0], 0, 64), int(item[1]) ])
	}));

if (param('connected') == '1')
	writefile(`${STATE}/ap-${ap}`, sprintf('%J', {
		time: time(), ssid: param('ssid'), host,
		signal: int(param('signal') ?? 0) || null, rx: int(param('rx') ?? 0), tx: int(param('tx') ?? 0),
		bitrate: int(param('bitrate') ?? 0) || null
	}));
else
	unlink(`${STATE}/ap-${ap}`);

// Names only: every source to listen for, and the ones that may be joined.
const watch = [], sources = [];
c.foreach('hotspot_failover', 'hotspot', s => {
	if (!s.ssid)
		return;
	push(watch, s.ssid);
	if (s.disabled != '1' && s.key)
		push(sources, s.ssid);
});
let ssh_port = 22;
c.foreach('dropbear', 'dropbear', s => {
	if (s.Port && ssh_port == 22)
		ssh_port = int(s.Port);
});
const active = trim(readfile(`${STATE}/active`) ?? '');
// The member the coordinator chose to join a source, and which source.
let designated = null;
try {
	designated = json(readfile(`${STATE}/designated`) ?? 'null');
}
catch (e) {}

reply('200 OK', {
	enabled: true,
	approved: true,
	failover: trim(readfile(`${STATE}/failover`) ?? '') == '1',
	active: length(active) ? int(active) : null,
	designated: type(designated) == 'object' ? { ap: int(designated.ap), ssid: designated.ssid } : null,
	router: `${prefix}.${ap}.1`,
	address: `${prefix}.${ap}.2`,
	radio_ssid: c.get('hotspot_failover', 'settings', 'radio_ssid') ?? null,
	ssh_port,
	watch,
	sources
});
