// shunt - passive DNS observer
//
// Opens an AF_PACKET socket with a BPF filter on DNS answers and turns a
// captured frame into a verdict: which policies want it, or why not.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Dirk Brenken <dev@brenken.org>

import { decap } from 'shunt.frame';
import { question, answers, cnames, TYPE } from 'shunt.dns';

export const RECV_LEN = 4160;

export function open(dev) {
	let sock, bpf;

	try {
		sock = require('socket');
	}
	catch (e) {
		return { ok: false, err: 'socket module missing - install ucode-mod-socket' };
	}

	try {
		bpf = require('shunt.snoop_bpf').BPF;
	}
	catch (e) {
		return { ok: false,
			err: 'shunt.snoop_bpf missing - reinstall the shunt package' };
	}

	let s = sock.create(sock.AF_PACKET, sock.SOCK_RAW, 0);
	if (!s)
		return { ok: false, err: `create: ${sock.error()}` };

	if (!s.setopt(sock.SOL_SOCKET, sock.SO_ATTACH_FILTER,
		{ len: length(bpf), filter: bpf })) {
		let err = `SO_ATTACH_FILTER: ${sock.error()}`;
		s.close();
		return { ok: false, err };
	}

	if (!s.bind({ family: sock.AF_PACKET, interface: dev,
		protocol: 0x0003, address: '00:00:00:00:00:00' })) {
		let err = `bind: ${sock.error()}`;
		s.close();
		return { ok: false, err };
	}

	return { ok: true, sock: s };
};

// Returns { policies, qname, via, a, aaaa, ttl } or { drop: <verdict> }. The
// verdict strings are contract; the fixtures compare them verbatim.
//
// The name is matched before the answers are read: most answers belong to no
// policy, and turning their addresses into strings first was most of what a
// frame cost. So a name no policy wants, directly or through a CNAME, is
// `nomatch` even where its answer section would not have parsed, and
// `noaddr` counts only names a policy wants.
export function observe(frame, matcher) {
	let f = decap(frame);
	if (!f.ok)
		return { drop: `frame:${f.err}` };

	let q = question(f.payload);
	if (!q.ok)
		return { drop: `dns:${q.err}` };

	if (q.qtype != TYPE.A && q.qtype != TYPE.AAAA)
		return { drop: 'qtype' };

	// A name no policy wants may still lead to one: a CDN pattern is met as
	// the target of the CNAME a site's own name points to. The first target
	// in the chain that a policy wants decides, as the name itself would.
	let policies = matcher.test(q.qname), via = null;

	if (policies == null && q.ancount > 1)
		for (let n in cnames(f.payload, q)) {
			policies = matcher.test(n);
			if (policies != null) {
				via = n;
				break;
			}
		}

	if (policies == null)
		return { drop: 'nomatch' };

	let r = answers(f.payload, q);
	if (!r.ok)
		return { drop: `dns:${r.err}` };

	if (!length(r.a) && !length(r.aaaa))
		return { drop: 'noaddr' };

	return { policies, qname: q.qname, via, a: r.a, aaaa: r.aaaa, ttl: r.ttl };
};
