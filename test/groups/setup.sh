# shellcheck shell=bash
# Installation, configuration errors, R1, R4, R9, R10, direct mode.
install_a || exit 1

setup setup init
check M2 "a second init keeps every secret and shows none" all "status 0" "times 3 '^kept'" 'hasnt "$SECRET"' 'contains "$HOSTKEY"'
OUT=$(dc run --rm -T setup init 2>&1 </dev/null)
check R10 "init refuses to print the secret outside a terminal" has 'run it in a terminal'
PASSPHRASE='' setup -v /data setup init
check R4 "init refuses an empty passphrase" has 'empty passphrase is refused'
CLIENT_KEY='ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAAAgQC7' setup -v /data setup init
check R1 "init refuses a client key of another type" has 'not a public key of an accepted type'

try_start() { OUT=$(docker run --rm --hostname a -v "${COMPOSE_PROJECT_NAME}_data-a:/data" sshatch:local 2>&1 </dev/null); }
data_write a targets <<<"$TARGETS"'
-x        node-a  root   22     servers
auto      node-a  root   22     servers
node-a    node-a  root   22     servers
short     node-a
bad-port  node-a  root   99999  servers
bad-user  node-a  -oX    22     servers
bad-host  -oX     root   22     servers'
try_start
check M2 "invalid targets stop the start-up, with their line numbers" all \
  "has 'line 5: invalid name'" "has 'line 6: reserved name'" "has 'line 7: duplicate'" "has 'line 8: expected 5'" \
  "has 'line 9: invalid port'" "has 'line 10: invalid user'" "has 'line 11: invalid host'" "has 'not started'" "hasnt ready"
data_write a targets <<<"$TARGETS"
data_write a config <<<$'NOPE=1\nWEB=maybe\ntext\nNOTIFY=telegram\nNOTIFY_TOKEN=a"b\nUSER=root'
try_start
check M2 "invalid configuration stops the start-up, and values are not printed" all \
  "has 'line 1: unknown key NOPE'" "has 'line 2: invalid value for WEB'" "has 'line 3: expected KEY=value'" \
  "has 'NOTIFY=telegram needs'" "has 'line 5: invalid value for NOTIFY_TOKEN'" "has 'system account'" "hasnt 'a\"b'" "hasnt ready"

# Another account name, without the proxy.
data_write a config <<<"$CONFIG"$'\nUSER=rescue\nENTRY=direct'
# As with a directory that belongs to an ordinary user of the Docker host, readable by all.
docker run --rm --entrypoint sh -v "${COMPOSE_PROJECT_NAME}_data-a:/data" sshatch:local -c 'chown -R 1000:1000 /data; chmod -R a+rX /data'
start_a || exit 1
docker network connect "${COMPOSE_PROJECT_NAME}_web" "$HOSTNAME"
sed 's/^ssh.example.org /bastion-a /' "$WORK/known_hosts" > "$WORK/known_direct"
fresh
CODES=$CODE run ssh -F /dev/null -tt -p 2222 -i "$WORK/client" -o "UserKnownHostsFile=$WORK/known_direct" \
  -o HostKeyAlias=bastion-a -o StrictHostKeyChecking=yes rescue@bastion-a "node-a -- echo secret-command-text"
check M2 "direct mode, with another account name" all "has '^secret-command-text$'" "status 0"
OUT=$(../check.sh --direct --host bastion-a --port 2222 --user rescue --hostkey "$HOSTKEY")
check M3 "check.sh in direct mode" has 'refused without a key'

OUT=$(in_a doctor)
check M3 "the start-up closes the permissions of /data" has 'ok    permissions of /data'

OUT=$(in_a sh -c '/usr/sbin/sshd -T -f /run/sshatch/sshd_config')
check R1 "sshd asks for a key of an accepted type, then a code" all \
  "has '^authenticationmethods publickey,keyboard-interactive:pam$'" "has '^passwordauthentication no$'" \
  "has '^pubkeyacceptedalgorithms ssh-ed25519,sk-ssh-ed25519@openssh.com$'" "has '^disableforwarding yes$'"

OUT=$(in_a sh -c 'touch /usr/x; touch /usr/local/lib/sshatch/x; cat /proc/1/status' 2>&1)
check R9 "read-only root, no new privileges, the six listed capabilities" all \
  "times 2 'Read-only file system'" "has 'NoNewPrivs:.*1'" "has 'CapBnd:.*00000000200400c3'"
OUT=$(docker inspect -f '{{.HostConfig.PidsLimit}} {{.HostConfig.Memory}} {{.HostConfig.Privileged}}' "$(id_of a)")
check R9 "process and memory limits" has '^256 268435456 false$'

sleep 2
OUT=$(dc logs a sink; events)
check R10 "no secret in the logs or notifications" all "has 'event=connect target=node-a'" 'hasnt "$SECRET"' \
  'hasnt "$PASSPHRASE"' "hasnt webhook-token" "hasnt secret-command-text" "hasnt 'PRIVATE KEY'" 'hasnt "$CODE"'
check R10 "the log names the client key" contains "event=login target=- detail=ssh,$(ssh-keygen -lf "$WORK/client.pub" | cut -d ' ' -f 2)"
OUT=$(ACCOUNT=rescue as_account sh -c 'ls /data; cat /run/sshatch/totp/state /run/sshatch/host_key /run/sshatch/shadow' 2>&1)
check R10 "the bastion account reads neither /data, nor the TOTP state, nor the host key" times 4 'Permission denied'
OUT=$(docker run --rm --entrypoint sh sshatch:local \
  -c 'ls -A /data; find / -xdev \( -name "ssh_host_*" -o -name "*.age" -o -name authorized_keys \)')
check R10 "no key in the image" hasnt .
