/* qmail-remote's CNAME lookup must ask for CNAME records, not ANY.
 *
 * Unless control/smtproutes names a relay, qmail-remote rewrites each
 * recipient's domain to its canonical name with dns_cname().  netqmail
 * asks for ANY records, which resolvers today often refuse, answer
 * with SERVFAIL, or answer with a placeholder (RFC 8482); an answer to
 * ANY can also be larger than qmail's 512-byte buffer.  A failure there
 * defers the message with "CNAME lookup failed temporarily. (#4.4.3)".
 *
 * This test replaces the resolver with one that fails every ANY query
 * the way such a server does (TRY_AGAIN) and answers CNAME queries
 * properly, then checks that dns_cname() follows a CNAME and never
 * asks for ANY.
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
#include "dns.h"

static int any_queries = 0;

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

/* Our definition takes the place of the C library's. */
int res_query(const char *dname, int class, int type,
              unsigned char *answer, int anslen)
{
  unsigned char *p = answer;
  int n;

  (void) class;
  if (type == T_ANY) {
    ++any_queries;
    h_errno = TRY_AGAIN;
    return -1;
  }
  if (anslen < 512) { h_errno = NO_RECOVERY; return -1; }
  memset(answer, 0, 512);
  answer[2] = 0x81; answer[3] = 0x80;        /* response, RD, RA */
  answer[5] = 1;                             /* one question */
  n = 12;
  n += putname(p + n, dname);
  p[n++] = 0; p[n++] = type; p[n++] = 0; p[n++] = C_IN;
  if (type == T_CNAME && !strcmp(dname, "alias.example.test")) {
    int rdlen;
    answer[7] = 1;                           /* one answer */
    p[n++] = 0xc0; p[n++] = 12;              /* name: the question's */
    p[n++] = 0; p[n++] = T_CNAME; p[n++] = 0; p[n++] = C_IN;
    p[n++] = 0; p[n++] = 0; p[n++] = 0x0e; p[n++] = 0x10;  /* TTL */
    rdlen = putname(p + n + 2, "mx.example.test");
    p[n++] = 0; p[n++] = rdlen;
    n += rdlen;
  }
  return n;
}

int main(void)
{
  stralloc sa = {0};
  int r;
  int failures = 0;

  setvbuf(stdout, 0, _IONBF, 0);
  dns_init(0);
  if (!stralloc_copys(&sa, "alias.example.test")) return 111;
  r = dns_cname(&sa);
  if (!stralloc_0(&sa)) return 111;

  printf("  %s: dns_cname() succeeds (returned %d)\n",
         r == 1 ? "ok" : "WRONG", r);
  if (r != 1) ++failures;
  printf("  %s: the CNAME is followed (got %s)\n",
         !strcmp(sa.s, "mx.example.test") ? "ok" : "WRONG", sa.s);
  if (strcmp(sa.s, "mx.example.test")) ++failures;
  printf("  %s: no ANY queries (%d sent)\n",
         any_queries == 0 ? "ok" : "WRONG", any_queries);
  if (any_queries) ++failures;
  return failures ? 1 : 0;
}
