#!/bin/sh
# Smoke test: run inside the image as root.  Starts qmail-send with
# Maildir delivery, injects one message to a local user, and checks
# that it arrives in the user's Maildir, owned by that user.
#
#   docker run --rm -v "$PWD/tests:/tests:ro,Z" qmail sh /tests/smoke-local-delivery.sh
set -e
Q=/var/qmail
echo mail.example.test > $Q/control/me
echo example.test > $Q/control/locals
useradd -m tester
$Q/bin/maildirmake /home/tester/Maildir
chown -R tester: /home/tester/Maildir

env - PATH=$Q/bin:/usr/bin:/bin qmail-start ./Maildir/ cat > /tmp/qmail.log 2>&1 &
sleep 1
printf 'To: tester@example.test\nSubject: smoke test\n\nhello\n' | $Q/bin/qmail-inject

i=0
while [ $i -lt 10 ]; do
  f=$(ls /home/tester/Maildir/new)
  [ -n "$f" ] && break
  sleep 1; i=$((i + 1))
done
f=/home/tester/Maildir/new/$f
if [ -f "$f" ] && grep -q '^hello$' "$f" && [ "$(stat -c %U "$f")" = tester ]; then
  echo "PASS: delivered to $f"
else
  echo "FAIL"; cat /tmp/qmail.log; exit 1
fi
