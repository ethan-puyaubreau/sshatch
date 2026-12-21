# shellcheck shell=bash
# Edge cases of the one-time code check, with a state file written by hand. Runs in a throwaway sshatch container.
mkdir -p /data/totp /run/sshatch/totp
head -c 20 /dev/urandom | base32 > /data/totp/secret
state=/run/sshatch/totp/state
now=$(date +%s)
code() { oathtool --totp -b --now "@$((now + $1))" @/data/totp/secret; }
set_state() { printf '%s\n%s\n%s\n' "$1" "$2" "$3" > "$state"; }
# try <expected status> <text> <code>
try() {
  local out rc
  out=$(printf '%s\0' "$3" | /usr/local/lib/sshatch/totp 2>/dev/null)
  rc=$?
  if [[ $rc == "$1" ]]; then echo "PASS $2"; else echo "FAIL $2: status $rc, $out"; fi
}
set_state 0 0 '';                       try 0 "current code accepted" "$(code 0)"
                                        try 1 "same code refused the second time" "$(code 0)"
set_state 0 0 '';                       try 0 "code typed with a space accepted" "$(code 0 | sed 's/.../& /')"
set_state 0 0 '';                       try 1 "code three steps old refused" "$(code -90)"
                                        try 1 "code three steps ahead refused" "$(code 90)"
                                        try 1 "empty code refused" ''
                                        try 1 "seven digits refused" "$(code 0)1"
set_state $((now / 30 + 5000)) 0 '';    try 0 "clock set back: accepted again" "$(code 0)"
set_state 0 $((now + 999999)) '';       try 0 "clock set back: old lockout ignored" "$(code 0)"
set_state 0 $((now + 100)) '';          try 1 "locked: right code refused" "$(code 0)"
set_state 0 0 "$((now - 904)) $((now - 903)) $((now - 902)) $((now - 901))"
                                        try 1 "failures older than 15 minutes" 000000
                                        try 0 "failures older than 15 minutes do not lock" "$(code 0)"
set_state 0 0 "$((now - 9)) $((now - 8)) $((now - 7)) $((now - 6))"
                                        try 1 "fifth failure" 000000
                                        try 1 "fifth failure locks" "$(code 0)"
: > "$state";                           try 1 "empty state: refused" "$(code 0)"
# shellcheck disable=SC2016
echo 'a[$(touch /tmp/pwned)]' > "$state"; try 1 "damaged state: refused" "$(code 0)"
if [[ -e /tmp/pwned ]]; then echo "FAIL the state is not evaluated"; else echo "PASS the state is not evaluated"; fi
set_state 0 0 ''; mv /data/totp/secret /data/totp/moved
                                        try 1 "no secret: refused" 123456
