#!/bin/sh
# Test checkpassword as qmail-smtpd runs it: as qmaild, group nofiles,
# against a test user in the image's own /etc/shadow.  Run on the host,
# after building the image, with Docker or podman (see tools/engine):
#
#   docker build -t qmail .
#   sh tests/checkpassword.sh qmail
#
# It adds a layer with the test user (password "correct horse battery
# staple", stored as a SHA-512 crypt hash) and runs
# checkpassword-cases.sh in it.
set -e
image=${1:-qmail}
dir=$(cd "$(dirname "$0")" && pwd)
engine=$(sh "$dir/../tools/engine")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$dir/checkpassword-cases.sh" "$tmp/"
cat > "$tmp/Dockerfile" <<END
FROM $image
RUN useradd -m tester && \\
    usermod -p '\$6\$panopticqmailtst\$E.WNBfVKP1dXrJNrtiHjOcJtatXa747D7QWVG8RLiIYvP1THNvB0ifU39mJg1ycQyCdrtmN/HZpZ.JQNZD8Tr0' tester
COPY checkpassword-cases.sh /checkpassword-cases.sh
END
"$engine" build -q -t qmail-checkpassword-test "$tmp" >/dev/null
"$engine" run --rm --user qmaild:nofiles qmail-checkpassword-test sh /checkpassword-cases.sh
"$engine" run --rm --user qmailr:qmail qmail-checkpassword-test sh /checkpassword-cases.sh not-nofiles
"$engine" rmi -f qmail-checkpassword-test >/dev/null
