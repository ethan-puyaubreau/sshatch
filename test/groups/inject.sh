# shellcheck shell=bash
# Scenario 5: requirement R2. The marker is a file on the bastion: if it exists, something typed had an effect there.
install_a && start_a || exit 1
clean() { in_a sh -c 'test ! -e /tmp/pwned && test ! -e /run/sshatch/home/pwned'; }

hatch 'node-a -oProxyCommand=id>/tmp/pwned'
check 5 "node-a -oProxyCommand=...: refused" all clean "has 'command refused'" "status 126"
hatch 'node-a -L 9999:node-b:22'
check 5 "node-a -L ...: refused" all clean "has 'command refused'" "status 126"
hatch 'node-a -F /tmp/pwned'
check 5 "node-a -F ...: refused" all clean "has 'command refused'" "status 126"
hatch -- -x
check 5 "target named -x: refused" all clean "has 'command refused'" "status 126"
hatch 'auto -- -oProxyCommand=id>/tmp/pwned'
check 5 "auto -- -oProxyCommand=...: refused" all clean "has 'auto refuses a command'" "status 126"
