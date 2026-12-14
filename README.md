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
- `Dockerfile`, `container/`: the container build.
- `tests/`: tests run against a built image.
- `.github/`: continuous integration and releases.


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
