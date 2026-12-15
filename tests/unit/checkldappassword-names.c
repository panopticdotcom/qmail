/* checkldappassword's handling of user names: user_ok() accepts 1 to
 * 256 bytes of valid UTF-8 and nothing else, and escape_value() writes
 * every byte that isn't a letter or digit as \XX (RFC 4514), so no
 * user name can change the structure of the DN.
 *
 * The test includes checkldappassword.c itself (from the build stage's
 * /checkldappassword) to reach its static functions.
 */
/* link: -lldap -llber */
#include <stdio.h>
#include <string.h>
#define main checkldappassword_main
#include "/checkldappassword/checkldappassword.c"
#undef main

static int failures = 0;

static void check(int ok, const char *what)
{
  printf("  %s: %s\n", ok ? "ok" : "WRONG", what);
  if (!ok) ++failures;
}

static void name(const char *u, int want, const char *what)
{
  check(user_ok(u) == want, what);
}

int main(void)
{
  char buf[1024], *end;

  setvbuf(stdout, 0, _IONBF, 0);
  name("tester", 1, "accepts ASCII");
  name("j\xc3\xbcrgen", 1, "accepts a 2-byte character");
  name("\xc3\xbc", 1, "accepts a name starting with a 2-byte character");
  name("\xe2\x82\xac", 1, "accepts a 3-byte character");
  name("\xf0\x9f\x98\x80", 1, "accepts a 4-byte character");
  name("#a, b+c=\"d\"\\e<f>;g", 1, "accepts DN-special characters");
  name("", 0, "refuses an empty name");
  name("\xff", 0, "refuses a byte that is never UTF-8");
  name("\x80", 0, "refuses a stray continuation byte");
  name("\xc0\xaf", 0, "refuses an overlong 2-byte form");
  name("\xe0\x80\xaf", 0, "refuses an overlong 3-byte form");
  name("\xf0\x80\x80\xaf", 0, "refuses an overlong 4-byte form");
  name("\xed\xa0\x80", 0, "refuses a UTF-16 surrogate");
  name("\xf4\x90\x80\x80", 0, "refuses a character beyond U+10FFFF");
  name("\xc3", 0, "refuses a sequence cut off at the end");
  name("a\xe2\x82", 0, "refuses a 3-byte sequence cut off");
  name("\xc3" "A", 0, "refuses a lead byte followed by ASCII");
  name("\xe2\x82" "A", 0, "refuses a 3-byte sequence with an ASCII third byte");
  memset(buf, 'a', 257); buf[257] = 0;
  name(buf, 0, "refuses 257 bytes");
  buf[256] = 0;
  name(buf, 1, "accepts 256 bytes");

  end = escape_value(buf, "a,b+c=\"d\"\\e<f>;#g h@i.j\xc3\xbc");
  *end = 0;
  check(!strcmp(buf, "a\\2Cb\\2Bc\\3D\\22d\\22\\5Ce\\3Cf\\3E\\3B\\23g\\20h\\40i\\2Ej\\C3\\BC"),
        "escapes every byte that isn't a letter or digit");
  end = escape_value(buf, "Tester42");
  *end = 0;
  check(!strcmp(buf, "Tester42"), "leaves letters and digits as they are");

  return failures ? 1 : 0;
}
