#!/bin/sh
# Cases for tests/smtp-auth.sh; runs inside the test image as
# qmaild:nofiles.  Each case feeds qmail-smtpd a whole SMTP session on
# standard input and checks the replies.
Q=/var/qmail
fail=0
good='correct horse battery staple'
b64() { printf "$1" | base64 -w0; }
# smtpd [ARGS...]: run qmail-smtpd with the session on stdin, replies
# (CRs removed) on stdout
smtpd() { env - TCPREMOTEIP=192.0.2.1 TCPLOCALIP=192.0.2.25 $Q/bin/qmail-smtpd "$@" | tr -d '\r'; }
auth() { smtpd mail.example.test $Q/bin/checkpassword /bin/true; }
# has NAME PATTERN: the last session's replies include a line matching PATTERN
has() { if printf '%s\n' "$out" | grep -q -E "$2"; then echo "  ok: $1"; else echo "  WRONG: $1"; printf '%s\n' "$out" | sed 's/^/      /'; fail=1; fi; }
# count NAME PATTERN N: exactly N reply lines match PATTERN
count() { n=$(printf '%s\n' "$out" | grep -c -E "$2"); if [ "$n" = "$3" ]; then echo "  ok: $1"; else echo "  WRONG: $1 ($n, want $3)"; printf '%s\n' "$out" | sed 's/^/      /'; fail=1; fi; }
hasnt() { if printf '%s\n' "$out" | grep -q -E "$2"; then echo "  WRONG: $1"; printf '%s\n' "$out" | sed 's/^/      /'; fail=1; else echo "  ok: $1"; fi; }
relay='RCPT TO:<someone@elsewhere.test>'

out=$(printf 'EHLO client.test\r\nMAIL FROM:<a@client.test>\r\n%s\r\nQUIT\r\n' "$relay" | auth)
has "EHLO offers AUTH LOGIN and PLAIN, and nothing else" '^250-AUTH LOGIN PLAIN$'
has "without AUTH, relaying is refused" "^553 sorry, that domain isn't in my list of allowed rcpthosts"

out=$(printf 'EHLO client.test\r\nAUTH PLAIN %s\r\nMAIL FROM:<a@client.test>\r\n%s\r\nQUIT\r\n' "$(b64 "\0tester\0$good")" "$relay" | auth)
has "AUTH PLAIN with the right password is accepted" '^235 '
count "after AUTH, relaying is allowed (MAIL and RCPT both 250)" '^250 ok$' 2

out=$(printf 'EHLO client.test\r\nAUTH PLAIN\r\n%s\r\nQUIT\r\n' "$(b64 "\0tester\0$good")" | auth)
has "AUTH PLAIN with the response on its own line is accepted" '^235 '

out=$(printf 'EHLO client.test\r\nAUTH LOGIN\r\n%s\r\n%s\r\nMAIL FROM:<a@client.test>\r\n%s\r\nQUIT\r\n' "$(b64 tester)" "$(b64 "$good")" "$relay" | auth)
has "AUTH LOGIN prompts for the user name" '^334 VXNlcm5hbWU6$'
has "AUTH LOGIN with the right password is accepted" '^235 '
count "after AUTH LOGIN, relaying is allowed (MAIL and RCPT both 250)" '^250 ok$' 2

out=$(printf 'EHLO client.test\r\nAUTH PLAIN %s\r\nMAIL FROM:<a@client.test>\r\n%s\r\nQUIT\r\n' "$(b64 "\0tester\0wrong password")" "$relay" | auth)
has "a wrong password is refused" '^535 '
has "after a refused AUTH, relaying is still refused" '^553 '

out=$(printf 'EHLO client.test\r\nAUTH PLAIN %s\r\nQUIT\r\n' "$(b64 "\0nosuchuser\0$good")" | auth)
has "an unknown user is refused" '^535 '

out=$(printf 'EHLO client.test\r\nAUTH PLAIN %s\r\nAUTH PLAIN %s\r\nQUIT\r\n' "$(b64 "\0tester\0$good")" "$(b64 "\0tester\0$good")" | auth)
has "a second AUTH is refused" "^503 you're already authenticated"

out=$(printf 'EHLO client.test\r\nMAIL FROM:<a@client.test>\r\nAUTH PLAIN %s\r\nQUIT\r\n' "$(b64 "\0tester\0$good")" | auth)
has "AUTH inside a mail transaction is refused" '^503 no auth during mail transaction'

out=$(printf 'EHLO client.test\r\nAUTH NOSUCHMECH\r\nQUIT\r\n' | auth)
has "an unknown mechanism is refused" '^504 '

out=$(printf 'EHLO client.test\r\nAUTH CRAM-MD5\r\nQUIT\r\n' | auth)
has "CRAM-MD5 is refused as unimplemented" '^504 auth type unimplemented'
hasnt "CRAM-MD5 sends no challenge" '^334 '

out=$(printf 'EHLO client.test\r\nAUTH LOGIN\r\n*\r\nQUIT\r\n' | auth)
has "the client can cancel with *" '^501 auth exchange cancelled'

out=$(printf 'EHLO client.test\r\nAUTH PLAIN !!!!\r\nQUIT\r\n' | auth)
has "malformed base64 is refused" '^501 malformed auth input'

out=$(printf 'EHLO client.test\r\nAUTH PLAIN %s\r\nQUIT\r\n' "$(b64 "a\0tester\0$good" | tr -d =)" | auth)
has "base64 without its padding is refused" '^501 malformed auth input'
out=$(printf 'EHLO client.test\r\nAUTH PLAIN %s\r\nQUIT\r\n' "$(b64 "a\0tester\0$good")" | auth)
has "...and accepted with it (authorization id a, ignored)" '^235 '

# A user name with a 0 byte in it would put the rest of the name where
# checkprogram expects the password.
out=$(printf 'EHLO client.test\r\nAUTH LOGIN\r\n%s\r\n%s\r\nQUIT\r\n' "$(b64 "tester\0$good")" "$(b64 x)" | auth)
has "a LOGIN user name containing a 0 byte is refused" '^501 malformed auth input'
hasnt "...and not accepted with the password hidden in it" '^235 '
out=$(printf 'EHLO client.test\r\nAUTH LOGIN\r\n%s\r\n%s\r\nQUIT\r\n' "$(b64 tester)" "$(b64 "$good\0x")" | auth)
has "a LOGIN password containing a 0 byte is refused" '^501 malformed auth input'

out=$(printf 'EHLO client.test\r\nAUTH PLAIN %s\r\nQUIT\r\n' "$(b64 "\0tester\0$good")" | smtpd)
has "without the new arguments, AUTH is not available" '^503 auth not available'
hasnt "without the new arguments, EHLO doesn't offer AUTH" '^250-AUTH'
has "without the new arguments, EHLO is netqmail's" '^250-PIPELINING$'

out=$(printf 'EHLO client.test\r\nAUTH PLAIN %s\r\nQUIT\r\n' "$(b64 "\0tester\0$good")" | smtpd mail.example.test $Q/bin/checkpassword)
hasnt "with no subprogram, EHLO doesn't offer AUTH" '^250-AUTH'
has "with no subprogram, AUTH is not available" '^503 auth not available'

# A checkprogram's error messages go to qmail-smtpd's stderr (the log),
# not to the client.
plain=$(b64 "\0tester\0$good")
out=$(printf 'EHLO client.test\r\nAUTH PLAIN %s\r\nQUIT\r\n' "$plain" | \
  env - TCPREMOTEIP=192.0.2.1 $Q/bin/qmail-smtpd mail.example.test sh -c 'echo checkprogram-error >&2; exit 1' 2>/tmp/err | tr -d '\r')
hasnt "the checkprogram's stderr doesn't reach the client" 'checkprogram-error'
has "a failing checkprogram means 535" '^535 '
if grep -q checkprogram-error /tmp/err; then echo "  ok: the checkprogram's stderr goes to qmail-smtpd's stderr"; else echo "  WRONG: the checkprogram's stderr goes to qmail-smtpd's stderr"; fail=1; fi
out=$(printf 'EHLO client.test\r\nAUTH PLAIN %s\r\nQUIT\r\n' "$plain" | \
  env - TCPREMOTEIP=192.0.2.1 $Q/bin/qmail-smtpd mail.example.test $Q/bin/checkpassword /bin/true 2>&- | tr -d '\r')
has "AUTH works when qmail-smtpd runs with stderr closed" '^235 '

[ $fail = 0 ] && echo "PASS: smtp-auth" || { echo "FAIL: smtp-auth"; exit 1; }
