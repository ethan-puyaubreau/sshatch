# shellcheck shell=bash
# Scenarios 1, 2 and 8.
install_a && start_a || exit 1

fresh
CODES=$CODE CHOICES=1 session hatch
check 1 "key and code: menu, then target" all \
  "has 'instance a'" "has '1  .*node-a +servers +.*online'" "has 'ghost.*offline'" "has '^LANDED=node-a'" "status 0"

ssh-keygen -q -t ed25519 -N '' -f "$WORK/intruder"
CODES=000000 run ssh -F ../examples/ssh_config -i "$WORK/intruder" -o "UserKnownHostsFile=$WORK/known_hosts" hatch
check 2 "unknown key: refused before the code is asked" all "has 'Permission denied \(publickey\)'" "hasnt 'Password:'"

agents() { in_a sh -c 'cat /proc/[0-9]*/comm' | grep -c '^ssh-agent'; }
fresh
(CODES=$CODE CHOICES=1 HOLD=50 session hatch; echo "$OUT" > "$WORK/first.log") &
first=$!
sleep 8
opened=$(agents)
hatch node-b -- hostname
check 8 "second session while the first is open: passphrase asked again" all \
  "((opened == 1))" "has 'Enter passphrase for'" "has '^node-b$'" "kill -0 $first"
wait "$first"
sleep 11   # ssh-agent checks every ten seconds that its session is alive
OUT="agents left: $(agents)"
check 8 "no agent left after the sessions" has ': 0$'
