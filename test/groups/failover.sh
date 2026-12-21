# shellcheck shell=bash
# Scenario 12, with a second instance installed by export and import.
CONFIG+=$'\nPEER=bastion-b:2222'
install_a || exit 1
setup setup export
check 12 "export" all "has 'Written: /data/sshatch-export.age'" "status 0"
docker run --rm --entrypoint cat -v "${COMPOSE_PROJECT_NAME}_data-a:/data" sshatch:local /data/sshatch-export.age > "$WORK/export.age"
check 12 "the archive is encrypted" all \
  "head -c 21 $WORK/export.age | grep -q age-encryption.org/v1" "! grep -qaE 'OPENSSH|$SECRET' $WORK/export.age"
data_write b sshatch-export.age < "$WORK/export.age"
setup setup-b import
check 12 "import on the second host" all "has 'Installed'" "status 0"
setup setup-b import
check 12 "import refuses to overwrite" all "has 'already exists'" "status 1"
dc up -d --no-build b 2>&1 | grep -iE 'error|failed'
wait_ready b && start_a || exit 1

OUT=$(in_a doctor)
check 12 "doctor sees the second instance" has 'ok    second instance bastion-b:2222: same host key'
dc stop -t 1 a >/dev/null 2>&1
sleep 5
fresh
CODES=$CODE CHOICES=1 session hatch
check 12 "instance A stopped: B answers, same fingerprint" all "has 'instance b'" "has '^LANDED=node-a'" "hasnt IDENTIFICATION"
