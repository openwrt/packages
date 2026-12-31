#!/usr/bin/ucode
// captive portal auto-login script for all hotspots that only want a click on
// 'accept': sends the form of the portal page like a browser, boxes ticked
// Copyright (c) 2026 Dirk Brenken (dev@brenken.org)
// This is free software, licensed under the GNU General Public License v3.

import { unlink } from 'fs';
import { RUNDIR } from 'travelmate.common';
import { classify, MARKER, BODY_MAX } from 'travelmate.net';
import { fetch, captiveurl } from 'travelmate.login';
import { find, redirect, absolute } from 'travelmate.form';

// pages to go through at most, e.g. redirect, terms and a final 'continue'
const PAGES_MAX = 5;

let jar = RUNDIR + '/generic-click.cookie';

// load a page, returns { ok, online, url, body }
function load(url, referer, args) {
	let raw = fetch(url, { write_out: '\\n' + MARKER + '%{json}', args: [ '--globoff', '--cookie', jar, '--cookie-jar', jar,
		'--max-filesize', '' + BODY_MAX, ...(referer ? [ '--referer', referer ] : []), ...(args ?? []) ] }).body;
	let i = rindex(raw, MARKER), meta = null;

	try { meta = json(substr(raw, i + length(MARKER))); } catch (e) { }

	return {
		ok: i >= 0 && meta?.exitcode == 0, online: classify(raw, captiveurl, true).net == 'ok',
		url: '' + (meta?.url_effective ?? url), body: (i >= 0) ? substr(raw, 0, i) : ''
	};
}

// exit codes: 0 online, 1 a page doesn't load, 2 the portal wants some user
// input, 3 nothing to click on the page, 255 still not online
function login() {
	let page = load(captiveurl);

	if (page.online)
		return 0;

	for (let n = 0; n < PAGES_MAX; n++) {
		if (!page.ok)
			return 1;

		let form = find(page.body), url;

		if (form?.asks)
			return 2;

		if (form == null) {
			let target = redirect(page.body);

			url = length(target) ? absolute(target, page.url) : null;

			if (url == null)
				return n ? 255 : 3;

			page = load(url, page.url);
			continue;
		}

		url = absolute(form.action, page.url);

		if (url == null)
			return 3;

		// a get form replaces the query of its action
		if (form.method == 'GET')
			page = load(split(url, '?')[0] + '?' + form.data, page.url);
		else
			page = load(url, page.url, [ '--data-raw', form.data ]);

		// some hotspots need a moment to open up
		sleep(2000);

		if (load(captiveurl).online)
			return 0;
	}

	return 255;
}

let rc = login();

unlink(jar);
exit(rc);
