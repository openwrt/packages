# SPDX-License-Identifier: GPL-2.0-only

glinet_panel_supported() {
	local file=/etc/board-panel.json
	local profile

	profile="$(jsonfilter -i "$file" -e "@.boards['$(board_name)']")" || return 1
	jsonfilter -i "$file" -e "@.profiles['$profile'].display" >/dev/null
}
