# shellcheck shell=bash
# shellcheck disable=SC2016
# Scenarios 6 and 11: requirement R3.
install_a && start_a || exit 1

# The account "verbatim" returns, in base64, the exact string that reached the target.
sent='printf "%s|" "a  b" '"'c;d'"' "$(hostname)" `id -un` $HOME \\x -- *  ; echo "é" && false || exit 3 '
hatch "verbatim -- $sent"
check 6 "remote command: byte for byte the same on the target" line "$(printf %s "$sent" | base64 -w 0)"

hatch 'node-a -- printf "%s|" "a  b" '"'c;d'"' "$(hostname)" $((6*7)); echo'
check 6 "quotes, ; and \$() are evaluated on the target only" has '^a  b\|c;d\|node-a\|42\|$'

hatch 'node-a -- echo ran on $(hostname); exit 37'
check 11 "remote command fails: its exit code, no retry elsewhere" all "status 37" "times 1 '^ran on'" "has '^ran on node-a'"

# The sshd process of the session is the parent of the remote shell.
hatch 'node-a -- echo ran on $(hostname); sleep 1; kill -9 $PPID; sleep 5'
check 11 "link lost during a command: 255, no retry elsewhere" all "status 255" "times 1 '^ran on'" "hasnt 'node-b'"
