{%
import * as rtnl from 'rtnl';

function send_response(status, body) {
	uhttpd.send(
		`Status: ${status}\r\n`,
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
		send_response('500 Internal Server Error', `ERROR: MAC not found for IP ${ip}\n`);
		return;
	}

	let ret = system([
		'/usr/sbin/nft', 'add', 'element', 'inet', 'simple-captive-portal',
		'guest_macs', '{', mac, '}'
	]);
	if (ret != 0) {
		send_response('500 Internal Server Error', 'ERROR: failed to add mac to set\n');
		return;
	}

	send_response('200 OK', 'You now have internet access\n');
};
