# shellcheck shell=bash
# Common part of the bench. Runs inside the runner container; one isolated environment per group.
set -uo pipefail
cd /repo/test || exit 1

WORK=/tmp/work
mkdir -p "$WORK"
export PASSPHRASE='correct horse battery' CODES='' CHOICES='' HOLD=0 TRUST=yes CLIENT_KEY=''
export SSL_CERT_FILE=$WORK/ca.pem
FAILED=0
LAST_STEP=0

dc() { docker compose -f compose.yml "$@"; }
log() { printf '%(%H:%M:%S)T %s\n' -1 "$*"; }

# check <scenario> <text> <command...>: runs the command, records PASS or FAIL, prints OUT on failure.
check() {
  local n=$1 text=$2
  shift 2
  if "$@"; then printf 'RESULT PASS %s | %s\n' "$n" "$text"; return 0; fi
  printf 'RESULT FAIL %s | %s\n' "$n" "$text"
  printf '%s\n' "${OUT:-}" | sed 's/^/    | /'
  FAILED=1
}
has() { grep -qE -- "$1" <<<"$OUT"; }
line() { grep -qxF -- "$1" <<<"$OUT"; }
contains() { grep -qF -- "$1" <<<"$OUT"; }
hasnt() { ! has "$1"; }
times() { [[ $(grep -cE -- "$2" <<<"$OUT") == "$1" ]]; }
status() { [[ $RC == "$1" ]]; }
# all <condition...>: each one is a command line of the bench, evaluated here.
all() { local c; for c in "$@"; do eval "$c" || { echo "    not true: $c"; return 1; }; done; }

# fresh: sets CODE to a code never used before in this group. One per 30 seconds, as in real life.
fresh() {
  local step=$(($(date +%s) / 30))
  while ((step <= LAST_STEP)); do sleep 0.5; step=$(($(date +%s) / 30)); done
  LAST_STEP=$step
  CODE=$(oathtool --totp --base32 "$SECRET")
}

SSH_OPTS=(-F ../examples/ssh_config -i "$WORK/client" -o "UserKnownHostsFile=$WORK/known_hosts" -o StrictHostKeyChecking=yes)

run() { OUT=$(./hatch.exp "$@" 2>&1); RC=$?; OUT=${OUT//$'\r'/}; }
# session <ssh arguments>: one session, with the codes given in CODES. Sets OUT and RC.
session() { run ssh "${SSH_OPTS[@]}" "$@"; }
# hatch <command>: a session with a fresh code.
hatch() { fresh; CODES=$CODE session hatch "$@"; }
# web <menu choice...>: the same through the browser door, with the current CODE.
web() { OUT=$(./web.py "$CODE" "$PASSPHRASE" "$@" 2>&1); OUT=${OUT//$'\r'/}; }
setup() { OUT=$(./setup.exp docker compose -f compose.yml run --rm "$@" 2>&1); RC=$?; OUT=${OUT//$'\r'/}; }
id_of() { dc ps -q "$1"; }
# as_account <command>: in the running bastion, under the account of the login shell.
as_account() { in_a runuser -u "${ACCOUNT:-hatch}" -- "$@"; }
in_a() { docker exec "$(id_of a)" "$@"; }
events() { docker exec "$(id_of sink)" curl -s http://localhost:8080/events; }
data_write() { docker run --rm -i --entrypoint tee -v "${COMPOSE_PROJECT_NAME}_data-$1:/data" sshatch:local "/data/$2" >/dev/null; }

ready_count() { dc logs "$1" 2>/dev/null | grep -c 'sshatch: ready'; }
wait_ready() {
  local _
  for _ in $(seq 60); do (($(ready_count "$1") >= ${2:-1})) && return 0; sleep 0.5; done
  dc logs "$1"
  return 1
}

CONFIG="WEB=on
CLOCK_URL=http://sink:8080/clock
NOTIFY=webhook
NOTIFY_URL=http://sink:8080/notify
NOTIFY_TOKEN=webhook-token-for-the-bench"
TARGETS='node-a    node-a   root      22    servers
node-b    node-b   root      22    servers
verbatim  node-b   verbatim  22    other
ghost     sink     root      9     other'

# A complete installation by the documented commands, without starting the service.
install_a() {
  local line f
  openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj /CN=bench-ca -keyout "$WORK/ca.key" -out "$WORK/ca.pem" 2>/dev/null
  openssl req -newkey rsa:2048 -nodes -subj /CN=ssh.example.org -keyout "$WORK/leaf.key" 2>/dev/null \
    | openssl x509 -req -CA "$WORK/ca.pem" -CAkey "$WORK/ca.key" -days 30 -out "$WORK/leaf.pem" \
      -extfile <(echo 'subjectAltName=DNS:ssh.example.org,DNS:hatch.example.org') 2>/dev/null
  ssh-keygen -q -t ed25519 -N '' -C bench-client -f "$WORK/client"
  CLIENT_KEY=$(cat "$WORK/client.pub")

  dc up -d --no-build node-a node-b sink 2>&1 | grep -iE 'error|failed'
  dc create --no-build proxy 2>&1 | grep -iE 'error|failed'
  for f in proxy.yml:dynamic.yml "$WORK/leaf.pem:leaf.pem" "$WORK/leaf.key:leaf.key"; do
    docker cp -q "${f%:*}" "$(dc ps -aq proxy):/${f##*:}" || return 1
  done
  docker network connect "${COMPOSE_PROJECT_NAME}_lan" "$HOSTNAME" || return 1

  setup setup init
  INIT=$OUT
  SECRET=$(sed -n 's/^Secret: //p' <<<"$INIT")
  HOSTKEY=$(sed -n 's/^ *ssh\.example\.org ssh-ed25519/ssh-ed25519/p' <<<"$INIT")
  echo "ssh.example.org $HOSTKEY" > "$WORK/known_hosts"
  line=$(grep -m 1 'from="<address of A>' <<<"$INIT" | sed -e 's/^ *//' \
    -e "s/<address of A>/10.213.$NET.141/" -e "s/<address of B>/10.213.$NET.142/")
  [[ $RC == 0 && -n $SECRET && -n $HOSTKEY && -n $line ]] || { echo "$INIT"; return 1; }
  for f in node-a node-b; do
    docker exec -i "$(id_of $f)" sh -c \
      'tee /root/.ssh/authorized_keys > /home/verbatim/.ssh/authorized_keys; chown verbatim /home/verbatim/.ssh/*' <<<"$line"
  done
  data_write a config <<<"$CONFIG"
  data_write a targets <<<"$TARGETS"
  # The ghost never answers, so trust ends with an error; that is expected.
  setup setup trust
  all "has 'node-a: recorded'" "has 'verbatim: recorded'" "has 'ghost: no answer'" "status 1" || { echo "$OUT"; return 1; }
  log installed
}
start_a() {
  local _
  dc up -d --no-build a 2>&1 | grep -iE 'error|failed'
  wait_ready a || return 1
  # The code of the current time step is refused at start-up, by design.
  LAST_STEP=$(($(date +%s) / 30))
  dc up -d --no-build --no-deps proxy 2>&1 | grep -iE 'error|failed'
  for _ in $(seq 40); do
    ../check.sh --host ssh.example.org --hostkey "$HOSTKEY" >/dev/null 2>&1 && { log started; return 0; }
    sleep 0.5
  done
  ../check.sh --host ssh.example.org --hostkey "$HOSTKEY"
  dc logs proxy
  return 1
}
restart_a() {
  local n
  n=$(ready_count a)
  dc restart -t 2 a >/dev/null 2>&1
  wait_ready a $((n + 1))
  LAST_STEP=$(($(date +%s) / 30))
  sleep 3   # health check of the proxy
}
