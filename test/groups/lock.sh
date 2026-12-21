# shellcheck shell=bash
# Scenario 4: requirement R6. In real time, so this group lasts more than 15 minutes.
install_a && start_a || exit 1

for i in 1 2 3; do
  CODES='000000 111111' session hatch status
  if ((i == 2)); then check 4 "not locked after 4 wrong codes" hasnt 'Locked'; fi
done
start=$(date +%s)
check 4 "locked by the fifth of six wrong codes, over three connections" has 'Locked for'

hatch status
check 4 "right code refused during the lockout" all "has 'Locked for another'" "hasnt 'latency'"
fresh
web 1
check 4 "web door locked too" all "has 'Locked for another'" "hasnt 'latency'"
OUT=$(events)
check 4 "one lockout notification" times 1 '"event":"lockout"'

sleep $((start + 850 - $(date +%s)))
hatch status
check 4 "still locked after 14 minutes" all "has 'Locked for another'" "hasnt 'latency'"
sleep $((start + 903 - $(date +%s)))
hatch status
check 4 "unlocked after 15 minutes" has 'node-a.*online'
