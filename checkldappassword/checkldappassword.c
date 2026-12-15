/* checkldappassword: check a password by binding to LDAP as the user.
 *
 * It follows djb's checkpassword interface
 * (https://cr.yp.to/checkpwd/interface.html):
 *
 *   checkldappassword prog [arg ...]
 *
 * reads "user\0password\0timestamp\0" (at most 512 bytes) from file
 * descriptor 3, and if LDAP accepts a simple bind as the user with
 * that password, runs prog.  Exit status: 1 if the password is
 * refused, 2 on misuse, 111 on a temporary failure (including bad
 * configuration).
 *
 * Unlike djb's checkpassword it does not switch to the user's uid,
 * gid or home directory: it runs prog as whoever ran it.  That is all
 * qmail-smtpd's SMTP AUTH needs, which only looks at the exit status.
 * It must not be installed setuid, and refuses to run if it is.
 *
 * Settings come from the environment:
 *
 *   LDAP_URI              ldaps://host[:port], ldap://host[:port] or
 *                         ldapi://socket  (required)
 *   LDAP_USER_DN          the user's DN, with %u where the user name
 *                         goes, e.g. uid=%u,ou=People,dc=example,dc=com
 *                         (required)
 *   LDAP_CA_FILE          CA certificates to trust; default: the
 *                         system's trust store
 *   LDAP_TIMEOUT          seconds to wait for the server; default 10
 *   LDAP_INSECURE_NO_TLS  1 to use ldap:// without StartTLS, sending
 *                         the password in clear text
 *
 * ldap:// always upgrades to TLS with StartTLS unless
 * LDAP_INSECURE_NO_TLS=1; certificates are always verified, including
 * the host name.  OpenLDAP's own ldap.conf files and LDAP* environment
 * variables are ignored, so only the settings above apply.
 *
 * Written for panoptic qmail; dedicated to the public domain under
 * CC0 1.0 (see LICENSE).
 */

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <unistd.h>
#include <ldap.h>

#define PROTOCOL_MAX 512
#define USER_MAX 64

static char buf[PROTOCOL_MAX + 1];
static int buflen;

static void wipe(void)
{
  explicit_bzero(buf, sizeof buf);
}

static void die(int code, const char *msg, const char *detail)
  __attribute__((noreturn));

static void die(int code, const char *msg, const char *detail)
{
  wipe();
  if (msg)
    fprintf(stderr, "checkldappassword: %s%s%s\n", msg,
            detail ? ": " : "", detail ? detail : "");
  _exit(code);
}

/* User names: 1 to 64 of A-Z a-z 0-9 . _ -, starting with a letter
 * or digit.  None of these is special in a DN, so the name can go
 * into LDAP_USER_DN as it is, and no name can change which entry is
 * checked. */
static int user_ok(const char *u)
{
  size_t i, n = strlen(u);
  if (n < 1 || n > USER_MAX) return 0;
  for (i = 0; i < n; ++i) {
    char c = u[i];
    int alnum = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
                (c >= '0' && c <= '9');
    if (!alnum && (i == 0 || (c != '.' && c != '_' && c != '-')))
      return 0;
  }
  return 1;
}

static void read_fd3(void)
{
  ssize_t r;
  buflen = 0;
  for (;;) {
    r = read(3, buf + buflen, sizeof buf - buflen);
    if (r == 0) break;
    if (r < 0) {
      if (errno == EINTR) continue;
      die(2, "unable to read file descriptor 3", strerror(errno));
    }
    buflen += r;
    if (buflen > PROTOCOL_MAX) die(2, "more than 512 bytes on file descriptor 3", 0);
  }
  close(3);
}

int main(int argc, char **argv)
{
  const char *uri, *tmpl, *ca, *s, *pct;
  char *user, *pass, *end, *dn;
  int starttls, rc, version = LDAP_VERSION3, demand = LDAP_OPT_X_TLS_DEMAND;
  int tlsmin = LDAP_OPT_X_TLS_PROTOCOL_TLS1_2;
  long timeout = 10;
  struct timeval tv;
  struct berval cred;
  LDAP *ld;
  size_t n;

  /* Settings come from the environment, which whoever runs a setuid
   * program controls; such a copy could be pointed at a fake server. */
  if (getuid() != geteuid() || getgid() != getegid())
    die(111, "refusing to run setuid or setgid", 0);
  if (argc < 2) die(2, "usage: checkldappassword prog [arg ...]", 0);

  read_fd3();
  user = buf;
  end = memchr(buf, 0, buflen);
  if (!end) die(2, "bad input on file descriptor 3", 0);
  pass = end + 1;
  if (!memchr(pass, 0, buflen - (pass - buf))) die(2, "bad input on file descriptor 3", 0);

  /* An empty password would be an "unauthenticated" bind, which many
   * servers accept as an anonymous login. */
  if (!*pass) die(1, 0, 0);
  if (!user_ok(user)) die(1, 0, 0);

  uri = getenv("LDAP_URI");
  if (!uri || !*uri) die(111, "LDAP_URI is not set", 0);
  if (strpbrk(uri, " \t,")) die(111, "LDAP_URI must name one server", uri);
  if (!strncmp(uri, "ldaps://", 8)) starttls = 0;
  else if (!strncmp(uri, "ldap://", 7)) {
    s = getenv("LDAP_INSECURE_NO_TLS");
    starttls = !(s && !strcmp(s, "1"));
  }
  else if (!strncmp(uri, "ldapi://", 8)) starttls = 0;
  else die(111, "LDAP_URI must start with ldaps://, ldap:// or ldapi://", uri);

  tmpl = getenv("LDAP_USER_DN");
  if (!tmpl || !*tmpl) die(111, "LDAP_USER_DN is not set", 0);
  pct = strchr(tmpl, '%');
  if (!pct || pct[1] != 'u' || strchr(pct + 2, '%'))
    die(111, "LDAP_USER_DN must contain %u exactly once and no other %", tmpl);

  s = getenv("LDAP_TIMEOUT");
  if (s && *s) {
    timeout = strtol(s, &end, 10);
    if (*end || timeout < 1 || timeout > 300)
      die(111, "LDAP_TIMEOUT must be 1 to 300 seconds", s);
  }
  ca = getenv("LDAP_CA_FILE");

  n = strlen(tmpl) - 2 + strlen(user) + 1;
  dn = malloc(n);
  if (!dn) die(111, "out of memory", 0);
  snprintf(dn, n, "%.*s%s%s", (int) (pct - tmpl), tmpl, user, pct + 2);

  /* Ignore ldap.conf, ~/.ldaprc and LDAP* variables. */
  if (setenv("LDAPNOINIT", "1", 1)) die(111, "out of memory", 0);

  tv.tv_sec = timeout; tv.tv_usec = 0;
  if (ldap_set_option(NULL, LDAP_OPT_X_TLS_REQUIRE_CERT, &demand) != LDAP_OPT_SUCCESS ||
      ldap_set_option(NULL, LDAP_OPT_X_TLS_PROTOCOL_MIN, &tlsmin) != LDAP_OPT_SUCCESS ||
      (ca && *ca && ldap_set_option(NULL, LDAP_OPT_X_TLS_CACERTFILE, ca) != LDAP_OPT_SUCCESS))
    die(111, "unable to set TLS options", 0);

  rc = ldap_initialize(&ld, uri);
  if (rc != LDAP_SUCCESS) die(111, "bad LDAP_URI", ldap_err2string(rc));
  if (ldap_set_option(ld, LDAP_OPT_PROTOCOL_VERSION, &version) != LDAP_OPT_SUCCESS ||
      ldap_set_option(ld, LDAP_OPT_REFERRALS, LDAP_OPT_OFF) != LDAP_OPT_SUCCESS ||
      ldap_set_option(ld, LDAP_OPT_NETWORK_TIMEOUT, &tv) != LDAP_OPT_SUCCESS ||
      ldap_set_option(ld, LDAP_OPT_TIMEOUT, &tv) != LDAP_OPT_SUCCESS)
    die(111, "unable to set LDAP options", 0);

  if (starttls) {
    rc = ldap_start_tls_s(ld, NULL, NULL);
    if (rc != LDAP_SUCCESS) die(111, "StartTLS failed", ldap_err2string(rc));
  }

  cred.bv_val = pass;
  cred.bv_len = strlen(pass);
  rc = ldap_sasl_bind_s(ld, dn, LDAP_SASL_SIMPLE, &cred, NULL, NULL, NULL);
  wipe();
  ldap_unbind_ext_s(ld, NULL, NULL);
  free(dn);

  switch (rc) {
    case LDAP_SUCCESS:
      break;
    case LDAP_INVALID_CREDENTIALS:
    case LDAP_INVALID_DN_SYNTAX:
    case LDAP_NO_SUCH_OBJECT:
    case LDAP_INAPPROPRIATE_AUTH:
    case LDAP_UNWILLING_TO_PERFORM:
      die(1, 0, 0);
    default:
      die(111, "LDAP bind failed", ldap_err2string(rc));
  }

  execvp(argv[1], argv + 1);
  die(111, "unable to run", argv[1]);
  return 111;
}
