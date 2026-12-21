# shellcheck shell=bash
# shellcheck disable=SC2034  # these variables are used by the scripts that source this file
# Shared by every sshatch script: configuration, targets, probes, events.
# Files are parsed, never sourced.

export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C.UTF-8

DATA=/data
RUN=/run/sshatch
LIB=/usr/local/lib/sshatch
SHARE=/usr/local/share/sshatch
SSH_PORT=2222
WEB_PORT=7681
NAME_RE='^[a-z0-9][a-z0-9-]*$'
INVALID=0

die() { printf 'sshatch: %s\n' "$*" >&2; exit 1; }
invalid() { printf 'sshatch: %s\n' "$*" >&2; INVALID=1; }

# Key -> accepted values. An unknown key or a value that does not match stops the start-up.
URL_RE='https?://[A-Za-z0-9:/?&=._~%@+-]+'
declare -A RULE=(
  [USER]='[a-z][a-z0-9_-]{0,30}'
  [INSTANCE]='[A-Za-z0-9][A-Za-z0-9._-]{0,62}'
  [DEFAULT_GROUP]='[a-z0-9][a-z0-9-]*'
  [ENTRY]='sni|direct'
  [WEB]='on|off'
  [PROBE_TIMEOUT]='[1-9][0-9]?'
  [PEER]='[A-Za-z0-9][A-Za-z0-9.-]*:[0-9]{1,5}'
  [CLOCK_URL]="$URL_RE"
  [NOTIFY]='telegram|ntfy|webhook'
  [NOTIFY_URL]="$URL_RE"
  [NOTIFY_TOKEN]='[A-Za-z0-9:_-]+'
  [TELEGRAM_CHAT_ID]='-?[0-9]+'
)
declare -A CFG=()

# load_config <file>: an empty value means the default.
load_config() {
  local file=$1 line key value re n=0
  CFG=([USER]=hatch [INSTANCE]=$(hostname) [ENTRY]=sni [WEB]=off [PROBE_TIMEOUT]=2
       [CLOCK_URL]=https://www.debian.org/)
  [[ -r $file ]] || { invalid "cannot read $file"; return 0; }
  while IFS= read -r line || [[ -n $line ]]; do
    n=$((n + 1))
    [[ $line =~ ^[[:space:]]*(#.*)?$ ]] && continue
    [[ $line =~ ^([A-Z_]+)=(.*)$ ]] || { invalid "$file line $n: expected KEY=value"; continue; }
    key=${BASH_REMATCH[1]} value=${BASH_REMATCH[2]}
    [[ -n ${RULE[$key]:-} ]] || { invalid "$file line $n: unknown key $key"; continue; }
    [[ -z $value ]] && continue
    re="^(${RULE[$key]})\$"
    # The value is not printed: it may be a token.
    [[ $value =~ $re ]] || { invalid "$file line $n: invalid value for $key"; continue; }
    CFG[$key]=$value
  done < "$file"
  case ${CFG[NOTIFY]:-} in
    telegram) [[ -n ${CFG[NOTIFY_TOKEN]:-} && -n ${CFG[TELEGRAM_CHAT_ID]:-} ]] \
      || invalid "$file: NOTIFY=telegram needs NOTIFY_TOKEN and TELEGRAM_CHAT_ID" ;;
    ntfy | webhook) [[ -n ${CFG[NOTIFY_URL]:-} ]] || invalid "$file: NOTIFY=${CFG[NOTIFY]} needs NOTIFY_URL" ;;
  esac
}

declare -a T_NAME=() T_HOST=() T_USER=() T_PORT=() T_GROUP=() S_UP=() S_MS=()

# load_targets <file>: "name host user port group", in order of preference.
load_targets() {
  local file=$1 line n=0 name host user port group extra
  T_NAME=() T_HOST=() T_USER=() T_PORT=() T_GROUP=()
  [[ -r $file ]] || { invalid "cannot read $file"; return 0; }
  while IFS= read -r line || [[ -n $line ]]; do
    n=$((n + 1))
    [[ $line =~ ^[[:space:]]*(#.*)?$ ]] && continue
    read -r name host user port group extra <<<"$line"
    [[ -n $group && -z $extra ]] || { invalid "$file line $n: expected 5 fields: name host user port group"; continue; }
    [[ $name =~ $NAME_RE ]] || { invalid "$file line $n: invalid name"; continue; }
    [[ $name =~ ^(auto|status|menu)$ || $name =~ ^[0-9]+$ ]] && { invalid "$file line $n: reserved name $name"; continue; }
    index_of "$name" >/dev/null && { invalid "$file line $n: duplicate name $name"; continue; }
    [[ $host =~ ^[A-Za-z0-9][A-Za-z0-9.-]*$ || $host =~ ^[0-9a-fA-F:]+$ ]] || { invalid "$file line $n: invalid host"; continue; }
    [[ $user =~ ^[A-Za-z_][A-Za-z0-9_.-]*$ ]] || { invalid "$file line $n: invalid user"; continue; }
    [[ $port =~ ^[1-9][0-9]{0,4}$ && $port -le 65535 ]] || { invalid "$file line $n: invalid port"; continue; }
    [[ $group =~ $NAME_RE ]] || { invalid "$file line $n: invalid group"; continue; }
    T_NAME+=("$name") T_HOST+=("$host") T_USER+=("$user") T_PORT+=("$port") T_GROUP+=("$group")
  done < "$file"
  (( ${#T_NAME[@]} > 0 )) || { invalid "$file: no target"; return 0; }
  : "${CFG[DEFAULT_GROUP]:=${T_GROUP[0]}}"
  has_group "${CFG[DEFAULT_GROUP]}" || invalid "DEFAULT_GROUP: no target in group ${CFG[DEFAULT_GROUP]}"
}

index_of() {
  local i
  for i in "${!T_NAME[@]}"; do
    [[ ${T_NAME[i]} == "$1" ]] && { echo "$i"; return 0; }
  done
  return 1
}

has_group() {
  local g
  for g in "${T_GROUP[@]}"; do [[ $g == "$1" ]] && return 0; done
  return 1
}

# A target is online when its port answers with an SSH banner. Prints "1 <ms>" or "0 -".
probe_one() {
  local t0=${EPOCHREALTIME/./} banner
  # shellcheck disable=SC2016  # expanded by the inner bash
  banner=$(timeout "${CFG[PROBE_TIMEOUT]}" /bin/bash -c \
    'exec 3<>"/dev/tcp/$1/$2" && head -c 4 <&3' probe "$1" "$2" 2>/dev/null | tr -d '\0')
  if [[ $banner == SSH- ]]; then echo "1 $(((${EPOCHREALTIME/./} - t0) / 1000))"; else echo "0 -"; fi
}

# All targets in parallel: the slowest one sets the total time.
probe_all() {
  local dir i pids=()
  dir=$(mktemp -d) || return 1
  for i in "${!T_NAME[@]}"; do
    probe_one "${T_HOST[i]}" "${T_PORT[i]}" > "$dir/$i" &
    pids+=($!)
  done
  wait "${pids[@]}"
  for i in "${!T_NAME[@]}"; do read -r "S_UP[i]" "S_MS[i]" < "$dir/$i"; done
  rm -rf "$dir"
}

# event <name> <target|-> <detail>: one line to the event daemon, which logs and notifies.
# Opened read-write so that a missing reader can never block the caller.
event() {
  { printf '%s %s %s\n' "$1" "$2" "$3" 1<>"$RUN/events"; } 2>/dev/null || true
}

# send_notification <event> <target|->: returns curl's status. Secrets go through stdin, not the command line.
send_notification() {
  local when text json
  when=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  text="sshatch ${CFG[INSTANCE]}: $1"
  [[ $2 == - ]] || text+=", target $2"
  text+=", $when"
  json="{\"event\":\"$1\",\"instance\":\"${CFG[INSTANCE]}\",\"target\":\"$2\",\"time\":\"$when\"}"
  case ${CFG[NOTIFY]:-} in
    telegram) printf 'url = "https://api.telegram.org/bot%s/sendMessage"\ndata-urlencode = "chat_id=%s"\ndata-urlencode = "text=%s"\n' \
      "${CFG[NOTIFY_TOKEN]}" "${CFG[TELEGRAM_CHAT_ID]}" "$text" ;;
    ntfy) printf 'url = "%s"\ndata = "%s"\n' "${CFG[NOTIFY_URL]}" "$text"
      [[ -z ${CFG[NOTIFY_TOKEN]:-} ]] || printf 'header = "Authorization: Bearer %s"\n' "${CFG[NOTIFY_TOKEN]}" ;;
    webhook) printf 'url = "%s"\nheader = "Content-Type: application/json"\ndata = "%s"\n' \
      "${CFG[NOTIFY_URL]}" "${json//\"/\\\"}"
      [[ -z ${CFG[NOTIFY_TOKEN]:-} ]] || printf 'header = "Authorization: Bearer %s"\n' "${CFG[NOTIFY_TOKEN]}" ;;
    *) return 0 ;;
  esac | curl -fsS -m 5 -o /dev/null -K - 2>/dev/null
}
