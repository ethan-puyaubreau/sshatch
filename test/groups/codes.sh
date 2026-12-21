# shellcheck shell=bash
# Scenario 3: requirement R7.
install_a && start_a || exit 1

CODES=000000 session hatch status
check 3 "wrong code refused over SSH" all "has 'Password:'" "hasnt 'latency'"

fresh
CODES=$CODE session hatch status
check 3 "right code accepted over SSH" has 'node-a.*online'
web 1
check 3 "code used over SSH, refused by the web door" all "has 'already used'" "hasnt 'latency'"

fresh
web 1
check 3 "right code accepted by the web door, then passphrase, then target" all "has 'Enter passphrase'" "has 'LANDED=node-a'"
CODES=$CODE session hatch status
check 3 "code used by the web door, refused over SSH" all "has 'already used'" "hasnt 'latency'"

fresh
OUT=$(in_a bash -c 'for i in 1 2 3 4 5 6 7 8; do { printf "%s\0" "$1" | /usr/local/lib/sshatch/totp >/dev/null && echo accepted; } & done; wait' _ "$CODE")
check 3 "the same code given eight times at once: accepted once" times 1 accepted

CODE=123456
web 1
check 3 "wrong code refused by the web door" all "has 'Refused'" "hasnt 'latency'"
