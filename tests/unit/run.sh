#!/bin/sh
# Compile each tests/unit/*.c against qmail's own built libraries and
# run it.  A test passes if it exits 0 and is skipped if it exits 77;
# any other exit status, including a crash, is a failure.  A test can
# name extra objects to link in a line of its own:  /* link: x.o y.a */
#
# Tests that need several GB of memory run only when QMAIL_BIG_TESTS=1;
# otherwise they skip.  CI sets it only when run on demand.
#
# Run in the image's build stage, which has the compiled sources:
#
#   podman build --target build -t qmail-build .
#   podman run --rm -v "$PWD/tests:/tests:ro,Z" qmail-build sh /tests/unit/run.sh
cd /src || exit 1
fail=0
for t in /tests/unit/*.c; do
  name=$(basename "$t" .c)
  extra=$(sed -n 's|^/\* link: \(.*\) \*/$|\1|p' "$t")
  if ! cc -O2 -I. -o "/tmp/$name" "$t" $extra \
      stralloc.a substdio.a alloc.a str.a error.a 2>"/tmp/$name.err"; then
    echo "FAIL: $name (does not compile)"; cat "/tmp/$name.err"; fail=1
    continue
  fi
  "/tmp/$name"; rc=$?
  case $rc in
    0) echo "PASS: $name" ;;
    77) echo "SKIP: $name" ;;
    *) echo "FAIL: $name (exit $rc)"; fail=1 ;;
  esac
done
exit $fail
