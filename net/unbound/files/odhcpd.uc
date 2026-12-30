#!/usr/bin/ucode
/*
 * Copyright (C) 2026 David Härdeman <david@hardeman.nu>
 *
 * Based on odhcpd.sh and odhcpd.awk, Copyright (C) 2016 Eric Luehrsen
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License version 2 as
 * published by the Free Software Foundation.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * Load DHCP-DNS records for the leases of odhcpd into Unbound. This allows
 * Unbound+odhcpd without dnsmasq. The current leases are fetched from odhcpd
 * via ubus and turned into A, AAAA and PTR records. Also lift a function from
 * dnsmasq and use the DHCPv4 MAC to find IPv6 SLAAC hosts.
 *
 * Seed authoritative fragments and local data before Unbound starts.
 * Lease events reconcile each authoritative zone and local data independently.
 *
 * This is run by a procd trigger on odhcpd's "dhcp.hosts.update" event (see
 * unbound.init), and with "seed" as argument before Unbound is started, to
 * write the configuration files with the current records.
 */

'use strict';

import { cursor } from 'uci';
import { connect } from 'ubus';
import { access, open, popen, readfile, writefile, unlink, chmod, rename } from 'fs';

const UB_VARDIR = '/var/lib/unbound';
const UB_TOTAL_CONF = `${UB_VARDIR}/unbound.conf`;
const UB_DHCP_CONF = `${UB_VARDIR}/dhcp.conf`;
const UB_STATIC_RECORDS = `${UB_VARDIR}/dns_static.records`;
const UB_STATIC_ZONES = `${UB_VARDIR}/dns_static.zones`;
const UB_CONTROL = '/usr/sbin/unbound-control';
/* Records loaded by the previous run */
const UB_DHCP_RECORDS = `${UB_VARDIR}/dhcp_odhcpd.records`;
const UB_ODHCPD_LOCK = '/var/lock/unbound_odhcpd.lock';
const TTL = 300;

function log(msg) {
	system([ 'logger', '-t', 'unbound-odhcpd', msg ]);
}

function shell_quote(str) {
	return "'" + replace(str, "'", "'\\''") + "'";
}

/* Expand an IPv6 address to 32 hex digits, or return null */
function ipv6_nibbles(addr) {
	const halves = split(addr, '::');
	if (length(halves) > 2)
		return null;

	const head = length(halves[0]) ? split(halves[0], ':') : [];
	const tail = (length(halves) == 2 && length(halves[1])) ? split(halves[1], ':') : [];
	const fill = 8 - length(head) - length(tail);

	if ((length(halves) == 1 && fill != 0) || fill < 0)
		return null;

	let groups = [ ...head ];
	for (let i = 0; i < fill; i++)
		push(groups, '0');
	push(groups, ...tail);

	let hex = '';
	for (let g in groups) {
		if (!match(g, /^[0-9a-fA-F]{1,4}$/))
			return null;
		hex += substr('000' + lc(g), -4);
	}

	return hex;
}

function ipv4_ptr(addr) {
	return join('.', reverse(split(addr, '.'))) + '.in-addr.arpa.';
}

function ipv6_ptr(addr) {
	const hex = ipv6_nibbles(addr);
	return hex ? join('.', reverse(split(hex, ''))) + '.ip6.arpa.' : null;
}

/* Global unicast (2000::/3) */
function ipv6_is_ga(addr) {
	const hex = ipv6_nibbles(addr);
	return hex ? (substr(hex, 0, 1) == '2' || substr(hex, 0, 1) == '3') : false;
}

/* Modified EUI-64 interface identifier (RFC 4291) of a MAC, as used by SLAAC */
function slaac_eui64(mac) {
	mac = lc(replace(mac ?? '', ':', ''));
	if (!match(mac, /^[0-9a-f]{12}/))
		return null;

	/* Invert the universal/local bit */
	const b = split(mac, '');
	b[1] = sprintf('%x', hex(b[1]) ^ 2);

	return `${b[0]}${b[1]}${b[2]}${b[3]}:${b[4]}${b[5]}ff:fe${b[6]}${b[7]}:${b[8]}${b[9]}${b[10]}${b[11]}`;
}

/* The routed (on-link) IPv6 prefixes of a network device */
function device_prefixes(dev) {
	const prefixes = [];
	const p = popen(`ip -6 --oneline route show dev ${shell_quote(dev)}`);
	if (!p)
		return prefixes;

	for (let line = p.read('line'); length(line); line = p.read('line')) {
		const prefix = split(trim(line), ' ')[0];

		if (index(prefix, '::/') < 0 || index(line, 'anycast') >= 0 ||
		    index(line, 'via') >= 0 || substr(prefix, 0, 5) > 'fdff:')
			continue;

		push(prefixes, prefix);
	}

	p.close();
	return prefixes;
}

/* Normalise a hostname into a single DNS label, or return null */
function dns_label(hostname) {
	const label = replace(hostname ?? '', '_', '-');
	return match(label, /^[A-Za-z0-9]([-A-Za-z0-9]*[A-Za-z0-9])?$/) ? label : null;
}

/* Compare ownership independently of TTL and address spelling. */
function record_key(record) {
	const fields = split(trim(record), /\s+/);

	if (length(fields) == 5)
		splice(fields, 1, 1);

	if (length(fields) != 4 || fields[1] != 'IN')
		return null;

	let value = fields[3];

	switch (fields[2]) {
	case 'AAAA':
		value = arrtoip(iptoarr(value));
		break;

	case 'PTR':
		value = lc(replace(value, /\.$/, ''));
		break;

	case 'A':
		break;

	default:
		return null;
	}

	return value ? `${lc(fields[0])} IN ${fields[2]} ${value}` : null;
}

function static_records(manual) {
	const owned = { exact: {}, ttl: {}, cname: {} };
	if (manual)
		return owned;

	const contents = readfile(UB_STATIC_RECORDS);
	if (contents == null)
		return null;

	for (let line in split(contents, '\n')) {
		if (!length(line))
			continue;

		const fields = split(line, ' ');
		if (length(fields) < 5 || !match(fields[1], /^\d+$/) || fields[2] != 'IN')
			return null;

		const name = lc(fields[0]);
		const type = fields[3];
		if (type == 'CNAME') {
			owned.cname[name] = true;
			continue;
		}

		if (type in [ 'MX', 'SRV', 'TXT' ])
			continue;

		const key = record_key(line);
		if (!key)
			return null;

		owned.exact[key] = true;
		owned.ttl[`${name} ${type}`] = fields[1];
	}

	return owned;
}

function static_zones(manual) {
	const zones = { auth: {}, policy: {}, fragments: {} };
	if (manual)
		return zones;

	const contents = readfile(UB_STATIC_ZONES);
	if (contents == null)
		return null;

	for (let line in split(contents, '\n')) {
		if (!length(line))
			continue;

		const fields = split(line, ' ');
		const name = fields[0];
		const id = fields[2];

		if (fields[1] == 'local_auth_zone' && length(fields) == 3 &&
		    match(id, /^[A-Za-z0-9_]+(-[0-9]+)?$/)) {
			zones.auth[name] = id;
			zones.fragments[id] = {};

		} else if (fields[1] == 'local_zone' && length(fields) == 4 && length(fields[3])) {
			if (fields[3] != 'nodefault')
				zones.policy[name] = fields[3];

		} else
			return null;
	}

	return zones;
}

function write_fragment(path, data) {
	const tmp = path + '.new';

	unlink(tmp);
	const file = open(tmp, 'wx');
	if (!file)
		return false;

	const written = file.write(data);
	if (!file.close() || written !== length(data) || !chmod(tmp, 0644) || !rename(tmp, path)) {
		unlink(tmp);
		return false;
	}

	return true;
}

function zone_control(cmd, name) {
	return system([ UB_CONTROL, '-c', UB_TOTAL_CONF, cmd, name ]) === 0;
}

function finish_fragment(name, path) {
	const reload = path + '.reload_pending';
	const flush = path + '.flush_pending';
	const recovery = path + '.recovery_pending';
	let failed = false;

	if (access(reload)) {
		failed = !zone_control('auth_zone_reload', name);
		if (!rename(reload, failed ? recovery : flush))
			return false;
	}

	if (access(recovery)) {
		const previous = readfile(recovery);
		if (previous == null || !write_fragment(path, previous) ||
		    !zone_control('auth_zone_reload', name) || !zone_control('flush_zone', name))
			return false;

		/* Report the rejected update even when rollback succeeded. */
		return unlink(recovery) && !failed;
	}

	return !access(flush) || (zone_control('flush_zone', name) && unlink(flush));
}

function reconcile_fragment(name, path, desired, seed) {
	if (seed) {
		if (!write_fragment(path, desired))
			return false;

		for (let state in [ 'reload_pending', 'flush_pending', 'recovery_pending' ]) {
			const backup = path + '.' + state;
			if (access(backup) && !unlink(backup))
				return false;
		}

		return true;
	}

	if (!finish_fragment(name, path))
		return false;

	const installed = readfile(path);
	if (installed == null)
		return false;
	if (installed === desired)
		return true;

	/* Publish the backup before replacing the live file. */
	const backup = path + '.reload_pending';
	if (!write_fragment(backup, installed))
		return false;

	if (!write_fragment(path, desired)) {
		unlink(backup);
		return false;
	}

	return finish_fragment(name, path);
}

function lease_records(opts, owned, zones) {
	const ubus = connect();
	const records = {};
	const conf = [];

	if (!ubus)
		return null;

	function place(name, type, value, addr) {
		const ttl = owned.ttl[`${name} ${type}`] ?? TTL;
		const record = `${name} ${ttl} IN ${type} ${value}`;
		if (exists(owned.cname, name) || exists(owned.exact, record_key(record)))
			return;

		let domain = name;
		let policy = null;
		let apex = null;

		/* A policy never changes authoritative ownership. */
		while (true) {
			if (exists(zones.auth, domain)) {
				const id = zones.auth[domain];
				zones.fragments[id][type == 'PTR' ? record + '.' : record] = true;
				return;
			}

			if (!policy && exists(zones.policy, domain)) {
				policy = zones.policy[domain];
				apex = domain;
			}

			if (domain == '.')
				break;

			domain = substr(domain, index(domain, '.') + 1) || '.';
		}

		if (policy in [ 'redirect', 'inform_redirect' ] && name != apex) {
			log(`Skipping ${type} for ${name} below ${policy} zone ${apex}`);
			return;
		}

		records[record] = true;
		if (type == 'PTR')
			push(conf, `local-data-ptr: "${addr} ${ttl} ${value}"`);
		else
			push(conf, `local-data: "${record}"`);
	}

	function add(fqdn, type, addr, ptr) {
		place(fqdn + '.', type, addr);
		place(ptr, 'PTR', fqdn, addr);
	}

	function add_ipv6(fqdn, addr) {
		const ptr = ipv6_ptr(addr);

		if (!ptr || length(iptoarr(addr)) != 16)
			return;

		if (opts.exclude_ipv6_ga && ipv6_is_ga(addr)) {
			log(`Excluding GA IPv6 address: ${addr} for ${fqdn}`);
			return;
		}

		add(fqdn, 'AAAA', addr, ptr);
	}

	for (let family in [ 4, 6 ]) {
		const reply = ubus.call('dhcp', `ipv${family}leases`);

		if (reply == null) {
			log(`Cannot read DHCPv${family} leases`);
			ubus.disconnect();
			return null;
		}

		for (let name, iface in reply.device ?? reply.interface ?? {}) {
			for (let lease in iface?.leases ?? []) {
				const label = dns_label(lease.hostname);

				/* odhcpd also lists leases which have only been offered */
				if (!label || !('bound' in (lease.flags ?? [])))
					continue;

				const fqdn = lc(`${label}.${opts.domain}`);
				if (!length(opts.domain) || length(label) > 63 || length(fqdn) > 253)
					continue;

				if (family == 4) {
					if (length(iptoarr(lease.address)) != 4)
						continue;

					add(fqdn, 'A', lease.address, ipv4_ptr(lease.address));

					const eui64 = opts.slaac ? slaac_eui64(lease.mac) : null;
					if (!eui64)
						continue;

					/* Use the DHCPv4 MAC to find the GA and ULA SLAAC addresses */
					for (let prefix in device_prefixes(iface.device)) {
						if (opts.exclude_ipv6_ga && ipv6_is_ga(prefix)) {
							log(`Excluding GA IPv6 address: ${prefix} for ${fqdn}`);
							continue;
						}

						let addr = replace(prefix, /\/.*/, '') + eui64;
						if (length(split(addr, ':')) > 8)
							addr = replace(addr, '::', ':');

						add_ipv6(fqdn, addr);
					}
				}
				else {
					/* Only addresses (IA_NA), not delegated prefixes (IA_PD) */
					for (let a in lease['ipv6-addr'] ?? [])
						add_ipv6(fqdn, a.address);
				}
			}
		}
	}

	ubus.disconnect();
	return { records, conf };
}

function unbound_control(cmd, lines) {
	if (!length(lines))
		return true;

	const p = popen(`${UB_CONTROL} -c ${UB_TOTAL_CONF} ${cmd} >/dev/null 2>&1`, 'w');
	if (!p)
		return false;

	p.write(join('\n', lines) + '\n');
	return p.close() == 0;
}

/* After a partial update, check only records we may have installed. */
function recover_records(previous) {
	const pending = {};

	for (let record in keys(previous))
		pending[record_key(record)] = record;

	const p = popen(`${UB_CONTROL} -c ${UB_TOTAL_CONF} list_local_data`, 'r');

	if (!p)
		return false;

	for (let line = p.read('line'); length(line); line = p.read('line')) {
		const key = record_key(line);

		if (key && exists(pending, key))
			delete pending[key];
	}

	if (p.close() != 0)
		return false;

	for (let record in values(pending))
		delete previous[record];

	return true;
}

function main(seed) {
	const uci = cursor();
	const opt = (name) => uci.get_first('unbound', 'unbound', name);
	const opts = {
		domain: replace(opt('domain') ?? 'lan', /\.$/, ''),
		slaac: opt('dhcp4_slaac6') == '1',
		exclude_ipv6_ga: false,
	};

	switch (opt('exclude_ipv6_ga') ?? '0') {
	case '0':
		break;

	case '1':
		opts.exclude_ipv6_ga = true;
		break;

	default:
		log('invalid exclude_ipv6_ga value, using default (0)');
	}

	if (opt('dhcp_link') != 'odhcpd' || (!seed && !access(UB_TOTAL_CONF)))
		return 0;

	if (length(opts.domain) && !match(opts.domain, /^[A-Za-z0-9_-]{1,63}(\.[A-Za-z0-9_-]{1,63})*$/)) {
		log('Invalid DHCP domain');
		return 1;
	}

	const lock = open(UB_ODHCPD_LOCK, 'w');
	if (!lock || !lock.lock('x'))
		return 1;

	const manual = lc(opt('manual_conf') ?? '0') in [ '1', 'true', 'yes', 'on', 'enabled' ];
	const owned = static_records(manual);

	if (!owned) {
		log(`Cannot read static DNS records from ${UB_STATIC_RECORDS}`);
		return 1;
	}

	const zones = static_zones(manual);
	if (!zones) {
		log(`Cannot read static DNS zones from ${UB_STATIC_ZONES}`);
		return 1;
	}

	const current = lease_records(opts, owned, zones);
	if (!current)
		return 1;

	let status = 0;
	for (let name, id in zones.auth) {
		const path = `${UB_VARDIR}/dhcp_auth__${id}.zone`;
		const lines = sort(keys(zones.fragments[id]));
		const desired = length(lines) ? join('\n', lines) + '\n' : '';

		if (!reconcile_fragment(name, path, desired, seed)) {
			log(`Failed to update DHCP fragment for ${name}`);
			status = 1;
		}
	}

	if (seed && status)
		return status;

	if (writefile(UB_DHCP_CONF, join('\n', current.conf) + '\n') == null)
		return 1;

	const records = join('\n', keys(current.records)) + '\n';
	if (seed)
		return writefile(UB_DHCP_RECORDS, records) == null ? 1 : 0;

	const previous = {};
	const contents = readfile(UB_DHCP_RECORDS) ?? '';
	for (let line in split(contents, '\n'))
		/* Ignore bare names left by older versions after a failed update. */
		if (match(line, /^\S+ \d+ IN (A|AAAA|PTR) \S+$/) && !exists(owned.exact, record_key(line)))
			previous[line] = true;

	if (index(contents, '#retry\n') == 0 && !recover_records(previous))
		return 1;

	const remove = [];
	for (let record in keys(previous))
		if (!exists(current.records, record))
			push(remove, record);

	const add = [];
	for (let record in keys(current.records))
		if (!exists(previous, record))
			push(add, record);

	const removed = unbound_control('local_datas_remove', remove);
	if (!removed || !unbound_control('local_datas', add)) {
		/* Only the attempted batch may have been partially applied. */
		const possible = removed ? current.records : previous;
		writefile(UB_DHCP_RECORDS, '#retry\n' + join('\n', keys(possible)) + '\n');
		return 1;
	}

	return writefile(UB_DHCP_RECORDS, records) == null ? 1 : status;
}

exit(main(ARGV[0] == 'seed'));
