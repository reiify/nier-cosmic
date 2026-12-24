#!/bin/sh
# Builds the Quickshell bundle in a container and puts it into packaging/out. Needs Docker, about 6 GB for the time of the build.
set -eu  # stops with an error when the build fails
cd "$(dirname "$(readlink -f "$0")")"
args=$(sed -n 's/^\([A-Z_0-9]*\)=\(.*\)$/--build-arg \1=\2/p' versions | tr '\n' ' ')
# shellcheck disable=SC2086
DOCKER_BUILDKIT=1 docker build $args --progress=plain --output type=local,dest=out .
cat out/SHA256SUMS
