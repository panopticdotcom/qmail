#!/bin/sh
# Compile each tests/unit/*.c against qmail's own built libraries and
# run it.  A test passes if it exits 0; any other exit status,
# including a crash, is a failure.
#
# Run in the image's build stage, which has the compiled sources:
#
#   podman build --target build -t qmail-build .
#   podman run --rm -v "$PWD/tests:/tests:ro,Z" qmail-build sh /tests/unit/run.sh
cd /src || exit 1
fail=0
for t in /tests/unit/*.c; do
  name=$(basename "$t" .c)
  if ! cc -O2 -I. -o "/tmp/$name" "$t" \
      stralloc.a substdio.a alloc.a str.a error.a 2>"/tmp/$name.err"; then
    echo "FAIL: $name (does not compile)"; cat "/tmp/$name.err"; fail=1
    continue
  fi
  "/tmp/$name"; rc=$?
  if [ $rc -eq 0 ]; then echo "PASS: $name"; else echo "FAIL: $name (exit $rc)"; fail=1; fi
done
exit $fail
