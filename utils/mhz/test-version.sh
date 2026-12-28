#!/bin/sh

# shellcheck shell=busybox

# mhz is built from a git snapshot and has no version option
mhz -h 2>&1 | grep -F "Usage:"
