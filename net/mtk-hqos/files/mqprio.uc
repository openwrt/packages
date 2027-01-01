'use strict';

// This handle identifies the root installed by this controller.
const handle = '7a12:';

export function mqprioMap(value) {
	if (type(value) != 'string') die('Expected 16 mqprio queue IDs');
	const fields = split(trim(value), /\s+/);
	if (length(fields) != 16) die('Expected 16 mqprio queue IDs');
	return map(fields, (q) => {
		if (!match(q, /^(0|[1-9]|1[0-5])$/)) die('Invalid mqprio queue ID');
		return +q;
	});
}

function command(device, execute) {
	if (type(device) != 'string' || !match(device, /^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,14}$/))
		die('Invalid mqprio device');
	return function(cmd) {
		const r = execute(cmd);
		if (r.code) die('mqprio on ' + device + ': ' + r.output);
		return r.output;
	};
}

export function readMqprio(device, execute) {
	const run = command(device, execute);
	const all = json(run('tc -j -d qdisc show dev ' + device));
	let root = null;
	for (let q in all) {
		if (q.root) root = q;
		else if (q.kind != 'clsact' && q.kind != 'ingress' && q.handle != '0:')
			die('Custom child qdisc on ' + device);
	}
	if (root?.kind == 'mq' && root.handle == '0:') return null;
	if (root?.kind != 'mqprio' || root.handle != handle)
		die('Another root qdisc owns ' + device);
	const o = root.options;
	if (o.mode != 'channel' || o.shaper != 'dcb' || length(o.map) != 16)
		die('Unexpected mqprio options on ' + device);
	return map(o.map, (i) => {
		const r = o.queues[i];
		if (type(r) != 'array' || length(r) != 2 || r[0] != r[1] ||
		    type(r[0]) != 'int' || r[0] < 0 || r[0] > 15)
			die('Unexpected mqprio queue range');
		return r[0];
	});
}

export function applyMqprio(device, wanted, owned, execute) {
	const run = command(device, execute);
	function install(m) {
		let queues = [];
		for (let q = 0; q < 16; q++) if (index(m, q) >= 0) push(queues, q);
		run('tc qdisc add dev ' + device + ' root handle ' + handle +
		    ' mqprio num_tc ' + length(queues) + ' map ' +
		    join(' ', map(m, (q) => index(queues, q))) + ' queues ' +
		    join(' ', map(queues, (q) => '1@' + q)) + ' hw 1 mode channel');
	}
	function remove() { run('tc qdisc del dev ' + device + ' root handle ' + handle); }
	const previous = readMqprio(device, execute);
	if (previous && !owned) die('Unmanaged mqprio handle on ' + device);
	if (sprintf('%J', previous) == sprintf('%J', wanted)) return previous;
	try {
		if (previous) remove();
		if (wanted) install(wanted);
		if (sprintf('%J', readMqprio(device, execute)) != sprintf('%J', wanted)) die('mqprio readback mismatch');
	} catch (e) {
		try {
			const now = readMqprio(device, execute);
			if (sprintf('%J', now) != sprintf('%J', previous)) {
				if (now) remove();
				if (previous) install(previous);
				if (sprintf('%J', readMqprio(device, execute)) != sprintf('%J', previous)) die('readback mismatch');
			}
		} catch (undo) { die((e.message ?? e) + '; mqprio rollback failed: ' + (undo.message ?? undo)); }
		die(e.message ?? e);
	}
	return previous;
}
