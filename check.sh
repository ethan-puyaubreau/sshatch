#!/usr/bin/env bash
# External check of an sshatch entry point, for cron or a monitoring tool. Holds no secret.
#
#   check.sh --host ssh.example.org --hostkey "ssh-ed25519 AAAA..." [--port 443] [--user hatch] [--direct]
#   check.sh --lan 192.0.2.31 [--web-port 7681]
#
# First form: name, TLS certificate, host key through the proxy, refusal without a key.
# Second form, from a LAN machine other than the proxy: the web port must not answer.
# --direct skips TLS. Needs bash, openssl and ssh. Exit status: 0 good, 1 failed, 2 usage.
# It cannot prove a complete login: that needs a person.
set -uo pipefail

host='' hostkey='' port=443 user=hatch direct=0 lan='' web_port=7681
usage() { sed -n '2,11s/^# \{0,1\}//p' "$0" >&2; exit 2; }
while (($# > 0)); do
  case $1 in
    --direct) direct=1; shift; continue ;;
    --host | --hostkey | --port | --user | --lan | --web-port) (($# > 1)) || usage ;;
    *) usage ;;
  esac
  case $1 in
    --host) host=$2 ;;
    --hostkey) hostkey=$2 ;;
    --port) port=$2 ;;
    --user) user=$2 ;;
    --lan) lan=$2 ;;
    --web-port) web_port=$2 ;;
  esac
  shift 2
done
name_re='^[A-Za-z0-9][A-Za-z0-9.-]*$'
[[ -n $host || -n $lan ]] || usage
if [[ -n $host ]]; then
  [[ $host =~ $name_re && $hostkey =~ ^ssh-ed25519\ [A-Za-z0-9+/=]+ ]] || usage
  hostkey=${BASH_REMATCH[0]}   # without the comment
fi
[[ -z $lan || $lan =~ $name_re ]] || usage
[[ $port =~ ^[0-9]{1,5}$ && $web_port =~ ^[0-9]{1,5}$ && $user =~ ^[a-z][a-z0-9_-]*$ ]] || usage

failures=0
ok() { printf 'ok    %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*"; failures=$((failures + 1)); }

if [[ -n $host ]]; then
  tls=(openssl s_client -connect "$host:$port" -servername "$host" -verify_return_error -verify_hostname "$host")
  if ((direct == 0)); then
    if out=$("${tls[@]}" </dev/null 2>&1); then
      ok "TLS connection and certificate name"
      if openssl x509 -noout -checkend $((14 * 86400)) <<<"$out" >/dev/null 2>&1; then
        ok "certificate valid for more than 14 days"
      else
        bad "certificate expires within 14 days"
      fi
    else
      bad "TLS: $(grep -m 1 -iE 'verify error|resol|refused|timed out|error' <<<"$out" || echo 'connection failed')"
    fi
  fi

  opts=(-F /dev/null -T -p "$port" -l "$user" -o HostKeyAlias=sshatch -o UserKnownHostsFile=/dev/null
    -o GlobalKnownHostsFile=/dev/null -o "KnownHostsCommand=/bin/echo sshatch $hostkey"
    -o StrictHostKeyChecking=yes -o HostKeyAlgorithms=ssh-ed25519
    -o PreferredAuthentications=none -o BatchMode=yes -o ConnectTimeout=10)
  ((direct)) || opts+=(-o "ProxyCommand=${tls[*]} -quiet -verify_quiet")
  out=$(ssh "${opts[@]}" -- "$host" status 2>&1 </dev/null)
  if grep -q 'Permission denied (publickey)\.' <<<"$out"; then
    ok "host key as expected"
    ok "refused without a key, and only a key is offered"
  elif grep -q 'Host key verification failed' <<<"$out"; then
    bad "host key differs from the expected one"
  elif grep -q 'Permission denied' <<<"$out"; then
    ok "host key as expected"
    bad "another authentication than a key is offered: $(grep -m 1 'Permission denied' <<<"$out")"
  else
    bad "no SSH answer: $(tail -n 1 <<<"$out")"
  fi
fi

if [[ -n $lan ]]; then
  # shellcheck disable=SC2016  # expanded by the inner bash
  if timeout 5 bash -c 'exec 3<>"/dev/tcp/$1/$2"' check "$lan" "$web_port" 2>/dev/null; then
    bad "the web port $lan:$web_port answers from this machine: the SSO can be bypassed"
  else
    ok "the web port $lan:$web_port does not answer from this machine"
  fi
fi

((failures == 0)) || exit 1
