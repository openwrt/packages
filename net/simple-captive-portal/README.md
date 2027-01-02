# Simple captive portal

This package intercepts/blocks traffic from configured 'interface's and
redirects http requests to a splash page that you can personalize,
stored in '/etc/simple-captive-portal/' ('index.html' and 'connected.html').
After clicking on 'connect' the MAC of the client is allowed,
for 'timeout' seconds (24h), allowing both IPv4 and IPv6.
To let specific devices bypass the portal, add their MAC address with
'list exempt'.

To clear all allowed guest MACs, run '/etc/init.d/simple-captive-portal flush_guests'.

Since version 2027.01.02, firewall rules allowing TCP traffic on
'port_redirect' and 'port_portal' (8888-8889 by default) are registered
dynamically with firewall4 and no longer need to be added manually.

Here an example (ipv4) firewall configuration.

```
config zone
	option name 'guest'
	option forward 'REJECT'
	option output 'ACCEPT'
	option input 'REJECT'
	option network 'guest'

config forwarding
	option dest 'wans'
	option src 'guest'

config rule
	option name 'guest-dhcp'
	option src 'guest'
	option family 'ipv4'
	option proto 'udp'
	option dest_port '67'
	option target 'ACCEPT'

config rule
	option name 'guest-dns'
	option src 'guest'
	option family 'ipv4'
	list proto 'tcp'
	list proto 'udp'
	option dest_port '53'
	option target 'ACCEPT'
```

To disable simple-captive-portal, just unset/comment 'interface' in the uci config.
