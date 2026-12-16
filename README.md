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
- `upstream/`: every original archive and patch this repository is
  built from (qmail, netqmail, checkpassword, the SMTP AUTH and
  ANY-to-CNAME patches), committed as downloaded, with a README giving each one's source,
  checksum, license and import commit.
- `tools/`: `engine` (Docker or podman), `export-patches` and
  `check-patches` (see Patches).
- `Dockerfile`, `container/`: the container build.
- `tests/`: a smoke test and tests of checkpassword and SMTP AUTH run
  against a built image, and unit tests
  (`tests/unit/`) run in its build stage.
- `.github/`: continuous integration and releases (see Releases).


Base
----

The first two commits in this repository import the original
releases, unmodified, into `src/`.  Both archives are in `upstream/`,
whose README says where each came from and what it was checked
against:

    qmail-1.03.tar.gz     D. J. Bernstein, 1998-06-15
      sha256 21ed6c562cbb55092a66197c35c8222b84115d1acab0854fdb1ad1f301626f88
    netqmail-1.06.tar.gz  2007-11-30
      sha256 8e7d98d15211fc9f9c28109e942e2268f42a6672d68df92a42f2afa90ff00532

Each checksum was confirmed against at least two independent sources.
qmail 1.03 has been in the public domain since 2007-11-30.


Building
--------

    docker build -t qmail .        (or: podman build -t qmail .)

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

    docker run --rm -v "$PWD/tests:/tests:ro,Z" qmail \
        sh /tests/smoke-local-delivery.sh

and, on the host, to test checkpassword and SMTP AUTH (each adds a
throwaway layer with a test user):

    sh tests/checkpassword.sh qmail
    sh tests/smtp-auth.sh qmail

The scripts in `tests/` use Docker, or podman if there is no `docker`
command (`tools/engine`); `CONTAINER_ENGINE=podman` or `=docker`
chooses.  podman's Docker compatibility runs every `docker` command
here unchanged.

The unit tests in `tests/unit/` are C programs compiled against
qmail's own built libraries.  They run in the image's build stage:

    docker build --target build -t qmail-build .
    docker run --rm -v "$PWD/tests:/tests:ro,Z" qmail-build \
        sh /tests/unit/run.sh

Tests that need several GB of memory are skipped unless you add
`-e QMAIL_BIG_TESTS=1` to `docker run`.  CI skips them too, to spare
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

    docker pull ghcr.io/panopticdotcom/qmail:2.0.0

The tag X.Y.Z never moves; X.Y points at the newest X.Y.z.  There is
no `latest` tag.  Images are built and published by
`.github/workflows/release.yml`, which refuses a tag that doesn't
match `src/VERSION`, and each image carries a signed
build-provenance attestation.  To check that an image was built by
that workflow from this repository:

    gh attestation verify oci://ghcr.io/panopticdotcom/qmail:2.0.0 \
        -R panopticdotcom/qmail

From 2.2.0 on, each release is also a GitHub release carrying
`panoptic-qmail-X.Y.Z-patches.tar.gz`, our changes as patch files
(see Patches), with its own attestation:

    gh attestation verify panoptic-qmail-2.2.0-patches.tar.gz \
        -R panopticdotcom/qmail


Patches
-------

The repository keeps the patched trees, `src/` and `checkpassword/`,
because they are easier to work on and review than patch files.  For
anyone who wants our changes as patches, for example to apply some of
them to their own netqmail:

    sh tools/export-patches [OUTDIR]       (default: dist/patches)

writes one patch per commit that changed a tree after it was
imported, in order, with the commit's message as the patch's
description, and a `series` file for each tree:

    netqmail-1.06/        changes to src/
    checkpassword-0.90/   changes to checkpassword/

Applied in order to the archives in `upstream/`, they give exactly the
trees in this repository:

    tar -xzf upstream/netqmail-1.06.tar.gz
    cd netqmail-1.06
    for p in $(cat ../dist/patches/netqmail-1.06/series); do
      patch -p1 < ../dist/patches/netqmail-1.06/$p
    done

CI checks that on every change (`tools/check-patches`): the archives
match `upstream/SHA256SUMS`, every patch applies, and the result is
identical to `src/` and `checkpassword/`.  The release patches include
the version bumps in `src/VERSION`; skip those if you apply patches
to your own tree.


License
-------

- qmail 1.03 and checkpassword 0.90 are D. J. Bernstein's code, which
  he placed in the public domain (qmail in 2007, checkpassword in
  2018; https://cr.yp.to/distributors.html).
- netqmail's distributors claim no copyright on their changes, except
  James Craig Burley's qmail-isoc patch, which is under an MIT-style
  license (`src/old-patches/qmail-isoc.patch`, `src/COPYRIGHT`).
- The SMTP AUTH patch (qmail-auth-20010105) is in the public domain.
- Everything written for this project is likewise dedicated to the
  public domain, under CC0 1.0 Universal (`LICENSE`).

`upstream/README` gives each third-party source's license with a
quote or link.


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

- What: `ci.yml` builds the image and runs the tests on every pull
  request and push to main, with Docker and again with podman.
  `release.yml` runs when a release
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
  Docker's credential file, so `release.yml` kept podman's login
  there (#7); it now builds and pushes with Docker, whose login is
  already there.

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
  distributed at https://www.memoryhole.net/qmail/any-to-cname.patch,
  also applied by notqmail (commit b05ec6c).  The original file is in
  `upstream/`, with its checksum, archived copies and license note
  in `upstream/README`.  The patch notes that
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
- For accounts in LDAP rather than /etc/passwd: checkldappassword,
  first written here, is now its own project.  It has the same
  interface and checks the password by binding to LDAP as the user,
  with packages for EL9, the system this image is built on:

      https://github.com/panopticdotcom/checkldappassword

  An image built FROM this one can install it with
  `dnf install` and its package's URL.

### SMTP AUTH (qmail-auth-20010105)

- What: qmail-smtpd accepts the ESMTP AUTH command (RFC 4954) with
  the LOGIN and PLAIN mechanisms (the patch's CRAM-MD5 is removed
  below).  It takes three new arguments:

      qmail-smtpd hostname checkprogram subprogram...

  For AUTH it runs checkprogram with the checkpassword interface
  (user name, password and a third field on file descriptor 3).  If
  checkprogram and subprogram succeed, the client may relay for the
  rest of the session, as if RELAYCLIENT were set, and the user name
  is recorded as TCPREMOTEINFO in the Received header.  For example,
  with checkpassword:

      qmail-smtpd mail.example.com /var/qmail/bin/checkpassword /bin/true

- Why: to let our own users send mail through our server from
  anywhere, with their password, without opening it to relaying.
- Source: Eric M. Johnston's qmail-auth-20010105, imported unmodified
  in #20.  The original archive is in `upstream/`, downloaded from the
  Internet Archive's copy of qmail.org (sha256
  2870fe605f1ce889c757de7d23544c88e81f4480996ea744981e5f7f9e708597;
  see `upstream/README`).  Public domain (README.auth).  `auth.patch` is applied to `src/`
  with only two context lines changed for netqmail 1.06 (`err_vrfy`
  and `smtp_rset` take an argument there); `base64.c` and `base64.h`
  are copied unchanged.  This is the same code panoptic.com has run
  since 2016.
- Behavior: AUTH is refused ("503 auth not available") unless the
  new arguments are given, so an existing qmail-smtpd setup keeps
  working as before.  Problems found reviewing the patch are fixed in
  the changes below.  qmail has no TLS, so passwords
  cross the network as plain text unless something in front of
  qmail-smtpd (a TLS proxy, or a port only reachable over a VPN)
  protects them.
- Tested: `tests/smtp-auth.sh` adds the checkpassword test user to
  the image and runs whole SMTP sessions through qmail-smtpd as
  qmaild, group nofiles: EHLO offers AUTH; relaying is refused before
  AUTH and allowed after AUTH PLAIN (with the response on the same
  line or the next) and AUTH LOGIN with the right password; a wrong
  password and an unknown user are refused and relaying stays
  refused; a second AUTH, AUTH inside a mail transaction, an unknown
  mechanism, a cancelled exchange and malformed base64 are refused;
  without the new arguments AUTH is not available.  The smoke, unit
  and checkpassword tests pass.

### SMTP AUTH: off unless configured

- What: qmail-smtpd offers AUTH in its EHLO reply, and accepts it,
  only when it is given all three arguments: hostname, checkprogram
  and subprogram.  Otherwise EHLO is netqmail's, and AUTH gets
  "503 auth not available".
- Why: as released, the patch advertises AUTH in every EHLO reply,
  even when qmail-smtpd has no program to check passwords with.
  Clients then try AUTH and fail, and an MX that was never meant to
  offer AUTH appears to.  With a hostname and checkprogram but no
  subprogram, every AUTH failed; now it isn't offered.  Without the
  arguments, main() also set childargs to point past the end of
  argv; it is now set only when they are present.
- Behavior: an unchanged netqmail setup (qmail-smtpd with no
  arguments) behaves exactly as netqmail 1.06.
- Tested: `tests/smtp-auth.sh` checks that EHLO offers no AUTH, and
  AUTH is refused, with no arguments and with no subprogram.  Those
  checks fail on the code before this change.

### SMTP AUTH: CRAM-MD5 removed

- What: qmail-smtpd no longer offers or accepts AUTH CRAM-MD5; only
  LOGIN and PLAIN.  AUTH CRAM-MD5 gets "504 auth type
  unimplemented".  The hostname argument is still required, so
  existing command lines keep working; it was only used to build the
  CRAM-MD5 challenge.
- Why: CRAM-MD5 can only be verified by a program that knows the
  user's password itself, not a hash of it.  checkpassword (which
  compares crypt() hashes) and checkldappassword (which binds to LDAP
  with the password) can't: for them the patch sends the challenge
  as the "password", so every CRAM-MD5 login fails, and with LDAP it
  also counts as a failed login against the account.  Clients that
  see CRAM-MD5 offered often prefer it to PLAIN, so offering it breaks
  logins that would otherwise work.  It also needs plaintext-
  equivalent password storage and MD5, and the IETF has recommended
  against it since 2008; with TLS in front, PLAIN is the better choice.
- Behavior: only LOGIN and PLAIN are offered.  A checkprogram that
  did support CRAM-MD5 (such as vpopmail's vchkpw) can no longer be
  used for it.
- Tested: `tests/smtp-auth.sh` checks that EHLO offers exactly
  `AUTH LOGIN PLAIN` and that AUTH CRAM-MD5 is refused without a
  challenge.  Those checks fail on the code before this change.

### SMTP AUTH: checkprogram's stderr goes to the log

- What: the checkprogram's standard error goes to qmail-smtpd's own
  standard error (normally the log), not to the SMTP client.
- Why: before running the checkprogram, the patch copied qmail-smtpd's
  network output onto its standard error, for the rest of the session.
  It did that only so the pipe it opens would land on file descriptor
  3, even if qmail-smtpd was started with stderr closed.  The side
  effect: anything the checkprogram (or, later in the session,
  qmail-queue) wrote to stderr was sent to the client in the middle of
  the SMTP conversation.  checkldappassword, for one, reports problems
  such as an unreachable LDAP server on stderr; those messages
  belong in the log, and they would also tell a stranger about our
  setup.  Now the child moves the pipe onto descriptor 3 itself, and
  qmail-smtpd's descriptors are left alone.
- Behavior: qmail-smtpd's stderr is netqmail's for the whole session.
  AUTH still works when qmail-smtpd is started with stderr closed.
- Tested: `tests/smtp-auth.sh` runs AUTH with a checkprogram that
  writes to stderr and fails: the client gets 535 and not the
  message, which appears on qmail-smtpd's stderr instead (both checks
  fail on the code before this change).  It also checks that AUTH
  succeeds with qmail-smtpd's stderr closed.

### SMTP AUTH: input handling

- What: three fixes to how the AUTH patch reads what the client sends.
  - Base64 that isn't a multiple of four characters is refused
    ("501 malformed auth input").  `b64decode()` looked at the second
    and third characters of the last group even when the input ended
    before them, reading up to two bytes past the end of its buffer.
    SASL always pads base64 (RFC 4648, RFC 4954), so real clients are
    unaffected.
  - AUTH LOGIN refuses a user name or password containing a 0 byte.
    The checkprogram reads 0-terminated fields, so a name like
    "user\0password" put the password in the user name field and
    the real password field after it was ignored.  It gave no access
    without the password, but the program checked something other
    than what the client typed.  (PLAIN already splits on 0 bytes,
    as its format requires.)
  - `if (r = b64decode(...) == 1)` assigned the result of the
    comparison, not of b64decode(), so an out-of-memory error from
    b64decode() was never noticed.  The parentheses are fixed, and
    qmail-smtpd.c includes base64.h.
- Behavior: well-formed AUTH exchanges are unchanged.
- Tested: a new unit test, `tests/unit/auth-base64.c`, puts each input
  at the very end of a readable page: unpadded input crashed the old
  decoder and is refused by the new one, while padded input still
  decodes.  `tests/smtp-auth.sh` checks that unpadded base64 and
  LOGIN fields containing a 0 byte get 501, where the old code
  accepted both, and that a PLAIN response with an authorization id
  still works.

### Mail taps: control/taps (qmail-tap 1.1)

- What: qmail-queue reads `control/taps`.  Each line is a POSIX
  extended regular expression, a colon, and an address:

      ^bob@example\.com$:archive@example.com
      !@example\.com$:outside@example.com

  If the message's sender or any recipient matches a line's regex
  (ignoring case), the line's address is added as an extra
  recipient.  A leading `!` negates the regex.  Lines are tried in
  order for each address, and a message is tapped at most once.
- Why: panoptic.com uses it to send copies of mail for some
  addresses to another mailbox.  It's done in qmail-queue, so it
  covers every message queued, from SMTP, local injection or
  forwarding alike.
- Source: Inter7's qmail-tap patch, version 1.1 (2005-06-06), which
  includes Evan Borgstrom's qregex.c.  The original is in
  `upstream/qmail-tap.diff`, from the Internet Archive's copy of
  inter7.com (sha256
  73d276207680ec4730cacd5ddda979957150db6d947a57ac08d175c11fdff398;
  see `upstream/README` for its license notes).  Applied to `src/`
  unchanged except for two hunks: `error.h` already includes
  `<errno.h>` in netqmail, so that hunk is dropped, and the
  qmail-queue.8 hunk is placed after netqmail's QMAILQUEUE
  paragraph.  This is the same code panoptic.com has run since 2011.
- Behavior: without `control/taps`, qmail-queue behaves as before.
  The extra recipient is added to the envelope only; the message
  itself is unchanged, so its recipients can't see the copy.
  Problems found reviewing the patch are fixed in the changes below.
- Tested: `tests/tap.sh` queues messages with qmail-queue in a
  container and reads back each queued envelope: no taps file leaves
  recipients unchanged; a matching recipient or sender adds the tap
  address; matching ignores case; a negated regex taps only when an
  address doesn't match; a later line's match adds that line's
  address; several matches add one copy only.  On the released 2.2.0
  image, the six cases that expect a tap fail.

### Mail taps: lines without a colon

- What: `tapcheck()` in qmail-queue skips a `control/taps` line that
  has no colon, and checks the end of the buffer before reading each
  byte instead of after.
- Why: the patch looked for the colon without stopping at the end of
  the line.  A line without one ran on into the next line: its regex
  was used with the next line's address, and the next line itself
  was skipped.  On the last line, the scan read one byte past the
  end of the file's buffer, and the tap address was taken from
  memory after it.  The file is written by the admin, so this can't
  be triggered remotely, but a typo in it shouldn't send mail to the
  wrong place.
- Tested: `tests/tap.sh` gains three cases.  A line without a colon
  followed by a valid line no longer borrows its address, and the
  valid line still works; both failed before the fix (CI run
  49746239488).  A line without a colon as the last line taps
  nothing; it passed before the fix too, because the bytes after the
  buffer happened to be zero, so the test can't show that
  out-of-bounds read.

### Mail taps: error handling

- What: qmail-queue exits 55 if `control/taps` exists but can't be
  read, and checks every memory allocation the tap code makes.
- Why: the patch exited 65 on a read failure, which qmail reports as
  "trouble creating files in queue"; 55 is qmail's code for "unable
  to read configuration", which tells the admin where to look.  Its
  stralloc calls ignored running out of memory, so a failed
  allocation could leave an address incomplete or compare against
  stale data.  Now they exit 51 ("out of memory"), removing any
  partly written queue files first, as qmail-queue does for its
  other errors.  The regex buffer in `tapcheck()` is reused instead
  of leaking a new one for every address.
- Tested: `tests/tap.sh` makes `control/taps` unreadable to qmailq
  and expects exit 55.  It got 65 before the fix (CI run
  49747047265).  The out-of-memory paths aren't tested: qmail's
  allocator serves small requests from a static pool, so they can't
  be made to fail reliably from outside.  They were checked by
  reading the code.

### Mail taps: declarations and an unused map

- What: qmail-queue.c includes `control.h` and `qregex.h` and
  declares `tapcheck()`, so the compiler checks those calls;
  `matchregex()` is called with its two arguments instead of three;
  the unused `maptap` constmap and its `constmap.o` link are removed;
  and the Makefile lists the headers qmail-queue.o now depends on.
- Why: the patch called `matchregex()` with an extra buffer argument
  it doesn't take.  That only worked because, without a prototype in
  scope, C doesn't check arguments.  `maptap` was built from the taps
  file and never used.
- Behavior: unchanged.  qmail-queue.c's compiler warnings go from 10
  back to netqmail's 7; the three removed are the implicit
  declarations of `control_readfile`, `tapcheck` and `matchregex`.
- Tested: `tests/tap.sh` passes unchanged; there's no behavior to
  show failing before.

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
