#!/bin/sh
#
# SPDX-License-Identifier: GPL-2.0-only

set -eu

case "${1:-}" in
	golang*doc|golang*misc|golang*src|golang*tests) exit 0 ;;
esac

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT INT TERM

cat <<'EOF' > "$tmpdir/hello.go"
package main

import "fmt"

func main() {
	fmt.Println("Hello, World!")
}
EOF

go run "$tmpdir/hello.go"
