/* b64decode() must not read past the end of its input.
 *
 * The AUTH patch's decoder works in groups of four characters and
 * looks at the second and third character of the last group even
 * when the input stops before them.  qmail-smtpd's input happens to
 * be followed by a 0 byte and usually some slack, so this mostly read
 * harmless bytes, but it is a read past the end of the buffer.
 * Base64 in SASL is always padded to a multiple of four characters
 * (RFC 4648), so b64decode() now refuses anything else.
 *
 * This test puts each input at the very end of a page, followed by a
 * page that can't be read: reading past the input crashes the test.
 */
/* link: base64.o */
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <sys/mman.h>
#include "stralloc.h"
#include "base64.h"

static int failures = 0;
static unsigned char *page;
static long pagesize;

static void check(int ok, const char *what)
{
  printf("  %s: %s\n", ok ? "ok" : "WRONG", what);
  if (!ok) ++failures;
}

/* decode S, placed so its last byte is the last readable byte */
static int decode(const char *s, stralloc *out)
{
  int l = strlen(s);
  unsigned char *in = page + pagesize - l;
  memcpy(in, s, l);
  return b64decode(in, l, out);
}

int main(void)
{
  stralloc out = {0};
  const char *lens[] = { "d", "dG", "dGV", "dGVzd", "dGVzdA", "dGVzdA=" };
  unsigned int i;

  pagesize = sysconf(_SC_PAGESIZE);
  page = mmap(0, 2 * pagesize, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
  if (page == MAP_FAILED || mprotect(page + pagesize, pagesize, PROT_NONE) == -1) {
    perror("mmap"); return 111;
  }

  check(decode("dGVzdA==", &out) == 0 && out.len == 4 && !memcmp(out.s, "test", 4),
        "padded input decodes");
  check(decode("dGVzdHM=", &out) == 0 && out.len == 5 && !memcmp(out.s, "tests", 5),
        "input with one pad character decodes");
  check(decode("dGVzdHMh", &out) == 0 && out.len == 6 && !memcmp(out.s, "tests!", 6),
        "input with no padding needed decodes");
  for (i = 0; i < sizeof lens / sizeof *lens; ++i) {
    char what[80];
    snprintf(what, sizeof what, "\"%s\" (length %d) is refused without reading past it",
             lens[i], (int) strlen(lens[i]));
    check(decode(lens[i], &out) == 1, what);
  }
  check(decode("dGV*dA==", &out) == 1, "a character outside base64 is refused");

  if (failures) { printf("FAIL: auth-base64\n"); return 1; }
  return 0;
}
