#!/bin/sh

# rustdesk-console ships a pre-built musl binary that cannot run in the
# CI's glibc test environment, and it has no --version flag. Skip the
# generic version check.
case "$1" in
	rustdesk-console|rustdesk-console-web)
		exit 0
		;;
esac

exit 1
