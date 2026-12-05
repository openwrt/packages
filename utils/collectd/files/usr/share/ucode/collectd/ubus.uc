// SPDX-License-Identifier: MIT
//
// Paths, lookups and marks of collectd-mod-ubus, for its rpcd script.
// Path syntax: jsonfilter's, without filters or unions; "{query.lookup}"
// after a "*" renames the key it matched from that lookup's table.
'use strict';

const STEP = /\[\*\]|\[[0-9]+\]|\["([^"\\]|\\.)*"\]|\['[^'\\]*'\]|\.?[^.[{]+|\{[^}]*\}/g;

// Returns { steps } or { error }.
export function parse(path) {
	let pos = match(path, /^[@$][.[]/) ? 1 : 0, steps = [];
	let fail = (what) => ({ error: `${what ?? `unexpected "${substr(path, pos, 1)}"`} at offset ${pos}` });

	if (path == '')
		return { error: 'empty path' };
	for (let m in match(substr(path, pos), STEP) ?? []) {
		let t = m[0], c = substr(t, 0, 1), last = steps[length(steps) - 1], key;

		if (substr(path, pos, length(t)) != t ||
		    (c != '[' && c != '{' && (c == '.') == (pos == 0)))
			return fail();
		if (c == '{') {
			let dot = rindex(t, '.');
			if (last?.kind != 'any' || last.mark != null)
				return fail('a mark needs a "*" before it');
			if (dot <= 1 || dot >= length(t) - 2)
				return fail('mark must be "query.lookup"');
			last.mark = substr(t, 1, length(t) - 2);
		} else {
			if (substr(t, 0, 2) == '["')
				try { key = json(substr(t, 1, length(t) - 2)); } catch { return fail(); }
			else if (c == '[')
				key = trim(substr(t, 1, length(t) - 2), "'");
			else
				key = c == '.' ? substr(t, 1) : t;
			push(steps, { kind: key == '*' && t != '["*"]' && t != "['*']" ? 'any' : 'key', key });
		}
		pos += length(t);
	}
	return pos < length(path) ? fail() : { steps };
}

// Keys such as MAC addresses must be safe in every output plugin.
function sanitize(str) {
	return replace(str, /[^A-Za-z0-9._-]/g, '_');
}

// e: { root, path } and either lookup ("query.name") or base, type, ti.
// known: { "query.name": true }. Returns what apply() needs, or { error }.
export function prepare(e, known) {
	let steps = [], rootn = 0;

	for (let part in [ 'root', 'path' ]) {
		if (e[part] == null)
			continue;
		// ucode before 8bd004a1 (OpenWrt 25.12) aborts on match(non-string).
		if (type(e[part]) != 'string')
			return { error: `invalid ${part}: not a string` };
		let r = parse(e[part]);
		if (r.error)
			return { error: part == 'path' && e.root != null
				? `invalid Path "${e.path}" (below the query's Path "${e.root}"): ${r.error}`
				: `invalid Path "${e[part]}": ${r.error}` };
		steps = [ ...steps, ...r.steps ];
		if (part == 'root')
			rootn = length(steps);
	}
	if (!length(steps))
		return { error: '<Value> needs a Path' };

	let wildcards = 0, last = null, marks = [];
	for (let s in steps) {
		if (s.kind != 'any') {
			last = s.key;
			continue;
		}
		wildcards++;
		push(marks, s.mark);
		if (s.mark != null && !known?.[s.mark]) {
			let dot = rindex(s.mark, '.');
			return { error: `mark {${s.mark}}: no query "${substr(s.mark, 0, dot)}" with a lookup <Value ${substr(s.mark, dot + 1)}>` };
		}
	}
	if (e.lookup != null) {
		let value = `<Value "${substr(e.lookup, rindex(e.lookup, '.') + 1)}">`;
		if (wildcards != 1)
			return { error: `${value}: its Path needs exactly one "*", for the keys to look up` };
		if (length(filter(marks, (m) => m != null)))
			return { error: `${value}: a lookup Path cannot hold marks` };
		return { steps, lookup: e.lookup };
	}
	// Default: the last key that is not "*", unless it repeats the type.
	let ti = e.ti ?? (last != null && last != e.type ? last : '');
	return { steps, rootn, root: e.root ?? '', wildcards, marks,
	         base: sanitize(e.base ?? ''), ti: sanitize(ti) };
}

// read makes rpcd (root) call whatever its caller names: only local root,
// not web sessions (they carry ubus_rpc_session), even admin ones.
export function caller_allowed(request) {
	return request?.info?.acl?.user == 'root' &&
		request?.args?.ubus_rpc_session == null;
}

// Methods that change the system, by name: a verb, then "_", an upper-case
// letter or the end (set_config, setPassword, reboot), or an action suffix
// (rrm_nr_set, link_measurement_req).
const CHANGES = /^(set|unset|add|del|delete|remove|rename|order|update|reload|restart|reconfigure|start|stop|kill|signal|exec|write|commit|apply|confirm|rollback|revert|reboot|sysupgrade|switch|create|destroy|grant|revoke|login|logout|notify|wps|bss_transition|event|init|up|down|renew|flush|clear|reset|trigger|scan|prepare|watchdog)([_A-Z]|$)|_(set|req|request)$/;

// read is for collecting: rpcd would run a call that changes the system
// as root at every interval. Returns why c is refused, or null. Known
// verbs only: not a complete list.
export function call_refused(object, method) {
	if (match(method, CHANGES) || (object == 'service' && method == 'state'))
		return `calling ${object} ${method} is refused: it may change the system; collectd-mod-ubus only reads`;
	return null;
}

// Calls cb(keys, leaf) for every leaf reached; keys: what each "*" matched.
function walk(node, steps, depth, keys, cb) {
	if (depth == length(steps))
		return cb(keys, node);

	let step = steps[depth], t = type(node);
	if (step.kind == 'any') {
		if (t == 'object') {
			for (let k, v in node) {
				push(keys, k);
				walk(v, steps, depth + 1, keys, cb);
				pop(keys);
			}
		} else if (t == 'array') {
			for (let i, v in node) {
				push(keys, '' + i);
				walk(v, steps, depth + 1, keys, cb);
				pop(keys);
			}
		}
	} else if (t == 'object') {
		if (exists(node, step.key))
			walk(node[step.key], steps, depth + 1, keys, cb);
	} else if (t == 'array' && match(step.key, /^[0-9]+$/) && length(step.key) <= 10) {
		let i = +step.key;
		if (i < length(node))
			walk(node[i], steps, depth + 1, keys, cb);
	}
}

function descend(node, steps, from) {
	for (let d = from; d < length(steps) && node != null; d++) {
		let key = steps[d].key, t = type(node);
		if (t == 'object')
			node = node[key];
		else if (t == 'array' && match(key, /^[0-9]+$/) && length(key) <= 10)
			node = node[+key];
		else
			return null;
	}
	return node;
}

function number(leaf) {
	let t = type(leaf);
	return t == 'int' || t == 'double' ? leaf : t == 'bool' ? (leaf ? 1 : 0) : null;
}

function named(p, keys, from, to, tables) {
	let parts = [];
	for (let j = from; j < to; j++) {
		let table = p.marks[j] != null ? tables[p.marks[j]] : null;
		push(parts, table?.[lc(keys[j])] ?? keys[j]);
	}
	return sanitize(join('-', parts));
}

// Lookup paths refill tables[lookup] (lower-case key -> name, first wins).
// Value paths return [ index, plugin instance, type instance, number ] in
// path order; paths below one root Path share one walk of it.
export function apply(reply, prepared, tables) {
	let groups = {}, order = [], found = [];

	for (let i, p in prepared) {
		if (p?.lookup == null)
			continue;
		let table = {};
		walk(reply, p.steps, 0, [], function(keys, leaf) {
			let key = lc(keys[0]);
			if (type(leaf) == 'string' && leaf != '' && !exists(table, key))
				table[key] = leaf;
		});
		tables[p.lookup] = table;
	}

	for (let i, p in prepared) {
		if (p == null || p.lookup != null)
			continue;
		let g = groups[p.root];
		if (g == null)
			push(order, g = groups[p.root] = { steps: slice(p.steps, 0, p.rootn), paths: [] });
		push(g.paths, [ i, p ]);
		found[i] = [];
	}

	for (let g in order) {
		let matches = [];
		walk(reply, g.steps, 0, [], (keys, node) => push(matches, [ [ ...keys ], node ]));
		let names = map(matches, (m) => length(m[0]) ? named(g.paths[0][1], m[0], 0, length(m[0]), tables) : null);
		for (let ip in g.paths) {
			let i = ip[0], p = ip[1], out = found[i];
			let plain = p.wildcards == length(filter(g.steps, (st) => st.kind == 'any'));
			for (let mi, m in matches) {
				let rootw = length(m[0]);
				let prefix = rootw ? p.base + '-' + names[mi] : p.base;
				if (plain) {
					let value = number(descend(m[1], p.steps, p.rootn));
					if (value != null)
						push(out, [ i, prefix, p.ti, value ]);
					continue;
				}
				walk(m[1], p.steps, p.rootn, m[0], function(keys, leaf) {
					let value = number(leaf);
					if (value != null)
						push(out, [ i, prefix + '-' + named(p, keys, rootw, length(keys), tables), p.ti, value ]);
				});
			}
		}
	}

	let out = [];
	for (let f in found)
		if (f != null)
			push(out, ...f);
	return out;
}
