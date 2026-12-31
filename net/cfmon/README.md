# CDN Flow Monitor (cfmon)

An OpenWrt module that monitors the netfilter connection tracking
table for **TCP and UDP** connections (IPv4 and IPv6) to configured
CDN domains, and maintains per-list IPset files plus nftables sets
that the firewall uses to block them. cfmon is an acronym for CDN 
Flow Monitor. cfmon only updates the IPset files defined in the 
firewall ruleset. Via the firewall ruleset blocking can be 
time-based. Though CDNs could filtered via DNS filtering, this is 
not time based. Also, via firewall rules filtering can be specified
for firewall zones or specific devices on the network. Note: IPsets 
and firewall rules need to be configured correctly befoe connections 
are actually dropped/filtered.

## Use case

CDNs can be very difficult to block. This module monitors the
connection tracking table for connections to configured CDNs. If a
new connection is observed, the list's IP file is updated and the
nftables sets are repopulated, so the next packets from that IP are
blocked. Why is this handy? E.g. the video section in the Chess.com
app cannot be blocked without blocking the entire app. If you don't
want to block the app, but do want to block the video, this module
will block the video.

## Configuration

Configuration is UCI, in **`/etc/config/cfmon`**. A `globals`
section holds global settings, and each `config list` section
defines one **named list**:

```
config globals 'globals'
	option interval '60'

config list
	option name 'cfmonlist1'
	list domain 'cloudfront.net'
	list domain 'cloudfront-net.com'

config list
	option name 'cfmonlist2'
	list domain 'amazonaws.com'
```

**`option interval`** is the number of seconds between conntrack
scans. Accepted values are **10 to 10000** (default 60); the daemon
rejects values outside this range and keeps the previous one, logging
a warning. It is editable both in LuCI (Network → CFmon → Global
settings) and via the CLI:

```sh
# set the check interval to 60 seconds (valid: 10-10000)
uci set cfmon.@globals[0].interval=60
uci commit cfmon
```

The list name is used for both the output files and the nftables
sets:

| List `cfmonlist1` | Path |
|---|---|
| IPv4 output | `/etc/luci-uploads/cfmonlist1_ipv4.txt` |
| IPv6 output | `/etc/luci-uploads/cfmonlist1_ipv6.txt` |
| nft set (v4) | `fw4/cfmonlist1_v4` |
| nft set (v6) | `fw4/cfmonlist1_v6` |

Limits: 16 lists (`MAX_LISTS`), 128 domains per list (`MAX_DOMAINS`).
Names may contain `A-Z a-z 0-9 _ -` only (max 31 chars), since they
become both filenames and nft identifiers.

Manage it with the uci CLI:

```sh
uci add cfmon list
uci set cfmon.@list[-1].name='cfmonlist3'
uci add_list cfmon.@list[-1].domain='akamaiedge.net'
uci commit cfmon
```

The daemon re-reads the config every cycle, so edits take effect
without a restart.

### LuCI web interface

If `luci-base` is installed (it comes with the default OpenWrt
image), the package adds a **Network → CFmon** page to LuCI:

- **Add a list** with the *Add* button; **delete** it with the trash
  icon. The name field validates `[A-Za-z0-9_-]`, max 31 chars —
  the same rules the daemon enforces.
- **Add/remove domains per list** with the *Add* / trash buttons on
  each domain row (a `DynamicList` widget).
- *Save & Apply* writes `/etc/config/cfmon`; the daemon picks the
  changes up on its next cycle (within a minute) — no restart needed.

The page reads and writes the same UCI config as the CLI above, so
the two are fully interchangeable.

## How it works

- Every 60 seconds the daemon re-reads `/etc/config/cfmon`, then
  scans `/proc/net/nf_conntrack`.
- Only **TCP (protocol 6)** and **UDP (protocol 17)** entries are
  considered; ICMP, GRE and other tracked protocols are skipped (the
  protocol is read from the positional column in the conntrack line).
  Both address families are supported: IPv4 and IPv6 entries both use
  the `src=`/`dst=` keys — the family is determined from the address
  content (a colon means IPv6).
- Every unique IP from those entries is **reverse-resolved** (PTR).
  An IP matches a list when its PTR record equals or is a subdomain
  of any of that list's domains — e.g. `cloudfront.net` matches
  `server-13-249-160-15.fra60.r.cloudfront.net`, but
  `notcloudfront.net` does not.
- Reverse-lookup results are **cached** for the daemon's lifetime, so
  each IP is looked up at most once; cached PTRs are re-evaluated
  against the current config, so config edits apply to cached IPs too.
- Newly matched IPs are appended to that list's per-family output
  file, one entry per line, deduplicated. With the **subnet filter**
  (default on, `option subnet_filter`) the written entry is the IP
  annotated with its CIDR subnet prefix instead of the bare host:
  `13.249.160.15` → `13.249.160.15/24` for IPv4, and the matching
  address with a `/64` suffix for IPv6 — so whole CDN subnets are
  covered, and sibling hosts in an already-blocked subnet are not
  appended again. Disable
  it to write individual IPs. Each file holds a single
  address family, so it can be fed to `ipset restore` or firewall
  includes without family sniffing.
- Whenever any output file changed, the daemon **flushes and
  re-populates every list's nft sets** (`<name>_v4` / `<name>_v6` in
  `inet fw4`) in a single atomic `nft -f` transaction — no firewall
  restart, so there is no connection blip, and the sets are never
  observed empty. At most one update per cycle.
- The daemon **creates missing sets** automatically, so the sets
  survive `service firewall restart` without manual re-creation.
- The daemon stays in the foreground; procd supervises it.

Addresses that can never belong to a public CDN are **skipped before
the reverse lookup**: `0.0.0.0/8`, `10.0.0.0/8`, `127.0.0.0/8`,
`169.254.0.0/16`, `172.16.0.0/12`, `192.168.0.0/16`, `100.64.0.0/10`
(CGNAT), `224.0.0.0/4` (multicast, including the reserved
`240.0.0.0/4`), `255.255.255.255`, the RFC 5737 documentation prefixes
`192.0.2.0/24`, `198.51.100.0/24` and `203.0.113.0/24`, and the IPv6
special-use ranges `::`, `::1`, `fe80::/10`, `fc00::/7`,
`::ffff:0:0/96` (IPv4-mapped) and `64:ff9b::/96` (RFC 6052). This
avoids pointless PTR queries for LAN, CGNAT and other non-internet
traffic and keeps the lookup cache free for addresses that can
actually match a CDN.

## Requirements

- OpenWrt with netfilter connection tracking exposed at
  `/proc/net/nf_conntrack`.
- A C compiler (`gcc` or `musl-gcc`).
- A working DNS resolver that serves PTR records. CDN PTRs are
  public, but internal-only DNS without reverse zones will never
  match — verify with `dig -x <ip>` on the router.
- `/etc/config/cfmon` must exist and define at least one list.
- The daemon runs as root (reading the full conntrack table and
  updating nftables both require it).
- conntrack package

## Build (OpenWrt package, apk)

OpenWrt 24.10 and later (including 25.x) use **apk** instead of
opkg/ipk. The root `Makefile` is a standard OpenWrt package
Makefile, so cfmon builds as a proper `.apk` package through the
OpenWrt build system / SDK:

```sh
# from the OpenWrt SDK or build root, with this repo as the package
# source (e.g. in your feeds or via src-link):
make package/cfmon/compile
```

The resulting package lands in `bin/packages/<arch>/base/cfmon_1.0-1.<arch>.apk`.

Install it on the router:

```sh
scp bin/packages/*/*/cfmon_*.apk root@192.168.1.1:/tmp/
ssh root@192.168.1.1 'apk add --allow-untrusted /tmp/cfmon_*.apk'
```

`apk add` installs the files, records the package metadata under
`/lib/apk/packages/cfmon/`, and the package's postinst enables the
service. You do not create anything in `/lib/apk/packages` by hand —
apk-tools manages that directory for installed packages.

Verify:

```sh
apk info cfmon                 # package installed?
/etc/init.d/cfmon status
logread -e cfmon
```

### Standalone build (testing only)

For quick testing outside the OpenWrt build system, a plain
Makefile is provided (it links `-lnetfilter_conntrack`, so the
development package is needed — see Requirements):

```sh
make -f Makefile.standalone
./cfmon -v &
logread -f
```

`make -f Makefile.standalone install` copies the binary, init script
and sample config onto the device by hand — fine for experimentation,
but the `.apk` package is the supported way to install and upgrade.

### Cross-compiling (avoid the glibc loader)

A binary built with a **glibc** cross-compiler (e.g.
`aarch64-linux-gnu-gcc`) fails on OpenWrt with a misleading
`-ash: ./cfmon: not found` even though the file exists: the kernel
cannot find the dynamic loader it was linked against. OpenWrt uses
**musl**, whose loader is `/lib/ld-musl-<arch>.so.1`, not glibc's
`/lib/ld-linux-<arch>.so.1`. Check what a binary expects with:

```sh
readelf -l cfmon | grep interpreter
# OpenWrt-correct:  [Requesting program interpreter: /lib/ld-musl-aarch64.so.1]
# Wrong:            [Requesting program interpreter: /lib/ld-linux-aarch64.so.1]
```

The supported fix is to build with the **OpenWrt SDK** for your
release and architecture (its toolchain targets musl), which is what
the package `Makefile` above is for:

```sh
# 1. download the SDK matching your router, e.g. for 24.10 aarch64:
#    openwrt-sdk-24.10.x-aarch64_cortex-a53_gcc-13.x_musl_l.64.tar.zst
tar xjf openwrt-sdk-*.tar.zst && cd openwrt-sdk-*

# 2. drop this repo in as the package source
mkdir -p package/cfmon
cp -r /path/to/cfmon/{Makefile,cfmon.c,files} package/cfmon/

# 3. build
make package/cfmon/compile V=s
# -> bin/packages/aarch64_cortex-a53/base/cfmon_1.0-3_aarch64_cortex-a53.apk
```

The SDK binary is dynamically linked against the router's own musl —
no static inclusion needed. Alternatively, compile directly **on the
router** (`apk add gcc make libnetfilter-conntrack-dev`, then
`gcc -O2 -Wall -o cfmon cfmon.c -lnetfilter_conntrack`); this is
painless and guarantees a matching interpreter.

Retargeting a glibc toolchain at musl by hand (`--sysroot` plus
`-Wl,--dynamic-linker=/lib/ld-musl-aarch64.so.1`) can work but is
fragile — the loader path varies per architecture and the musl
`libc.so` must match — which is exactly why the SDK route exists.

## Command-line options

```
usage: cfmon [-f] [-v]
  -f  stay in the foreground (the default; procd supervises
      the process, so there is no daemon mode)
  -v  verbose: raise the per-cycle detail lines from LOG_DEBUG
      to LOG_INFO
  -h  print usage and exit
```

All output goes to syslog. To test without installing, run the
freshly built binary directly and watch syslog in another terminal:

```sh
./cfmon -v &
logread -f                        # follow syslog
```

Ctrl-C (or `kill`) shuts it down cleanly.

## What the package installs

| Repo path | Installed to |
|---|---|
| `cfmon.c` (compiled) | `/usr/bin/cfmon` |
| `files/etc/init.d/cfmon` | `/etc/init.d/cfmon` |
| `files/etc/config/cfmon` | `/etc/config/cfmon` |

The `files/` tree is the OpenWrt package convention: everything
under it is copied into the router's filesystem with the path below
`files/` preserved. The package's postinst runs
`/etc/init.d/cfmon enable` on first install, so the daemon starts on
boot immediately.

## Enable / disable

With the package this happens automatically on install. Manually:

```sh
/etc/init.d/cfmon enable      # start on boot
/etc/init.d/cfmon start
logread -e cfmon              # check syslog output
```

The procd instance is configured with `respawn`, so the daemon is
restarted automatically if it crashes.

## Logging

All logging goes to syslog (`logread -e cfmon`):

- Startup banner with pid and configuration; shutdown line.
- Each loaded list with its domain count.
- Each newly identified connection, naming the **IP address and its
  domain** (PTR record) plus the matched list — logged at both the
  `basic` and `full` log levels, e.g.
  `blocked 13.249.160.15 (server-13-249-160-15.fra60.r.cloudfront.net)
  for list 'cfmonlist1' -> /etc/luci-uploads/cfmonlist1_ipv4.txt`.
  To keep a startup burst from flooding syslog, at most **`log_limit`
  detailed lines per cycle** are logged (default 20, set via
  `option log_limit` in the config's global section); any further
  identifications in the same cycle are counted and reported in a
  single summary line, and the per-cycle summary always shows the
  full total.
- Reverse-lookup failures are rate limited: the first failure, then
  every 30th consecutive one.
- Per-cycle counts at `LOG_DEBUG` level (visible with `-v`).
- At `full` level, additionally: nft set updates with element counts,
  and an error line if `nft` fails.

## nftables setup

The daemon maintains one set pair per list in OpenWrt's `inet fw4`
table and **creates them if missing**, so no manual setup is needed.
Reference them from an fw4 chain to actually block the IPs, e.g. via
`/etc/nftables.d/cfmon.nft`:

```nft
table inet fw4 {
    chain cfmon_forward {
        type filter hook forward priority filter+10; policy accept;
        ip  saddr @cfmonlist1_v4 drop
        ip6 saddr @cfmonlist1_v6 drop

        ip  saddr @cfmonlist2_v4 drop
        ip6 saddr @cfmonlist2_v6 drop
    }
}
```

Add a matching line pair for each list you want blocked, then apply
once with `service firewall restart`. The daemon only touches set
*elements* (and creates sets that don't exist yet) — it never modifies
your chains or rules.

If you only run IPv4, the IPv6 sets stay empty; the daemon skips
adding elements to them when no IPv6 IPs are present.

## Configuration reference

Compile-time values at the top of `cfmon.c`:

| Define | Default | Meaning |
|---|---|---|
| `CONFIG_FILE` | `/etc/config/cfmon` | UCI configuration |
| `CONNTRACK_FILE` | `/proc/net/nf_conntrack` | Conntrack table location |
| `OUT_DIR` | `/etc/luci-uploads` | Output directory |
| `NFT_TABLE` | `inet fw4` | nftables table holding the sets |
| `CHECK_INTERVAL` | `60` | Seconds between checks |
| `MAX_IPS` | `512` | Conntrack IPs per cycle |
| `MAX_CACHE` | `4096` | Cached reverse-lookup entries |
| `MAX_LISTS` | `16` | Named lists in the config |
| `MAX_DOMAINS` | `128` | Domains per list |
| `MAX_NAME` | `32` | Maximum list name length |
| `FAIL_LOG_EVERY` | `30` | Log every Nth consecutive lookup failure |
| `DEFAULT_LOG_LIMIT` | `20` | Default detailed per-IP syslog lines per cycle; overridden by `option log_limit` (0-512, 0 disables) |
| `DEFAULT_OUT_LIMIT` | `16384` | Default output file size limit in bytes; overridden by `option out_limit` (1024-1048576) |
| subnet filter | on | `option subnet_filter` (0/1, true/false, yes/no, on/off): write CIDR entries with /24 (IPv4) or /64 (IPv6) suffix, e.g. `142.250.27.43/24`, to the output files and nft sets instead of individual IPs |

## Notes

- Reverse DNS can lag: a brand-new CDN edge IP without a PTR record
  yet won't match until the record exists.
- The reverse-lookup cache stores PTR records and is never
  invalidated, so an IP that changes ownership keeps its old PTR
  until the daemon is restarted (unlikely for CDN ranges).
- Removing a domain from the config stops *new* matches, but IPs
  already written to the output files stay there — the daemon only
  removes entries through rotation (below). Prune the files (the sets
  follow on the next update) if you need to forget an IP sooner.
- Output files are append-only and deduplicated in memory; restarting
  the daemon resets the in-memory lists, so an IP already in a file
  may be appended once more after a restart.
- **Subnet filter** (default on): the output files and nft sets hold
  CIDR entries — the matched address with its /24 (IPv4) or /64
  (IPv6) prefix, e.g. `142.250.27.43/24` — rather than bare hosts,
  which both widens coverage of dynamic CDN ranges and shrinks the
  files.
  The in-memory dedupe tracks subnets, so hosts in an already-blocked
  subnet are skipped. Toggling the option does **not** rewrite
  existing files or sets — prune them (and let the next update
  rebuild the sets) if you switch modes and want the old entries
  gone.
- **Rotation:** when an output file exceeds `out_limit` bytes (default
  16 KB, set via `option out_limit` in the config's global section),
  the daemon rewrites it without its first *n* lines, where *n* is the
  number of entries appended to that file during the cycle — so the
  file loses exactly as many of the oldest entries as it gained, and
  stays near the limit. The nft sets are rebuilt from the files right
  after, so rotated-out IPs also leave the firewall sets. The
  in-memory dedupe lists are untouched, so a rotated-out IP that is
  seen again can be re-appended.
- The daemon creates the output directory (if missing) and **both**
  the IPv4 and IPv6 output file for every configured list right after
  loading the config; existing files are left untouched.
- To cover *all* ranges of a CDN rather than observed connections,
  providers publish lists — e.g. Amazon's at
  <https://ip-ranges.amazonaws.com/ip-ranges.json> (filter
  `service == "CLOUDFRONT"`).
- The daemon is very aggressive in deleting connections from the
  connection tracking table. All connections related to the ip range
  are deleted, not only those connections associated with just the
  nft set.
- fw4 -q reload can be used to force reloading of all nft sets
- conntrack -F will flush the entire connection tracking table
- QWEN4 35B A3B has been used during development.

## Uninstall

```sh
apk del cfmon
rm -f /etc/luci-uploads/cfmonlist*_ipv*.txt
```

(The UCI config is preserved by apk on removal; delete
`/etc/config/cfmon` manually if you want it gone.)

## To do
- Use libnetfilter_conntrack instead of conntrack tool
