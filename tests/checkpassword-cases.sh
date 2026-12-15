#!/bin/sh
# Cases for tests/checkpassword.sh; runs inside the test image.
cp=/var/qmail/bin/checkpassword
fail=0
check() { if [ "$1" = "$2" ]; then echo "  ok: $3"; else echo "  WRONG: $3 (got $1, want $2)"; fail=1; fi; }
# try USER PASSWORD PROGRAM...: feed USER\0PASSWORD\0timestamp\0 on fd 3
try() { u=$1; p=$2; shift 2; printf '%s\0%s\0%s\0' "$u" "$p" 0 | "$cp" "$@" 3<&0; }
good='correct horse battery staple'

if [ "$1" = not-nofiles ]; then
  try tester "$good" /bin/true 2>/dev/null; check $? 126 "a user outside group nofiles can't run it"
  [ $fail = 0 ] && echo "PASS: checkpassword (not nofiles)" || { echo "FAIL: checkpassword (not nofiles)"; exit 1; }
  exit 0
fi

out=$(try tester "$good" sh -c 'echo "$(id -un) $USER $HOME $(pwd)"'); rc=$?
check $rc 0 "the right password is accepted"
check "$out" "tester tester /home/tester /home/tester" "it runs the next program as the user, in their home"
try tester "$good" /bin/true; check $? 0 "qmail-smtpd's form (next program /bin/true) works"
try tester 'wrong password' /bin/true; check $? 1 "a wrong password is refused"
try tester '' /bin/true; check $? 1 "an empty password is refused"
try nosuchuser "$good" /bin/true; check $? 1 "an unknown user is refused"
out=$(try tester 'wrong' sh -c 'echo ran'); check "$out" "" "the next program doesn't run after a refusal"
[ $fail = 0 ] && echo "PASS: checkpassword" || { echo "FAIL: checkpassword"; exit 1; }
