'use strict';

// Backup uplink over a Wi-Fi hotspot source.
//
// The same package is installed on every device and enabled on one of them,
// the router with the main uplink. That device becomes the coordinator. The
// others are members: they find the coordinator as their default gateway and
// do nothing until it is enabled.
//
// The coordinator watches the main uplink and, while it is down, routes all
// traffic to the member that has joined a source. A member asks the
// coordinator every few seconds whether it is needed, joins the strongest
// source during an outage and leaves it afterwards.
//
// Members register over HTTP with their SSH host key. Members that register
// within ten minutes after the coordinator was enabled are approved at once,
// later ones wait for approval in LuCI. Source passwords are never sent over
// HTTP: an approved member reads them over SSH with its host key, which the
// coordinator allows to run nothing but the export below.

import * as uloop from 'uloop';
import { cursor } from 'uci';
import { connect } from 'ubus';
import { popen, readfile, writefile, mkdir, unlink, glob, rename } from 'fs';

const STATE = '/tmp/hotspot-failover';
// Below 256: busybox ip accepts only these table numbers.
const TABLE = 154, PRIO = 900;
const STA = 'hsfo_sta', WWAN = 'hsfo_wwan', IFNAME = 'hsfo-sta';
const HOST_KEY = '/etc/dropbear/dropbear_ed25519_host_key';
const AUTHORIZED_KEYS = '/etc/dropbear/authorized_keys';
const KEY_TAG = 'hotspot-failover';
const PROGRAM = '/usr/share/hotspot-failover/daemon.uc';
// During an outage everything runs faster, so joining and returning take less time.
const COORDINATOR_INTERVAL = 10000, MEMBER_INTERVAL = 15000, OUTAGE_INTERVAL = 5000;
const DOWN_AFTER = 3, UP_AFTER = 3, REPORT_AGE = 20, JOIN_TIMEOUT = 45, JOIN_GRACE = 60, CHOOSE_WAIT = 10;
const PAIRING_WINDOW = 600, SCAN_INTERVAL = 120, SEEN_AGE = 270, HISTORY = 90;

function log(message) {
	system([ 'logger', '-t', 'hotspot-failover', message ]);
}

function run(command) {
	return system(`${command} >/dev/null 2>&1`) == 0;
}

function output(command) {
	const proc = popen(command);
	if (!proc)
		return '';
	const data = proc.read('all') ?? '';
	proc.close();
	return data;
}

function status(name) {
	const bus = connect();
	const reply = bus?.call(`network.interface.${name}`, 'status');
	bus?.disconnect();
	return reply;
}

function ipv4(value) {
	return type(value) == 'string' && match(value, /^[0-9]{1,3}(\.[0-9]{1,3}){3}$/) ? value : null;
}

function octet(address) {
	return ipv4(address) ? int(split(address, '.')[3]) : null;
}

function device_name(value) {
	return type(value) == 'string' && match(value, /^[A-Za-z0-9._-]+$/) ? value : null;
}

function list_of(value) {
	return type(value) == 'array' ? value : value != null ? [ value ] : [];
}

function read_json(path) {
	try {
		return json(readfile(path) ?? 'null');
	}
	catch (e) {
		return null;
	}
}

function prefix_of(settings) {
	const value = settings?.transit ?? '10.99';
	return match(value, /^[0-9]{1,3}\.[0-9]{1,3}$/) ? value : '10.99';
}

function local_enabled() {
	return cursor().get('hotspot_failover', 'settings', 'enabled') == '1';
}

function delete_rules() {
	for (let prio in [ PRIO - 1, PRIO ])
		for (let i = 0; i < 8 && run(`ip rule del priority ${prio}`); i++);
}

function remove_transit(lan, prefix) {
	for (let line in split(lan ? output(`ip -4 -o addr show dev ${lan}`) : '', '\n')) {
		const m = match(line, /inet ([0-9.]+\/30)/);
		if (m && index(m[1], prefix + '.') == 0 && match(m[1], /\.1\/30$/))
			run(`ip addr del ${m[1]} dev ${lan}`);
	}
}

function urlencode(value) {
	let encoded = '';
	for (let i = 0; i < length(value); i++) {
		const ch = substr(value, i, 1);
		encoded += match(ch, /^[A-Za-z0-9._~-]$/) ? ch : sprintf('%%%02X', ord(value, i));
	}
	return encoded;
}

// The public part of the dropbear ed25519 host key, as in authorized_keys.
function host_public_key() {
	const data = readfile(HOST_KEY);
	if (!data || length(data) < 8)
		return null;
	const u32 = offset => (ord(data, offset) << 24) | (ord(data, offset + 1) << 16) | (ord(data, offset + 2) << 8) | ord(data, offset + 3);
	const be = n => chr((n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255);
	const name_length = u32(0);
	if (substr(data, 4, name_length) != 'ssh-ed25519' || u32(4 + name_length) != 64)
		return null;
	return b64enc(be(11) + 'ssh-ed25519' + be(32) + substr(data, 8 + name_length + 32, 32));
}

// ----------------------------------------------------------- coordinator ---

let failures = 0, successes = 0, failover = false, applied = null, chosen = null, outage_started = 0;
// What happens during an outage before traffic flows, for the LuCI status.
let phase = null;
let stats = null, hotspot_started = 0, source_key = null, since = 0;
let last_counters = null, history = [];

function public_ipv4(address) {
	if (!ipv4(address))
		return false;
	const o = map(split(address, '.'), int);
	return !(o[0] == 0 || o[0] == 10 || o[0] == 127 || o[0] >= 224 ||
		(o[0] == 100 && o[1] >= 64 && o[1] < 128) || (o[0] == 169 && o[1] == 254) ||
		(o[0] == 172 && o[1] >= 16 && o[1] < 32) || (o[0] == 192 && o[1] == 168));
}

// The main uplink works when one of the public DNS servers the coordinator
// resolves through answers a ping. Servers inside the provider's network are
// left out when they are not used, they answer during many outages.
function dns_servers(c, uplink) {
	const found = [];
	const add = address => {
		if (public_ipv4(address) && index(found, address) < 0 && length(found) < 4)
			push(found, address);
	};
	const yaml = readfile(c.get('adguardhome', 'config', 'config_file') ?? '/etc/adguardhome/adguardhome.yaml');
	let section = null;
	for (let line in split(yaml ?? '', '\n')) {
		let m = match(line, /^([a-z_]+):/) ?? match(line, /^  ([a-z_]+):/);
		if (m) {
			section = m[1];
			continue;
		}
		m = match(line, /^[ \t]+-[ \t]+(.*)$/);
		if (!m || (section != 'bootstrap_dns' && section != 'upstream_dns'))
			continue;
		let item = replace(m[1], /['"]/g, '');
		item = replace(item, /^\[[^]]*\]/, '');
		item = replace(item, /^[a-z]+:\/\//, '');
		add(match(item, /^([0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3})/)?.[1]);
	}
	let resolv = true;
	c.foreach('dhcp', 'dnsmasq', section => {
		if (section.noresolv == '1')
			resolv = false;
		for (let server in list_of(section.server))
			add(match(server, /([0-9.]+)(#[0-9]+)?$/)?.[1]);
	});
	if (resolv)
		for (let address in status(uplink)?.['dns-server'] ?? [])
			add(address);
	return found;
}

function coordinator_config() {
	const c = cursor();
	const settings = c.get_all('hotspot_failover', 'settings') ?? {};
	const uplink = device_name(settings.uplink) ?? 'wan';
	const members = [];
	c.foreach('hotspot_failover', 'access_point', section => {
		if (section.approved == '1' && ipv4(section.address) && section.key)
			push(members, { ap: octet(section.address), address: section.address, key: section.key });
	});
	// track_ip is an optional override, used for tests. Normally the DNS setup decides.
	let track = filter(list_of(settings.track_ip), ipv4);
	if (!length(track))
		track = dns_servers(c, uplink);
	if (!length(track))
		track = [ '1.1.1.1', '8.8.8.8' ];
	return { prefix: prefix_of(settings), uplink, members, access_points: map(members, m => m.ap), track };
}

// Approved members may run the export and nothing else. Only lines tagged by
// this program are touched, the rest of authorized_keys stays as it is.
function sync_keys(config) {
	const current = split(readfile(AUTHORIZED_KEYS) ?? '', '\n');
	const kept = filter(current, line => length(line) && !match(line, / hotspot-failover:[0-9.]+$/));
	const wanted = map(config.members, m => sprintf(
		'command="/usr/bin/ucode %s export %s",no-port-forwarding,no-agent-forwarding,no-X11-forwarding,no-pty ssh-ed25519 %s %s:%s',
		PROGRAM, m.address, m.key, KEY_TAG, m.address));
	const content = join('\n', [ ...kept, ...wanted ]) + '\n';
	if (content == join('\n', filter(current, line => length(line))) + '\n')
		return;
	mkdir('/etc/dropbear');
	writefile(`${AUTHORIZED_KEYS}.hsfo`, content);
	system([ 'chmod', '600', `${AUTHORIZED_KEYS}.hsfo` ]);
	rename(`${AUTHORIZED_KEYS}.hsfo`, AUTHORIZED_KEYS);
}

function remove_keys() {
	const current = readfile(AUTHORIZED_KEYS);
	if (current == null || !match(current, /hotspot-failover:/))
		return;
	const kept = filter(split(current, '\n'), line => length(line) && !match(line, / hotspot-failover:[0-9.]+$/));
	writefile(`${AUTHORIZED_KEYS}.hsfo`, length(kept) ? join('\n', kept) + '\n' : '');
	system([ 'chmod', '600', `${AUTHORIZED_KEYS}.hsfo` ]);
	rename(`${AUTHORIZED_KEYS}.hsfo`, AUTHORIZED_KEYS);
}

// Round trip time in ms, or null when there is no answer.
function ping(address, device) {
	const bind = device ? `-I ${device} ` : '';
	const m = match(output(`ping -c 1 -W 2 ${bind}${address} 2>/dev/null`), /time=([0-9.]+) ms/);
	return m ? +m[1] : null;
}

function primary_rtt(config) {
	const device = device_name(status(config.uplink)?.l3_device);
	if (!device)
		return null;
	for (let address in config.track) {
		const rtt = ping(address, device);
		if (rtt != null)
			return rtt;
	}
	return null;
}

// Outage history survives restarts. It is written only when the state changes.
const STATS = '/etc/hotspot-failover/stats.json';

function stats_save() {
	mkdir('/etc/hotspot-failover');
	writefile(STATS, sprintf('%J\n', stats));
}

// Mbit/s from two counter samples taken on the same source.
function rates(key, rx, tx, at) {
	const previous = last_counters;
	// The same sample again (members report less often): keep the last rate.
	if (previous?.key == key && at == previous.at)
		return previous.rate;
	let rate = null;
	if (previous?.key == key && at > previous.at && rx >= previous.rx && tx >= previous.tx)
		rate = {
			down: (rx - previous.rx) * 8 / (at - previous.at) / 1e6,
			up: (tx - previous.tx) * 8 / (at - previous.at) / 1e6
		};
	last_counters = { key, rx, tx, at, rate };
	return rate;
}

function coordinator_teardown() {
	delete_rules();
	run(`ip route flush table ${TABLE}`);
	run('nft delete table ip hotspot_failover');
	applied = null;
}

function coordinator_apply(config, lan, active) {
	const key = active == null ? null : `${config.prefix}.${active}`;
	if (key == applied)
		return;
	coordinator_teardown();
	if (key == null)
		return;
	run(`ip route replace default via ${key}.2 dev ${lan} src ${key}.1 table ${TABLE}`);
	// Local and LAN routes keep using the main table, only the default route moves.
	run(`ip rule add priority ${PRIO - 1} lookup main suppress_prefixlength 0`);
	run(`ip rule add priority ${PRIO} lookup ${TABLE}`);
	const nft = popen('nft -f -', 'w');
	nft?.write(`table ip hotspot_failover {
	chain postrouting {
		type nat hook postrouting priority srcnat; policy accept;
		oifname "${lan}" rt ip nexthop ${key}.2 snat to ${key}.1
	}
}
`);
	nft?.close();
	applied = key;
}

function coordinator_transit(config, lan) {
	const wanted = {};
	for (let ap in config.access_points)
		wanted[`${config.prefix}.${ap}.1/30`] = true;
	const present = {};
	for (let line in split(output(`ip -4 -o addr show dev ${lan}`), '\n')) {
		const m = match(line, /inet ([0-9.]+\/30)/);
		if (m)
			present[m[1]] = true;
	}
	for (let address in keys(wanted))
		if (!present[address])
			run(`ip addr add ${address} dev ${lan}`);
	for (let address in keys(present))
		if (!wanted[address] && index(address, config.prefix + '.') == 0)
			run(`ip addr del ${address} dev ${lan}`);
}

// A member on a source reports itself, its name and the source through the CGI.
function connected_report(ap, now) {
	const report = read_json(`${STATE}/ap-${ap}`);
	if (type(report) != 'object' || now - int(report.time) >= REPORT_AGE)
		return null;
	return { ap, ssid: report.ssid, host: report.host, signal: report.signal, rx: report.rx, tx: report.tx,
		bitrate: report.bitrate, time: int(report.time) };
}

// One member joins a source, the one that hears an enabled source best. It
// keeps that role while it stays connected, so traffic never jumps between
// members. A member that does not manage to join in time is replaced.
function coordinator_choose(config, now) {
	if (chosen) {
		phase = 'joining';
		if (connected_report(chosen.ap, now) || now - chosen.at < JOIN_GRACE)
			return;
		log(`access point ${config.prefix}.${chosen.ap}.2 did not join "${chosen.ssid}", choosing again`);
		chosen = null;
	}
	// After a restart a member may already be on a source: keep it.
	for (let ap in config.access_points) {
		const report = connected_report(ap, now);
		if (report) {
			chosen = { ap, ssid: report.ssid, host: report.host, at: now };
			phase = 'joining';
			return;
		}
	}
	const usable = {};
	cursor().foreach('hotspot_failover', 'hotspot', section => {
		if (section.disabled != '1' && section.ssid && section.key)
			usable[section.ssid] = true;
	});
	if (!length(usable)) {
		phase = 'disabled';
		return;
	}
	// Only scans made during this outage count. The choice waits until every
	// member has reported one, but not longer than CHOOSE_WAIT seconds.
	let best = null, reported = 0;
	for (let ap in config.access_points) {
		const heard = read_json(`${STATE}/seen-${ap}`);
		if (type(heard) != 'object' || int(heard.scanned) < outage_started)
			continue;
		reported++;
		for (let item in heard.list ?? [])
			if (usable[item?.[0]] && (best == null || int(item[1]) > best.signal))
				best = { ap, ssid: item[0], signal: int(item[1]), host: heard.host };
	}
	if (reported < length(config.access_points) && now - outage_started < CHOOSE_WAIT) {
		phase = 'searching';
		return;
	}
	phase = best ? 'joining' : 'out_of_range';
	if (best) {
		chosen = { ap: best.ap, ssid: best.ssid, host: best.host, at: now };
		log(`${best.host ?? config.prefix + '.' + best.ap + '.2'} hears "${best.ssid}" best (${best.signal} dBm) and joins it`);
	}
}

function coordinator_tick(config) {
	const lan = device_name(status('lan')?.l3_device);
	if (!lan)
		return;
	sync_keys(config);
	coordinator_transit(config, lan);
	if (!stats)
		stats = read_json(STATS) ?? {};
	const now = time();

	const main_rtt = primary_rtt(config);
	if (main_rtt != null) {
		failures = 0;
		successes++;
	}
	else {
		successes = 0;
		failures++;
	}
	if (!failover && failures >= DOWN_AFTER) {
		failover = true;
		outage_started = now;
		stats.outages = (stats.outages ?? 0) + 1;
		stats.last_outage_start = now;
		delete stats.last_outage_end;
		stats_save();
		log('main uplink down, waiting for an access point on a source');
	}
	else if (failover && successes >= UP_AFTER) {
		failover = false;
		stats.last_outage_end = now;
		stats_save();
		log('main uplink back, leaving the source');
	}

	if (failover)
		coordinator_choose(config, now);
	else {
		chosen = null;
		phase = null;
	}
	writefile(`${STATE}/designated`, chosen ? sprintf('%J', { ap: chosen.ap, ssid: chosen.ssid }) : 'null');
	const report = chosen ? connected_report(chosen.ap, now) : null;
	const active = report?.ap;
	const before = applied;
	coordinator_apply(config, lan, active);
	if (applied != before) {
		if (before != null) {
			stats.hotspot_seconds = (stats.hotspot_seconds ?? 0) + now - hotspot_started;
			stats_save();
		}
		if (applied != null) {
			hotspot_started = now;
			log(`traffic goes through "${report.ssid}" on ${report.host ?? config.prefix + '.' + active + '.2'}`);
		}
	}
	writefile(`${STATE}/failover`, failover ? '1' : '0');
	writefile(`${STATE}/active`, active == null ? '' : `${active}`);

	// What the LuCI page shows: where the internet comes from right now and a few numbers.
	const wan = status(config.uplink);
	const source = !failover ? 'main' : active != null ? 'hotspot' : 'none';
	const key = source == 'hotspot' ? `hotspot ${active} ${report.ssid}` : source;
	if (key != source_key) {
		source_key = key;
		since = source == 'main' && wan?.uptime ? now - wan.uptime : now;
	}
	const info = {
		source, since, now,
		outages: stats.outages ?? 0,
		last_outage_start: stats.last_outage_start,
		last_outage_end: stats.last_outage_end,
		hotspot_seconds: (stats.hotspot_seconds ?? 0) + (applied != null ? now - hotspot_started : 0),
		pairing_until: int(trim(readfile(`${STATE}/pairing`) ?? '0'))
	};
	if (source == 'none') {
		last_counters = null;
		info.phase = phase ?? 'searching';
		if (chosen) {
			info.ssid = chosen.ssid;
			info.host = chosen.host ?? `${config.prefix}.${chosen.ap}.2`;
		}
	}
	// Signal of every source as the members last heard it.
	info.sources = {};
	for (let ap in config.access_points) {
		const heard = read_json(`${STATE}/seen-${ap}`);
		if (type(heard) != 'object' || now - int(heard.time) > SEEN_AGE)
			continue;
		for (let item in heard.list ?? []) {
			const ssid = item?.[0], signal = int(item?.[1]);
			if (type(ssid) == 'string' && (info.sources[ssid] == null || signal > info.sources[ssid].signal))
				info.sources[ssid] = { signal, host: heard.host };
		}
	}
	if (source == 'hotspot' && report.ssid) {
		if (!info.sources[report.ssid])
			info.sources[report.ssid] = { signal: report.signal, host: report.host };
		info.sources[report.ssid].active = true;
		if (report.signal)
			info.sources[report.ssid].signal = report.signal;
		info.sources[report.ssid].host = report.host;
	}
	if (source == 'main') {
		info.proto = wan?.proto;
		info.rtt = main_rtt;
		const device = device_name(wan?.l3_device);
		if (device) {
			const counter = name => int(trim(readfile(`/sys/class/net/${device}/statistics/${name}`) ?? '0'));
			info.rate = rates(`main ${device}`, counter('rx_bytes'), counter('tx_bytes'), now);
		}
	}
	else if (source == 'hotspot') {
		// Everything not bound to the main uplink now leaves through the source.
		info.rtt = ping(config.track[0]);
		for (let field in [ 'ssid', 'host', 'signal', 'rx', 'tx', 'bitrate' ])
			info[field] = report[field];
		// Counters come from the member with the time it reported them.
		info.rate = rates(key, report.rx, report.tx, report.time);
	}
	push(history, [ now,
		info.rate ? +sprintf('%.2f', info.rate.down) : null,
		info.rate ? +sprintf('%.2f', info.rate.up) : null,
		source ]);
	while (length(history) > HISTORY)
		shift(history);
	info.history = history;
	writefile(`${STATE}/source`, sprintf('%J', info));
}

function coordinator_cleanup() {
	coordinator_teardown();
	const settings = cursor().get_all('hotspot_failover', 'settings') ?? {};
	remove_transit(device_name(status('lan')?.l3_device), prefix_of(settings));
	remove_keys();
	for (let file in glob(`${STATE}/*`))
		unlink(file);
}

// --------------------------------------------------------------- member ---

let joined_at = 0, last_scan = 0, seen = [], secrets = null, member_ready = false, member_outage = false;

function lan_info() {
	const lan_status = status('lan');
	let gateway = null;
	for (let route in lan_status?.route ?? [])
		if (route.target == '0.0.0.0' && route.mask == 0)
			gateway = ipv4(route.nexthop);
	return {
		lan: device_name(lan_status?.l3_device),
		own: ipv4(lan_status?.['ipv4-address']?.[0]?.address),
		gateway
	};
}

function member_ask(gateway, ssid) {
	const host = urlencode(trim(readfile('/proc/sys/kernel/hostname') ?? ''));
	const key = urlencode(host_public_key() ?? '');
	// The coordinator keeps 16 entries and reads at most 2048 bytes of this
	// list: send the strongest 16 and drop the weakest until it fits.
	let heard = map(slice(seen, 0, 16), item => [ item.ssid, item.signal ]);
	while (length(heard) && length(sprintf('%J', heard)) > 1800)
		pop(heard);
	let query = `connected=0&host=${host}&key=${key}`;
	if (ssid != null) {
		const link = output(`iw dev ${IFNAME} link`);
		const signal = int(match(link, /signal: (-?[0-9]+) dBm/)?.[1] ?? -100);
		const bitrate = match(link, /tx bitrate: ([0-9.]+) MBit\/s/)?.[1];
		const counter = name => int(trim(readfile(`/sys/class/net/${IFNAME}/statistics/${name}`) ?? '0'));
		seen = [ { ssid, signal } ];
		heard = [ [ ssid, signal ] ];
		query = `connected=1&ssid=${urlencode(ssid)}&host=${host}&key=${key}` +
			`&signal=${signal}&rx=${counter('rx_bytes')}&tx=${counter('tx_bytes')}&bitrate=${int(+(bitrate ?? 0))}`;
	}
	// How many seconds ago the scan was made: the coordinator only uses fresh ones.
	const age = ssid != null ? 0 : last_scan ? time() - last_scan : -1;
	query += `&seen=${urlencode(sprintf('%J', heard))}&age=${age}`;
	const data = output(`uclient-fetch -q -T 5 -O - 'http://${gateway}/cgi-bin/hotspot-failover?${query}' 2>/dev/null`);
	try {
		return json(data);
	}
	catch (e) {
		return null;
	}
}

// Passwords come over SSH only, when a source is about to be joined.
function member_secrets(gateway, port) {
	const proc = popen(`DROPBEAR_PASSWORD=x dbclient -T -y -p ${int(port) || 22} -i ${HOST_KEY} root@${gateway} sources </dev/null 2>/dev/null`);
	const data = proc?.read('all');
	proc?.close();
	let reply = null;
	try {
		reply = json(data ?? 'null');
	}
	catch (e) {}
	const found = {};
	for (let item in reply?.hotspots ?? [])
		if (type(item?.ssid) == 'string' && type(item?.key) == 'string')
			found[item.ssid] = item.key;
	return found;
}

function wireless_ifname(radio) {
	const bus = connect();
	const reply = bus?.call('network.wireless', 'status');
	bus?.disconnect();
	for (let item in reply?.[radio]?.interfaces ?? [])
		if (item?.config?.mode == 'ap' && item?.ifname)
			return item.ifname;
	return null;
}

function stations(ifname) {
	let count = 0;
	for (let line in split(output(`iw dev ${ifname} station dump`), '\n'))
		if (index(line, 'Station ') == 0)
			count++;
	return count;
}

// Radios of one band that serve clients, the one with the fewest clients
// first. Its clients move with it to the source's channel during an outage.
// radio_ssid on the coordinator can pin one radio instead.
function member_radios(c, band, ssid) {
	const radios = [];
	c.foreach('wireless', 'wifi-iface', section => {
		if (section.mode != 'ap' || section.disabled == '1' || !section.device)
			return;
		if (ssid ? section.ssid != ssid : c.get('wireless', section.device, 'band') != band)
			return;
		if (length(filter(radios, item => item.radio == section.device)))
			return;
		const ifname = wireless_ifname(section.device);
		if (ifname)
			push(radios, { radio: section.device, ifname, clients: stations(ifname) });
	});
	return sort(radios, (a, b) => a.clients - b.clients);
}

// The channels the radio may use in this country, without DFS, radar and
// no-IR channels: hotspots do not start on those.
function scan_frequencies(ifname, band) {
	const phy = device_name(trim(readfile(`/sys/class/net/${ifname}/phy80211/name`) ?? ''));
	if (!phy)
		return [];
	const found = [];
	for (let line in split(output(`iw phy ${phy} info`), '\n')) {
		const m = match(line, /^\s+\* ([0-9]+)(\.[0-9]+)? MHz \[[0-9]+\](.*)$/);
		if (!m || match(m[3], /disabled|radar|no IR/i))
			continue;
		const frequency = int(m[1]);
		if ((band == '2g' && frequency >= 2400 && frequency < 2500) ||
		    (band == '5g' && frequency >= 5150 && frequency < 5925))
			if (index(found, frequency) < 0)
				push(found, frequency);
	}
	return found;
}

// Known networks heard on the allowed channels, strongest first.
function member_scan(radio, band, known) {
	const frequencies = scan_frequencies(radio.ifname, band);
	if (!length(frequencies))
		return [];
	const heard = {};
	let current = null;
	const pick = () => {
		if (current?.ssid != null && known[current.ssid] && (heard[current.ssid] == null || current.signal > heard[current.ssid]))
			heard[current.ssid] = current.signal;
	};
	for (let line in split(output(`iw dev ${radio.ifname} scan ap-force freq ${join(' ', frequencies)} 2>/dev/null`), '\n')) {
		if (match(line, /^BSS /)) {
			pick();
			current = { signal: -100 };
			continue;
		}
		let m = match(line, /^\s+signal: (-?[0-9.]+) dBm/);
		if (m && current)
			current.signal = int(+m[1]);
		m = match(line, /^\s+SSID: (.*)$/);
		if (m && current)
			// iw prints bytes outside printable ASCII, a backslash and edge spaces as \xNN.
			current.ssid = replace(m[1], /\\x([0-9a-fA-F]{2})/g, (all, h) => chr(hex(h)));
	}
	pick();
	return sort(map(keys(heard), ssid => ({ ssid, signal: heard[ssid], radio: radio.radio })), (a, b) => b.signal - a.signal);
}

function member_routing(config, lan) {
	const address = ipv4(config.address), router = ipv4(config.router);
	if (!address || !router)
		return;
	if (index(output(`ip -4 -o addr show dev ${lan}`), ` ${address}/30 `) < 0) {
		run(`ip addr add ${address}/30 dev ${lan}`);
		writefile(`${STATE}/transit`, `${address}/30`);
	}
	// Only traffic sent by the coordinator goes to the source. With no source
	// it is refused here instead of looping back to the coordinator.
	if (index(output('ip rule show'), `from ${router} lookup ${TABLE}`) < 0) {
		delete_rules();
		run(`ip rule add priority ${PRIO} from ${router} lookup ${TABLE}`);
	}
	run(`ip route replace unreachable default metric 4294967295 table ${TABLE}`);
	run(`ip route replace ${router} dev ${lan} table ${TABLE}`);
	if (!run('nft list table ip hotspot_failover')) {
		const nft = popen('nft -f -', 'w');
		nft?.write(`table ip hotspot_failover {
	chain postrouting {
		type nat hook postrouting priority srcnat; policy accept;
		oifname "${IFNAME}" masquerade
	}
}
`);
		nft?.close();
	}
}

// The Wi-Fi client and its interface exist only while a source is joined.
// Outside an outage the wireless and network configuration stays exactly as
// it was, so nothing else sees an extra network.
function member_set_sta(c, radio, hotspot) {
	const previous = c.get('wireless', STA, 'device');
	if (hotspot) {
		if (!c.get('network', WWAN)) {
			c.set('network', WWAN, 'interface');
			c.set('network', WWAN, 'proto', 'dhcp');
			c.set('network', WWAN, 'ip4table', `${TABLE}`);
			c.set('network', WWAN, 'peerdns', '0');
			c.commit('network');
			run('ubus call network reload');
		}
		c.set('wireless', STA, 'wifi-iface');
		c.set('wireless', STA, 'device', radio);
		c.set('wireless', STA, 'mode', 'sta');
		c.set('wireless', STA, 'network', WWAN);
		c.set('wireless', STA, 'ifname', IFNAME);
		c.set('wireless', STA, 'encryption', 'sae-mixed');
		c.set('wireless', STA, 'ssid', hotspot.ssid);
		c.set('wireless', STA, 'key', hotspot.key);
		c.commit('wireless');
		run(`wifi up ${radio}`);
		if (previous && previous != radio)
			run(`wifi up ${previous}`);
		return;
	}
	if (c.get('wireless', STA)) {
		const disabled = c.get('wireless', STA, 'disabled') == '1';
		c.delete('wireless', STA);
		c.commit('wireless');
		if (previous && !disabled)
			run(`wifi up ${previous}`);
	}
	if (c.get('network', WWAN)) {
		c.delete('network', WWAN);
		c.commit('network');
		run('ubus call network reload');
	}
}

// Back to a plain access point: no client, no routes, no transit address,
// and no configuration left behind.
function member_teardown() {
	member_set_sta(cursor(), null, null);
	delete_rules();
	run(`ip route flush table ${TABLE}`);
	run('nft delete table ip hotspot_failover');
	const lan = lan_info().lan, transit = trim(readfile(`${STATE}/transit`) ?? '');
	if (lan && match(transit, /^[0-9.]+\/30$/))
		run(`ip addr del ${transit} dev ${lan}`);
	unlink(`${STATE}/transit`);
	seen = [];
	secrets = null;
	member_ready = false;
}

function member_tick() {
	const where = lan_info();
	const lan = where.lan, own = where.own, gateway = where.gateway;
	if (!lan || !own || !gateway)
		return;

	const c = cursor();
	// Left over from an older version: a client that is switched off.
	if (c.get('wireless', STA, 'disabled') == '1')
		member_set_sta(c, null, null);
	const enabled = c.get('wireless', STA) != null;
	const connected = enabled && status(WWAN)?.up == true &&
		index(output(`iw dev ${IFNAME} link`), 'Connected to') == 0;
	const config = member_ask(gateway, connected ? c.get('wireless', STA, 'ssid') : null);
	if (type(config) != 'object')
		return;
	writefile(`${STATE}/member`, sprintf('%J', { coordinator: gateway, enabled: !!config.enabled, approved: !!config.approved, time: time() }));
	member_outage = !!config.failover;
	if (!config.enabled || !config.approved) {
		if (member_ready)
			member_teardown();
		return;
	}

	const fives = member_radios(c, '5g', config.radio_ssid);
	const twos = config.radio_ssid ? [] : member_radios(c, '2g', null);
	const first = fives[0] ?? twos[0];
	if (!first)
		return;
	member_routing(config, lan);
	member_ready = true;
	const radio = c.get('wireless', STA, 'device');

	// Outside an outage: a short scan now and then for the signal indicators.
	// Only on 5 GHz, so the 2.4 GHz radio with its many small devices stays quiet.
	if (!config.failover && !enabled && fives[0] && time() - last_scan >= SCAN_INTERVAL) {
		last_scan = time();
		const watch = {};
		for (let ssid in config.watch ?? [])
			if (type(ssid) == 'string')
				watch[ssid] = true;
		seen = length(watch) ? member_scan(fives[0], '5g', watch) : [];
	}
	if (!config.failover) {
		secrets = null;
		if (enabled) {
			seen = [];
			log('main uplink back, leaving the source');
			member_set_sta(c, radio, null);
		}
		return;
	}

	const me = octet(own);
	const designated = config.designated;
	const mine = designated?.ap == me;
	if (enabled) {
		if (designated && !mine) {
			log('another access point was chosen, leaving the source');
			member_set_sta(c, radio, null);
			return;
		}
		if (connected)
			return;
		// The source went away or was turned off: leave, the coordinator chooses again.
		if (time() - joined_at > JOIN_TIMEOUT) {
			log(`no connection to "${c.get('wireless', STA, 'ssid')}", leaving`);
			member_set_sta(c, radio, null);
		}
		return;
	}
	// Another member was chosen: nothing to do, not even scanning.
	if (designated && !mine)
		return;
	// Until the coordinator has chosen, every member scans and reports what it hears.
	const usable = {};
	for (let ssid in config.sources ?? [])
		if (type(ssid) == 'string')
			usable[ssid] = true;
	// 5 GHz first. 2.4 GHz only when no source answers on 5 GHz.
	seen = fives[0] ? member_scan(fives[0], '5g', usable) : [];
	if (!length(seen) && twos[0])
		seen = member_scan(twos[0], '2g', usable);
	last_scan = time();
	if (!mine)
		return;
	if (!secrets?.[designated.ssid])
		secrets = member_secrets(gateway, config.ssh_port);
	if (!secrets[designated.ssid]) {
		log(`no password for "${designated.ssid}" from the coordinator`);
		return;
	}
	const heard = filter(seen, item => item.ssid == designated.ssid)[0];
	const target = heard?.radio ?? first.radio;
	log(`chosen for "${designated.ssid}"${heard ? ' (' + heard.signal + ' dBm)' : ''}, joining on ${target}`);
	joined_at = time();
	member_set_sta(c, target, { ssid: designated.ssid, key: secrets[designated.ssid] });
}

// ------------------------------------------------------------------- main ---

mkdir(STATE);

// Run by dropbear for an approved member: print the enabled sources with
// their passwords, and only to the address the key was approved for.
if (ARGV[0] == 'export') {
	const address = ipv4(ARGV[1]);
	const client = split(getenv('SSH_CLIENT') ?? '', ' ')[0];
	const c = cursor();
	let approved = false;
	c.foreach('hotspot_failover', 'access_point', section => {
		if (section.address == address && section.approved == '1')
			approved = true;
	});
	if (!local_enabled() || !address || client != address || !approved) {
		print('{ "hotspots": [ ] }\n');
		exit(1);
	}
	const hotspots = [];
	c.foreach('hotspot_failover', 'hotspot', section => {
		if (section.disabled != '1' && section.ssid && section.key)
			push(hotspots, { ssid: section.ssid, key: section.key });
	});
	printf('%J\n', { hotspots });
	exit(0);
}

if (ARGV[0] == 'cleanup') {
	member_teardown();
	coordinator_cleanup();
	exit(0);
}

// Dry run on a member: everything up to the scan, without joining.
if (ARGV[0] == 'check') {
	const gateway = lan_info().gateway;
	const config = member_ask(gateway, null);
	const c = cursor();
	print(sprintf('coordinator %s: %s, approved %s, failover %s\n', gateway,
		type(config) != 'object' ? 'no answer' : config.enabled ? 'enabled' : 'not enabled', config?.approved, config?.failover));
	const usable = {};
	for (let ssid in config?.watch ?? [])
		usable[ssid] = true;
	for (let band in [ '5g', '2g' ])
		for (let item in member_radios(c, band, config?.radio_ssid)) {
			print(sprintf('%s radio %s (%s): %d clients, %d channels\n', band, item.radio, item.ifname, item.clients,
				length(scan_frequencies(item.ifname, band))));
		}
	const fives = member_radios(c, '5g', config?.radio_ssid);
	if (fives[0]) {
		const found = member_scan(fives[0], '5g', usable);
		print(length(found) ? sprintf('heard %J\n', found) : 'no source in range on 5 GHz\n');
	}
	exit(0);
}

uloop.init();
let role = null, timer, started = true;
timer = uloop.timer(1000, () => {
	try {
		const now_enabled = local_enabled();
		if (now_enabled && role != 'coordinator') {
			if (role == 'member')
				member_teardown();
			coordinator_teardown();
			// A new coordinator accepts members for a while without asking.
			// After a restart it does so only while it has no members yet.
			if (!started || !length(coordinator_config().members)) {
				writefile(`${STATE}/pairing`, `${time() + PAIRING_WINDOW}`);
				log('enabled, access points registering in the next 10 minutes are approved automatically');
			}
			role = 'coordinator';
		}
		else if (!now_enabled && role != 'member') {
			if (role == 'coordinator') {
				coordinator_cleanup();
				failover = false;
				failures = successes = 0;
				log('disabled');
			}
			role = 'member';
		}
		started = false;
		timer.set(role == 'coordinator' ? (failover ? OUTAGE_INTERVAL : COORDINATOR_INTERVAL)
			: (member_outage ? OUTAGE_INTERVAL : MEMBER_INTERVAL));
		if (role == 'coordinator')
			coordinator_tick(coordinator_config());
		else
			member_tick();
	}
	catch (e) {
		log(`error: ${e}`);
		timer.set(MEMBER_INTERVAL);
	}
});
uloop.run();
