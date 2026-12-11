// shunt - DNS message parser
//
// Parses a response far enough to answer: which name was asked for, which
// A/AAAA addresses came back, and how long the answer is good for. Never
// trusts a length off the wire.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Dirk Brenken <dev@brenken.org>

// Hard limits: message size, name length, answers processed per message.
export const LIM = {
	msg: 4096,
	labels: 63,
	name: 255,
	answers: 64
};

export const TYPE = {
	A: 1,
	NS: 2,
	CNAME: 5,
	SOA: 6,
	TXT: 16,
	AAAA: 28,
	OPT: 41
};

// Parser verdicts. These identifiers are contract - fixtures and the LuCI
// labels compare them verbatim.
export const ERR = {
	SHORT: 'E_SHORT',
	MSGLEN: 'E_MSGLEN',
	NOTRESP: 'E_NOTRESP',
	TRUNC: 'E_TRUNC',
	RCODE: 'E_RCODE',
	QDCOUNT: 'E_QDCOUNT',
	QPTR: 'E_QPTR',
	LABEL: 'E_LABEL',
	NAMELEN: 'E_NAMELEN',
	CHARSET: 'E_CHARSET',
	RDLEN: 'E_RDLEN',
	ANSMAX: 'E_ANSMAX'
};

const HDR_LEN = 12;
const RR_FIXED = 10;

const F_QR = 0x8000;
const F_TC = 0x0200;
const M_RCODE = 0x000f;

const LBL_MASK = 0xc0;
const LBL_PTR = 0xc0;

function u16at(buf, off) {
	return (ord(buf, off) << 8) | ord(buf, off + 1);
}

function fmt4(buf, off) {
	return sprintf('%d.%d.%d.%d',
		ord(buf, off), ord(buf, off + 1),
		ord(buf, off + 2), ord(buf, off + 3));
}

function fmt6(buf, off) {
	let g = [];
	for (let i = 0; i < 8; i++)
		push(g, u16at(buf, off + i * 2));

	let bs = -1, bl = 0, cs = -1, cl = 0;
	for (let i = 0; i < 8; i++) {
		if (g[i] != 0) {
			cs = -1;
			cl = 0;
			continue;
		}
		if (cs < 0)
			cs = i;
		cl++;
		if (cl > bl) {
			bs = cs;
			bl = cl;
		}
	}

	if (bl < 2) {
		bs = -1;
		bl = 0;
	}

	let parts = [], i = 0;
	while (i < 8) {
		if (i == bs) {
			push(parts, '');
			i += bl;
			continue;
		}
		push(parts, sprintf('%x', g[i]));
		i++;
	}

	let out = join(':', parts);

	if (bs == 0)
		out = ':' + out;
	if (bs >= 0 && bs + bl == 8)
		out = out + ':';

	return out;
}

// The same charset match.uc accepts. A label is 1..63 bytes by its length
// octet already, so the class is all the regex has to check - measured three
// times faster than testing every byte in a loop. The regex engine stops at a
// NUL byte, so the match has to cover the whole label, not just reach $.
const RE_LABEL = /^[a-z0-9_-]+/;

export function decode_name(buf, off) {
	let blen = length(buf), labels = [], total = 1;

	while (true) {
		if (off >= blen)
			return { err: ERR.SHORT };

		let len = ord(buf, off);

		if ((len & LBL_MASK) == LBL_PTR)
			return { err: ERR.QPTR };
		if (len & LBL_MASK)
			return { err: ERR.LABEL };

		off++;
		if (!len)
			break;

		total += len + 1;
		if (total > LIM.name)
			return { err: ERR.NAMELEN };
		if (off + len > blen)
			return { err: ERR.SHORT };

		let lbl = lc(substr(buf, off, len));
		let m = match(lbl, RE_LABEL);
		if (!m || length(m[0]) != len)
			return { err: ERR.CHARSET };

		push(labels, lbl);
		off += len;
	}

	return { name: join('.', labels), next: off };
};

export function skip_name(buf, off) {
	let blen = length(buf);

	while (true) {
		if (off >= blen)
			return null;

		let len = ord(buf, off);

		if ((len & LBL_MASK) == LBL_PTR)
			return (off + 2 <= blen) ? off + 2 : null;
		if (len & LBL_MASK)
			return null;

		off++;
		if (!len)
			return off;

		off += len;
		if (off > blen)
			return null;
	}
};

// A name anywhere in the message, compression pointers followed - what the
// rdata of a CNAME usually is. A pointer must lead backwards, which bounds
// the walk by the message itself and rules out a loop. null when the name
// does not decode; the reason does not matter to the one caller.
export function read_name(buf, off) {
	let blen = length(buf), labels = [], total = 1, limit = off;

	while (true) {
		if (off >= blen)
			return null;

		let len = ord(buf, off);

		if ((len & LBL_MASK) == LBL_PTR) {
			if (off + 2 > blen)
				return null;

			let to = ((len & 0x3f) << 8) | ord(buf, off + 1);

			if (to >= limit)
				return null;

			off = limit = to;
			continue;
		}

		if (len & LBL_MASK)
			return null;

		off++;
		if (!len)
			break;

		total += len + 1;
		if (total > LIM.name || off + len > blen)
			return null;

		let lbl = lc(substr(buf, off, len));
		let m = match(lbl, RE_LABEL);
		if (!m || length(m[0]) != len)
			return null;

		push(labels, lbl);
		off += len;
	}

	return join('.', labels);
};

// The CNAME targets of the answer section in the order they appear, which
// is the order of the chain. Only the names - addresses are formatted by
// answers(), once a name is known to be wanted.
export function cnames(buf, q) {
	let blen = length(buf), off = q.next, out = [];

	for (let i = 0; i < q.ancount; i++) {
		off = skip_name(buf, off);
		if (off === null || off + RR_FIXED > blen)
			return out;

		let rtype = u16at(buf, off);
		let rdlen = u16at(buf, off + 8);
		off += RR_FIXED;

		if (off + rdlen > blen)
			return out;

		if (rtype == TYPE.CNAME) {
			let n = read_name(buf, off);

			if (n != null)
				push(out, n);
		}

		off += rdlen;
	}

	return out;
};

// Header and question only: enough to decide whether a message is wanted
// at all. Most answers on a segment belong to no policy, and formatting their
// addresses first would cost more than everything else a frame goes through.
export function question(buf) {
	let blen = length(buf ?? '');

	if (blen > LIM.msg)
		return { ok: false, err: ERR.MSGLEN };
	if (blen < HDR_LEN)
		return { ok: false, err: ERR.SHORT };

	let flags = u16at(buf, 2);

	if (!(flags & F_QR))
		return { ok: false, err: ERR.NOTRESP };
	if (flags & F_TC)
		return { ok: false, err: ERR.TRUNC };
	if (flags & M_RCODE)
		return { ok: false, err: ERR.RCODE };

	if (u16at(buf, 4) != 1)
		return { ok: false, err: ERR.QDCOUNT };

	let ancount = u16at(buf, 6);
	if (ancount > LIM.answers)
		return { ok: false, err: ERR.ANSMAX };

	let q = decode_name(buf, HDR_LEN);
	if (q.err)
		return { ok: false, err: q.err };

	let off = q.next;
	if (off + 4 > blen)
		return { ok: false, err: ERR.SHORT };

	return {
		ok: true,
		id: u16at(buf, 0),
		qname: q.name,
		qtype: u16at(buf, off),
		ancount,
		next: off + 4
	};
};

// The answer section of a message question() accepted.
export function answers(buf, q) {
	let blen = length(buf), off = q.next;
	let a = [], aaaa = [], ttl = null;

	for (let i = 0; i < q.ancount; i++) {
		off = skip_name(buf, off);
		if (off === null)
			return { ok: false, err: ERR.SHORT };

		if (off + RR_FIXED > blen)
			return { ok: false, err: ERR.SHORT };

		let rtype = u16at(buf, off);
		let rttl = (u16at(buf, off + 4) << 16) | u16at(buf, off + 6);
		let rdlen = u16at(buf, off + 8);
		off += RR_FIXED;

		// A TTL with the top bit set is to be read as zero (RFC 2181 8);
		// taken as it is, it would be clamped to the longest lifetime
		// instead of the shortest.
		if (rttl & 0x80000000)
			rttl = 0;

		if (off + rdlen > blen)
			return { ok: false, err: ERR.RDLEN };

		if (rtype == TYPE.A) {
			if (rdlen != 4)
				return { ok: false, err: ERR.RDLEN };
			push(a, fmt4(buf, off));
		}
		else if (rtype == TYPE.AAAA) {
			if (rdlen != 16)
				return { ok: false, err: ERR.RDLEN };
			push(aaaa, fmt6(buf, off));
		}

		// The records of one RRset share a TTL (RFC 2181 5.2); across the
		// sets of a message the shortest one bounds the whole answer.
		if ((rtype == TYPE.A || rtype == TYPE.AAAA) &&
			(ttl == null || rttl < ttl))
			ttl = rttl;

		off += rdlen;
	}

	return { ok: true, a, aaaa, ttl };
};

// Both in one go, for a caller that wants the whole message regardless.
export function parse(buf) {
	let q = question(buf);
	if (!q.ok)
		return q;

	let r = answers(buf, q);
	if (!r.ok)
		return r;

	return {
		ok: true,
		id: q.id,
		qname: q.qname,
		qtype: q.qtype,
		a: r.a,
		aaaa: r.aaaa,
		ttl: r.ttl
	};
};
