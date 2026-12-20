#!/bin/sh
# compile and load with the shipped ucode.
#

shunt 2>&1 | grep 'usage: shunt' || exit 1

ucode -e 'import * as a from "shunt.config"; import * as b from "shunt.nft";
	import * as c from "shunt.dns"; import * as d from "shunt.frame";
	import * as e from "shunt.match"; import * as f from "shunt.list_file";
	import * as g from "shunt.route"; import * as h from "shunt.rt";
	import * as i from "shunt.probe"; import * as j from "shunt.track"; import * as k from "shunt.learned";
	import * as l from "shunt.dedupe"; import * as m from "shunt.poll"; import * as n from "shunt.netifd";
	import * as o from "shunt.snoop";
	length(require("shunt.snoop_bpf").BPF) > 0 || die("snoop_bpf: empty filter");
	print("modules-ok\n");' |
	grep 'modules-ok'
