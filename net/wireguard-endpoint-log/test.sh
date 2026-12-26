#!/bin/sh
# Run the daemon with a stub wg and check that the endpoint is logged.

[ "$1" = wireguard-endpoint-log ] || exit 0

dir=$(mktemp -d)
printf '#!/bin/sh\nprintf "wg0\\tPUBKEY\\t192.0.2.1:51820\\n"\n' > "$dir/wg"
chmod +x "$dir/wg"

PATH="$dir:$PATH" wireguard-endpoint-log 1 1 "$dir/log" 0 0 &
pid=$!

ret=1
for _ in 1 2 3 4 5 6 7 8 9 10; do
	sleep 1
	if grep -F 'iface=wg0 peer=unnamed endpoint=192.0.2.1 pubkey=PUBKEY' "$dir/log"; then
		ret=0
		break
	fi
done

kill "$pid"
rm -rf "$dir"
exit "$ret"
