#!/usr/bin/env bash
# End-to-end bench. Needs Docker only.
#
#   test/run.sh                 every group, in parallel (17 minutes: the lockout is tested in real time)
#   test/run.sh login codes     only these groups
#
# Each group has its own networks, volumes and TOTP secret. Nothing is published on the host.
# Logs go to results/. Exit status 0 when everything passed.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
export MSYS_NO_PATHCONV=1   # Git Bash on Windows

all=(totp login codes lock inject inject-target remote refused forward targets failover ops setup)
groups=("$@")
((${#groups[@]} > 0)) || groups=("${all[@]}")

docker build -q -t sshatch:local . || exit 1
docker build -q -t sshatch-bench:local -f test/Dockerfile . || exit 1
docker image inspect traefik:v3.6 >/dev/null 2>&1 || docker pull -q traefik:v3.6 || exit 1
mkdir -p results

run_group() {
  local g=$1 net=$2 p=sshatch-test-$1 rc
  local -a runner=(docker run --rm -v /var/run/docker.sock:/var/run/docker.sock
    -e "COMPOSE_PROJECT_NAME=$p" -e "NET=$net")
  local -a down=("${runner[@]}" sshatch-bench:local docker compose --profile setup -f compose.yml down -v -t 1)
  # A volume first written by "docker run" is not known to Compose, so volumes are also removed by name.
  clean_group() { "${down[@]}"; docker volume rm -f "${p}_data-a" "${p}_data-b"; } >/dev/null 2>&1
  clean_group
  "${runner[@]}" --name "$p-runner" sshatch-bench:local ./group "$g" > "results/$g.log" 2>&1
  rc=$?
  clean_group
  echo "group $g: exit status $rc"
}

for g in "${groups[@]}"; do
  net=200
  for i in "${!all[@]}"; do [[ ${all[i]} == "$g" ]] && net=$((100 + i)); done
  run_group "$g" "$net" &
done
wait

echo
for g in "${groups[@]}"; do
  grep -h '^RESULT' "results/$g.log" | cut -d ' ' -f 2- | sed "s/\$/ [$g]/"
  tail -n 1 "results/$g.log" | grep -q ': end$' || echo "FAIL - | group $g did not finish [$g]"
done | sort -s -t ' ' -k 2,2V | tee results/summary.txt
echo
echo "$(grep -c '^PASS' results/summary.txt) passed, $(grep -c '^FAIL' results/summary.txt) failed, $(docker version -f '{{.Server.Arch}}')"
! grep -q '^FAIL' results/summary.txt
