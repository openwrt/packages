#!/bin/sh

case "$1" in
	mbedtls-clu)
		mbedtls version | grep -F "$2"
		;;
esac
