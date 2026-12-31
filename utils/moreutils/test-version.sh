#!/bin/sh

# shellcheck shell=busybox

# none of the moreutils tools print the package version
echo moreutils | sponge | grep -Fx moreutils
