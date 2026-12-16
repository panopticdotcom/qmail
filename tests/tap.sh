#!/bin/sh
# Test control/taps in qmail-queue.  Run on the host, after building
# the image, with Docker or podman (see tools/engine):
#
#   docker build -t qmail .
#   sh tests/tap.sh qmail
#
# It runs tap-cases.sh in a container from the image.  The cases
# queue messages with qmail-queue (qmail-send isn't running, so they
# stay in the queue) and read back each message's envelope.
set -e
image=${1:-qmail}
dir=$(cd "$(dirname "$0")" && pwd)
engine=$(sh "$dir/../tools/engine")
"$engine" run --rm -v "$dir/tap-cases.sh:/tap-cases.sh:ro,Z" "$image" sh /tap-cases.sh
