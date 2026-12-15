panoptic qmail
==============

panoptic qmail is netqmail 1.06 plus a short list of documented
changes.  It is configured and behaves like netqmail; anything that
works with netqmail 1.06 should work here.  It is maintained for the
mail servers at panoptic.com and published in case it is useful to
anyone else.

Every change from netqmail is listed below with what it changes, why,
where it came from, how it affects behavior, and how it was tested.
CHANGES has the one-line history, newest first, in qmail's own format.


Layout
------

- `src/`: qmail 1.03 and netqmail 1.06 exactly as released, plus the
  code changes listed below.  `src/README` and `src/CHANGES` are
  qmail's and netqmail's own.
- `checkpassword/`: D. J. Bernstein's checkpassword 0.90 exactly as
  released, plus the changes listed below; used for SMTP AUTH.
- `checkldappassword/`: checkldappassword, written for this project:
  checks a password by binding to LDAP as the user.
- `Dockerfile`, `container/`: the container build.
- `tests/`: a smoke test and tests of checkpassword and
  checkldappassword run against a built image, and unit tests
  (`tests/unit/`) run in its build stage.
- `.github/`: continuous integration and releases (see Releases).


Base
----

The first two commits in this repository import the original
releases, unmodified, into `src/`:

    qmail-1.03.tar.gz     D. J. Bernstein, 1998-06-15
      sha256 21ed6c562cbb55092a66197c35c8222b84115d1acab0854fdb1ad1f301626f88
    netqmail-1.06.tar.gz  2007-11-30
      sha256 8e7d98d15211fc9f9c28109e942e2268f42a6672d68df92a42f2afa90ff00532

Each checksum was confirmed against at least two independent sources
(see the commit messages).  qmail 1.03 has been in the public domain
since 2007-11-30.


Building
--------

    podman build -t qmail .        (or: docker build -t qmail .)

The image contains qmail installed in `/var/qmail` and nothing
site-specific: no control files, domains or aliases.  Supply those at
run time, for example as mounted files.  Running the image with no
command prints `qmail-showctl`'s report of the compiled-in settings.

qmail compiles its users' numeric IDs into its binaries, so
`container/qmail-ids.sh` creates them in the image with fixed IDs:

    groups  nofiles 200, qmail 201
    users   alias 200, qmaild 201, qmaill 202, qmailp 203,
            qmailq 204, qmailr 205, qmails 206

To test a built image:

    podman run --rm -v "$PWD/tests:/tests:ro,Z" qmail \
        sh /tests/smoke-local-delivery.sh

and, on the host, to test checkpassword (it adds a throwaway layer
with a test user):

    sh tests/checkpassword.sh qmail

and checkldappassword, against a throwaway OpenLDAP server
(`tests/ldap/`, Debian's slapd) with a test CA made for the run:

    sh tests/checkldappassword.sh qmail

The unit tests in `tests/unit/` are C programs compiled against
qmail's own built libraries.  They run in the image's build stage:

    podman build --target build -t qmail-build .
    podman run --rm -v "$PWD/tests:/tests:ro,Z" qmail-build \
        sh /tests/unit/run.sh

Tests that need several GB of memory are skipped unless you add
`-e QMAIL_BIG_TESTS=1` to `podman run`.  CI skips them too, to spare
the runners; run them on demand from the Actions tab (ci, Run
workflow, tick "big tests") when a change touches the code they
cover.


Releases
--------

Releases are numbered 2.x.y, to keep them apart from netqmail 1.06
and from notqmail's 1.07-1.09:

- 2.0.y: fixes only; no change in behavior or configuration.
- 2.x.0: a new feature or a change in behavior.
- 3.0.0: only if compatibility with netqmail's configuration breaks.

Each release is a git tag (for example `2.0.0`) and an image:

    podman pull ghcr.io/panopticdotcom/qmail:2.0.0

The tag X.Y.Z never moves; X.Y points at the newest X.Y.z.  There is
no `latest` tag.  Images are built and published by
`.github/workflows/release.yml`, which refuses a tag that doesn't
match `src/VERSION`, and each image carries a signed
build-provenance attestation.  To check that an image was built by
that workflow from this repository:

    gh attestation verify oci://ghcr.io/panopticdotcom/qmail:2.0.0 \
        -R panopticdotcom/qmail


License
-------

`src/` and `checkpassword/` are D. J. Bernstein's code, which he
placed in the public domain (qmail in 2007, checkpassword in 2018;
https://cr.yp.to/distributors.html).  Everything written for this
project is likewise dedicated to the public domain, under CC0 1.0
Universal (`LICENSE`).


Changes from netqmail 1.06
--------------------------

### Container build (Dockerfile)

- What: a two-stage Dockerfile.  The first stage compiles `src/`
  with AlmaLinux 9.9's GCC 11 and runs `make setup check`; the second
  copies `/var/qmail` into a minimal AlmaLinux 9.9 image and runs
  qmail's `instcheck` again, so that owners, modes and the setuid
  `qmail-queue` are verified in the final image.  Both base images
  are pinned by digest.  Adds `Dockerfile`, `.dockerignore`,
  `container/qmail-ids.sh` and `tests/smoke-local-delivery.sh`.
  No changes to `src/`.
- Why: a reproducible build with a known compiler.  Newer compilers
  (GCC 14 and later) reject qmail's pre-ANSI C by default; GCC 11
  compiles it with warnings only.
- Source: written here.
- Behavior: none; the `conf-*` files are unchanged (`/var/qmail`,
  split 23, concurrency limit 120).
- Tested: the image builds; `instcheck` passes in the final image;
  `tests/smoke-local-delivery.sh` delivers a message to a local
  Maildir, owned by the recipient.

### CI and release workflows (.github/workflows)

- What: `ci.yml` builds the image and runs the smoke test on every
  pull request and push to main.  `release.yml` runs when a release
  tag is pushed: it checks the tag against `src/VERSION`, builds and
  tests the image, pushes it to ghcr.io/panopticdotcom/qmail as X.Y.Z
  and X.Y, and adds a build-provenance attestation.  Actions are
  pinned to commit SHAs; only the release job can write packages.
- Why: so others can use a published image and check where it came
  from, and so every change is built and tested before it is merged.
- Source: written here.
- Behavior: none; no changes to `src/`.
- Tested: actionlint (with shellcheck) passes; `ci.yml` runs on the
  pull request that adds it.  The first 2.0.0 release run showed
  that the attestation step looks for the registry login only in
  Docker's credential file, so `release.yml` keeps podman's login
  there (#7).

### CVE-2005-1513: integer overflows in stralloc_readyplus() and alloc()

- What: the `GEN_ALLOC_ready` and `GEN_ALLOC_readyplus` macros
  (`src/gen_allocdefs.h`), which generate `stralloc_ready()`,
  `stralloc_readyplus()` and qmail's other growable arrays, now refuse
  any request whose size arithmetic would overflow an unsigned int:
  `len + n`, the grown size `base + n + n/8`, and that size times the
  element size.  `alloc()` (`src/alloc.c`) refuses sizes whose
  rounding up to 16 bytes would overflow.  A refused request fails
  as out of memory, exactly like a failed `malloc()`.
- Why: Georgi Guninski reported these overflows in 2005; Qualys showed
  in May 2020 that they are remotely exploitable on 64-bit systems.
  A message with a header line of nearly 4GB makes qmail-local's
  `stralloc_readyplus()` wrap the buffer size around; `alloc_re()`
  then copies the old, larger buffer into a smaller new one, and the
  resulting heap overflow lets an attacker run commands as the
  recipient.  qmail-local is not memory-limited in common setups.
  Advisory: https://www.qualys.com/2020/05/19/cve-2005-1513/remote-code-execution-qmail.txt
- Source: written here, following the Qualys advisory's analysis of
  the four overflow points.  Qualys's own patch instead caps every
  allocation in `alloc()` at about 256MB; notqmail's fix (commits
  8038bf6 and 2fe3ac7) adds compiler overflow builtins and a
  compatibility layer.  This fix checks the arithmetic where it
  happens and needs no new headers or compiler features.
- Behavior: none for real mail.  A single buffer can still grow to
  about 3.5GB; only requests that would overflow fail, as out of
  memory.  Ordinary qmail practice of running each service under a
  memory limit (DJB recommends `softlimit`) is still a good idea.
- Tested: `tests/unit/cve-2005-1513.c` sets up strallocs with sizes
  near 4GB (without allocating them) and checks each overflow point.
  Before the fix it reports a wrong answer and then crashes in
  `alloc_re()`; after it, all cases pass.  The compiler reports no new
  warnings, and the smoke test passes.

### CVE-2005-1514: signed integer overflow in commands()

- What: `commands()` (`src/commands.c`), which reads SMTP command
  lines for qmail-smtpd, keeps positions in the command line in an
  unsigned int instead of an int.  The return value of
  `substdio_get()`, which can be -1, gets its own int.
- Why: `commands()` finds the first space in the line with
  `str_chr()` and stored the result in an int.  For a line longer
  than 2GB with no space, the position became negative, and
  qmail-smtpd wrote a NUL byte about 2GB before its buffer.  Reported
  by Georgi Guninski in 2005 and confirmed by Qualys in 2020.
  qmail-smtpd is normally run under a memory limit far below 2GB,
  which prevents this in practice, but the code should not depend on
  that.
- Source: the fix Qualys suggested; notqmail made the same change
  (commit 628b866).
- Behavior: none.  A line of that size is still read in full and
  handled as an unknown command.
- Tested: `tests/unit/cve-2005-1514.c` feeds `commands()` a line of
  2^31 + 16 bytes from a generator and checks the handler gets an
  empty argument.  It needs about 5GB of memory, so it runs only on
  demand (`QMAIL_BIG_TESTS=1`), not on every pull request or
  release.  On the unfixed code it crashed with a segmentation fault
  in CI; with the fix it passes.

### CVE-2005-1515: signedness errors in substdio's output functions

- What: `substdio_put()`, `substdio_bput()` and `substdio_putflush()`
  (`src/substdo.c`) take the length as an unsigned int instead of an
  int, and so does the internal `allwrite()`.  `allwrite()` passes at
  most 1GB to the output function per call, since that function
  (usually `write()`) takes an int.
- Why: a length over 2GB became negative.  `substdio_put()` and
  `substdio_bput()` then skipped their "does it fit in the buffer?"
  checks and copied the data into the small output buffer, a heap
  overflow; `substdio_putflush()` passed the negative length on to
  `write()`.  Reported by Georgi Guninski in 2005 and confirmed by
  Qualys in 2020; `substdio_put()` is the case named in the CVE,
  and the other two have the same flaw.
- Source: written here, following notqmail's fix for
  `substdio_put()` (commit e794b49), extended to `substdio_bput()`
  and `substdio_putflush()`.  `qmail_put()` keeps its int parameter:
  it passes the value straight to `substdio_put()`, so the bits arrive
  unchanged.
- Behavior: none for lengths under 2GB.  Larger writes now work
  instead of corrupting memory.
- Tested: `tests/unit/cve-2005-1515.c` writes 2.25GB from a read-only
  mapping of zero pages (almost no real memory) through each function
  and checks every byte arrives in sanely sized chunks.  On the
  unfixed code in CI, `substdio_put` and `substdio_bput` crashed and
  `substdio_putflush` passed a negative length; with the fix all
  three pass.  Compiler warnings are unchanged and the smoke test
  passes.

### qmail-remote asks for CNAME records, not ANY

- What: `dns_cname()` (`src/dns.c`) queries for CNAME records instead
  of ANY when qmail-remote looks up a recipient domain's canonical
  name.  A one-line change.
- Why: unless `control/smtproutes` names a relay, qmail-remote looks
  up every recipient domain before delivery.  djb used an ANY query
  in 1996 to work around a bug in BIND releases before 4.9.4.  Today
  resolvers often refuse ANY (Cloudflare's 1.1.1.1 answers NOTIMP),
  answer with a placeholder (RFC 8482; Google's 8.8.8.8 answers
  HINFO "RFC8482"), or return a large answer that doesn't fit
  qmail's 512-byte buffer.  A temporary failure defers the message
  with "CNAME lookup failed temporarily. (#4.4.3)"; a refusal or a
  placeholder silently skips the CNAME rewrite.  A CNAME query asks
  for exactly what qmail uses, and caching resolvers can answer it
  from their cache.
- Source: Jonathan de Boyne Pollard's any-to-cname patch (2003),
  distributed at http://www.memoryhole.net/qmail/any-to-cname.patch,
  also applied by notqmail (commit b05ec6c).  The patch notes that
  djb's dnscache has problems answering CNAME queries; resolvers in
  common use don't.
- Behavior: the same rewrite as before, from a query today's
  resolvers answer.  It only affects deliveries without an
  smtproutes relay.  notqmail later removed the rewrite altogether,
  since RFC 5321 leaves CNAME handling to the receiving side; that
  would change behavior, so it isn't done here.
- Tested: `tests/unit/dns-cname-query.c` replaces the resolver with
  one that fails ANY queries (TRY_AGAIN) and answers CNAME queries.
  On the unfixed code `dns_cname()` returned DNS_SOFT, didn't follow
  the CNAME and sent an ANY query; with the fix it follows the CNAME
  and sends no ANY query.  Compiler warnings are unchanged (221) and
  the smoke test passes.  The patch has also run on the production
  qmail this fork replaces since 2021.

### DNS records that run past the end of the answer

- What: `findname()`, `findip()` and `findmx()` (`src/dns.c`) check
  that a record's stated data length fits in what's left of the
  answer, and treat a record that doesn't as a temporary DNS failure,
  as they already treat other malformed answers.
- Why: each record in a DNS answer states the length of its data.
  dns.c checked that a record's 10-byte header fit in the answer,
  but not its data.  For an address record it then read four bytes
  of address (two bytes of preference for an MX record) even when
  the answer ended right after the header, taking them from whatever
  followed the answer in memory.  The DNS server of any domain qmail
  sends mail to can send such an answer.
- Severity: low.  At most four bytes are read past the answer, from
  qmail's own variables; nothing is written.  The worst outcome is
  that qmail-remote tries to deliver one message to an address made
  of those bytes, which the sender of the answer can't choose.
- Source: written here; found while reviewing how dns.c handles
  oversized answers.  netqmail 1.06 and notqmail 1.09 have the same
  code.
- Behavior: none for well-formed answers.  A malformed answer now
  defers delivery ("Sorry, I couldn't find any host by that name.
  (#4.1.2)"), as other malformed answers already did.
- Tested: `tests/unit/dns-record-length.c` replaces the resolver and
  fills the rest of the buffer after each answer with the bytes of
  192.0.2.99.  On the unfixed code an address record with no data
  gave 192.0.2.99 and one with half its data gave 192.0.192.0, both
  as successful lookups; with the fix both are temporary failures
  with no address, and a well-formed answer still gives both of its
  addresses.  Compiler warnings are unchanged (221) and the smoke
  test passes.

### checkpassword 0.90 (checkpassword/)

- What: D. J. Bernstein's checkpassword 0.90, built and installed as
  `/var/qmail/bin/checkpassword`, owned by root and group nofiles,
  mode 4750 (setuid root; only group nofiles may run it).  It is the
  program qmail-smtpd's SMTP AUTH, added in a later release, uses to
  check a password against the system's own accounts
  (`/etc/passwd` and `/etc/shadow`).
- Why: SMTP AUTH needs a password checker with djb's checkpassword
  interface, and this is the original.  It reads the shadow file, so
  it must run as root; setuid lets qmail-smtpd, which runs as qmaild
  in group nofiles, call it, and the mode keeps everyone else out.
- Source: checkpassword-0.90.tar.gz from https://cr.yp.to/checkpwd.html,
  imported unmodified in #12 (sha256 74300364b6be26be08e34f768532e911789827179e680bc89db3525fe415762f,
  matching the NetBSD mirror and the FreeBSD and NetBSD package
  records).  djb placed this exact tarball in the public domain on
  2018-07-29 (https://cr.yp.to/distributors.html).  netqmail 1.06's
  errno patch for it (`src/other-patches/checkpassword-0.90.errno.patch`)
  is applied unchanged, so it builds with current glibc.
- Behavior: nothing changes unless something runs it.  On success it
  switches to the user's uid, gid and home directory and runs the
  next program, as djb documents.
- Tested: `tests/checkpassword.sh` adds a test user to the image and
  runs checkpassword as qmaild, group nofiles: the right password is
  accepted and the next program runs as the user in their home; a
  wrong password, an empty password and an unknown user are refused
  and the next program doesn't run; a user outside group nofiles
  can't run it at all.  The smoke and unit tests pass.

### checkldappassword (checkldappassword/)

- What: a program with djb's checkpassword interface that checks a
  password by binding to LDAP as the user, installed as
  `/var/qmail/bin/checkldappassword` (mode 755, not setuid).  For
  SMTP AUTH against LDAP accounts, alongside checkpassword for local
  ones.  It reads `user\0password\0timestamp\0` on descriptor 3 and,
  if LDAP accepts the bind, runs the next program; exit 1 means
  refused, 2 misuse, 111 a temporary failure.
- Settings, from the environment (with qmail, typically through
  `envdir`):

      LDAP_URI              ldaps://host[:port], ldap://host[:port]
                            or ldapi://socket  (required)
      LDAP_USER_DN          the user's DN, with %u for the user name,
                            e.g. uid=%u,ou=People,dc=example,dc=com
                            (required)
      LDAP_CA_FILE          CA certificates to trust; default: the
                            system's trust store
      LDAP_TIMEOUT          seconds to wait for the server; default 10
      LDAP_INSECURE_NO_TLS  1 to use ldap:// without StartTLS

- Why: our accounts are in LDAP, and the container has no LDAP name
  service for checkpassword to use.  Binding as the user lets the
  LDAP server check the password itself: no privileged LDAP account,
  no password hashes leave the server, no daemon, no setuid.  The
  existing checkpassword-compatible LDAP programs were either scripts
  or, in the C one reviewed (checkpassword-ldap, 2004), accepted empty
  passwords, put the user name into an LDAP filter unescaped, and
  kept a privileged account's password in the binary.
- How it guards the password:
  - An empty password is refused before contacting the server: a DN
    with an empty password is an "unauthenticated" bind, which many
    servers accept as an anonymous login.
  - Any user name SMTP AUTH can carry works: 1 to 256 bytes of valid
    UTF-8.  It goes into `LDAP_USER_DN` as an RFC 4514 attribute
    value with every byte that isn't a letter or digit written as
    `\XX`, so the server reads back exactly the name given and no
    name can change which entry is checked.  A name only matches if
    the directory has that exact value: with `uid=%u,...`, a login as
    `user@example.com` checks the entry whose uid is
    `user@example.com`, not `user`.
  - `ldap://` always upgrades with StartTLS, and fails if the server
    can't, unless `LDAP_INSECURE_NO_TLS=1`.  Certificates and host
    names are always verified, TLS 1.2 or later.  OpenLDAP's own
    `ldap.conf` files and `LDAP*` variables are ignored.
  - It refuses to run setuid or setgid: its settings come from the
    environment, and a setuid copy could be pointed at a fake server.
  - It doesn't switch to the user's uid, gid or home directory, as
    djb's checkpassword does; it runs the next program as whoever ran
    it.  SMTP AUTH only needs the exit status.  So it is not a
    drop-in replacement for qmail-pop3d's checkpassword.
- Source: written here; public domain under CC0 1.0.  Compiled with
  `-Wall -Wextra -Werror`.
- Tested: `tests/checkldappassword.sh` starts Debian's slapd with a
  test user, a test CA and a server certificate, and makes 40 checks,
  mostly as qmaild: the right password over ldaps and over ldap:// with
  StartTLS; a wrong password, an empty one (which the test server
  accepts as anonymous, as the test confirms) and an unknown user;
  names that try to change the DN, an empty, an overlong, a non-UTF-8 and
  an overlong-UTF-8 user name; a user whose name has every DN-special
  character, a space, an @ and a non-ASCII letter, logging in; ldap:// to a server without TLS, with
  and without `LDAP_INSECURE_NO_TLS=1`; an untrusted certificate, a
  certificate for another host name, and `LDAPTLS_REQCERT=never`;
  an unreachable server; bad settings; a setuid copy; misuse.  Builds
  with the empty-password check or the setuid check removed fail the
  test.
  `tests/unit/checkldappassword-names.c` checks the UTF-8 validation
  (including overlong forms, surrogates and cut-off sequences) and the
  escaping directly; a build without the continuation-byte check fails
  it.

Considered and not included
---------------------------

Changes that were reviewed and left out, and why, so the decision
doesn't have to be made again without new information.

### Oversize DNS answers (qmail-103.patch)

- What it does: lets dns.c accept DNS answers larger than 512 bytes,
  up to 64KB, by retrying the query over TCP into a larger buffer.
- Source: Christopher K. Davis's qmail-103.patch, distributed at
  http://www.memoryhole.net/qmail/#oversize-dns; notqmail applied it
  in 1.08 (commit 132dc86) and later fixed an ambiguous if/else in
  it.
- What happens without it: glibc already retries an oversized answer
  over TCP and reports its full length, but copies only what fits in
  qmail's 512-byte buffer and never writes past it.  dns.c parses the
  first 512 bytes, stops partway with a temporary failure, and the
  message is deferred and retried until control/queuelifetime (7
  days by default), then bounced.
- Why it isn't included:
  - qmail's lookups almost never get answers that large.  Measured
    on AlmaLinux 9 in December 2026, the MX answers for gmail.com,
    yahoo.com, outlook.com, aol.com and comcast.net were 69 to 206
    bytes, including the address records sent with them.  Answers
    over 512 bytes were TXT records (google.com 1,018 bytes,
    microsoft.com 4,832), which qmail never asks for.
  - The one qmail query that often drew large answers was the ANY
    query in dns_cname(), which this fork replaced with a CNAME query.
  - It doesn't help against a hostile domain.  A domain's DNS server
    can defer mail to that domain just as easily with a timeout or a
    slow MX, and the patch would have dns.c parse up to 64KB of that
    server's data instead of 512 bytes.
  - Reviewing it did find a real bug in dns.c, fixed separately (see
    "DNS records that run past the end of the answer" above).
- Would change the decision: deliveries deferred with "Sorry, I
  couldn't find any host by that name. (#4.1.2)" to a domain whose
  MX or address answers are over 512 bytes.
