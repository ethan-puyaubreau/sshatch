#!/usr/bin/env bash
# Known vulnerabilities of the image that have a fix, from the severity "high". Needs Docker only.
cd "$(dirname "$0")/.." || exit 1
export MSYS_NO_PATHCONV=1
{ docker create --name sshatch-scan -v /var/run/docker.sock:/var/run/docker.sock \
    anchore/grype@sha256:4a04a5aa499cf7b31034a7a64adc098d642ab35b76535db878503dfacf8e9a77 \
    docker:sshatch:local -c /.grype.yaml --only-fixed --fail-on high -q \
  && docker cp -q .grype.yaml sshatch-scan:/.grype.yaml; } >/dev/null || exit 1
docker start -a sshatch-scan
status=$?
docker rm sshatch-scan >/dev/null
exit "$status"
