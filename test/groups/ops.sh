# shellcheck shell=bash
# Scenarios 13 (requirement R8), 14 and 15, check.sh and the reminder.
install_a || exit 1
data_write a targets <<<"${TARGETS/ghost*/}"   # every target recorded
start_a || exit 1

# 13. The runner is on the client side. It tries the Docker host on that side, then both addresses of the bastion.
web_ip=$(docker inspect -f "{{(index .NetworkSettings.Networks \"${COMPOSE_PROJECT_NAME}_web\").IPAddress}}" "$(id_of a)")
for ip in "10.213.$NET.1" "$web_ip" "10.213.$NET.141"; do
  OUT=$(../check.sh --lan "$ip"); RC=$?
  check 13 "web port not reachable without the proxy (${ip/10.213.$NET./network address .})" all "status 0" "has 'does not answer'"
done
OUT=$(docker compose -f ../examples/compose.yml config | grep published)
check 13 "the example publishes 2222 only" all "times 1 published" "has 'published: \"2222\"'"
OUT=$(curl -s -o /dev/null -w '%{http_code}' https://hatch.example.org/)
check 13 "through the proxy, nothing without the SSO" has '^401$'
OUT=$(curl -s -o /dev/null -w '%{http_code}' -u sso: https://hatch.example.org/)
check 13 "through the proxy, the web door answers after the SSO" has '^200$'
OUT=$(../check.sh --lan ssh.example.org --web-port 443); RC=$?
check 13 "check.sh fails when the port does answer" all "status 1" "has 'SSO can be bypassed'"

# 14 and the rest of doctor.
OUT=$(in_a doctor); RC=$?
check 14 "doctor passes with the right time" all "status 0" "has 'ok    clock'" "has 'test notification accepted'" "has 'no redundancy'"
OUT=$(events)
check 14 "doctor sent a real notification" has '"event":"doctor-test","instance":"a"'
data_write a config <<<"${CONFIG/clock/shifted}"
OUT=$(in_a doctor); RC=$?
check 14 "clock five minutes away: doctor fails and says why" all \
  "status 1" "has 'FAIL  clock: -(29|30)[0-9] s .*codes will be refused'"

# A broken path and the reminder are reported by the daily self-test.
in_a sh -c 'echo $(( $(date +%s) - 90 * 86400 - 60 )) > /data/state/last-login'
in_a doctor --daily >/dev/null
sleep 2
OUT=$(events)
check M3 "daily self-test reports a broken path" has '"event":"doctor-failed"'
check M3 "reminder after 90 days without a complete login" has '"event":"reminder"'

# check.sh and the client configuration, through the proxy.
OUT=$(../check.sh --host ssh.example.org --hostkey "$HOSTKEY"); RC=$?
check M3 "check.sh passes from outside" all "status 0" "has 'valid for more than 14 days'" "has 'refused without a key'"
OUT=$(../check.sh --host ssh.example.org --hostkey "$CLIENT_KEY"); RC=$?
check M3 "check.sh fails on another host key" all "status 1" "has 'host key differs'"
OUT=$(../check.sh --host proxy --hostkey "$HOSTKEY"); RC=$?
check M3 "check.sh fails on another certificate name" all "status 1" "has 'FAIL  TLS'"
OUT=$(ssh "${SSH_OPTS[@]}" -o BatchMode=yes -o HostName=proxy hatch 2>&1); RC=$?
check M3 "the example client refuses another certificate name" all "status 255" "hasnt 'Permission denied'"

# 15. A service that never answers.
data_write a config <<<"${CONFIG/notify$'\n'/hang$'\n'}"
restart_a
fresh
t0=${EPOCHREALTIME/./}
CODES=$CODE session hatch status
ms=$(((${EPOCHREALTIME/./} - t0) / 1000))
check 15 "notification service that never answers: login not delayed ($ms ms, limit 4000)" all "has 'node-a.*online'" "((ms < 4000))"
sleep 5
OUT=$(dc logs a)
check 15 "the failure is in the log" has 'notification not sent \(login\)'
OUT=$(in_a doctor)
check 15 "doctor reports it" has 'FAIL  test notification not sent'
