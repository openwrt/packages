#!/bin/sh

[ "$1" = sinqtt ] || exit 0

set -e

sinqtt --version | grep -F "$2"
sinqtt --test --config /etc/sinqtt/config.yml

# No broker listens on the port of the shipped configuration, so the start
# has to fail there. sinqtt sets up the InfluxDB client with TLS before it
# connects to the broker, which makes this a check of that part too.
if timeout 60 sinqtt --config /etc/sinqtt/config.yml 2> /tmp/sinqtt-test.log
then
	echo "sinqtt started without a broker"
	exit 1
fi
cat /tmp/sinqtt-test.log
grep -F "MQTT connection error" /tmp/sinqtt-test.log
