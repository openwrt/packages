#!/usr/bin/env ucode
// SPDX-FileCopyrightText: 2023 Stijn Tintel <stijn@linux-ipv6.be>
// SPDX-License-Identifier: GPL-2.0-only
'use strict';

import * as fs from 'fs';
import * as libubus from 'ubus';

const OTCTL = '/usr/sbin/ot-ctl';
const PROG = '/usr/sbin/otbr-agent';
const RCP_PROG = '/usr/sbin/otbr-rcp';
const PERSIST = '/usr/libexec/openthread-persist';

// Seconds to wait for the agent's ubus object.
const UBUS_WAIT = 30;

function to_bool(value, fallback) {
	if (value == null || value === '')
		return fallback;

	return !!match(`${value}`, /^(1|on|true|yes|enabled)$/);
}

function to_int(value, fallback) {
	return match(`${value ?? ''}`, /^[0-9]+$/) ? int(value) : fallback;
}

// Runs in netifd itself: only reshape the section, as the shell handler's
// option types and defaults did.
function proto_config(ctx) {
	let d = ctx.data;

	return {
		backbone_network: d.backbone_network,
		ba_id: d.ba_id,
		dataset: d.dataset,
		device: d.device,
		extaddr: d.extaddr,
		persist: to_bool(d.persist, true),
		prefix: type(d.prefix) == 'array' ? d.prefix : (d.prefix ? [ d.prefix ] : []),
		radio_url: d.radio_url,
		rcp: d.rcp,
		rcp_firmware_update: to_bool(d.rcp_firmware_update, false),
		rest_listen_address: d.rest_listen_address,
		rest_listen_port: to_int(d.rest_listen_port, null),
		uart_baudrate: to_int(d.uart_baudrate, 0),
		uart_flow_control: to_bool(d.uart_flow_control, true),
		verbose: to_bool(d.verbose, false),
	};
}

function fail(proto, error) {
	proto.error([ error ]);
	// Keeps netifd from trying to bring the interface up over and over.
	proto.block_restart();
	proto.setup_failed();
	exit(1);
}

function run(argv) {
	let proc = fs.popen(argv);
	if (!proc)
		return null;

	let output = proc.read('all');
	proc.close();

	return output;
}

// ot-ctl exits 0 on errors too; only "Done" means the command took.
function ot_ctl(...args) {
	return !!match(run([ OTCTL, ...args ]) ?? '', /(^|\n)Done(\r?\n|$)/);
}

function wait_for_object(conn, name) {
	for (let i = 0; i < UBUS_WAIT * 10; i++) {
		if (index(conn.list() ?? [], name) >= 0)
			return true;

		sleep(100);
	}

	return false;
}

function rcp_tty(cfg) {
	// otbr-rcp locates the dongle by its USB properties and, when a handler
	// knows how, installs or updates its firmware. This runs here rather
	// than under the launched command: a flash can take minutes, and it
	// must not race the bounded wait for the agent's ubus object below.
	//
	// Only its RCPTTY= line is taken: otbr-rcp sources every firmware
	// handler in /usr/share/openthread-rcp/, which may print anything.
	let argv = [ RCP_PROG ];
	if (cfg.rcp_firmware_update)
		push(argv, '--update');
	push(argv, cfg.rcp || 'any');

	for (let line in split(run(argv) ?? '', '\n')) {
		let m = match(line, /^RCPTTY=(.+)$/);
		if (m)
			return m[1];
	}

	return null;
}

function radio_url(proto, cfg) {
	if (cfg.radio_url)
		return cfg.radio_url;

	let tty;
	if (match(cfg.rcp ?? '', /^\/dev\//)) {
		// A fixed serial device needs no discovery.
		tty = cfg.rcp;
	}
	else {
		tty = rcp_tty(cfg);
		// A missing RCP dongle is not a configuration error, but the
		// interface must still be blocked: netifd re-runs a failed setup
		// immediately and without backoff, which would busy-loop until a
		// dongle appears. The hotplug handler's ifup lifts the block.
		if (!tty)
			fail(proto, 'RCP_NOT_FOUND');
	}

	let url = `spinel+hdlc+uart://${tty}?uart-exclusive`;
	if (cfg.uart_baudrate)
		url += `&uart-baudrate=${cfg.uart_baudrate}`;
	if (cfg.uart_flow_control)
		url += '&uart-flow-control';

	return url;
}

function proto_setup(proto) {
	let cfg = proto.config;
	let device = cfg.device || proto.device;
	let conn = libubus.connect();

	if (!conn)
		fail(proto, 'MISSING_UBUS_OBJ');

	fs.mkdir('/var/lib');
	fs.mkdir('/var/lib/thread');

	if (!cfg.backbone_network)
		fail(proto, 'MISSING_BACKBONE_NETWORK');

	proto.add_host_dependency(null, cfg.backbone_network);

	let backbone = conn.call(`network.interface.${cfg.backbone_network}`, 'status', {})?.l3_device;
	if (!backbone)
		fail(proto, 'MISSING_BACKBONE_IFNAME');

	if (!device)
		fail(proto, 'MISSING_DEVICE');

	let cmd = [ PROG, '--auto-attach=0' ];
	if (cfg.verbose)
		push(cmd, '-v');
	push(cmd, `-I${device}`, `-B${backbone}`);
	// The REST API listens on 127.0.0.1 by default. Bind it elsewhere (e.g.
	// a LAN address) to let remote clients such as Home Assistant reach it.
	// The REST API is unauthenticated and can both read and replace the
	// Thread dataset, so any non-loopback address must be firewalled to
	// trusted hosts.
	if (cfg.rest_listen_address)
		push(cmd, `--rest-listen-address=${cfg.rest_listen_address}`);
	if (cfg.rest_listen_port != null)
		push(cmd, `--rest-listen-port=${cfg.rest_listen_port}`);
	push(cmd, radio_url(proto, cfg), `trel://${backbone}`);

	proto.run_command(cmd);

	if (!wait_for_object(conn, 'otbr'))
		fail(proto, 'MISSING_UBUS_OBJ');

	if (cfg.dataset)
		ot_ctl('dataset', 'set', 'active', cfg.dataset);

	// Settings are on tmpfs, so these would change at every boot. Thread is
	// still stopped here, which the extended address requires.
	if (cfg.extaddr && !ot_ctl('extaddr', cfg.extaddr))
		fail(proto, 'INVALID_EXTADDR');
	if (cfg.ba_id && !ot_ctl('ba', 'id', cfg.ba_id))
		fail(proto, 'INVALID_BA_ID');

	// An entry may carry flags after the prefix, as `ot-ctl prefix add` takes.
	for (let prefix in cfg.prefix) {
		let words = filter(split(trim(prefix), /[ \t]+/), (w) => w != '');
		if (length(words))
			ot_ctl('prefix', 'add', ...words);
	}

	conn.call('otbr', 'threadstart', {});
	if (conn.error())
		fail(proto, 'MISSING_UBUS_OBJ');

	ot_ctl('netdata', 'register');

	proto.update_link(true, { ifname: device, 'address-external': true });

	// OpenThread keeps its settings on tmpfs. openthread-persist writes the
	// network into this section, which this setup applies at the next start.
	if (cfg.persist)
		conn.call('service', 'set', {
			name: `openthread-persist-${proto.iface}`,
			instances: {
				persist: {
					command: [ PERSIST, proto.iface, device ],
					// procd reads these as strings only.
					respawn: [ '3600', '5', '0' ],
				},
			},
		});
}

function proto_teardown(proto) {
	let conn = libubus.connect();

	if (conn) {
		conn.call('service', 'delete', { name: `openthread-persist-${proto.iface}` });
		conn.call('otbr', 'threadstop', {});
	}

	proto.kill_command();
}

if (fs.access(PROG, 'x'))
	netifd.add_proto({
		name: 'openthread',
		available: true,
		'no-device': true,
		config: proto_config,
		setup: proto_setup,
		teardown: proto_teardown,
	});
