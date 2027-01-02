{%
global.handle_request = function(env) {
	let addr = env.SERVER_ADDR;
	let location = index(addr, ':') == -1 ? `http://${addr}/` : `http://[${addr}]/`;
	uhttpd.send(
		'Status: 302 Found\r\n',
		'Server: simple-captive-portal\r\n',
		`Location: ${location}\r\n`,
		'Cache-Control: no-cache\r\n',
		'Content-Length: 0\r\n\r\n'
	);
};
