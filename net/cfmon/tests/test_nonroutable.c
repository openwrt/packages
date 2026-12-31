/* Unit tests for nonroutable_ip() from ../cfmon.c.
 *
 * cfmon.c is compiled into this test with -Dmain=cfmon_main, so the
 * real function is exercised, not a copy. main() is renamed; the test
 * provides its own.
 *
 * Build and run:  make -C tests
 */
#include <stdio.h>
#include <string.h>

/* Rename the daemon's main() so we can link cfmon.c and call its
 * statics via an include (see below). */
#define main cfmon_main
#include "../cfmon.c"
#undef main

static int failures;

static void check(const char *ip, int want)
{
    int got = nonroutable_ip(ip);

    if (got != want) {
        failures++;
        printf("FAIL: %s: nonroutable_ip() = %d, expected %d\n",
               ip, got, want);
    }
}

int main(void)
{
    /* --- IPv4: ranges that must be skipped --- */
    check("0.0.0.0", 1);            /* 0.0.0.0/8 */
    check("0.255.255.255", 1);
    check("10.0.0.1", 1);           /* 10.0.0.0/8 */
    check("10.255.255.255", 1);
    check("127.0.0.1", 1);          /* 127.0.0.0/8 */
    check("127.255.255.255", 1);
    check("169.254.1.1", 1);        /* 169.254.0.0/16 */
    check("169.254.255.254", 1);
    check("172.16.0.1", 1);         /* 172.16.0.0/12 */
    check("172.31.255.255", 1);
    check("192.168.0.1", 1);        /* 192.168.0.0/16 */
    check("192.168.255.255", 1);
    check("100.64.0.1", 1);         /* 100.64.0.0/10 (CGNAT) */
    check("100.127.255.255", 1);
    check("224.0.0.1", 1);          /* 224.0.0.0/4 multicast */
    check("239.255.255.255", 1);
    check("240.0.0.1", 1);          /* 240.0.0.0/4 reserved */
    check("255.255.255.255", 1);    /* broadcast */
    check("192.0.2.1", 1);          /* 192.0.2.0/24 TEST-NET-1 */
    check("192.0.2.255", 1);
    check("198.51.100.1", 1);       /* 198.51.100.0/24 TEST-NET-2 */
    check("198.51.100.255", 1);
    check("203.0.113.1", 1);        /* 203.0.113.0/24 TEST-NET-3 */
    check("203.0.113.255", 1);

    /* --- IPv4: boundaries just outside each range --- */
    check("1.0.0.1", 0);            /* after 0.0.0.0/8 */
    check("9.255.255.255", 0);      /* before 10.0.0.0/8 */
    check("11.0.0.1", 0);           /* after 10.0.0.0/8 */
    check("126.255.255.255", 0);    /* before 127.0.0.0/8 */
    check("128.0.0.1", 0);          /* after 127.0.0.0/8 */
    check("169.253.255.255", 0);    /* before 169.254.0.0/16 */
    check("169.255.0.1", 0);        /* after 169.254.0.0/16 */
    check("172.15.255.255", 0);     /* before 172.16.0.0/12 */
    check("172.32.0.1", 0);         /* after 172.16.0.0/12 */
    check("192.167.255.255", 0);    /* before 192.168.0.0/16 */
    check("192.169.0.1", 0);        /* after 192.168.0.0/16 */
    check("100.63.255.255", 0);     /* before 100.64.0.0/10 */
    check("100.128.0.1", 0);        /* after 100.64.0.0/10 */
    check("223.255.255.255", 0);    /* before 224.0.0.0/4 */
    check("192.0.3.1", 0);          /* after 192.0.2.0/24 */
    check("192.0.1.255", 0);        /* before 192.0.2.0/24 */
    check("198.51.101.1", 0);       /* after 198.51.100.0/24 */
    check("198.51.99.255", 0);      /* before 198.51.100.0/24 */
    check("203.0.112.255", 0);      /* before 203.0.113.0/24 */
    check("203.0.114.1", 0);        /* after 203.0.113.0/24 */

    /* --- IPv4: public addresses that must NOT match --- */
    check("8.8.8.8", 0);
    check("1.1.1.1", 0);
    check("13.249.160.15", 0);      /* a Cloudflare/Cloudfront edge */
    check("104.16.0.1", 0);
    check("151.101.1.140", 0);
    check("198.18.0.1", 0);         /* benchmarking range: NOT skipped */
    check("198.51.99.1", 0);        /* 198.51.x outside TEST-NET-2 */
    check("203.0.112.1", 0);        /* 203.0.x outside TEST-NET-3 */

    /* --- IPv6: ranges that must be skipped --- */
    check("::", 1);                 /* unspecified */
    check("::1", 1);                /* loopback */
    check("fe80::1", 1);            /* fe80::/10 link-local */
    check("fbff::1", 1);            /* fe80::/10 upper bound */
    check("fc00::1", 1);            /* fc00::/7 ULA */
    check("fdff:ffff:ffff:ffff:ffff:ffff:ffff:ffff", 1); /* ULA upper */
    check("::ffff:1.2.3.4", 1);     /* ::ffff:0:0/96 IPv4-mapped */
    check("::ffff:255.255.255.255", 1);
    check("64:ff9b::1", 1);         /* 64:ff9b::/96 translation */
    check("64:ff9b:1::1", 1);

    /* --- IPv6: boundaries just outside each range --- */
    check("::2", 0);                /* after ::1 */
    check("fe7f:ffff:ffff:ffff:ffff:ffff:ffff:ffff", 0); /* before fe80::/10 */
    check("fbff:ffff:ffff:ffff:ffff:ffff:ffff:ffff", 1); /* inside fc00::/7 */
    check("fa00::1", 0);            /* before fc00::/7 */
    check("ff00::1", 0);            /* multicast v6: NOT skipped */
    check("64:ff9a::1", 0);         /* before 64:ff9b::/96 */
    check("64:ff9c::1", 0);         /* after 64:ff9b::/96 */
    check("2001:4860:4860::8888", 0); /* Google DNS */
    check("2606:4700::1111", 0);    /* Cloudflare DNS */
    check("2a03:2880::1", 0);

    if (failures) {
        printf("%d test(s) FAILED\n", failures);
        return 1;
    }
    printf("all tests passed\n");
    return 0;
}
