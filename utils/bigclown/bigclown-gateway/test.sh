#!/bin/sh

[ "$1" = "bigclown-gateway" ] || exit 0

bcg --help > /dev/null || exit 1

# The gateway reads numbers from the dongle as Decimal
python3 - << PYTHON
import decimal
import json
from bcg.gateway import DecimalJSONEncoder

payload = {"value": decimal.Decimal("21.50"), "list": [None, True, 7]}
assert json.loads(json.dumps(payload, cls=DecimalJSONEncoder)) == \
    {"value": 21.5, "list": [None, True, 7]}

# The MQTT client needs these to connect
import ssl
"localhost".encode("idna")
PYTHON
