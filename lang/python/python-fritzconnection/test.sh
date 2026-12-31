#!/bin/sh

[ "$1" = "python3-fritzconnection" ] || exit 0

python3 - << EOF
import sys
import fritzconnection

if fritzconnection.__version__ != "$2":
    print("Wrong version: " + fritzconnection.__version__)
    sys.exit(1)

sys.exit(0)
EOF
[ $? -eq 0 ] || exit 1
