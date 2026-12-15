#!/bin/sh
# Cases for tests/checkldappassword.sh; runs as qmaild in a container
# sharing the test LDAP server's network.
cl=/var/qmail/bin/checkldappassword
good='correct horse battery staple'
fail=0
check() { if [ "$1" = "$2" ]; then echo "  ok: $3"; else echo "  WRONG: $3 (got $1, want $2)"; fail=1; fi; }
# try USER PASSWORD COMMAND...: feed USER\0PASSWORD\0timestamp\0 on fd 3
try() { u=$1; p=$2; shift 2; printf '%s\0%s\0%s\0' "$u" "$p" 0 | "$@" 3<&0 2>/dev/null; }
ran() { echo ran; }

export LDAP_USER_DN='uid=%u,ou=People,dc=example,dc=test'
export LDAP_CA_FILE=/test/ca.crt
export LDAP_TIMEOUT=5
# 127.0.0.1, not localhost: for "localhost" OpenLDAP checks the
# certificate against the machine's own host name instead.
S=ldaps://127.0.0.1

out=$(LDAP_URI=$S try tester "$good" $cl sh -c 'echo ran'); rc=$?
check $rc 0 "ldaps: the right password is accepted"
check "$out" ran "ldaps: the next program runs"
out=$(LDAP_URI=$S try tester 'wrong' $cl sh -c 'echo ran'); rc=$?
check $rc 1 "a wrong password is refused"
check "$out" "" "the next program doesn't run after a refusal"
LDAP_URI=$S try tester '' $cl true; check $? 1 "an empty password is refused"
LDAP_URI=$S try nosuchuser "$good" $cl true; check $? 1 "an unknown user is refused"
for u in 'tester,ou=People' '*' 'tester)' '' '-tester' 'test er' 'tester@example.test' "$(printf 'x%.0s' $(seq 65))"; do
  LDAP_URI=$S try "$u" "$good" $cl true; check $? 1 "user name '$u' is refused"
done

LDAP_URI=ldap://127.0.0.1 try tester "$good" $cl true; check $? 0 "ldap:// with StartTLS works"
LDAP_URI=ldap://127.0.0.1:3389 try tester "$good" $cl true; check $? 111 "ldap:// to a server without TLS fails (temporary)"
LDAP_INSECURE_NO_TLS=1 LDAP_URI=ldap://127.0.0.1:3389 try tester "$good" $cl true; check $? 0 "LDAP_INSECURE_NO_TLS=1 allows ldap:// without TLS"
LDAP_INSECURE_NO_TLS=1 LDAP_URI=ldap://127.0.0.1:3389 try tester wrong $cl true; check $? 1 "... and still refuses a wrong password"
LDAP_INSECURE_NO_TLS=yes LDAP_URI=ldap://127.0.0.1:3389 try tester "$good" $cl true; check $? 111 "only LDAP_INSECURE_NO_TLS=1 turns TLS off"

LDAP_CA_FILE=/test/other-ca.crt LDAP_URI=$S try tester "$good" $cl true; check $? 111 "an untrusted certificate fails"
LDAP_CA_FILE=/test/other-ca.crt LDAP_URI=ldap://127.0.0.1 try tester "$good" $cl true; check $? 111 "an untrusted certificate fails with StartTLS too"
LDAP_URI=ldaps://127.0.0.2 try tester "$good" $cl true; check $? 111 "a certificate for another host name fails"
LDAPTLS_REQCERT=never LDAP_CA_FILE=/test/other-ca.crt LDAP_URI=$S try tester "$good" $cl true; check $? 111 "OpenLDAP's LDAPTLS_REQCERT=never is ignored"
LDAP_URI=ldaps://127.0.0.1:9 try tester "$good" $cl true; check $? 111 "an unreachable server is a temporary failure"

try tester "$good" env -u LDAP_URI $cl true; check $? 111 "LDAP_URI unset fails"
LDAP_URI=http://127.0.0.1 try tester "$good" $cl true; check $? 111 "a non-LDAP URI fails"
LDAP_URI="$S $S" try tester "$good" $cl true; check $? 111 "more than one URI fails"
for t in 'uid=tester,ou=People,dc=example,dc=test' 'uid=%u,cn=%u' 'uid=%s'; do
  LDAP_USER_DN=$t LDAP_URI=$S try tester "$good" $cl true; check $? 111 "LDAP_USER_DN '$t' fails"
done
LDAP_TIMEOUT=0 LDAP_URI=$S try tester "$good" $cl true; check $? 111 "LDAP_TIMEOUT=0 fails"

LDAP_URI=$S try tester "$good" /test/checkldappassword-setuid true; check $? 111 "a setuid copy refuses to run"
LDAP_URI=$S try tester "$good" $cl; check $? 2 "no next program is misuse"
printf 'tester\0' | LDAP_URI=$S $cl true 3<&0 2>/dev/null; check $? 2 "input without a password is misuse"

[ $fail = 0 ] && echo "PASS: checkldappassword" || { echo "FAIL: checkldappassword"; exit 1; }
