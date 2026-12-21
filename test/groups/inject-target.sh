# shellcheck shell=bash
# Scenario 5, continued: what follows "--", the menu, and a longer list given directly to the restricted shell.
install_a && start_a || exit 1
clean() { in_a sh -c 'test ! -e /tmp/pwned && test ! -e /run/sshatch/home/pwned'; }
option='-oProxyCommand=id>/tmp/pwned'

hatch "verbatim -- $option"
check 5 "after --, an option is the text of the remote command" all clean 'line "$(printf %s "$option" | base64 -w 0)"'

fresh
# shellcheck disable=SC2016
CODES=$CODE CHOICES="$option"' $(id>/tmp/pwned) ;id>/tmp/pwned a[$(id>/tmp/pwned)] 99' session hatch
check 5 "menu: hostile choices are unknown choices" all clean "times 5 'unknown choice'"

# Same shell, same account, without the login: many cases in a few seconds.
restricted() { OUT=$(as_account /usr/local/lib/sshatch/shell "$@" 2>&1 </dev/null); RC=$?; }
refused() { status 126 && has '^sshatch: usage:' && clean; }
restricted -c 'status --json'
check 5 "(control: the restricted shell does answer when called this way)" all "status 0" "has '\"name\":\"node-a\"'"
wrong=0
while IFS= read -r line; do
  restricted -c "$line"
  if ! refused; then echo "    not refused (status $RC): $line"; wrong=$((wrong + 1)); fi
done <<'CASES'
node-a -E /tmp/pwned
node-a -E/tmp/pwned
node-a -w0:0
node-a;id>/tmp/pwned
node-a$(id>/tmp/pwned)
node-a`id>/tmp/pwned`
node-a|tee /tmp/pwned
status;id>/tmp/pwned
status --json;id>/tmp/pwned
status --json -- id
auto servers -oProxyCommand=id>/tmp/pwned
auto -oProxyCommand=id>/tmp/pwned
-oProxyCommand=id>/tmp/pwned node-a
-- node-a
 node-a
node-a  -- id
node-a --
node-a --id
../node-a
NODE-A
root@node-a
nope
nope -- id
--json
CASES
OUT="$wrong not refused"
check 5 "24 hostile command lines refused by the restricted shell" has '^0 '
restricted -c $'node-a\nid>/tmp/pwned'
check 5 "line break in a command line refused" refused
restricted -x -c 'id>/tmp/pwned'
check 5 "extra arguments to the shell refused" refused
