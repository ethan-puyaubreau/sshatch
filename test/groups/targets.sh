# shellcheck shell=bash
# Scenarios 9 and 10: requirement R5.
TARGETS="flaky     sink     root      2222  servers
$TARGETS"
install_a || exit 1
# The flaky target cannot give a host key to trust. Any recorded key makes the connection really tried.
docker run --rm --entrypoint sh -v "${COMPOSE_PROJECT_NAME}_data-a:/data" sshatch:local \
  -c 'k=$(sed -n "s/^node-a /flaky /p" /data/known_hosts); echo "$k" >> /data/known_hosts'
start_a || exit 1

hatch auto
check 10 "target down between probe and connection: auto uses the next one" all \
  "has '-> flaky'" "has 'flaky: connection failed'" "has '^LANDED=node-a'"

dc stop -t 1 node-a >/dev/null 2>&1
hatch auto servers
check 10 "first target down: auto uses the next one" all "hasnt '-> node-a'" "has '^LANDED=node-b'"
dc start node-a >/dev/null 2>&1

node=$(id_of node-b)
docker exec "$node" sh -c 'find /etc/ssh -name "ssh_host_*" -delete; ssh-keygen -A' >/dev/null
docker restart -t 1 "$node" >/dev/null
sleep 1
hatch node-b -- hostname
check 9 "changed host key: refused with a clear message" all \
  "has 'REMOTE HOST IDENTIFICATION HAS CHANGED'" "has 'host key refused'" "hasnt '^node-b$'" "status 255"
hatch ghost -- hostname
check 9 "host key never recorded: refused" all "has 'ghost: host key not recorded, refused'" "hasnt 'passphrase for'" "status 255"
OUT=$(in_a doctor)
check 9 "doctor reports the changed host key" has 'FAIL  node-b: host key differs'
TRUST=no setup setup trust node-b
check 9 "trust warns about the change and records nothing without a yes" all "has 'node-b CHANGED'" "has 'not recorded'" "status 1"
