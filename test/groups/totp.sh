# shellcheck shell=bash
# Requirements R6 and R7: edge cases of the one-time code check.
OUT=$(docker run --rm -i --entrypoint /bin/bash sshatch:local -s < totp-cases.sh)
while read -r result text; do
  check R6 "$text" [ "$result" = PASS ]
done <<<"$OUT"
check R6 "every case was played" times 18 '^PASS'
