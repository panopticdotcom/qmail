#!/bin/sh
# Cases for tests/tap.sh, run as root in a container from the image.
# Each case writes control/taps, queues one message with qmail-queue,
# and compares the queued envelope's recipients with what's expected.
Q=/var/qmail
fail=0
printf 'Subject: tap test\n\nbody\n' > /tmp/msg

# queue SENDER RCPT...: queue a message, print its envelope recipients
# one per line, sorted, and empty the queue again.
queue() {
  sender=$1; shift
  { printf 'F%s\0' "$sender"; for r in "$@"; do printf 'T%s\0' "$r"; done; printf '\0'; } > /tmp/env
  $Q/bin/qmail-queue < /tmp/msg 1< /tmp/env
  rc=$?
  if [ $rc -ne 0 ]; then echo "qmail-queue exit $rc"; return; fi
  f=$(find $Q/queue/todo -type f | head -1)
  tr '\0' '\n' < "$f" | sed -n 's/^T//p' | sort
  find $Q/queue/todo $Q/queue/mess $Q/queue/intd $Q/queue/pid -type f -exec rm -f {} +
}

# check NAME EXPECTED SENDER RCPT...: EXPECTED is the recipients,
# space-separated, in sorted order.
check() {
  name=$1; want=$2; shift 2
  got=$(queue "$@" | tr '\n' ' ' | sed 's/ $//')
  if [ "$got" = "$want" ]; then echo "PASS: $name"
  else echo "FAIL: $name: want [$want] got [$got]"; fail=1; fi
}

taps() { printf '%s\n' "$@" > $Q/control/taps; }

rm -f $Q/control/taps
check "no taps file: recipients unchanged" \
  "bob@example.test" alice@example.test bob@example.test

taps '^bob@example\.test$:archive@example.test'
check "recipient matches: archive added" \
  "archive@example.test bob@example.test" alice@example.test bob@example.test
check "no match: recipients unchanged" \
  "carol@example.test" alice@example.test carol@example.test

taps '^alice@:archive@example.test'
check "sender matches: archive added" \
  "archive@example.test bob@example.test" alice@example.test bob@example.test

taps 'BOB@EXAMPLE\.TEST:archive@example.test'
check "matching ignores case" \
  "archive@example.test bob@example.test" alice@example.test bob@example.test

taps '!@example\.test$:archive@example.test'
check "negated regex: a recipient outside example.test is tapped" \
  "archive@example.test dave@elsewhere.test" alice@example.test dave@elsewhere.test
check "negated regex: all addresses inside, not tapped" \
  "bob@example.test" alice@example.test bob@example.test

taps '^nobody@:first@example.test' '^bob@:second@example.test'
check "second line matches: its address is added" \
  "bob@example.test second@example.test" alice@example.test bob@example.test

taps '@example\.test$:archive@example.test'
check "several matches: one copy only" \
  "archive@example.test bob@example.test carol@example.test" alice@example.test bob@example.test carol@example.test

taps '^bob@'
check "line without a colon (last line): ignored" \
  "bob@example.test" alice@example.test bob@example.test

taps '^bob@' '^nobody@:archive@example.test'
check "line without a colon: doesn't take the next line's address" \
  "bob@example.test" alice@example.test bob@example.test

taps '^bob@' '^carol@:archive@example.test'
check "line without a colon: the next line still works" \
  "archive@example.test carol@example.test" alice@example.test carol@example.test

# qmail-queue runs as qmailq, so a taps file it can't read stands in
# for any read failure.  qmail reports 55 as "unable to read
# configuration".
taps '^bob@:archive@example.test'
chmod 000 $Q/control/taps
got=$(queue alice@example.test bob@example.test)
if [ "$got" = "qmail-queue exit 55" ]; then echo "PASS: unreadable taps file: exit 55"
else echo "FAIL: unreadable taps file: want [qmail-queue exit 55] got [$got]"; fail=1; fi

rm -f $Q/control/taps
exit $fail
