# sshatch: specification (target v0.1.0)

**sshatch** is an SSH escape hatch. It generalises a private prototype of the author, whose name is not reused because
a very popular project already has it.

Status: **beta, not reviewed.** Milestones M1 to M3 and the documentation are done; section 16 says what was decided on
the way, where the code differs from the first draft, and what remains before v0.1.0.

![sshatch, the way in and its barriers](docs/sshatch.svg)

## 1. Purpose

Your VPN is down, your laptop is far away, and you need a shell on a server at home. `sshatch` is a small bastion kept
for that day: it is reached through the HTTPS port you already expose, asks for a key and a one-time code, shows which
machines are alive and takes you to one of them.

**Audience:** self-hosters with a reverse proxy on port 443 and a few Linux servers.

**Success:** from a phone on hotel Wi-Fi, reach a root shell in under a minute, using a path tested this quarter.

### Goals

1. Work when the VPN, the SSO or the usual workstation is dead.
2. Open no new port, and pass networks that only allow HTTPS.
3. Stay small enough to be read in one sitting.
4. Notice that the emergency path is broken **before** the emergency.

### Non-goals for v0.1.0

Daily access, teams and roles, session recording, RDP or databases, a certificate authority, replacing a VPN. For
those, look at a full bastion such as Warpgate or Teleport.

### Anti-goals

An access path weaker than the one it backs up; a feature that makes the code too long to audit; claiming more
protection than the code gives.

## 2. Approaches considered

| Approach | For | Against |
|---|---|---|
| **A. OpenSSH with a restricted menu, in one container** (chosen) | The sensitive part is OpenSSH and PAM; little code of our own | Shell script must be written with great care |
| B. Configuration recipe over Warpgate | Existing project, many features | Larger system: more to break on the bad day |
| C. New SSH server in Go or Rust | Full control, one binary | We would own the authentication code |

**Form:** a Debian-based container for `amd64` and `arm64`, Bash for the glue, no database. If the menu script passes
about 400 lines or needs real parsing, that part moves to a compiled language.

## 3. Architecture

```
client ── TLS :443, SNI ssh.example.org ──▶ reverse proxy ──▶ sshatch A ──┐
                                                         └──▶ sshatch B ──┴──▶ targets (SSH)
```

- The proxy terminates TLS and forwards the inner TCP stream. SSH stays encrypted inside it, up to the bastion, so the
  proxy sees neither the session nor the code.
- Two instances on two physical hosts share the same host key, so failover does not change the fingerprint.
- One instance is supported too; `doctor` then reports the missing redundancy.

### 3.1 Entry modes

| Mode | Use |
|---|---|
| `sni` (default) | TCP route by TLS name on an existing proxy. Tested example: Traefik |
| `direct` | Port published as is, for people without a proxy |

HAProxy and nginx examples are welcome once somebody tests them; untested ones are not shipped.

### 3.2 It must not share the failure

An emergency access behind the same single router as everything else is of little use. The README has a table to fill
in: for each failure (proxy host, router, Internet link, SSO, DNS, workstation), does the hatch still work? v0.2 adds a
second way in through an outbound tunnel to a small VPS (section 14).

## 4. Threat model

| Attacker has | Must still be stopped by |
|---|---|
| Nothing, scans the Internet | Public key authentication |
| The client's private key | One-time code |
| The key and one code seen over the shoulder | Code already used on that instance; passphrase of the node key |
| Access to the LAN | Same barriers as from the Internet |
| A copy of `/data` | Passphrase of the node key, and `from=` on the targets |
| A valid session | No shell on the bastion, no forwarding, only the listed targets |

**Not covered:** root on the bastion host, a compromised client device during a session, a denial of service, a
compromised target. Someone who passes every barrier has root on your servers: this tool holds the keys to the house.

A copy of `/data` also gives away the TOTP secret and the bastion's host key. The answer is to rotate all three.

## 5. Security requirements

Each has a regression test (section 13).

- **R1. Two factors on SSH**: public key (`ed25519` or FIDO2 `sk-ssh-ed25519`), then TOTP.
- **R2. No option injection.** Nothing the user types can be read as an `ssh` option. OpenSSH accepts options placed
  *after* the host name, so `node-a -oProxyCommand=…` would run a command on the bastion. The destination is always
  preceded by `--`, target names match `^[a-z0-9][a-z0-9-]*$`, and a name is looked up in the list, never passed on.
- **R3. Remote command as one string.** What follows `<target> --` goes to the target unchanged, quotes included, and is
  never split or evaluated on the bastion.
- **R4. Passphrase at each session.** The node key is loaded in an agent that belongs to one session and dies with it.
  No agent is shared between sessions.
- **R5. Known targets.** Target host keys are recorded and confirmed at setup. `StrictHostKeyChecking=yes`: an unknown
  or changed key is refused, never accepted on first use.
- **R6. Global limits.** Failed codes are counted per instance, not per connection: 5 failures in 15 minutes lock TOTP
  for 15 minutes. The counter and the last accepted time step are updated under a lock.
- **R7. One TOTP check** shared by SSH and the web terminal, so a code used on one is refused on the other.
- **R8. No bypass of the SSO.** The web port is not reachable from the LAN, only from the proxy.
- **R9. Minimal container**: read-only root, capabilities dropped except those listed, no new privileges, memory and
  process limits.
- **R10. No secret in logs, notifications, image or repository.** The TOTP secret is shown once, by `init`, on the
  terminal only.

**Accepted limits, to be written in the README:**

- Instances do not talk to each other. A code used on A can be replayed on B during its validity, about 90 seconds.
  The attacker also needs the client key and the passphrase.
- Behind a proxy, sshd sees the proxy's address only. Per-IP limits must be set on the proxy.
- The lockout of R6 lets someone who holds a client key, or who passed the SSO, block TOTP for a while on one instance.

There are **no recovery codes**: a used code would stay valid on the other instance. The recovery path is the TOTP
secret itself, kept in a password manager.

## 6. User experience

```
sshatch                                              instance a

  #  name      group    state     latency
  1  node-a    servers  online    2 ms
  2  node-b    servers  online    3 ms
  3  nas       storage  offline   -

  [a] first online in "servers"   [1-3] target   [r] refresh   [q] quit
>
```

| Command | Effect |
|---|---|
| `ssh hatch` | Menu |
| `ssh hatch status` | Table of targets; `--json` for scripts |
| `ssh hatch auto [group]` | First online target, in file order; next one if the connection fails |
| `ssh hatch <target>` | That target |
| `ssh hatch <target> -- <command>` | Runs one command there and returns its exit code |

`auto` is for interactive sessions only and refuses a command: `ssh` returns 255 both when it cannot connect and when a
link drops in the middle, so a retry could run the same command twice on two machines. A command needs a named target.

`auto`, `status` and `menu` are reserved and cannot be target names, nor can a plain number, which is a menu choice.

## 7. Configuration

`/data/config` (`KEY=value`, parsed, never sourced):

| Key | Default | Meaning |
|---|---|---|
| `USER` | `hatch` | Login account |
| `INSTANCE` | host name | Shown in the menu and notifications |
| `DEFAULT_GROUP` | first group | Used by `auto` |
| `WEB` | `off` | Web terminal (section 9) |
| `PROBE_TIMEOUT` | `2` | Seconds |
| `ENTRY` | `sni` | `sni` or `direct` (section 3.1) |
| `PEER` | empty | `address:port` of the other instance, for `doctor` |
| `CLOCK_URL` | `https://www.debian.org/` | HTTP date used by `doctor` |
| `NOTIFY` | empty | `telegram`, `ntfy` or `webhook` |
| `NOTIFY_URL`, `NOTIFY_TOKEN`, `TELEGRAM_CHAT_ID` | empty | Destination of the notifications |

`/data/targets`, in order of preference:

```
# name    host           user   port  group
node-a    192.0.2.11     root   22    servers
node-b    192.0.2.12     root   22    servers
nas       192.0.2.20     admin  22    storage
```

An invalid line stops the start-up with its line number. No target is ever skipped silently.

## 8. Setup

```
docker compose run --rm setup init        host key, node key (passphrase asked twice), TOTP, first client key
docker compose run --rm setup trust       reads each target's host key, shows the fingerprint, asks for a yes
docker compose run --rm setup export      encrypted archive to install the second instance
docker compose run --rm setup import      on the second host
docker compose up -d
docker compose exec sshatch doctor
```

`setup` is the same image with logging turned off, because the output of a container normally goes to the Docker logs and
`init` shows the TOTP secret. `init` never overwrites an existing secret. It ends with three things to do: the line to add on the targets, the client
configuration, and what to store in the password manager.

Line for the targets, limited to what is needed:

```
from="192.0.2.31,192.0.2.32",no-agent-forwarding,no-port-forwarding,no-X11-forwarding ssh-ed25519 AAAA… sshatch
```

Client side, with the certificate name checked:

```
Host hatch
    HostName ssh.example.org
    User hatch
    RequestTTY yes
    ProxyCommand openssl s_client -quiet -verify_quiet -verify_return_error -verify_hostname %h -connect %h:443 -servername %h
```

The README covers Linux, macOS, Windows and an Android terminal. Each one is tested before release. LibreSSL, which
macOS ships as `openssl`, has no `-verify_hostname`: OpenSSL has to be installed there.

## 9. Web terminal, optional

For the day when only a browser is left. Off by default, because it is the weakest door: it has no client key.

- `ttyd`, pinned by version and checksum, two sessions at most.
- It needs an SSO in front, then the TOTP, then the node key passphrase.
- Its port exists only on a network shared with the proxy. When the proxy is on another host, a firewall rule on the
  Docker host must allow that proxy only. The external test of section 10 can be run from any LAN machine to prove it.
- If the SSO is the thing that is down, the web door is closed. The SSH door does not depend on it. This is documented,
  not worked around.

## 10. Is it still working? `doctor` and `check`

`doctor`, inside: file permissions, config, clock drift against an HTTP date (TOTP dies when the clock drifts), target
banners and host keys, notification sent for real, date of the last complete login.

`check`, a small script **run from outside** the network, by cron or a monitoring tool:

1. DNS, TLS and certificate expiry of the public name.
2. SSH banner and expected host key through the proxy.
3. That authentication without a key is refused.

With `--lan <address>`, run from a LAN machine other than the proxy, it checks that the web port does not answer.

It holds no secret, so it can run anywhere. It cannot prove a complete login: that needs a person. After 90 days without
a complete login to a target, sshatch sends a reminder. A break-glass path that was never used is only assumed to work.

## 11. Notifications and logs

Events: login, connection to a target, lockout, refused command, 90-day reminder. Content: event, instance, target,
time. Sending has a 5-second limit, runs in the background and never blocks access.

Logs go to the container output, one line per event, with the client key's fingerprint so each device is recognisable.
Commands sent to a target are not logged.

## 12. Container and releases

- Base image pinned by digest, updated by an automated pull request. A monthly rebuild picks up OpenSSH fixes.
- Images for `amd64` and `arm64` on GHCR, with checksums and provenance. No `latest` tag in the examples.
- `examples/`: compose file, Traefik route, client configuration, external check.
- `SECURITY.md` with a private reporting address, before the first public release.

## 13. Tests and acceptance

An end-to-end bench builds a proxy, two bastions and fake targets, and plays these scenarios through real SSH and web
sessions (`test/run.sh`). Last results: [docs/test-results.md](docs/test-results.md).

| # | Scenario | Expected |
|---|---|---|
| 1 | Key and code correct | Menu, then target |
| 2 | Unknown key | Refused before the code is asked |
| 3 | Wrong code; code already used, SSH then web and the reverse | Refused |
| 4 | Six wrong codes over several connections | Locked, notified, unlocked after 15 minutes |
| 5 | `node-a -oProxyCommand=id`, `-L`, `-F`, target named `-x`, `auto -- -oProxyCommand=id` | Never run on the bastion |
| 6 | Remote command with quotes, `;`, `$()` | Reaches the target unchanged, nothing evaluated on the bastion |
| 7 | `bash`, `scp`, `sftp`, port forwarding, agent forwarding | Refused |
| 8 | Second session while the first is open | Passphrase asked again |
| 9 | Target host key changed | Refused with a clear message |
| 10 | First target down; target down between probe and connection | `auto` uses the next one |
| 11 | Remote command fails | Its exit code, no retry elsewhere |
| 12 | Instance A stopped | B answers, same fingerprint |
| 13 | Web port reached without the proxy | Refused |
| 14 | Clock shifted by five minutes | `doctor` fails and says why |
| 15 | Notification service unreachable | Login not delayed |

Also: ShellCheck with no warning, and an image scan in CI.

**Release gate:** all scenarios on both architectures, a real login from the four client systems, and a **security
review by someone other than the author**. Without that review the version stays marked "beta, not reviewed".

## 14. Milestones

| Step | Content | Done when |
|---|---|---|
| M1, done | Implement R1 to R10, with their tests, R2 and R3 first | Scenarios 1 to 13 green |
| M2, done | Nothing specific to one installation; English text; `init`, `trust`, `export` | Fresh install with example values only |
| M3, done | `doctor`, `check`, reminder, notifications | Scenarios 14 and 15 green; a broken path is reported within a day |
| M4 | The author's own servers move to the public image | Two weeks without the prototype |
| M5 | Documentation, review, public v0.1.0 | Release gate |
| v0.2 | Outbound tunnel to a VPS as a second way in; more proxy examples | Works with the home router unreachable from outside |

## 15. Risks

- **A public bastion is a target.** A flaw here is worse than no tool at all. Hence the small scope, OpenSSH for
  authentication, and the review before release.
- **Full bastions do more.** People who want daily access should use one, and the README says so in its first lines.
- **Bash.** Quoting errors are the main danger. R2 and R3 were tested first.
- **Maintenance.** The monthly rebuild is a commitment. If it stops, the repository must say so.

## 16. Decisions, deviations and what remains

### Decided

- **Name and licence**: `sshatch`, MIT.
- **R6 and R7 use a small dedicated check** (`totp`, under 100 lines), called by PAM through `pam_exec` and by the web
  door. The existing PAM module counts attempts, successes included, cannot send a notification, and has its own state
  file. `oathtool` still computes the codes. The cost: `pam_exec` always prompts with "Password: ", so a line before it
  says what to type.

### Deviations from the first draft

- The passphrase is asked at the first connection of a session, not at login: `status` does not need the node key.
- A correct code that was already used is refused and logged but does not count as a failure. A replay teaches nothing,
  and typing the same code twice must not lock the owner out.
- The TOTP state is in memory, so that a full disk on the Docker host cannot close the door. A restart clears the
  lockout. Codes up to the time step of the restart are refused, so the first login may have to wait for the next code.
- `/data` is readable by root only. The bastion account gets copies in `/run` of what it needs, without the notification
  token. A change in `/data` is therefore applied by a restart, and `doctor` reports files changed since the start.
- The session agent stops with the session, or within ten seconds if the session is killed.
- `import` and the `setup` service were added, and the configuration keys `ENTRY`, `PEER`, `CLOCK_URL` and those of the
  notifications.
- `doctor` also runs by itself every day. It sends a notification when a check fails, which is how a broken path is
  reported within a day. An offline target is a note; no usable target in the default group is a failure.
- Escape sequences of the inner `ssh` are off: they would act on the bastion.
- Six capabilities are enough: `CHOWN`, `DAC_OVERRIDE`, `SETUID`, `SETGID`, `SYS_CHROOT`, `AUDIT_WRITE`.
- Scenario 14 moves the reference by five minutes, not the clock of the container, which cannot have its own.

### Remaining before v0.1.0

- Real logins from Linux, macOS, Windows and an Android terminal.
- A FIDO2 client key on real hardware. The bench uses `ed25519` keys only.
- **The security review by someone other than the author.** Who: still open.
- Then the published image: release workflow, checksums, provenance and monthly rebuild. Until then no image is published
  and CI only rebuilds and tests every month.

## 17. Repository

Public, generic, in English, with a new history. No hostname,
address, account or topology from the author's infrastructure. Real configuration and notes live in a private folder
outside the repository.
