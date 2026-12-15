#!/bin/sh
# Test checkldappassword against a throwaway OpenLDAP server
# (tests/ldap/).  Run on the host, after building the image:
#
#   podman build -t qmail .
#   sh tests/checkldappassword.sh qmail
#
# It makes a test CA and a server certificate for localhost and
# 127.0.0.1, plus a second, unrelated CA; starts the server; and runs
# checkldappassword-cases.sh as qmaild in a container sharing the
# server's network, so the server is at 127.0.0.1.
set -e
image=${1:-qmail}
dir=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
srv=qmail-ldap-test-$$
cleanup() {
  podman rm -f "$srv" >/dev/null 2>&1 || true
  podman rmi -f qmail-ldap-test-server qmail-checkldappassword-test >/dev/null 2>&1 || true
  rm -rf "$tmp"
}
trap cleanup EXIT

cd "$tmp"
mkdir server client
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=test-ca \
  -keyout ca.key -out client/ca.crt 2>/dev/null
openssl req -newkey rsa:2048 -nodes -subj /CN=localhost \
  -keyout server/server.key -out server.csr 2>/dev/null
printf 'subjectAltName=DNS:localhost,IP:127.0.0.1\n' > san.ext
openssl x509 -req -in server.csr -CA client/ca.crt -CAkey ca.key \
  -CAcreateserial -days 2 -extfile san.ext -out server/server.crt 2>/dev/null
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=other-ca \
  -keyout other.key -out client/other-ca.crt 2>/dev/null
cp client/ca.crt server/
chmod 644 server/server.key
cp "$dir"/ldap/* server/
cp "$dir/checkldappassword-cases.sh" client/
cat > client/Containerfile <<END
FROM $image
COPY ca.crt other-ca.crt checkldappassword-cases.sh /test/
RUN cp /var/qmail/bin/checkldappassword /test/checkldappassword-setuid && \\
    chmod 4755 /test/checkldappassword-setuid
END

podman build -q -t qmail-ldap-test-server server >/dev/null
podman build -q -t qmail-checkldappassword-test client >/dev/null
podman run -d --name "$srv" qmail-ldap-test-server >/dev/null
i=0
until podman exec "$srv" ldapwhoami -x -H ldap://127.0.0.1:3389 >/dev/null 2>&1 &&
      podman exec "$srv" ldapwhoami -x -H ldap://127.0.0.1 >/dev/null 2>&1; do
  i=$((i + 1)); [ $i -lt 30 ] || { echo "FAIL: test LDAP server didn't start"; podman logs "$srv"; exit 1; }
  sleep 1
done

# The server really does accept a DN with an empty password (as
# anonymous): checkldappassword must refuse it itself.
who=$(podman exec "$srv" ldapwhoami -x -H ldap://127.0.0.1:3389 \
  -D uid=tester,ou=People,dc=example,dc=test -w '' 2>&1) || true
if [ "$who" = anonymous ]; then
  echo "  ok: the test server accepts an empty password as anonymous"
else
  echo "FAIL: the test server should accept an empty password: $who"; exit 1
fi

podman run --rm --user qmaild:nofiles --network "container:$srv" \
  qmail-checkldappassword-test sh /test/checkldappassword-cases.sh
