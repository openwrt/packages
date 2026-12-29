#!/bin/sh
# wg-alert: notify when a WireGuard tunnel goes down or comes back up

STATE=/var/run/wg-alert.state

opt() { uci -q get "wg-alert.main.$1" || echo "$2"; }

send() {
	title="$1"; msg="$2"
	case "$(opt provider ntfy)" in
	ntfy)
		topic="$(opt ntfy_topic)"
		[ -n "$topic" ] || { logger -t wg-alert "ntfy_topic is not set"; return 1; }
		uclient-fetch -q -T 10 -O /dev/null \
			--header="Title: $title" \
			--header="Priority: $(opt ntfy_priority high)" \
			--post-data="$msg" \
			"$(opt ntfy_server https://ntfy.sh)/$topic"
		;;
	telegram)
		token="$(opt telegram_token)"; chat="$(opt telegram_chat)"
		[ -n "$token" ] && [ -n "$chat" ] || { logger -t wg-alert "telegram_token/telegram_chat not set"; return 1; }
		text="$(printf '%s - %s' "$title" "$msg" | sed 's/ /%20/g')"
		uclient-fetch -q -T 10 -O /dev/null \
			--post-data="chat_id=$chat&text=$text" \
			"https://api.telegram.org/bot$token/sendMessage"
		;;
	*)
		logger -t wg-alert "unknown provider"; return 1
		;;
	esac
	rc=$?
	logger -t wg-alert "sent '$msg' -> $([ $rc -eq 0 ] && echo ok || echo failed)"
	return $rc
}

is_down() {
	now=$(date +%s)
	hs=$(wg show "$1" latest-handshakes 2>/dev/null | awk '{print $2}' | sort -n | tail -1)
	[ -z "$hs" ] || [ "$hs" -eq 0 ] || [ $((now - hs)) -gt "$2" ]
}

sleep "$(opt startup_delay 60)"

while :; do
	iface="$(opt interface wg0)"
	if is_down "$iface" "$(opt max_age 180)"; then new=down; else new=up; fi
	old="$(cat "$STATE" 2>/dev/null || echo up)"
	if [ "$new" != "$old" ]; then
		if [ "$new" = down ]; then msg="$iface is down"; else msg="$iface is back up"; fi
		send "WireGuard" "$msg" && echo "$new" > "$STATE"
	fi
	sleep "$(opt interval 30)"
done
