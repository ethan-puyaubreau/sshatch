# shellcheck shell=bash
# Scenario 7.
install_a && start_a || exit 1

hatch bash
check 7 "bash: refused" all "has 'unknown target'" "status 126"

fresh
CODES=$CODE run scp -O "${SSH_OPTS[@]}" /etc/hostname hatch:/tmp/x
check 7 "scp (old protocol): refused" all "has 'command refused'" "! in_a test -e /tmp/x"

fresh
CODES=$CODE run sftp "${SSH_OPTS[@]}" hatch
check 7 "sftp, and scp with the new protocol: refused" all "has 'subsystem request failed'" "hasnt 'sftp>'"

fresh
CODES=$CODE session -o ExitOnForwardFailure=yes -R 9998:node-a:22 hatch
check 7 "remote port forwarding: refused" all "has 'remote port forwarding failed'" "hasnt latency"
