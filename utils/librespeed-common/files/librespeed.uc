#!/usr/bin/env ucode
// ubus interface for LibreSpeed measurements.
//
// Runs inside rpcd, which is exactly why it never measures anything itself: a
// measurement takes tens of seconds and would stall rpcd's event loop -- and
// with it every rpcd consumer on the system. Anything long-lived is handed to
// librespeed-run as a detached process.

'use strict';

import { lsdir, open, popen, readfile, stat } from 'fs';
import { cursor } from 'uci';

const STATE_DIR = '/tmp/librespeed';
const STATE = `${STATE_DIR}/state.json`;
const RESULT = `${STATE_DIR}/result.json`;
const FAILED = `${STATE_DIR}/failed`;
const LOCK = '/var/lock/librespeed.lock';
const RUN = '/usr/libexec/librespeed-run';

// The most the entries of a reply may weigh in a ubus message. ubus carries
// no message over 1 MiB: the caller then gets nothing, and on 25.12 rpcd is
// dropped from the bus with every object it serves. The 16 KiB left over are
// for what goes around the entries: the reply's own table, its `resolution`
// and `truncated` and the headers ubus adds, under 100 bytes together.
const REPLY_BUDGET = 1024 * 1024 - 16 * 1024;

// What v weighs in a ubus message under a name of klen bytes: the attribute
// header, the name padded to four bytes, the value, and padding again. The
// values come from JSON, so they are of the types below. Any other counts
// as its header alone, which is how rpcd sends one.
function blob_size(v, klen) {
	let n = 4 + ((3 + klen + 3) & ~3);

	switch (type(v)) {
	case 'string':
		n += length(v) + 1;
		break;
	case 'int':
		n += (v >= -2147483648 && v <= 2147483647) ? 4 : 8;
		break;
	case 'double':
		n += 8;
		break;
	case 'bool':
		n += 1;
		break;
	case 'object':
		for (let k, x in v)
			n += blob_size(x, length(k));
		break;
	case 'array':
		for (let x in v)
			n += blob_size(x, 0);
		break;
	}

	return (n + 3) & ~3;
}

function read_json(path) {
	const text = readfile(path);

	if (text == null)
		return null;

	let value = null;

	try {
		value = json(text);
	}
	catch (e) {
		value = null;
	}

	return value;
}

// Each interface's last failure, newest first, kept until its link succeeds.
// A name neither configured nor scheduled any more (removed, renamed) is left
// out: no run can clear it, and a page would show a name that is gone.
function failures() {
	const out = [];
	let known = null;

	for (let name in (lsdir(FAILED) ?? [])) {
		if (!match(name, /^[A-Za-z0-9_]+$/))
			continue;

		if (known == null) {
			const uci = cursor();
			const main = uci.get('librespeed', 'main', 'interface');

			known = {};
			known[(main == null || main == '') ? 'wan' : main] = true;
			uci.foreach('librespeed', 'schedule', (s) => { if (s.interface) known[s.interface] = true; });
			uci.foreach('network', 'interface', (s) => { known[s['.name']] = true; });
			uci.unload('librespeed');
			uci.unload('network');
		}

		if (!known[name])
			continue;

		const m = match(readfile(`${FAILED}/${name}`) ?? '', /^([0-9]+) ([^\n]*)/);

		if (m)
			push(out, { interface: name, error: m[2], finished: int(m[1]) });
	}

	return sort(out, (a, b) => b.finished - a.finished);
}

// The lock says whether a measurement runs, not a field in a file: a process
// that dies takes its lock with it, so there is no stale state to age out.
function is_running() {
	const f = open(LOCK, 'r');

	if (!f)
		return false;

	const acquired = f.lock('xn');

	if (acquired)
		f.lock('u');

	f.close();

	return !acquired;
}

function config_get(uci, section, option, fallback) {
	const v = uci.get('librespeed', section, option);

	return (v == null || v == '') ? fallback : v;
}

// Next occurrences of the drawn cron line, computed here rather than in the
// browser: the schedule fires in the router's timezone, and the browser may
// well sit in another one. Understands only the shapes librespeed.init
// emits: numbers, ranges, ranges with a step, star, and comma lists.
// Hoisted: ucode recompiles a regex literal on every evaluation, and these
// two dominate cron_next's cost inside rpcd, which must never stall.
const CRON_STEP = /^(.+)\/([0-9]+)$/;
const CRON_RANGE = /^([0-9]+)-([0-9]+)$/;

function cron_next(line, count) {
	const f = split(trim(line ?? ''), /\s+/);

	if (length(f) < 5)
		return [];

	const match_field = function(pat, val) {
		for (let part in split(pat, ',')) {
			let step = 1;
			let m = match(part, CRON_STEP);

			if (m) {
				part = m[1];
				step = int(m[2]);
			}

			let a, b;

			if (part == '*') {
				a = 0;
				b = 59;
			}
			else {
				m = match(part, CRON_RANGE);
				if (m) {
					a = int(m[1]);
					b = int(m[2]);
				}
				else {
					a = int(part);
					b = a;
				}
			}

			if (val >= a && val <= b && (val - a) % step == 0)
				return true;
		}

		return false;
	};

	const out = [];
	let t = time();
	t -= t % 60;

	// A miss skips the rest of the day or hour instead of walking its
	// minutes; that keeps this cheap inside rpcd's event loop, and cheap
	// enough for a five-week horizon, which a weekly schedule needs to
	// fill three rows where eight days could not. The day jump aims at
	// 23:00, not midnight: it is computed in local minutes but applied as
	// real ones, and across a spring-forward that lands an hour long --
	// from 23:00 the hour branch walks the last hour and cannot overshoot
	// into minutes that were never examined.
	for (let i = 0; i < 35 * 24 * 60 && length(out) < count; ) {
		t += 60;
		const lt = localtime(t);
		let skip;

		// % 7 folds both weekday conventions onto cron's 0-6 with Sunday 0.
		if (!match_field(f[4], lt.wday % 7)) {
			skip = (24 - lt.hour) * 60 - lt.min - 60;
			if (skip <= 0)
				skip = 60 - lt.min;
		}
		else if (!match_field(f[1], lt.hour))
			skip = 60 - lt.min;
		else {
			if (match_field(f[0], lt.min))
				push(out, t);
			i++;
			continue;
		}

		t += (skip - 1) * 60;
		i += skip;
	}

	return out;
}

// Synchronous: the runner takes no lock, netifd gets 5 s. It exits 1 when
// netifd gave no dump: that is no reply, not an empty one.
function links() {
	if (!stat(RUN))
		return { error: 'not installed' };

	const p = popen(`${RUN} --links 2>/dev/null`, 'r');
	let v = null;

	try {
		v = json(p?.read('all') ?? '');
	}
	catch (e) {
		v = null;
	}

	const rc = p?.close();

	return (rc === 0 && type(v?.interfaces) == 'object') ? v : { error: 'no reply' };
}

const methods = {
	start: {
		args: { interface: '' },
		call: function(request) {
			const iface = request.args?.interface ?? '';

			if (is_running())
				return { error: 'already running' };

			if (!stat(RUN))
				return { error: 'not installed' };

			// A UCI network interface only: any session the ACL admits gets
			// here, and the name goes into a shell command below.
			if (iface != '' && (type(iface) != 'string' ||
			    !match(iface, /^[A-Za-z0-9_]+$/) ||
			    cursor().get('network', iface) != 'interface'))
				return { error: 'unknown interface' };

			// Refused here as the runner would: its links name every interface
			// netifd lists (loopback aside) and those whose link is down.
			const name = iface || config_get(cursor(), 'main', 'interface', 'wan');
			const known = links();

			if (known.error)
				return { error: 'netifd did not answer' };
			if (known.interfaces[name] == null)
				return { error: 'interface disabled or not configured' };
			if (name in (known.down ?? []))
				return { error: 'interface is down' };

			// --start returns once the run holds the lock and status names
			// it. A start already past the checks above is refused there.
			const arg = (iface != '') ? ` ${iface}` : '';
			const p = popen(`${RUN} --start${arg} 2>&1`, 'r');
			const out = trim(p?.read('all') ?? '');
			const rc = p?.close();

			if (rc === 0)
				return { started: true };

			return { error: (rc === 3) ? 'already running' : (out || 'not started') };
		}
	},

	stop: {
		call: function() {
			const st = read_json(STATE);

			// The run's trap ends librespeed-cli and the sampler with it.
			// Only a librespeed-run is signalled, not whatever holds the pid
			// of a stale record.
			const pid = int(st?.pid ?? 0);
			const cmd = (pid > 1) ? (readfile(`/proc/${pid}/cmdline`) ?? '') : '';

			if (is_running() && index(cmd, 'librespeed-run') >= 0)
				system(`kill -TERM ${pid} 2>/dev/null`);

			return { stopped: true };
		}
	},

	status: {
		call: function() {
			const st = read_json(STATE) ?? {};

			if (is_running()) {
				const out = { running: true, phase: st.phase ?? '' };

				// Written once the run is bound. A state that is not running
				// is the last run's, not this one's.
				if (st.running && type(st.interface) == 'string' && st.interface != '')
					out.interface = st.interface;
				if (st.pid)
					out.pid = int(st.pid);
				if (st.started) {
					out.started = int(st.started);
					// Elapsed is computed here, on the clock that stamped
					// started: the browser's clock may sit anywhere.
					out.elapsed = time() - int(st.started);
				}
				if (st.mbps != null)
					out.mbps = st.mbps + 0.0;
				if (st.progress != null)
					out.progress = int(st.progress);
				out.failures = failures();

				return out;
			}

			const out = { running: false, last_error: st.last_error ?? '' };

			if (out.last_error != '' && type(st.interface) == 'string' && st.interface != '')
				out.interface = st.interface;
			if (st.last_finished)
				out.last_finished = int(st.last_finished);
			out.failures = failures();

			return out;
		}
	},

	result: {
		call: function() {
			return read_json(RESULT) ?? {};
		}
	},

	// Contract: one response comes from exactly one source. A range that fits
	// the raw retention window returns raw measurements; an older range is
	// served from the daily archive at 1d resolution (completed days only, so
	// today is absent there). The two never mix in one response --
	// `resolution` names the source, and a consumer comparing two windows
	// must compare like with like.
	// A range too big for one ubus message is cut to its newest entries, and
	// `truncated` says so. The older part can be asked for with `to`. It is
	// set only when entries that were asked for are missing: a `limit` that
	// the reply satisfies is the caller's own cut and sets nothing.
	history: {
		args: { from: 0, to: 0, limit: 0 },
		call: function(request) {
			const from = int(request.args?.from ?? 0);
			const to = int(request.args?.to ?? 0);
			const limit = int(request.args?.limit ?? 0);

			const uci = cursor();
			const raw_path = config_get(uci, 'history', 'path',
				`${STATE_DIR}/history.jsonl`);
			const archive_path = config_get(uci, 'history', 'archive_path', '');
			const raw_days = int(config_get(uci, 'history', 'retention', '30d')) || 30;
			uci.unload('librespeed');

			// Ranges the raw window can answer come from raw; anything reaching
			// further back is served from the daily archive when one is kept.
			// The hour of slack keeps the boundary request -- "the last 30
			// days" against a 30-day window -- from flapping between sources
			// over clock skew.
			let resolution = 'raw';
			let path = raw_path;

			if (archive_path != '' && stat(archive_path) &&
			    (from == 0 || from < time() - raw_days * 86400 - 3600)) {
				resolution = '1d';
				path = archive_path;
			}

			const entries = [];
			const sizes = [];
			let size = 0, first = 0, skipped = -1;
			const f = open(path, 'r');

			if (f) {
				for (let line = f.read('line'); length(line); line = f.read('line')) {
					let e = null;

					try {
						e = json(line);
					}
					catch (err) {
						continue;
					}

					if (from > 0 && int(e?.epoch ?? 0) < from)
						continue;
					if (to > 0 && int(e?.epoch ?? 0) > to)
						continue;

					const n = blob_size(e, 0);

					// An entry that no reply could carry even alone is left
					// out. Where it would have stood is kept, to tell later
					// whether it was among the entries asked for.
					if (n > REPLY_BUDGET) {
						skipped = length(entries);
						continue;
					}

					push(entries, e);
					push(sizes, n);
					size += n;

					// The oldest go first, and are let go at once: a year of
					// raw history need not stay in memory to be cut. Entries
					// of one epoch go together, as the archive has one a day
					// for each interface, so that `to` can ask for the rest.
					while (size > REPLY_BUDGET) {
						const cut = entries[first]?.epoch;

						size -= sizes[first];
						entries[first++] = null;

						while (cut != null && first < length(entries) &&
						       entries[first]?.epoch == cut) {
							size -= sizes[first];
							entries[first++] = null;
						}
					}
				}

				f.close();
			}

			const fit = first > 0 ? slice(entries, first) : entries;

			// Newest N, still oldest first.
			const kept = (limit > 0 && length(fit) > limit)
				? slice(fit, -limit) : fit;
			const reply = { resolution: resolution, entries: kept };

			// Only when entries that were asked for are missing: older
			// ones that did not fit, or one left out among the newest N.
			if ((first > 0 && (limit <= 0 || limit > length(fit))) ||
			    (skipped >= 0 && (limit <= 0 || limit > length(entries) - skipped)))
				reply.truncated = true;

			return reply;
		}
	},

	config: {
		call: function() {
			const uci = cursor();
			const main_iface = config_get(uci, 'main', 'interface', 'wan');

			// A line's section: the first enabled one naming its interface,
			// legacy first, as librespeed.init picks it unless a hand-set
			// interval is invalid. A bare line is legacy's.
			const legacy = uci.get_all('librespeed', 'schedule');
			const owners = legacy ? [ legacy ] : [];

			uci.foreach('librespeed', 'schedule', (s) => { push(owners, s); });

			const owner = (arg) => (arg == '') ? legacy : filter(owners, (s) =>
				s.interface == arg &&
				(s.enabled in [ '1', 'on', 'true', 'yes', 'enabled' ]))[0];
			const opt = (sec, o, fallback) =>
				(sec?.[o] == null || sec[o] == '') ? fallback : sec[o];

			// The drawn schedule lives in the crontab, not in UCI: for a daily
			// interval the time is picked at sync. Handing the line out lets
			// the frontend show when measurements will actually run.
			const schedules = [];
			let own = null;
			const cf = open('/etc/crontabs/root', 'r');

			if (cf) {
				for (let line = cf.read('line'); length(line); line = cf.read('line')) {
					if (index(line, RUN) < 0)
						continue;

					const f = split(trim(line), /\s+/);
					const at = index(f, RUN);
					const arg = (at >= 0) ? (f[at + 1] ?? '') : '';
					const sec = owner(arg);
					const entry = {
						interface: (arg != '') ? arg : main_iface,
						interval: opt(sec, 'interval', '1d'),
						days: opt(sec, 'days', '*'),
						hours: opt(sec, 'hours', ''),
						cron: trim(line),
						next_runs: cron_next(line, 3)
					};

					push(schedules, entry);

					if (arg == '' || sec?.['.name'] == 'schedule')
						own = entry;
				}
				cf.close();
			}

			const out = {
				interface: main_iface,
				server: config_get(uci, 'main', 'server', 'auto'),
				scheme: config_get(uci, 'main', 'scheme', 'auto'),
				server_list: config_get(uci, 'main', 'server_list', ''),
				// The legacy section and its own line, not another schedule's.
				schedule: {
					// What the crontab holds, not what UCI intends: a
					// hand-set 'true' satisfies the init script's bool but
					// not a string compare, and the page would say No while
					// cron fires. The line is the one source of truth.
					enabled: own != null,
					interval: config_get(uci, 'schedule', 'interval', '1d'),
					days: config_get(uci, 'schedule', 'days', '*'),
					hours: config_get(uci, 'schedule', 'hours', ''),
					cron: own?.cron ?? '',
					next_runs: own?.next_runs ?? []
				},
				schedules: schedules,
				history: {
					enabled: config_get(uci, 'history', 'enabled', '1') != '0',
					path: config_get(uci, 'history', 'path',
						`${STATE_DIR}/history.jsonl`),
					retention: config_get(uci, 'history', 'retention', '30d')
				}
			};

			uci.unload('librespeed');

			return out;
		}
	},

	links: {
		call: links
	}
};

return { librespeed: methods };
