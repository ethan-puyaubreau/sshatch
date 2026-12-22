# sshatch

A small break-glass SSH bastion for self-hosters: the way in for the day when the VPN, the SSO or your usual
workstation is dead. It is reached through the HTTPS port you already expose, asks for a key and a one-time code, shows
which machines are alive and takes you to one of them.

**Status: beta, not reviewed.** Nobody other than the author has reviewed its security. v0.1.0-beta.1 is a pre-release.
This tool holds the keys to your servers: read the code before you trust it.

**For daily access, use a full bastion** such as [Warpgate](https://github.com/warp-tech/warpgate) or
[Teleport](https://github.com/gravitational/teleport). sshatch has no teams, roles, session recording or web
administration, and will not have them.

![The way in and its barriers](docs/sshatch.svg)

```
sshatch  instance a

  #  name             group        state    latency
  1  node-a           servers      online   2 ms
  2  node-b           servers      online   3 ms
  3  nas              storage      offline  -

  [a] first online in "servers"   [1-3] target   [r] refresh   [q] quit
>
```

| Command | Effect |
|---|---|
| `ssh hatch` | Menu |
| `ssh hatch status` | Table of targets; `ssh -T hatch status --json` for scripts |
| `ssh hatch auto [group]` | First online target, in file order; the next one if the connection fails |
| `ssh hatch <target>` | That target |
| `ssh hatch <target> -- <command>` | Runs one command there and returns its exit code |

A command refused by sshatch returns 126. A connection that fails or is lost returns 255.

## How it works

OpenSSH and PAM do the authentication. The rest is Bash, in one Debian container without a database.

1. **Client key**, `ed25519` or FIDO2 (`sk-ssh-ed25519`).
2. **One-time code**, used once per instance. Five wrong codes in 15 minutes lock it for 15 minutes.
3. **Passphrase of the node key**, asked at the first connection of each session. The key is held by an agent that
   belongs to that session.
4. **Listed targets only**, with a host key recorded beforehand. What you type is never an `ssh` option.
5. On the target, the key is accepted only from the addresses of the bastions.

There is no shell on the bastion and no forwarding. The proxy routes by TLS name and never sees the SSH session.

## Installation

You need Docker with Compose, and a TLS name such as `ssh.example.org` that reaches your proxy. No image is published
yet: build it from the source.

```
git clone --branch v0.1.0-beta.1 https://github.com/ethan-puyaubreau/sshatch
cd sshatch/examples
docker compose build
docker compose run --rm setup init
```

`init` creates the host key, the node key and the TOTP secret, and asks for the public key of your first device. It
shows the TOTP secret once, and never overwrites a secret. Do what it says at the end:

1. Add the line it prints to `~/.ssh/authorized_keys` on each target, with the addresses of your Docker hosts.
2. Configure each client (below), and record the host key it prints for your public name in `~/.ssh/known_hosts`.
3. Store the passphrase and the TOTP secret in your password manager. **There is no recovery code**: the TOTP secret is
   the recovery path.

Then edit `data/targets` and `data/config`, as root because `data/` is closed to other users, and start:

```
docker compose run --rm setup trust     # shows the host key of each target, asks for a yes
docker compose up -d
docker compose exec sshatch doctor
```

After any change in `data/`, restart: `docker compose restart`. An invalid line stops the start-up and is named in the
log.

### Second instance

Put it on another physical host. Both instances share the host key, so failover does not change the fingerprint.

```
docker compose run --rm setup export    # writes data/sshatch-export.age, encrypted with a passphrase
# copy that file to data/ on the second host, set "hostname: b" in its compose.yml, then there:
docker compose run --rm setup import
docker compose up -d
```

Delete both copies of the archive, and set `PEER=<address>:2222` on each side so that `doctor` checks the other one.
The lists of keys and targets are not synchronised: change them on both sides.

### Proxy

[`examples/traefik.yml`](examples/traefik.yml) routes `ssh.example.org` on port 443 to both instances. Only Traefik is
tested. Without a proxy, set `ENTRY=direct` and publish the port as is.

sshd sees only the address of the proxy: limits per client address must be set on the proxy, as in the example.

### Configuration

`data/config` holds `KEY=value` lines, without quotes.

| Key | Default | Meaning |
|---|---|---|
| `USER` | `hatch` | Login account |
| `INSTANCE` | host name | Shown in the menu and notifications |
| `DEFAULT_GROUP` | first group | Used by `auto` |
| `ENTRY` | `sni` | `direct` when clients connect without a proxy: turns on the per-address penalties of OpenSSH |
| `WEB` | `off` | Web terminal |
| `PROBE_TIMEOUT` | `2` | Seconds |
| `PEER` | empty | `address:port` of the other instance, checked by `doctor` |
| `CLOCK_URL` | `https://www.debian.org/` | Its HTTP date is compared with the clock |
| `NOTIFY` | empty | `telegram`, `ntfy` or `webhook` |
| `NOTIFY_URL` | empty | ntfy topic or webhook address |
| `NOTIFY_TOKEN` | empty | Telegram bot token, or bearer token for the two others |
| `TELEGRAM_CHAT_ID` | empty | Telegram chat |

`data/targets` lists the targets in order of preference:

```
# name    host           user   port  group
node-a    192.0.2.11     root   22    servers
node-b    192.0.2.12     root   22    servers
nas       192.0.2.20     admin  22    storage
```

## Clients

The configuration is in [`examples/ssh_config`](examples/ssh_config). SSH travels inside a TLS connection opened by
`openssl s_client`, which checks the name in the certificate.

| System | State |
|---|---|
| Linux | Tested by the automatic bench, on Debian 13. Not yet by hand |
| macOS | **Not tested.** The system `openssl` is LibreSSL, which has no `-verify_hostname`: install OpenSSL and give its full path in `ProxyCommand` |
| Windows | **Not tested.** Needs an `openssl.exe`, for example the one shipped with Git for Windows |
| Android | **Not tested.** Needs a terminal with `openssh` and `openssl`, such as Termux |

The one-time code is asked by a prompt that says "Password:". This text comes from PAM and cannot be changed.

## Will it work on the day?

`docker compose exec sshatch doctor` checks permissions, clock, targets and their host keys, the second instance and
the notifications. The container runs the same checks every day and notifies you when one fails.

[`check.sh`](check.sh) runs from **outside** your network, by cron or a monitoring tool. It holds no secret:

```
check.sh --host ssh.example.org --hostkey "ssh-ed25519 AAAA..."
```

Neither can prove a complete login: that needs a person. After 90 days without one, sshatch sends a reminder.

An emergency access is of little use if it fails with the rest. Fill in this table for your own installation:

| What fails | Does the hatch still work? |
|---|---|
| Host of the proxy | |
| Host of instance A | |
| Router | |
| Internet link | |
| SSO | |
| DNS | |
| Your usual workstation | |

With one proxy and one router, the honest answer to several of these is no. A second way in, through an outbound
tunnel, is planned for v0.2.

## Web terminal

For the day when only a browser is left. It is off by default because it is the weakest door: it asks for no client key.

- **It must be behind your SSO.** Then come the one-time code and the passphrase. If the SSO is down, this door is
  closed; the SSH door does not depend on it.
- Never publish its port, 7681. Put the proxy and sshatch on a Docker network **that holds nothing else**: any other
  container there could reach the terminal without the SSO.
- If the proxy is on another host, the port has to be published and a firewall rule on the Docker host must allow the
  proxy only. Published ports bypass most host firewalls: the rule goes in the `DOCKER-USER` chain. This setup is not
  covered by the bench.
- Prove it from a LAN machine other than the proxy: `check.sh --lan <address of the Docker host>`.

## Limits you accept

- The two instances do not talk to each other. A code used on A can be replayed on B while it is valid, about 90
  seconds. The attacker also needs the client key and the passphrase.
- Someone who holds a client key, or who passed the SSO, can lock the one-time code of an instance for a while.
- The lockout and the list of used codes are in memory. A restart clears the lockout; codes older than the restart
  stay refused.
- Someone with root on the Docker host has everything except the passphrase, and can capture it at your next login.
- A copy of `data/` gives away the TOTP secret and the host key. The node key in it is protected by its passphrase
  only: choose a long one. After a leak, replace all three.
- Someone who passes every barrier has the access you gave to the node key, root in most cases.

[SPEC.md](SPEC.md) has the threat model and the security requirements.

## Tests

```
test/lint.sh      # ShellCheck
test/run.sh       # end-to-end bench, needs Docker only
```

The bench builds a proxy, bastions and targets, installs them with the commands above and plays the 15 scenarios of the
specification through real SSH and web sessions. It takes about 17 minutes, because the lockout is tested in real time.
Last recorded results: [docs/test-results.md](docs/test-results.md).

## Security reports

See [SECURITY.md](SECURITY.md). A review by someone else is wanted.

## Licence

[MIT](LICENSE)
