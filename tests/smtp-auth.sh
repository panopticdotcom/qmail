#!/bin/sh
# Test SMTP AUTH in qmail-smtpd, run as qmail runs it: as qmaild,
# group nofiles, with checkpassword checking a test user in the
# image's own /etc/shadow.  Run on the host, after building the
# image, with Docker or podman (see tools/engine):
#
#   docker build -t qmail .
#   sh tests/smtp-auth.sh qmail
#
# It adds a layer with the test user (the same one as
# tests/checkpassword.sh), control files for mail.example.test, and
# runs smtp-auth-cases.sh in it.
set -e
image=${1:-qmail}
dir=$(cd "$(dirname "$0")" && pwd)
engine=$(sh "$dir/../tools/engine")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$dir/smtp-auth-cases.sh" "$tmp/"
cat > "$tmp/Dockerfile" <<END
FROM $image
RUN useradd -m tester && \\
    usermod -p '\$6\$panopticqmailtst\$E.WNBfVKP1dXrJNrtiHjOcJtatXa747D7QWVG8RLiIYvP1THNvB0ifU39mJg1ycQyCdrtmN/HZpZ.JQNZD8Tr0' tester && \\
    echo mail.example.test > /var/qmail/control/me && \\
    echo example.test > /var/qmail/control/rcpthosts
COPY smtp-auth-cases.sh /smtp-auth-cases.sh
END
"$engine" build -q -t qmail-smtp-auth-test "$tmp" >/dev/null
"$engine" run --rm --user qmaild:nofiles qmail-smtp-auth-test sh /smtp-auth-cases.sh
"$engine" rmi -f qmail-smtp-auth-test >/dev/null
