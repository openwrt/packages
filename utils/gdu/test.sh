#!/bin/sh

BINARY="/usr/bin/gdu"
PKG_VERSION="$2"

if strings "$BINARY" | grep -F "$PKG_VERSION"; then
    echo "Version $PKG_VERSION found in binary $BINARY"
    exit 0
else
    echo "Version $PKG_VERSION NOT found in binary $BINARY"
    exit 1
fi
