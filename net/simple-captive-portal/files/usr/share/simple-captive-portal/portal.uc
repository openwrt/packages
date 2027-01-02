{%
import * as rtnl from 'rtnl';

function send_error(body) {
	uhttpd.send(
		'Status: 500 Internal Server Error\r\n',
		'Server: simple-captive-portal\r\n',
		'Content-Type: text/plain\r\n\r\n',
		body
	);
}

global.handle_request = function(env) {
	let ip = env.REMOTE_ADDR;
	let family = index(ip, ':') == -1 ? rtnl.const.AF_INET : rtnl.const.AF_INET6;
	let neighs = rtnl.request(rtnl.const.RTM_GETNEIGH, rtnl.const.NLM_F_DUMP, { family });
	let mac;

	if (neighs) {
		for (let n in neighs) {
			if (n.dst == ip && n.lladdr) {
				mac = n.lladdr;
				break;
			}
		}
	}

	if (!mac) {
		send_error(`ERROR: MAC not found for IP ${ip}\n`);
		return;
	}

	let ret = system([
		'/usr/sbin/nft', 'add', 'element', 'inet', 'simple-captive-portal',
		'guest_macs', '{', mac, '}'
	]);
	if (ret != 0) {
		send_error('ERROR: failed to add mac to set\n');
		return;
	}

	let addr = env.SERVER_ADDR;
	let location = index(addr, ':') == -1 ? `http://${addr}/connected.html` : `http://[${addr}]/connected.html`;
	uhttpd.send(
		'Status: 302 Found\r\n',
		'Server: simple-captive-portal\r\n',
		`Location: ${location}\r\n`,
		'Cache-Control: no-cache\r\n',
		'Content-Length: 0\r\n\r\n'
	);
};
