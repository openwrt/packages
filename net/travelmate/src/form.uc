// travelmate - login forms of captive portal pages: finds the form that only
// wants a click on 'accept' and the data a browser would send with it

// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2016-2026 Dirk Brenken <dev@brenken.org>

import { urlencode } from 'travelmate.login';

// the part of a page that is searched, in bytes, and the number of tags
// that may go on behind a '<' in an attribute value
const PAGE_MAX = 262144;
const JOIN_MAX = 32;

// the only tags whose attributes matter
const TAGS = [ 'form', 'input', 'button', 'select', 'textarea', 'meta' ];

// boxes that are never ticked and buttons that are never pressed
const OPTIONAL = [ 'news', 'market', 'promo', 'advert', 'werb', 'offer' ];
const DECLINE = [ 'declin', 'cancel', 'reject', 'refuse', 'disagree', 'logout', 'logoff', 'ablehn', 'abbrech', 'abmeld' ];

const ENTITIES = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'" };

function has(s, list) {
	s = lc(s);

	for (let w in list)
		if (index(s, w) >= 0)
			return true;

	return false;
}

function space(c) {
	return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f';
}

// resolve the html entities of an attribute value, unknown ones stay
function plain(s) {
	let p = split(s, '&'), out = p[0];

	for (let i = 1; i < length(p); i++) {
		let e = index(p[i], ';'), name = (e > 0 && e < 10) ? substr(p[i], 0, e) : '', c = ENTITIES[name];

		if (substr(name, 0, 1) == '#') {
			let n = (lc(substr(name, 1, 1)) == 'x') ? hex(substr(name, 2)) : int(substr(name, 1));

			c = (n == n && n > 0 && n < 0x110000) ? uchr(n) : null;
		}

		out += (c != null) ? c + substr(p[i], e + 1) : '&' + p[i];
	}

	return out;
}

// one tag from the text behind its '<': { name, attr, text }, text is what
// follows the tag; null if the tag doesn't end in t
function tag(t) {
	let n = length(t), i = 0, attr = {}, name;

	while (i < n && !space(substr(t, i, 1)) && substr(t, i, 1) != '>' && (i == 0 || substr(t, i, 1) != '/'))
		i++;

	name = lc(substr(t, 0, i));

	if (!(name in TAGS))
		return { name, attr, text: substr(t, index(t, '>') + 1) };

	while (i < n) {
		let c = substr(t, i, 1);

		if (c == '>')
			return { name, attr, text: substr(t, i + 1) };

		if (space(c) || c == '/') {
			i++;
			continue;
		}

		let s = i++, key, val = '';

		while (i < n && !space(c = substr(t, i, 1)) && c != '=' && c != '>' && c != '/')
			i++;

		key = lc(substr(t, s, i - s));

		while (i < n && space(substr(t, i, 1)))
			i++;

		if (substr(t, i, 1) == '=') {
			i++;

			while (i < n && space(substr(t, i, 1)))
				i++;

			let q = substr(t, i, 1);

			if (q == '"' || q == "'") {
				let e = index(substr(t, i + 1), q);

				if (e < 0)
					return null;

				val = substr(t, i + 1, e);
				i += e + 2;
			}
			else {
				s = i;

				while (i < n && !space(c = substr(t, i, 1)) && c != '>')
					i++;

				val = substr(t, s, i - s);
			}
		}

		// the first one of the same name counts
		attr[key] ??= plain(val);
	}

	return null;
}

// the tags of a page in order, without comments and scripts
function tags(body) {
	let p = split(substr(body, 0, PAGE_MAX), '<'), out = [], skip = null, joins = 0;

	for (let i = 1; i < length(p); i++) {
		if (skip != null) {
			if ((skip == '-->') ? index(p[i], skip) >= 0 : index(lc(p[i]), skip) == 0)
				skip = null;

			continue;
		}

		if (substr(p[i], 0, 3) == '!--') {
			if (index(p[i], '-->') < 0)
				skip = '-->';

			continue;
		}

		let t = tag(p[i]);

		// a '<' within an attribute value
		for (let s = p[i], k = i + 1; t == null && k < length(p) && joins < JOIN_MAX; k++) {
			joins++;
			s += '<' + p[k];
			t = tag(s);

			if (t != null)
				i = k;
		}

		if (t == null)
			continue;

		push(out, t);

		if (t.name == 'script' || t.name == 'style')
			skip = '/' + t.name;
	}

	return out;
}

// add one input or button to a form
function control(form, t, text) {
	let a = t.attr, type = lc(a.type ?? ((t.name == 'button') ? 'submit' : 'text'));
	let name = a.name ?? '', value = a.value ?? '';

	if (a.disabled != null)
		return;

	switch (type) {
	case 'hidden':
		push(form.data, [ name, value ]);
		break;

	case 'checkbox':
		if (a.required != null || !has(name + ' ' + (a.id ?? ''), OPTIONAL))
			push(form.data, [ name, a.value ?? 'on' ]);

		form.box = true;
		break;

	// one of each group, the preset or the first one
	case 'radio':
		if (form.radio[name] == null)
			push(form.data, form.radio[name] = [ name, a.value ?? 'on' ]);
		else if (a.checked != null)
			form.radio[name][1] = a.value ?? 'on';

		break;

	case 'submit':
	case 'image':
		if (form.submit || has(join(' ', [ name, value, a.id ?? '', text ]), DECLINE))
			break;

		form.submit = true;

		if (type == 'image')
			push(form.data, [ length(name) ? name + '.x' : 'x', '1' ], [ length(name) ? name + '.y' : 'y', '1' ]);
		else
			push(form.data, [ name, value ]);

		break;

	case 'button':
	case 'reset':
		break;

	// everything else is for the user, e.g. a name, a room number or a code
	default:
		form.asks = true;
	}
}

// the form to send: { method, action, data } with the data urlencoded; null
// if there is none, { asks: true } if all of them want some user input
export function find(body) {
	let forms = [], form = null, list = tags(body);

	for (let i = 0; i < length(list); i++) {
		let t = list[i];

		if (t.name == 'form') {
			form = {
				method: (lc(t.attr.method ?? '') == 'post') ? 'POST' : 'GET', action: trim(t.attr.action ?? ''),
				data: [], radio: {}, box: false, submit: false, asks: false
			};
			push(forms, form);
		}
		else if (t.name == '/form')
			form = null;
		else if (form == null)
			continue;
		else if (t.name == 'input')
			control(form, t, '');
		else if (t.name == 'button') {
			let text = t.text;

			for (let k = i + 1; k < length(list) && list[k].name != '/button' && k < i + 8; k++)
				text += list[k].text;

			control(form, t, text);
		}
		else if (t.name == 'select' || t.name == 'textarea')
			form.asks = true;
	}

	let asks = length(filter(forms, (f) => f.asks)) > 0;

	forms = filter(forms, (f) => !f.asks);

	// with a box to tick, with a button, last the hidden fields a script would
	// send - but not next to a form for the user
	let f = filter(forms, (f) => f.submit && f.box)[0] ?? filter(forms, (f) => f.submit)[0] ??
		(asks ? null : filter(forms, (f) => length(f.data) && !f.box)[0]);

	if (f == null)
		return asks ? { asks: true } : null;

	return {
		method: f.method, action: f.action,
		data: join('&', map(filter(f.data, (d) => length(d[0])), (d) => urlencode(d[0]) + '=' + urlencode(d[1])))
	};
};

// the target of a meta refresh or of a script redirect, '' if there is none
export function redirect(body) {
	for (let t in tags(body)) {
		if (t.name != 'meta' || lc(t.attr['http-equiv'] ?? '') != 'refresh')
			continue;

		let c = t.attr.content ?? '', i = index(lc(c), 'url=');

		if (i >= 0)
			return trim(substr(c, i + 4), ' \t\r\n"\'');
	}

	for (let key in [ 'location.href', 'location.replace(', 'location.assign(', 'window.location', 'document.location' ]) {
		let i = index(body, key);

		if (i < 0)
			continue;

		// only a plain string, nothing a script puts together
		let s = ltrim(substr(body, i + length(key), 2048), ' \t\r\n=('), q = substr(s, 0, 1);

		if (q != '"' && q != "'")
			continue;

		s = substr(s, 1);
		i = index(s, q);

		if (i > 0 && index(';)}<', substr(ltrim(substr(s, i + 1)), 0, 1)) >= 0)
			return replace(substr(s, 0, i), '\\/', '/');
	}

	return '';
};

// absolute http(s) url of a link on a page, null for anything else
export function absolute(url, page) {
	url = split(trim(url), '#')[0];
	page = split(page, '#')[0];

	let i = index(page, '://'), scheme = lc(substr(page, 0, i)), rest = substr(page, i + 3);

	if (i < 0 || (scheme != 'http' && scheme != 'https'))
		return null;

	let path = split(rest, '?')[0], slash = index(path, '/'), host = split(path, '/')[0];
	let c = substr(url, 0, 1), low = lc(url);

	if (!length(url))
		return page;

	if (index(low, 'http://') == 0 || index(low, 'https://') == 0)
		return url;

	if (substr(url, 0, 2) == '//')
		return scheme + ':' + url;

	if (c == '/')
		return scheme + '://' + host + url;

	if (c == '?')
		return scheme + '://' + ((slash < 0) ? path + '/' : path) + url;

	// another scheme, e.g. 'javascript:'
	let colon = index(url, ':');

	if (colon >= 0 && index(substr(url, 0, colon), '/') < 0 && index(substr(url, 0, colon), '?') < 0)
		return null;

	return scheme + '://' + ((slash < 0) ? path + '/' : substr(path, 0, rindex(path, '/') + 1)) + url;
};
