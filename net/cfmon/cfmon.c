/*
 * cfmon - OpenWrt module that monitors the netfilter connection
 *         tracking table for connections to configured CDN domains
 *         and maintains per-list, per-family IP files plus nftables
 *         sets used by the firewall to block them.
 *
 * Configuration is UCI, in /etc/config/cfmon:
 *
 *   config list
 *       option name 'cfmonlist1'
 *       list domain 'cloudfront.net'
 *       list domain 'cloudfront-net.com'
 *
 *   config list
 *       option name 'cfmonlist2'
 *       list domain 'amazonaws.com'
 *
 * Each list must contain at least one domain: a domain-less list can
 * never match anything, so it is refused at load time (logged).
 *
 * For each named list the daemon:
 *   - reverse-resolves (PTR) every unique src/dst IP seen in TCP/UDP
 *     conntrack entries; an IP matches a list when its PTR record
 *     equals or is a subdomain of any of that list's domains
 *   - appends newly matched IPs to
 *       /etc/luci-uploads/<name>_ipv4.txt
 *       /etc/luci-uploads/<name>_ipv6.txt
 *   - flushes and re-populates the nftables sets <name>_v4 and
 *     <name>_v6 in the fw4 table, in one atomic transaction
 *   - after a successful nft set update, deletes the conntrack
 *     entries (both source and destination side, IPv4 and IPv6) of
 *     the newly-added IPs, so flows already established to them are
 *     torn down instead of riding the accepted-connection path
 *     (libnetfilter_conntrack; failures are logged and never fatal
 *     to the daemon)
 *
 * The config is re-read every cycle, so edits take effect without a
 * restart. Reverse-lookup results are cached for the daemon's
 * lifetime, so each IP is looked up at most once.
 *
 * The daemon stays in the foreground; procd supervises it.
 *
 * Build:  cc -O2 -Wall -o cfmon cfmon.c
 */

#define _GNU_SOURCE
#include <arpa/inet.h>
#include <ctype.h>
#include <errno.h>
#include <getopt.h>
#include <netdb.h>
#include <sys/stat.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <syslog.h>
#include <unistd.h>

#define CONNTRACK_FILE   "/proc/net/nf_conntrack"
#define CONFIG_FILE      "/etc/config/cfmon"
#define OUT_DIR          "/etc/luci-uploads"
#define CHECK_INTERVAL   60             /* default seconds between
                                         * checks; overridden by
                                         * 'option interval' in the
                                         * config's global section */
#define MIN_INTERVAL     10             /* accepted interval range */
#define MAX_INTERVAL     10000
#define MAX_IPS          512            /* conntrack IPs per cycle   */
#define MAX_CACHE        4096           /* cached reverse lookups    */
#define MAX_LISTS        16             /* named lists in the config */
#define MAX_DOMAINS      128            /* domains per list          */
#define MAX_NAME         32             /* list name length          */
#define FAIL_LOG_EVERY   30             /* log every Nth consecutive
                                         * reverse-lookup failure    */
#define DEFAULT_LOG_LIMIT 20            /* default detailed per-IP
                                         * syslog lines per cycle;
                                         * the rest are summarized in
                                         * one line (no syslog flood
                                         * on the startup burst).
                                         * Overridden by 'option
                                         * log_limit' in the config's
                                         * global section. */
#define MIN_LOG_LIMIT    0              /* 0 = log no detailed lines */
#define MAX_LOG_LIMIT    512            /* = MAX_IPS per cycle       */
#define DEFAULT_OUT_LIMIT 16384         /* default output file size
                                         * limit in bytes; when
                                         * exceeded, the same number of
                                         * oldest entries as were
                                         * appended this cycle are
                                         * dropped (rotation).
                                         * Overridden by 'option
                                         * out_limit' in the config's
                                         * global section. */
#define MIN_OUT_LIMIT  1024             /* a single IPv6 line plus
                                         * margin; below this the
                                         * rotation would drop more
                                         * than it keeps */
#define MAX_OUT_LIMIT  1048576          /* 1 MiB sanity cap          */

#define NFT_TABLE        "inet fw4"

static volatile sig_atomic_t running = 1;
static volatile sig_atomic_t reload_requested = 0;

/* Log levels (option loglevel in the config's global section):
 *   0 = quiet  - nothing to syslog except fatal errors
 *   1 = basic  - one line per cycle: new connections identified,
 *                plus one line per newly identified connection
 *                naming the IP address and its domain (PTR), when
 *                the subnet filter is off
 *   2 = full   - basic, plus blocked-subnet detail lines, nft set
 *                updates, conntrack flushes and per-list output
 *                file paths
 * Errors and warnings (bad config, nft failures) are logged at every
 * level so problems never go invisible; reverse-lookup failures are
 * rate-limited noise and only appear at full level. */
#define LOG_QUIET  0
#define LOG_BASIC  1
#define LOG_FULL   2

static int loglevel = LOG_BASIC;

#define CF_LOG(min, ...) do { \
	if (loglevel >= (min)) \
		syslog(__VA_ARGS__); \
} while (0)

/* Consecutive reverse-lookup failures, used to rate-limit syslog. */
static int dns_failures = 0;

/* One configured list: a name and the domains whose PTR records
 * should be tracked into that list's output files and nft sets. */
struct list_cfg {
    char name[MAX_NAME];
    char domains[MAX_DOMAINS][NI_MAXHOST];
    int  n_domains;
};

static struct list_cfg lists[MAX_LISTS];
static int n_lists = 0;

/* Check interval in seconds, read from 'option interval' in the
 * config's global section; clamped to [MIN_INTERVAL, MAX_INTERVAL]. */
static int check_interval = CHECK_INTERVAL;

/* Maximum detailed per-IP syslog lines per cycle, read from 'option
 * log_limit' in the config's global section; 0 disables them. */
static int log_limit = DEFAULT_LOG_LIMIT;

/* Output file size limit in bytes, read from 'option out_limit' in
 * the config's global section; above it the oldest entries are
 * rotated out. */
static long out_limit = DEFAULT_OUT_LIMIT;

/* Subnet filter, read from 'option subnet_filter' in the config's
 * global section (default on): when set, IPs written to the output
 * files carry their CIDR subnet prefix - /24 for IPv4, /64 for
 * IPv6 - so whole CDN subnets are matched instead of single hosts. */
static int subnet_filter = 1;

/* Annotate an address with its subnet prefix in canonical CIDR
 * notation: the host bits are zeroed and the result suffixed with
 * /24 for IPv4 or /64 for IPv6 (192.178.24.142 -> 192.178.24.0/24).
 * The zeroing matters: nft's interval sets reject two elements of
 * the same block, overlapping host-suffixed ranges and bare
 * addresses inside a block range, each with "conflicting intervals",
 * which fails the whole transaction. Writes the result to `out`.
 * Returns 0 on success. */
static int to_subnet(const char *ip, char *out, size_t outlen)
{
    struct in_addr a4;
    struct in6_addr a6;
    char txt[INET6_ADDRSTRLEN];

    if (inet_pton(AF_INET, ip, &a4) == 1) {
        ((unsigned char *)&a4)[3] = 0;
        if (!inet_ntop(AF_INET, &a4, txt, sizeof(txt)))
            return -1;
        if ((size_t)snprintf(out, outlen, "%s/24", txt) >= outlen)
            return -1;
        return 0;
    }
    if (inet_pton(AF_INET6, ip, &a6) == 1) {
        int i;

        for (i = 8; i < 16; i++)
            a6.s6_addr[i] = 0;
        if (!inet_ntop(AF_INET6, &a6, txt, sizeof(txt)))
            return -1;
        if ((size_t)snprintf(out, outlen, "%s/64", txt) >= outlen)
            return -1;
        return 0;
    }
    return -1;
}

/* Reverse-lookup cache: one entry per IP ever seen. */
struct cache_entry {
    char ip[INET6_ADDRSTRLEN];
    char ptr[NI_MAXHOST]; /* PTR record, empty if lookup failed */
};

static struct cache_entry cache[MAX_CACHE];
static int n_cache = 0;

static void on_signal(int sig)
{
    static volatile sig_atomic_t terminate_seen = 0;

    if (sig == SIGHUP) {
        /* procd sends SIGHUP on "service cfmon reload" / UCI commit
         * (procd_add_reload_trigger): reload the config immediately
         * instead of waiting for the next cycle. */
        reload_requested = 1;
        return;
    }

    /* SIGTERM/SIGINT: first signal logs and asks the loop to stop;
     * but the loop may be parked in a blocking call (the interval
     * sleep, a reverse lookup, pclose() waiting for nft) that the
     * running flag cannot interrupt - which is why procd had to
     * SIGKILL us after PROC_TIMEOUT. A second termination signal, or
     * one arriving while already shutting down, exits immediately. */
    if (terminate_seen || !running) {
        _exit(0);
    }
    terminate_seen = 1;
    syslog(LOG_INFO, "received signal %d, shutting down", sig);
    running = 0;
}

/* Crash handler for SIGSEGV/SIGBUS/SIGILL: log the faulting address
 * and a best-effort backtrace before dying, so a crash in the flush
 * path names itself in syslog instead of vanishing into a procd
 * respawn loop. Best-effort: if any of this is not
 * async-signal-safe we still die with the original signal. */
static void on_crash(int sig, siginfo_t *si, void *uc)
{
    char buf[192];
    int n;

    (void)uc;
    n = snprintf(buf, sizeof(buf), "cfmon crashed: signal %d, fault address %p",
                 sig, si ? (void *)si->si_addr : NULL);
    if (n > 0 && (size_t)n < sizeof(buf)) {
        write(STDERR_FILENO, buf, (size_t)n);
        syslog(LOG_ERR, "%s", buf);
    }
    {
#ifdef CF_HAVE_BACKTRACE
        void *bt[32];
        int frames = backtrace(bt, 32);

        if (frames > 0) {
            syslog(LOG_ERR, "cfmon crashed: backtrace (%d frames):", frames);
            backtrace_symbols_fd(bt, frames, STDERR_FILENO);
        }
#else
        /* musl: no backtrace(); the signal and fault address logged
         * above plus the CF_LOG traces around the flush path are the
         * diagnostic there. */
#endif
    }
    _exit(128 + sig);
}

static int ip_in_list(const char *ip, char list[][INET6_ADDRSTRLEN + 8], int n)
{
    int i;
    for (i = 0; i < n; i++)
        if (strcmp(ip, list[i]) == 0)
            return 1;
    return 0;
}

/* Is this a usable list name? Only [A-Za-z0-9_-], since it becomes
 * both a filename and an nft identifier. */
static int valid_name(const char *s)
{
    size_t i, n = strlen(s);

    if (n == 0 || n >= MAX_NAME)
        return 0;
    for (i = 0; i < n; i++)
        if (!isalnum((unsigned char)s[i]) && s[i] != '_' && s[i] != '-')
            return 0;
    return 1;
}

/* Does hostname equal or fall under any domain of the given list? */
static int host_in_list(const char *host, const struct list_cfg *l)
{
    int i;

    for (i = 0; i < l->n_domains; i++) {
        size_t dlen = strlen(l->domains[i]);
        size_t hlen = strlen(host);

        if (hlen >= dlen &&
            strcmp(host + hlen - dlen, l->domains[i]) == 0 &&
            (hlen == dlen || host[hlen - dlen - 1] == '.'))
            return 1;
    }
    return 0;
}

/* Strip surrounding whitespace and quotes from a UCI value.
 * Returns the pointer to the first character of the value. */
static char *unquote(char *s)
{
    char *end;

    while (*s == ' ' || *s == '\t')
        s++;
    end = s + strlen(s);
    while (end > s && (end[-1] == '\n' || end[-1] == '\r' ||
                       end[-1] == ' '  || end[-1] == '\t'))
        *--end = '\0';
    if (*s == '\'' || *s == '"') {
        char q = *s++;
        size_t len = strlen(s);
        if (len && s[len - 1] == q)
            s[len - 1] = '\0';
        else
            s--;
    }
    return s;
}

/* (Re)read the UCI config. Returns the number of lists loaded. */
static int load_config(void)
{
    FILE *f = fopen(CONFIG_FILE, "r");
    char line[512];
    struct list_cfg *cur = NULL;
    int n = 0;
    int in_global = 0;

    n_lists = 0;
    check_interval = CHECK_INTERVAL;
    loglevel = LOG_BASIC;
    log_limit = DEFAULT_LOG_LIMIT;
    out_limit = DEFAULT_OUT_LIMIT;
    subnet_filter = 1;

    if (!f) {
        syslog(LOG_ERR, "cannot open config %s: %s", CONFIG_FILE,
               strerror(errno));
        return 0;
    }

    while (fgets(line, sizeof(line), f)) {
        char *p = line;
        char *kw, *key = NULL, *val = "", *s;

        while (*p == ' ' || *p == '\t')
            p++;
        if (p[0] == '\0' || p[0] == '#' || p[0] == '\n')
            continue;

        /* UCI syntax is whitespace-separated: "keyword [key] [value]".
         * Split the line into tokens in place. */
        kw = p;
        for (s = p; *s && *s != ' ' && *s != '\t'; s++)
            ;
        if (!*s)
            continue;
        *s++ = '\0';
        while (*s == ' ' || *s == '\t')
            s++;

        /* section headers: "config list" / "config globals 'globals'"
         * (the OpenWrt convention) or "config global" */
        if (strcmp(kw, "config") == 0) {
            char *sect = s;
            for (s = sect; *s && *s != ' ' && *s != '\t'; s++)
                ;
            /* a quoted section name may follow; it is ignored */
            in_global = (strcmp(sect, "global") == 0 ||
                         strcmp(sect, "globals") == 0);
            if (!in_global && strcmp(sect, "list") != 0)
                cur = NULL;
            continue;
        }

        /* option/list lines: "option name 'foo'"  /
         * "list domain 'foo'"  /
         * "option interval '60'" (in the global section) */
        key = s;
        for (s = key; *s && *s != ' ' && *s != '\t'; s++)
            ;
        if (*s) {
            *s++ = '\0';
            val = unquote(s);
        }

        if (strcmp(kw, "option") == 0) {
            /* The global options have unique names and are accepted in
             * any section: restricting them to "config global(s)"
             * silently dropped the value (and fell back to the default)
             * whenever the section was spelled differently. */
            if (strcmp(key, "loglevel") == 0) {
                int ll = -1;

                if (strcmp(val, "quiet") == 0 || strcmp(val, "0") == 0)
                    ll = LOG_QUIET;
                else if (strcmp(val, "basic") == 0 || strcmp(val, "1") == 0)
                    ll = LOG_BASIC;
                else if (strcmp(val, "full") == 0 || strcmp(val, "2") == 0)
                    ll = LOG_FULL;

                if (ll < 0) {
                    syslog(LOG_WARNING, "invalid loglevel '%s' "
                           "(use quiet, basic or full), using %d",
                           val, loglevel);
                } else {
                    loglevel = ll;
                }
                continue;
            }

            if (strcmp(key, "log_limit") == 0) {
                long ll = strtol(val, NULL, 10);

                if (ll < MIN_LOG_LIMIT || ll > MAX_LOG_LIMIT) {
                    syslog(LOG_WARNING,
                           "log_limit %ld out of range (%d-%d), "
                           "using %d", ll, MIN_LOG_LIMIT, MAX_LOG_LIMIT,
                           log_limit);
                } else {
                    log_limit = (int)ll;
                }
                continue;
            }

            if (strcmp(key, "out_limit") == 0) {
                long ol = strtol(val, NULL, 10);

                if (ol < MIN_OUT_LIMIT || ol > MAX_OUT_LIMIT) {
                    syslog(LOG_WARNING,
                           "out_limit %ld out of range (%d-%d), "
                           "using %ld", ol, MIN_OUT_LIMIT, MAX_OUT_LIMIT,
                           out_limit);
                } else {
                    out_limit = ol;
                }
                continue;
            }

            if (strcmp(key, "subnet_filter") == 0) {
                /* accept 0/1 and the UCI boolean spellings */
                if (strcmp(val, "0") == 0 || strcmp(val, "false") == 0 ||
                    strcmp(val, "no") == 0 || strcmp(val, "off") == 0)
                    subnet_filter = 0;
                else if (strcmp(val, "1") == 0 || strcmp(val, "true") == 0 ||
                         strcmp(val, "yes") == 0 || strcmp(val, "on") == 0)
                    subnet_filter = 1;
                else
                    syslog(LOG_WARNING,
                           "invalid subnet_filter '%s' (use 0/1, true/"
                           "false, yes/no, on/off), using %d",
                           val, subnet_filter);
                continue;
            }

            if (strcmp(key, "interval") == 0) {
                long iv = strtol(val, NULL, 10);

                if (iv < MIN_INTERVAL || iv > MAX_INTERVAL) {
                    syslog(LOG_WARNING,
                           "interval %ld out of range (%d-%d), "
                           "using %d", iv, MIN_INTERVAL, MAX_INTERVAL,
                           check_interval);
                } else {
                    check_interval = (int)iv;
                }
                continue;
            }

            if (strcmp(key, "name") == 0) {
                if (n >= MAX_LISTS) {
                    syslog(LOG_WARNING, "too many lists (max %d), "
                           "ignoring '%s'", MAX_LISTS, val);
                    continue;
                }
                if (!valid_name(val)) {
                    syslog(LOG_ERR, "invalid list name '%s' "
                           "(use [A-Za-z0-9_-], max %d chars)",
                           val, MAX_NAME - 1);
                    continue;
                }
                cur = &lists[n++];
                strncpy(cur->name, val, MAX_NAME - 1);
                cur->name[MAX_NAME - 1] = '\0';
                cur->n_domains = 0;
            }
        } else if (strcmp(kw, "list") == 0) {
            if (cur && strcmp(key, "domain") == 0) {
                if (cur->n_domains >= MAX_DOMAINS) {
                    syslog(LOG_WARNING, "list '%s' has too many "
                           "domains (max %d)", cur->name, MAX_DOMAINS);
                    continue;
                }
                /* an empty entry can never match anything and must
                 * not count toward the list's domain count */
                if (val[0] == '\0') {
                    syslog(LOG_WARNING, "list '%s': ignoring empty "
                           "domain entry", cur->name);
                    continue;
                }
                strncpy(cur->domains[cur->n_domains], val, NI_MAXHOST - 1);
                cur->domains[cur->n_domains][NI_MAXHOST - 1] = '\0';
                cur->n_domains++;
            }
        }
    }
    fclose(f);

    /* Refuse to load lists without any domain: such a list could
     * never match an address, yet it would still get output files
     * and empty nft sets, looking as if it worked. LuCI blocks this
     * on Save & Apply, but the config can also be edited directly
     * via the uci CLI. Drop the list, keep the rest, and log why. */
    {
        int i, k = 0;

        for (i = 0; i < n; i++) {
            if (lists[i].n_domains > 0) {
                lists[k++] = lists[i];
            } else {
                syslog(LOG_WARNING,
                       "list '%s' has no domains, not loading it "
                       "(each list needs at least one domain)",
                       lists[i].name);
            }
        }
        n = k;
    }

    n_lists = n;
    if (n == 0) {
        syslog(LOG_WARNING, "config %s defines no lists", CONFIG_FILE);
    } else {
        int i;
        CF_LOG(LOG_FULL, LOG_INFO, "loaded %d list(s) from %s", n, CONFIG_FILE);
        CF_LOG(LOG_FULL, LOG_INFO,
               "settings: interval %ds, loglevel %d, log_limit %d, "
               "out_limit %ld, subnet_filter %d",
               check_interval, loglevel, log_limit, out_limit, subnet_filter);
        for (i = 0; i < n; i++)
            CF_LOG(LOG_FULL, LOG_INFO, "  list '%s': %d domain(s)",
                   lists[i].name, lists[i].n_domains);
    }
    return n;
}

/* Is this address in a range that is never routable on the public
 * internet (this-network, private, loopback, link-local, CGNAT,
 * multicast, ULA, documentation/test)? Such addresses can never
 * PTR-match a CDN domain, so skip the reverse lookup. */
static int nonroutable_ip(const char *ip)
{
    struct in_addr a4;
    struct in6_addr a6;

    if (inet_pton(AF_INET, ip, &a4) == 1) {
        const unsigned char *b = (const unsigned char *)&a4;

        return b[0] == 0 ||                            /* 0.0.0.0/8 */
               b[0] == 10 ||                           /* 10.0.0.0/8 */
               b[0] == 127 ||                          /* 127.0.0.0/8 */
               (b[0] == 172 && (b[1] & 0xf0) == 16) || /* 172.16.0.0/12 */
               (b[0] == 192 && b[1] == 168) ||         /* 192.168.0.0/16 */
               (b[0] == 169 && b[1] == 254) ||         /* 169.254.0.0/16 */
               (b[0] == 100 && (b[1] & 0xc0) == 64) || /* 100.64.0.0/10 */
               (b[0] & 0xf0) == 224 ||                 /* 224.0.0.0/4 */
               b[0] == 255 ||                          /* 255.255.255.255 */
               (b[0] == 192 && b[1] == 0 &&            /* 192.0.2.0/24 */
                b[2] == 2) ||
               (b[0] == 198 && b[1] == 51 &&           /* 198.51.100.0/24 */
                b[2] == 100) ||
               (b[0] == 203 && b[1] == 0 &&            /* 203.0.113.0/24 */
                b[2] == 113);
    }
    if (inet_pton(AF_INET6, ip, &a6) == 1) {
        const unsigned char *b = a6.s6_addr;
        int i, allzero = 1;

        for (i = 0; i < 15; i++)
            if (b[i] != 0)
                allzero = 0;

        return (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) || /* fe80::/10 */
               (b[0] & 0xfe) == 0xfc ||                     /* fc00::/7 */
               (allzero && b[15] == 1) ||                   /* ::1 */
               allzero ||                                   /* :: */
               (allzero && b[10] == 0xff) ||                /* ::ffff:0:0/96 */
               (b[0] == 0x00 && b[1] == 0x64 &&            /* 64:ff9b::/96 */
                b[2] == 0xff && b[3] == 0x9b);
    }
    return 0;
}

/* Look up the cache entry for ip; resolve and cache the PTR on first
 * sight. Returns the PTR record (empty string if the lookup failed)
 * or NULL if the cache is full. */
static const char *lookup_ptr(const char *ip)
{
    struct cache_entry *e;
    int i;

    for (i = 0; i < n_cache; i++)
        if (strcmp(cache[i].ip, ip) == 0)
            return cache[i].ptr;

    if (n_cache >= MAX_CACHE) {
        syslog(LOG_WARNING, "reverse-lookup cache full (%d), ignoring %s",
               MAX_CACHE, ip);
        return NULL;
    }

    e = &cache[n_cache];
    strncpy(e->ip, ip, sizeof(e->ip) - 1);
    e->ip[sizeof(e->ip) - 1] = '\0';
    e->ptr[0] = '\0';

    {
        struct sockaddr_storage ss;
        socklen_t slen = 0;

        if (strchr(ip, ':')) {
            struct sockaddr_in6 *sa = (struct sockaddr_in6 *)&ss;
            sa->sin6_family = AF_INET6;
            inet_pton(AF_INET6, ip, &sa->sin6_addr);
            slen = sizeof(*sa);
        } else {
            struct sockaddr_in *sa = (struct sockaddr_in *)&ss;
            sa->sin_family = AF_INET;
            inet_pton(AF_INET, ip, &sa->sin_addr);
            slen = sizeof(*sa);
        }

        if (slen &&
            getnameinfo((struct sockaddr *)&ss, slen,
                        e->ptr, sizeof(e->ptr), NULL, 0, NI_NAMEREQD) == 0) {
            dns_failures = 0;
        } else {
            dns_failures++;
            /* rate limit: count the first failure, then every
             * FAIL_LOG_EVERY-th consecutive one; only logged at
             * full log level, so 'loglevel basic' stays quiet */
            if (dns_failures == 1 || dns_failures % FAIL_LOG_EVERY == 0)
                CF_LOG(LOG_FULL, LOG_WARNING,
                       "reverse lookup failed for %s "
                       "(consecutive failure #%d, errno %d)",
                       ip, dns_failures, errno);
        }
    }

    n_cache++;
    return e->ptr;
}

/* Consecutive conntrack-scan failures, for the rate-limited log line
 * and the per-cycle summary. */
static int scan_failures = 0;

/* Scan the conntrack table; collect unique src/dst IPs from TCP and
 * UDP entries (both IPv4 and IPv6) into ips[]. */
static int scan_conntrack(char ips[][INET6_ADDRSTRLEN + 8], int *n_ips)
{
    FILE *f = fopen(CONNTRACK_FILE, "r");
    char line[1024];

    if (!f) {
        syslog(LOG_ERR, "cannot open %s: %s", CONNTRACK_FILE, strerror(errno));
        return -1;
    }

    while (fgets(line, sizeof(line), f)) {
        char tmp[1024], *saveptr, *tok;
        int proto = -1;      /* IP protocol number, positional field */
        char addrs[4][INET6_ADDRSTRLEN + 8]; /* src/dst address values */
        int n_addrs = 0;
        int field = 0;       /* positional field index               */

        strncpy(tmp, line, sizeof(tmp) - 1);
        tmp[sizeof(tmp) - 1] = '\0';

        for (tok = strtok_r(tmp, " \t\n", &saveptr); tok;
             tok = strtok_r(NULL, " \t\n", &saveptr), field++) {
            char *eq = strchr(tok, '=');

            /* The L4 protocol is a positional column, not a key=value
             * pair: "<l3proto> <l3num> <l4name> <l4num> <timeout>
             * <state> src=... dst=...". Field 3 is the protocol
             * number; accept it when it is 6 (TCP) or 17 (UDP). */
            if (!eq && (field == 3)) {
                int p = atoi(tok);
                if (p == 6 || p == 17)
                    proto = p;
                continue;
            }

            if (!eq)
                continue;
            *eq = '\0';

            /* IPv4 and IPv6 entries both use src=/dst=; the family is
             * determined later from the address content. */
            if ((strcmp(tok, "src") == 0 || strcmp(tok, "dst") == 0 ||
                 strcmp(tok, "src6") == 0 || strcmp(tok, "dst6") == 0) &&
                n_addrs < 4) {
                strncpy(addrs[n_addrs++], eq + 1, INET6_ADDRSTRLEN + 8 - 1);
                addrs[n_addrs - 1][INET6_ADDRSTRLEN + 8 - 1] = '\0';
            }
        }

        if (proto != 6 && proto != 17)
            continue;

        {
            int a;
            for (a = 0; a < n_addrs; a++) {
                int ok;

                if (strchr(addrs[a], ':'))
                    ok = inet_pton(AF_INET6, addrs[a],
                                   &(struct in6_addr){0}) == 1;
                else
                    ok = inet_pton(AF_INET, addrs[a],
                                   &(struct in_addr){0}) == 1;

                if (ok && !ip_in_list(addrs[a], ips, *n_ips) &&
                    *n_ips < MAX_IPS) {
                    strncpy(ips[*n_ips], addrs[a], INET6_ADDRSTRLEN + 8 - 1);
                    ips[*n_ips][INET6_ADDRSTRLEN + 8 - 1] = '\0';
                    (*n_ips)++;
                }
            }
        }
    }

    fclose(f);
    return 0;
}

/* Build "/etc/luci-uploads/<name>_ipv4.txt" or "..._ipv6.txt". */
static void out_path(char *buf, size_t len, const char *name, int v6)
{
    snprintf(buf, len, "%s/%s_%s.txt", OUT_DIR, name,
             v6 ? "ipv6" : "ipv4");
}

/* Make sure the output directory exists (mkdir -p semantics). It may
 * be missing on a fresh boot before LuCI has created it; fopen() then
 * fails with ENOENT. Returns 0 on success. */
static int ensure_out_dir(void)
{
    if (mkdir(OUT_DIR, 0755) == 0 || errno == EEXIST)
        return 0;
    syslog(LOG_ERR, "cannot create %s: %s", OUT_DIR, strerror(errno));
    return -1;
}

/* Create the per-family output files for every configured list if
 * they do not exist yet, so both <name>_ipv4.txt and <name>_ipv6.txt
 * are always present. Existing files are left untouched. */
static void ensure_out_files(void)
{
    char path[512];
    int i, v6;

    for (i = 0; i < n_lists; i++) {
        for (v6 = 0; v6 < 2; v6++) {
            FILE *f;

            out_path(path, sizeof(path), lists[i].name, v6);
            f = fopen(path, "a");
            if (!f)
                syslog(LOG_ERR, "cannot create %s: %s", path,
                       strerror(errno));
            else
                fclose(f);
        }
    }
}

/* Append a single entry to its list's per-family output file. With
 * subnet_filter enabled, `ip` is annotated with its /24 (IPv4) or
 * /64 (IPv6) subnet prefix first; `log` controls whether the detailed
 * syslog
 * line is emitted (the caller rate-limits it so a startup burst
 * cannot flood syslog). Returns 1 if the entry was written, 0 on
 * failure. */
static int append_ip(const char *name, const char *ip, const char *ptr,
                     int log)
{
    char path[512];
    char entry[INET6_ADDRSTRLEN + 8]; /* room for the /24 or /64 suffix */
    const char *w = ip;
    int v6 = strchr(ip, ':') != NULL;
    FILE *f;

    if (subnet_filter && to_subnet(ip, entry, sizeof(entry)) == 0)
        w = entry;

    out_path(path, sizeof(path), name, v6);
    f = fopen(path, "a");
    if (!f) {
        syslog(LOG_ERR, "cannot open %s: %s", path, strerror(errno));
        return 0;
    }
    fprintf(f, "%s\n", w);
    fclose(f);
    if (log) {
        if (w == entry)
            /* per-subnet detail only at full level: with the subnet
             * filter on (the default) this is the common case and
             * would otherwise log one line per blocked subnet at
             * basic level */
            CF_LOG(LOG_FULL, LOG_INFO,
                   "blocked subnet %s (from %s, %s) for list '%s' -> %s",
                   entry, ip, ptr, name, path);
        else
            CF_LOG(LOG_BASIC, LOG_INFO, "blocked %s (%s) for list '%s' -> %s",
                   ip, ptr, name, path);
    }
    return 1;
}

/* Rotate an output file: drop its first `n_drop` lines. Used when a
 * file exceeds MAX_OUT_BYTES, so the same number of oldest entries as
 * were appended this cycle are removed and the file stays near the
 * limit. Returns 0 on success. */
static int rotate_out_file(const char *path, int n_drop)
{
    char tmp[520];
    FILE *in, *out;
    char line[256];
    int dropped = 0;

    snprintf(tmp, sizeof(tmp), "%s.tmp", path);
    in = fopen(path, "r");
    if (!in) {
        syslog(LOG_ERR, "cannot rotate %s: %s", path, strerror(errno));
        return -1;
    }
    out = fopen(tmp, "w");
    if (!out) {
        syslog(LOG_ERR, "cannot rotate %s: %s", tmp, strerror(errno));
        fclose(in);
        return -1;
    }
    while (fgets(line, sizeof(line), in)) {
        if (dropped < n_drop) {
            dropped++;
            continue;
        }
        if (fputs(line, out) == EOF) {
            syslog(LOG_ERR, "cannot rotate %s: %s", tmp, strerror(errno));
            fclose(in);
            fclose(out);
            remove(tmp);
            return -1;
        }
    }
    fclose(in);
    if (fclose(out) == EOF) {
        syslog(LOG_ERR, "cannot rotate %s: %s", tmp, strerror(errno));
        remove(tmp);
        return -1;
    }
    if (rename(tmp, path) != 0) {
        syslog(LOG_ERR, "cannot rotate %s: %s", path, strerror(errno));
        remove(tmp);
        return -1;
    }
    CF_LOG(LOG_BASIC, LOG_INFO,
           "rotated %s: dropped %d oldest entr%s (limit %ld bytes)",
           path, dropped, dropped == 1 ? "y" : "ies", out_limit);
    return 0;
}

/* Canonicalize one set element: an address carrying a /24 or /64
 * suffix gets its host bits zeroed, so two spellings of the same
 * block (192.178.24.99/24 and 192.178.24.142/24) become one
 * identical element (192.178.24.0/24) that dedupe can catch. Bare
 * addresses are passed through unchanged. Returns 0 on success,
 * -1 if the element cannot be parsed (caller keeps the original). */
static int canon_entry(const char *in, char *out, size_t outlen)
{
    const char *slash = strchr(in, '/');
    char addr[INET6_ADDRSTRLEN];
    char txt[INET6_ADDRSTRLEN];
    size_t alen;

    if (!slash) {
        if ((size_t)snprintf(out, outlen, "%s", in) >= outlen)
            return -1;
        return 0;
    }

    alen = (size_t)(slash - in);
    if (alen == 0 || alen >= sizeof(addr))
        return -1;
    memcpy(addr, in, alen);
    addr[alen] = '\0';

    if (strcmp(slash + 1, "24") == 0) {
        struct in_addr a4;

        if (inet_pton(AF_INET, addr, &a4) != 1)
            return -1;
        ((unsigned char *)&a4)[3] = 0;
        if (!inet_ntop(AF_INET, &a4, txt, sizeof(txt)))
            return -1;
        if ((size_t)snprintf(out, outlen, "%s/24", txt) >= outlen)
            return -1;
        return 0;
    }
    if (strcmp(slash + 1, "64") == 0) {
        struct in6_addr a6;
        int i;

        if (inet_pton(AF_INET6, addr, &a6) != 1)
            return -1;
        for (i = 8; i < 16; i++)
            a6.s6_addr[i] = 0;
        if (!inet_ntop(AF_INET6, &a6, txt, sizeof(txt)))
            return -1;
        if ((size_t)snprintf(out, outlen, "%s/64", txt) >= outlen)
            return -1;
        return 0;
    }
    return -1;
}

/* Does bare address ip lie inside cidr (a canonical /24 or /64
 * element, same family)? nft's interval sets reject a single
 * address that falls inside an element's range with "conflicting
 * intervals", so such addresses must be dropped before the script
 * is built. */
static int addr_in_cidr(const char *ip, const char *cidr)
{
    char net[INET6_ADDRSTRLEN];
    const char *slash = strchr(cidr, '/');
    size_t alen;

    if (!slash)
        return 0;
    alen = (size_t)(slash - cidr);
    if (alen == 0 || alen >= sizeof(net))
        return 0;
    memcpy(net, cidr, alen);
    net[alen] = '\0';

    if ((strchr(ip, ':') != NULL) != (strchr(cidr, ':') != NULL))
        return 0;

    if (strchr(ip, ':')) {
        struct in6_addr a, n;

        if (inet_pton(AF_INET6, ip, &a) != 1 ||
            inet_pton(AF_INET6, net, &n) != 1)
            return 0;
        return memcmp(a.s6_addr, n.s6_addr, 8) == 0;
    } else {
        struct in_addr a, n;

        if (inet_pton(AF_INET, ip, &a) != 1 ||
            inet_pton(AF_INET, net, &n) != 1)
            return 0;
        return (ntohl(a.s_addr) & 0xFFFFFF00u) ==
               (ntohl(n.s_addr) & 0xFFFFFF00u);
    }
}

/* Rewrite a freshly-read element list into a shape nft's interval
 * sets accept: canonicalize CIDR elements (host bits zeroed), drop
 * duplicates, and drop bare addresses that lie inside one of the
 * CIDR elements (files written before subnet_filter was enabled
 * still contain such single IPs). Returns the new element count. */
static int sanitize_ips(char ips[][INET6_ADDRSTRLEN + 8], int *n)
{
    int i, j, out_n = 0;
    char tmp[INET6_ADDRSTRLEN + 8];

    /* pass 1: canonicalize + dedupe */
    for (i = 0; i < *n; i++) {
        int dup = 0;

        if (canon_entry(ips[i], tmp, sizeof(tmp)) != 0)
            snprintf(tmp, sizeof(tmp), "%s", ips[i]);
        for (j = 0; j < out_n; j++)
            if (strcmp(tmp, ips[j]) == 0) {
                dup = 1;
                break;
            }
        if (dup)
            continue;
        strncpy(ips[out_n++], tmp, INET6_ADDRSTRLEN + 8 - 1);
        ips[out_n - 1][INET6_ADDRSTRLEN + 8 - 1] = '\0';
    }

    /* pass 2: drop bare addresses covered by a CIDR element */
    for (i = j = 0; i < out_n; i++) {
        if (strchr(ips[i], '/') == NULL) {
            int covered = 0;

            for (j = 0; j < out_n; j++)
                if (strchr(ips[j], '/') != NULL &&
                    addr_in_cidr(ips[i], ips[j])) {
                    covered = 1;
                    break;
                }
            if (covered)
                continue;
        }
        if (j != i)
            memmove(ips[j], ips[i], INET6_ADDRSTRLEN + 8);
        j++;
    }

    *n = j;
    return *n;
}

/* Read a per-family output file into ips[]; returns the number of
 * unique IPs read (0 if the file does not exist yet). Duplicates are
 * skipped: the persistent output files can accumulate the same subnet
 * across restarts (the in-memory dedupe resets, and rotation only drops
 * as many lines as were appended), and nft interval sets reject
 * repeated intervals with "conflicting intervals", failing the whole
 * transaction. */
static int read_ip_file(const char *path, char ips[][INET6_ADDRSTRLEN + 8],
                        int max)
{
    FILE *f = fopen(path, "r");
    char line[256];
    int n = 0;

    if (!f)
        return 0;

    while (n < max && fgets(line, sizeof(line), f)) {
        char *nl = strchr(line, '\n');

        if (nl)
            *nl = '\0';
        if (line[0] == '\0')
            continue;
        if (ip_in_list(line, ips, n))
            continue;
        strncpy(ips[n++], line, INET6_ADDRSTRLEN + 8 - 1);
        ips[n - 1][INET6_ADDRSTRLEN + 8 - 1] = '\0';
    }
    fclose(f);
    return n;
}

/* Append "add element <table> <set> { ... }" for one family, with no
 * trailing comma after the last element (nft rejects "a, b, }"). */
static void add_elements(char *script, size_t cap, size_t *off,
                         const char *set, char ips[][INET6_ADDRSTRLEN + 8],
                         int n)
{
    int i;

    if (n <= 0 || *off >= cap - 128)
        return;

    *off += (size_t)snprintf(script + *off, cap - *off,
                             "add element %s %s { %s", NFT_TABLE, set, ips[0]);
    for (i = 1; i < n && *off < cap - 64; i++)
        *off += (size_t)snprintf(script + *off, cap - *off, ", %s", ips[i]);
    *off += (size_t)snprintf(script + *off, cap - *off, "}\n");
}

/* Update every list's nft sets in ONE atomic transaction: ensure the
 * sets exist, flush them, and re-add all elements from the per-list
 * output files. nft -f applies the whole script as a single
 * transaction, so the sets are never observed empty. */

/* setname always holds "<name>_v4" or "<name>_v6"; MAX_NAME (31 chars
 * + NUL) plus the longest suffix ("_v6" + NUL) is 35 <= 64. This
 * compile-time proof also quiets GCC's -Wformat-truncation, which
 * cannot correlate load_config()'s runtime name-length validation
 * with the snprintf calls here once this function is inlined. */
#define SETNAME_SIZE 64
_Static_assert(MAX_NAME - 1 + 4 <= SETNAME_SIZE,
               "list name plus _v4/_v6 suffix must fit setname");

/* Format "<name>_v4" or "<name>_v6" into setname; returns 0 on
 * success, -1 (with a log line) if truncation somehow occurred. */
static int setname_fmt(char *setname, size_t len, const char *name, int v6)
{
    int n = snprintf(setname, len, "%s_%s", name, v6 ? "v6" : "v4");

    if (n < 0 || (size_t)n >= len) {
        syslog(LOG_WARNING, "set name for list '%s' truncated", name);
        return -1;
    }
    return 0;
}

static int update_nft_sets(void)
{
    static char v4[MAX_IPS][INET6_ADDRSTRLEN + 8];
    static char v6[MAX_IPS][INET6_ADDRSTRLEN + 8];
    static char script[65536];
    size_t off = 0;
    char setname[SETNAME_SIZE], path[512];
    int i, n_v4, n_v6;
    FILE *p;
    int rc;

    /* ensure each list's sets exist (self-heals after fw4 restarts),
     * then flush them */
    for (i = 0; i < n_lists && off < sizeof(script) - 512; i++) {
        setname_fmt(setname, sizeof(setname), lists[i].name, 0);
        off += (size_t)snprintf(script + off, sizeof(script) - off,
            "add set %s %s { type ipv4_addr; flags interval, timeout;"
            " timeout 24h; }\n"
            "flush set %s %s\n",
            NFT_TABLE, setname, NFT_TABLE, setname);

        setname_fmt(setname, sizeof(setname), lists[i].name, 1);
        off += (size_t)snprintf(script + off, sizeof(script) - off,
            "add set %s %s { type ipv6_addr; flags interval, timeout;"
            " timeout 24h; }\n"
            "flush set %s %s\n",
            NFT_TABLE, setname, NFT_TABLE, setname);
    }

    /* re-populate each list's sets from its output files */
    for (i = 0; i < n_lists && off < sizeof(script) - 512; i++) {
        int before;

        setname_fmt(setname, sizeof(setname), lists[i].name, 0);
        out_path(path, sizeof(path), lists[i].name, 0);
        n_v4 = read_ip_file(path, v4, MAX_IPS);
        before = n_v4;
        n_v4 = sanitize_ips(v4, &n_v4);
        if (n_v4 != before)
            CF_LOG(LOG_FULL, LOG_INFO,
                   "list '%s' v4: aggregated %d element(s) from the "
                   "output file down to %d (canonicalized/deduped "
                   "blocks, bare IPs covered by them dropped)",
                   lists[i].name, before, n_v4);
        add_elements(script, sizeof(script), &off, setname, v4, n_v4);

        setname_fmt(setname, sizeof(setname), lists[i].name, 1);
        out_path(path, sizeof(path), lists[i].name, 1);
        n_v6 = read_ip_file(path, v6, MAX_IPS);
        before = n_v6;
        n_v6 = sanitize_ips(v6, &n_v6);
        if (n_v6 != before)
            CF_LOG(LOG_FULL, LOG_INFO,
                   "list '%s' v6: aggregated %d element(s) from the "
                   "output file down to %d (canonicalized/deduped "
                   "blocks, bare IPs covered by them dropped)",
                   lists[i].name, before, n_v6);
        add_elements(script, sizeof(script), &off, setname, v6, n_v6);
    }

    CF_LOG(LOG_FULL, LOG_INFO, "updating nft sets for %d list(s) atomically", n_lists);

    p = popen("nft -f -", "w");
    if (!p) {
        syslog(LOG_ERR, "failed to run nft: %s", strerror(errno));
        return -1;
    }

    fputs(script, p);
    rc = pclose(p);

    if (rc == -1) {
        syslog(LOG_ERR, "nft failed: %s", strerror(errno));
        return -1;
    }
    if (WIFEXITED(rc) && WEXITSTATUS(rc) != 0) {
        syslog(LOG_ERR, "nft transaction failed with status %d; "
               "sets left unchanged", WEXITSTATUS(rc));
        return -1;
    }
    if (!WIFEXITED(rc)) {
        /* nft was killed by a signal: the transaction did not
         * complete, so never report success and let the caller skip
         * the conntrack flush. */
        syslog(LOG_ERR, "nft terminated abnormally (rc %d); "
               "sets left unchanged", rc);
        return -1;
    }
    return 0;
}

/* Delete the conntrack entries whose source or destination is one of
 * the newly-added IPs (raw addresses collected by scan_conntrack for
 * this cycle), for both families and in both directions, by shelling
 * out to the conntrack-tools binary:
 *
 *     conntrack -D -s <ip>   and   conntrack -D -d <ip>
 *
 * per IP. This replaces the libnetfilter_conntrack implementation, which
 * kept producing netlink-protocol bugs (wrong DUMP argument, undrained
 * NLM_F_ACK replies, NULL-ct callback, pointer-stride mistakes). The
 * shell approach is trivially correct and the cost - one process spawn
 * per IP per direction, bounded by MAX_IPS - is fine for a daemon that
 * runs every 60s. Called only after the nft set update succeeded, so
 * blocked IPs do not keep riding their already-accepted flows. Returns
 * the number of delete commands that ran, or -1 if conntrack could not
 * be run at all (logged as a warning; the daemon keeps running). */
static int flush_conntrack_for_ips(const char *const *ips, int n_ips)
{
    static char cmd[256];
    FILE *p;
    int i, ran = 0;

    if (n_ips <= 0)
        return 0;

    for (i = 0; i < n_ips; i++) {
        for (int dir = 0; dir < 2; dir++) {
            snprintf(cmd, sizeof(cmd), "conntrack -D -%c '%s' >/dev/null 2>&1",
                     dir ? 'd' : 's', ips[i]);
            p = popen(cmd, "r");
            if (!p) {
                syslog(LOG_WARNING, "conntrack flush: cannot run conntrack: %s",
                       strerror(errno));
                return ran > 0 ? ran : -1;
            }
            pclose(p);
            ran++;
        }
    }

    CF_LOG(LOG_FULL, LOG_INFO,
           "ran %d conntrack delete command(s) for %d newly-added IP(s)",
           ran, n_ips);
    return ran;
}

int main(int argc, char *argv[])
{
    /* static so the daemon doesn't stack-allocate several MB */
    static char ips[MAX_IPS][INET6_ADDRSTRLEN + 8];  /* unique conntrack IPs */
    static char written[MAX_LISTS][MAX_IPS][INET6_ADDRSTRLEN + 8]; /* per list */
    static int  n_written[MAX_LISTS];
    int s, c;

    while ((c = getopt(argc, argv, "fvh")) != -1) {
        switch (c) {
        case 'f':
            /* always foreground; procd supervises the process */
            break;
        case 'v':
            /* kept for compatibility; the config's loglevel option
             * now governs routine output */
            loglevel = LOG_FULL;
            break;
        case 'h':
            printf("usage: %s [-f] [-v]\n"
                   "  -f  stay in the foreground (default)\n"
                   "  -v  verbose: log per-cycle details to syslog\n"
                   "  -h  this help\n", argv[0]);
            return 0;
        default:
            fprintf(stderr, "try '%s -h'\n", argv[0]);
            return 2;
        }
    }

    openlog("cfmon", LOG_PID | LOG_NDELAY, LOG_DAEMON);
    syslog(LOG_INFO, "cfmon starting (pid %d)", (int)getpid());
    syslog(LOG_INFO, "config: %s, output: %s/<list>_{ipv4,ipv6}.txt "
           "(interval and loglevel from config)",
           CONFIG_FILE, OUT_DIR);

    signal(SIGTERM, on_signal);
    signal(SIGINT,  on_signal);
    signal(SIGHUP,  on_signal);
    {
        /* keep the default action (terminate) but log first */
        struct sigaction sa;

        memset(&sa, 0, sizeof(sa));
        sa.sa_sigaction = on_crash;
        sa.sa_flags = SA_SIGINFO | SA_RESTART;
        sigaction(SIGSEGV, &sa, NULL);
        sigaction(SIGBUS,  &sa, NULL);
        sigaction(SIGILL,  &sa, NULL);
    }

    while (running) {
        int n_ips = 0, i, l;
        int n_appended = 0, n_new_ips = 0;

        /* re-read the config every cycle, and immediately after a
         * SIGHUP (procd reload trigger from LuCI "Save & Apply") */
        if (reload_requested) {
            reload_requested = 0;
            CF_LOG(LOG_BASIC, LOG_INFO, "reload requested, re-reading config");
        }

        if (load_config() == 0) {
            for (s = 0; s < check_interval && running; s++)
                sleep(1);
            continue;
        }

        /* output directory and per-list files must exist before the
         * first append; retry every cycle in case of a later failure */
        if (ensure_out_dir() == 0)
            ensure_out_files();

        if (scan_conntrack(ips, &n_ips) == 0) {
            scan_failures = 0;
            /* raw IPs newly added to the nft sets this cycle; their
             * conntrack entries are flushed after the update */
            static char new_ips[MAX_IPS][INET6_ADDRSTRLEN + 8];
            static const char *new_ip_ptrs[MAX_IPS];
            static int  new_ip_seen[MAX_IPS];
            int n_logged = 0;
            int n_rotated[MAX_LISTS][2]; /* entries appended per list
                                          * and family, this cycle */
            long fsize;
            FILE *fs;
            char rpath[512];
            int li, fam;

            memset(n_rotated, 0, sizeof(n_rotated));
            memset(new_ip_seen, 0, sizeof(new_ip_seen));

            for (i = 0; i < n_ips; i++) {
                const char *ptr;
                char entry[INET6_ADDRSTRLEN + 8];
                const char *w = ips[i];

                /* skip private/loopback/link-local/ULA addresses:
                 * they can never match a public CDN domain */
                if (nonroutable_ip(ips[i]))
                    continue;

                /* with the subnet filter on, the file (and the nft
                 * sets) hold subnets; dedupe on what gets written */
                if (subnet_filter &&
                    to_subnet(ips[i], entry, sizeof(entry)) == 0)
                    w = entry;

                ptr = lookup_ptr(ips[i]);

                if (!ptr || ptr[0] == '\0')
                    continue;

                /* an IP may match several lists */
                for (l = 0; l < n_lists; l++) {
                    if (!host_in_list(ptr, &lists[l]))
                        continue;
                    if (n_written[l] >= MAX_IPS)
                        continue;
                    if (ip_in_list(w, written[l], n_written[l]))
                        continue;

                    /* remember this IP as newly added to the nft sets,
                     * so its conntrack entries (src and dst side) can
                     * be flushed once the set update succeeds */
                    if (n_new_ips < MAX_IPS && !new_ip_seen[n_new_ips]) {
                        strncpy(new_ips[n_new_ips], ips[i],
                                INET6_ADDRSTRLEN + 8 - 1);
                        new_ips[n_new_ips][INET6_ADDRSTRLEN + 8 - 1] = '\0';
                        new_ip_seen[n_new_ips] = 1;
                        new_ip_ptrs[n_new_ips] = new_ips[n_new_ips];
                        n_new_ips++;
                    }

                    if (append_ip(lists[l].name, ips[i], ptr,
                                  n_logged < log_limit)) {
                        fam = strchr(ips[i], ':') != NULL;
                        n_rotated[l][fam]++;
                    }
                    if (n_logged < log_limit)
                        n_logged++;
                    strncpy(written[l][n_written[l]++], w,
                            INET6_ADDRSTRLEN + 8 - 1);
                    n_appended++;
                }
            }

            if (n_appended > n_logged)
                CF_LOG(LOG_BASIC, LOG_INFO,
                       "%d further connection(s) identified but not "
                       "logged (limit %d per cycle)",
                       n_appended - n_logged, log_limit);

            /* rotate files that grew past the limit: drop as many of
             * the oldest entries as were appended this cycle */
            for (li = 0; li < n_lists; li++) {
                for (fam = 0; fam < 2; fam++) {
                    if (n_rotated[li][fam] <= 0)
                        continue;
                    out_path(rpath, sizeof(rpath), lists[li].name, fam);
                    fs = fopen(rpath, "r");
                    if (!fs)
                        continue;
                    fseek(fs, 0, SEEK_END);
                    fsize = ftell(fs);
                    fclose(fs);
                    if (fsize > out_limit) {
                        if (rotate_out_file(rpath, n_rotated[li][fam]) == 0)
                            n_rotated[li][fam] = 0;
                    }
                }
            }

            CF_LOG(LOG_FULL, LOG_INFO, "cycle: about to run nft update (%d appended, %d new IP(s))",
                   n_appended, n_new_ips);
            if (n_appended > 0 && update_nft_sets() == 0) {
                CF_LOG(LOG_FULL, LOG_INFO, "nft update ok, flushing conntrack");
                flush_conntrack_for_ips(new_ip_ptrs, n_new_ips);
                CF_LOG(LOG_FULL, LOG_INFO, "conntrack flush done");
            }
        } else {
            /* rate-limit the failure log like the DNS failures */
            scan_failures++;
            if (scan_failures == 1 || scan_failures % 10 == 0)
                syslog(LOG_WARNING, "conntrack scan failed (%d consecutive; "
                       "is the nf_conntrack module loaded?)", scan_failures);
        }

        /* basic level: one line per cycle proving the daemon runs,
         * outside the scan-success branch so a failing scan is still
         * visible as cycling */
        if (scan_failures)
            CF_LOG(LOG_BASIC, LOG_INFO,
                   "cycle: scan failed (%d consecutive), nothing done",
                   scan_failures);
        else
            CF_LOG(LOG_BASIC, LOG_INFO,
                   "cycle: %d unique IP(s) in conntrack, "
                   "%d new identified connection(s)",
                   n_ips, n_appended);

        for (s = 0; s < check_interval && running; s++)
            sleep(1);
    }

    syslog(LOG_INFO, "cfmon stopping (cache %d entries)", n_cache);
    closelog();
    return 0;
}
