#!/bin/sh

[ "$1" = gatling ] || exit 1

# The HTTP server identification contains the version. The help output
# tested by test.sh does not include it.
strings "$(command -v gatling)" | grep -Fx "Server: Gatling/$2"
