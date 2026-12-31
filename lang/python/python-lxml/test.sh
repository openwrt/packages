#!/bin/sh

[ "$1" = python3-lxml ] || exit 0

EXP_VER="$2"

python3 - << EOF
import lxml
import sys

if (lxml.__version__) != "$EXP_VER":
    print("Wrong version: " + lxml.__version__)
    sys.exit(1)

from lxml import etree

root = etree.Element("root")
root.append(etree.Element("child1"))
root.append(etree.Element("child2"))
root.append(etree.Element("child3"))

exp_str = "b'<root><child1/><child2/><child3/></root>'"
got_str = str(etree.tostring(root))
if (got_str != exp_str):
    print("Expected: '" + exp_str + "' . Got: '" + got_str + "'")
    sys.exit(1)
else:
    print("OK")

# Import every lxml module, so that a missing runtime dependency on a
# python3-* package fails here. Skip modules that need optional
# packages which are not dependencies of python3-lxml.
import importlib
import pkgutil

optional = (
    "lxml.cssselect",           # cssselect
    "lxml.doctestcompare",      # doctest
    "lxml.usedoctest",
    "lxml.html.usedoctest",
    "lxml.html.ElementSoup",    # BeautifulSoup
    "lxml.html.soupparser",
    "lxml.html._html5builder",  # html5lib
    "lxml.html.html5parser",
    "lxml.html.clean",          # lxml_html_clean
)

for mod in pkgutil.walk_packages(lxml.__path__, "lxml."):
    if mod.name in optional:
        continue
    try:
        importlib.import_module(mod.name)
    except ImportError as e:
        print("Failed to import " + mod.name + ": " + str(e))
        sys.exit(1)

from lxml import html

doc = html.fromstring("<p>Hello <b>OpenWrt</b></p>")
if doc.text_content() != "Hello OpenWrt":
    print("Unexpected html text: " + doc.text_content())
    sys.exit(1)

sys.exit(0)
EOF
