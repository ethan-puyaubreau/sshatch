# shellcheck shell=bash
# Scenario 7, continued: local, dynamic and agent forwarding inside an accepted session.
install_a && start_a || exit 1

eval "$(ssh-agent -s)" >/dev/null
ssh-add -q "$WORK/client"
fresh
(CODES=$CODE CHOICES=1 HOLD=14 session -A -L 9999:node-b:22 -D 9997 hatch; echo "$OUT" > "$WORK/forward.log") &
session=$!
sleep 8
OUT=$( (exec 3<>/dev/tcp/127.0.0.1/9999 && timeout 3 head -c 4 <&3) 2>&1)
check 7 "local port forwarding: nothing comes back" all "hasnt 'SSH-'" "hasnt 'Connection refused'"
OUT=$(timeout 5 curl -sS --socks5-hostname 127.0.0.1:9997 http://sink:8080/clock 2>&1)
RC=$?
check 7 "dynamic port forwarding: refused" all "! status 0" "hasnt \"Couldn't connect to server\""
OUT=$(in_a find /tmp /run/sshatch/home -type s)
check 7 "agent forwarding: only the agent of the session on the bastion" times 1 agent
OUT=$(docker exec "$(id_of node-a)" find /tmp /root -type s)
check 7 "no agent forwarded to the target" hasnt .
wait "$session"
OUT=$(cat "$WORK/forward.log")
check 7 "the session itself was open during these checks" all "has '^LANDED=node-a'" "has 'open failed: administratively prohibited'"
