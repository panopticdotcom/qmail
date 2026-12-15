/* dns.c must not read a record's data past the end of the answer.
 *
 * Each record in a DNS answer states the length of its data.  dns.c
 * checked that a record's fixed header fits in the answer, but not
 * that the stated data does: for an address record it then read four
 * bytes of address even when the answer ended right after the header,
 * taking them from whatever followed the answer in memory.  A DNS
 * server controlled by anyone qmail sends mail to can send such an
 * answer.
 *
 * This test replaces the resolver.  After each answer it writes the
 * bytes of 192.0.2.99 into the rest of the buffer, so a record read
 * past the end turns into that address.
 */
/* link: dns.o ipalloc.o ip.o fs.a */
#include <stdio.h>
#include <string.h>
#include <netdb.h>
#include <sys/types.h>
#include <netinet/in.h>
#include <arpa/nameser.h>
#include <resolv.h>
#include "stralloc.h"
#include "ipalloc.h"
#include "dns.h"

static int failures = 0;

static void check(int ok, const char *what)
{
  printf("  %s: %s\n", ok ? "ok" : "WRONG", what);
  if (!ok) ++failures;
}

static int putname(unsigned char *p, const char *name)
{
  int n = 0;
  while (*name) {
    const char *dot = strchr(name, '.');
    int len = dot ? dot - name : (int) strlen(name);
    p[n++] = len;
    memcpy(p + n, name, len);
    n += len;
    name += len;
    if (*name == '.') ++name;
  }
  p[n++] = 0;
  return n;
}

/* An A record for the question's name: header, then 'have' of the 4
 * address bytes it claims. */
static int arecord(unsigned char *p, const unsigned char *addr, int have)
{
  int n = 0;
  p[n++] = 0xc0; p[n++] = 12;
  p[n++] = 0; p[n++] = T_A; p[n++] = 0; p[n++] = C_IN;
  p[n++] = 0; p[n++] = 0; p[n++] = 0x0e; p[n++] = 0x10;
  p[n++] = 0; p[n++] = 4;
  memcpy(p + n, addr, have);
  return n + have;
}

/* Our definition takes the place of the C library's. */
int res_query(const char *dname, int class, int type,
              unsigned char *answer, int anslen)
{
  static const unsigned char a1[4] = {192,0,2,1}, a2[4] = {192,0,2,2};
  static const unsigned char trap[4] = {192,0,2,99};
  unsigned char *p = answer;
  int n, i;

  (void) class;
  if (anslen < 512) { h_errno = NO_RECOVERY; return -1; }
  memset(answer, 0, 512);
  answer[2] = 0x81; answer[3] = 0x80;
  answer[5] = 1;
  n = 12;
  n += putname(p + n, dname);
  p[n++] = 0; p[n++] = type; p[n++] = 0; p[n++] = C_IN;
  if (type != T_A) return n;
  if (!strcmp(dname, "good.example.test")) {
    answer[7] = 2;
    n += arecord(p + n, a1, 4);
    n += arecord(p + n, a2, 4);
  }
  else if (!strcmp(dname, "short.example.test")) {
    answer[7] = 1;
    n += arecord(p + n, a1, 0);
  }
  else if (!strcmp(dname, "partial.example.test")) {
    answer[7] = 1;
    n += arecord(p + n, a1, 2);
  }
  for (i = n; i < 512; ++i) answer[i] = trap[(i - n) % 4];
  return n;
}

static int lookup(const char *name, ipalloc *ia)
{
  stralloc sa = {0};
  if (!stralloc_copys(&sa, name)) return DNS_MEM;
  return dns_ip(ia, &sa);
}

static int has(ipalloc *ia, int last)
{
  int i;
  for (i = 0; i < ia->len; ++i)
    if (ia->ix[i].ip.d[0] == 192 && ia->ix[i].ip.d[3] == last) return 1;
  return 0;
}

int main(void)
{
  ipalloc ia = {0};
  int r;

  setvbuf(stdout, 0, _IONBF, 0);
  dns_init(0);

  r = lookup("good.example.test", &ia);
  check(r == 0 && ia.len == 2 && has(&ia, 1) && has(&ia, 2),
        "a well-formed answer gives both addresses");

  r = lookup("short.example.test", &ia);
  check(ia.len == 0 && !has(&ia, 99), "no address is read from past the answer");
  check(r == DNS_SOFT, "a record with no data is a temporary failure");

  r = lookup("partial.example.test", &ia);
  check(ia.len == 0, "no address is completed from past the answer");
  check(r == DNS_SOFT, "a record with half its data is a temporary failure");

  return failures ? 1 : 0;
}
