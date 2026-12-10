#!/bin/bash
#
# Copyright (C) 2026 George Sapkin
#
# SPDX-License-Identifier: GPL-2.0-only

set -euo pipefail

usage() {
	echo "Usage: $0 [--all] <path-to-packages-feed>" >&2
	exit 1
}

ALL=0
if [ "${1:-}" = "--all" ]; then
	ALL=1
	shift
fi

if [ $# -ne 1 ]; then
	usage
fi

BASE_DIR="$1"
if [ ! -d "$BASE_DIR" ]; then
	echo "Error: '$BASE_DIR' is not a directory" >&2
	exit 1
fi

BASE_DIR=$(readlink -f "$BASE_DIR")

if ! git -C "$BASE_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
	echo "Error: '$BASE_DIR' is not a git work tree" >&2
	exit 1
fi

DIRTY=$(git -C "$BASE_DIR" status --porcelain --untracked-files=no)
if [ -n "$DIRTY" ]; then
	echo 'Error: uncommitted changes detected, aborting:' >&2
	echo "$DIRTY" >&2
	exit 1
fi

GO_DIR="$BASE_DIR/lang/golang"
GO_VALUES_MK="$GO_DIR/golang-values.mk"
if [ ! -d "$GO_DIR" ]; then
	echo "Error: '$GO_DIR' does not exist" >&2
	exit 1
fi
if [ ! -f "$GO_VALUES_MK" ]; then
	echo "Error: '$GO_VALUES_MK' does not exist" >&2
	exit 1
fi

# Default Go version, e.g. GO_DEFAULT_VERSION:=1.27
DEFAULT_VERSION=$(sed \
	-n 's/^[[:space:]]*GO_DEFAULT_VERSION[[:space:]]*:=[[:space:]]*\([0-9][0-9.]*\)[[:space:]]*$/\1/p' \
	"$GO_VALUES_MK" | head -n1
)

if [ -z "$DEFAULT_VERSION" ]; then
	echo "Error: could not extract GO_DEFAULT_VERSION from $GO_VALUES_MK" >&2
	exit 1
fi

# Discover Go version directories: golang1.26, golang1.27, etc.
readarray -t VERSIONS < <(
	find "$GO_DIR" -maxdepth 1 -type d -name 'golang[0-9]*' -printf '%f\n' \
		| sed 's/^golang//' \
		| sort -V
)

if [ ${#VERSIONS[@]} -eq 0 ]; then
	echo "No Go version directories found in $GO_DIR" >&2
	exit 1
fi

# The default version must exist as a directory.
DEFAULT_EXISTS=0
for v in "${VERSIONS[@]}"; do
	[ "$v" = "$DEFAULT_VERSION" ] && DEFAULT_EXISTS=1
done

if [ "$DEFAULT_EXISTS" -eq 0 ]; then
	echo "Error: default version $DEFAULT_VERSION has no $GO_DIR/golang$DEFAULT_VERSION directory" >&2
	exit 1
fi

if [ "$ALL" -eq 1 ] || [ ${#VERSIONS[@]} -le 2 ]; then
	# All versions are current.
	CURRENT_VERSIONS=("${VERSIONS[@]}")
else
	# Only the two latest versions are current, no need to bump irrelevant
	# packages.
	CURRENT_VERSIONS=("${VERSIONS[-2]}" "${VERSIONS[-1]}")
fi

echo "Go versions found: ${VERSIONS[*]}"
echo "Default version:   $DEFAULT_VERSION"
echo "Current versions:  ${CURRENT_VERSIONS[*]}"

# Build the dependency regexes. golang/host tracks the default version.
DEFAULT_IS_CURRENT=0
for v in "${CURRENT_VERSIONS[@]}"; do
	[ "$v" = "$DEFAULT_VERSION" ] && DEFAULT_IS_CURRENT=1
done

CURRENT_ALTS=$(IFS='|'; echo "${CURRENT_VERSIONS[*]//./\\.}")
ALL_ALTS=$(IFS='|'; echo "${VERSIONS[*]//./\\.}")

# Any Go host dependency on a known version.
ANY_GO_HOST_RE="golang/host|golang($ALL_ALTS)/host"

# Go host dependencies that qualify for a bump.
if [ "$DEFAULT_IS_CURRENT" -eq 1 ]; then
	CURRENT_GO_HOST_RE="golang/host|golang($CURRENT_ALTS)/host"
else
	CURRENT_GO_HOST_RE="golang($CURRENT_ALTS)/host"
fi

# Find Makefiles with any Go host build dependency, excluding the lang/golang
# directory itself. They are split later into current and old.
MATCHING=$(find "$BASE_DIR" \
		-name Makefile \
		-type f \
		-not -path "$GO_DIR/*" \
		-exec grep \
		-lE "$ANY_GO_HOST_RE" {} + \
	|| true
)

if [ -z "$MATCHING" ]; then
	echo 'No Makefiles with Go host dependency found.'
	exit 0
fi

MODIFIED=()

print_res() {
	local proj="$1"
	shift
	printf '%-30s %s\n' "$proj" "$*"
}

for mk in $MATCHING; do
	project="${mk%/Makefile}"
	project="${project##*/}"
	if ! grep -qE "$CURRENT_GO_HOST_RE" "$mk"; then
		version=$(grep -oE "$ANY_GO_HOST_RE" "$mk" | head -n1)
		print_res "$project" "Found old host version ($version). Skipped." >&2
		continue
	fi

	# Extract current PKG_RELEASE value
	current=$(sed \
		-n 's/^[[:space:]]*PKG_RELEASE[[:space:]]*:=[[:space:]]*\([0-9][0-9]*\)[[:space:]]*$/\1/p' \
		"$mk" | head -n1
	)

	if [ -z "$current" ]; then
		print_res "$project" "No plain numeric PKG_RELEASE found. Skipped." >&2
		continue
	fi

	new=$((current + 1))

	# Bump first PKG_RELEASE assignment in place
	sed -i "0,/^\([[:space:]]*PKG_RELEASE[[:space:]]*:=[[:space:]]*\)[0-9][0-9]*[[:space:]]*$/s//\1$new/" "$mk"

	if git -C "$BASE_DIR" diff --quiet -- "$mk" 2>/dev/null; then
		print_res "$project" "Failed to bump PKG_RELEASE $current -> $new" >&2
	else
		MODIFIED+=("$mk")
		print_res "$project" "Bumped PKG_RELEASE $current -> $new"
	fi
done

if [ ${#MODIFIED[@]} -eq 0 ]; then
	echo 'Nothing modified.'
	exit 0
fi

# Stage and commit all modified Makefiles in one commit
git -C "$BASE_DIR" add -- "${MODIFIED[@]}"
git -C "$BASE_DIR" commit --message 'treewide: bump Go packages to be rebuilt' \
	--message 'Bump releases for all packages that depend on the current Go host versions
so they can be rebuilt after a new release of Go.' \
	--message "Bump packages using Go versions: ${CURRENT_VERSIONS[*]}." \
	--signoff

echo "Committed ${#MODIFIED[@]} Makefile(s)."
