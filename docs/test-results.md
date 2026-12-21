# Test results

Commit `8c558d0`, 2026-12-21, by the CI of this repository. Bench: `test/run.sh`, all groups.

| Architecture | Runner | Passed | Failed |
|---|---|---|---|
| amd64 | ubuntu-24.04 | 108 | 0 |
| arm64 (native, not emulated) | ubuntu-24.04-arm | 108 | 0 |

The same checks passed on both. In scenario 15 the login took 938 ms on amd64 and 493 ms on arm64, with a notification service that never answers.

Not covered: real logins from macOS, Windows and Android, a FIDO2 key on real hardware, the web door with a proxy on another host, and a security review by someone else.

Numbers are the scenarios of [SPEC.md](../SPEC.md), section 13. R1 to R10 are the requirements of section 5, M2 and M3 the milestones of section 14.

| # | Check | Result |
|---|---|---|
| 1 | key and code: menu, then target | passed |
| 2 | unknown key: refused before the code is asked | passed |
| 3 | wrong code refused over SSH | passed |
| 3 | right code accepted over SSH | passed |
| 3 | code used over SSH, refused by the web door | passed |
| 3 | right code accepted by the web door, then passphrase, then target | passed |
| 3 | code used by the web door, refused over SSH | passed |
| 3 | the same code given eight times at once: accepted once | passed |
| 3 | wrong code refused by the web door | passed |
| 4 | not locked after 4 wrong codes | passed |
| 4 | locked by the fifth of six wrong codes, over three connections | passed |
| 4 | right code refused during the lockout | passed |
| 4 | web door locked too | passed |
| 4 | one lockout notification | passed |
| 4 | still locked after 14 minutes | passed |
| 4 | unlocked after 15 minutes | passed |
| 5 | node-a -oProxyCommand=...: refused | passed |
| 5 | node-a -L ...: refused | passed |
| 5 | node-a -F ...: refused | passed |
| 5 | target named -x: refused | passed |
| 5 | auto -- -oProxyCommand=...: refused | passed |
| 5 | after --, an option is the text of the remote command | passed |
| 5 | menu: hostile choices are unknown choices | passed |
| 5 | (control: the restricted shell does answer when called this way) | passed |
| 5 | 24 hostile command lines refused by the restricted shell | passed |
| 5 | line break in a command line refused | passed |
| 5 | extra arguments to the shell refused | passed |
| 6 | remote command: byte for byte the same on the target | passed |
| 6 | quotes, ; and $() are evaluated on the target only | passed |
| 7 | bash: refused | passed |
| 7 | scp (old protocol): refused | passed |
| 7 | sftp, and scp with the new protocol: refused | passed |
| 7 | remote port forwarding: refused | passed |
| 7 | local port forwarding: nothing comes back | passed |
| 7 | dynamic port forwarding: refused | passed |
| 7 | agent forwarding: only the agent of the session on the bastion | passed |
| 7 | no agent forwarded to the target | passed |
| 7 | the session itself was open during these checks | passed |
| 8 | second session while the first is open: passphrase asked again | passed |
| 8 | no agent left after the sessions | passed |
| 9 | changed host key: refused with a clear message | passed |
| 9 | host key never recorded: refused | passed |
| 9 | doctor reports the changed host key | passed |
| 9 | trust warns about the change and records nothing without a yes | passed |
| 10 | target down between probe and connection: auto uses the next one | passed |
| 10 | first target down: auto uses the next one | passed |
| 11 | remote command fails: its exit code, no retry elsewhere | passed |
| 11 | link lost during a command: 255, no retry elsewhere | passed |
| 12 | export | passed |
| 12 | the archive is encrypted | passed |
| 12 | import on the second host | passed |
| 12 | import refuses to overwrite | passed |
| 12 | doctor sees the second instance | passed |
| 12 | instance A stopped: B answers, same fingerprint | passed |
| 13 | web port not reachable without the proxy (network address .1) | passed |
| 13 | web port not reachable without the proxy (network address .66) | passed |
| 13 | web port not reachable without the proxy (network address .141) | passed |
| 13 | the example publishes 2222 only | passed |
| 13 | through the proxy, nothing without the SSO | passed |
| 13 | through the proxy, the web door answers after the SSO | passed |
| 13 | check.sh fails when the port does answer | passed |
| 14 | doctor passes with the right time | passed |
| 14 | doctor sent a real notification | passed |
| 14 | clock five minutes away: doctor fails and says why | passed |
| 15 | notification service that never answers: login not delayed (limit 4000 ms) | passed |
| 15 | the failure is in the log | passed |
| 15 | doctor reports it | passed |
| M2 | a second init keeps every secret and shows none | passed |
| M2 | invalid targets stop the start-up, with their line numbers | passed |
| M2 | invalid configuration stops the start-up, and values are not printed | passed |
| M2 | direct mode, with another account name | passed |
| M3 | daily self-test reports a broken path | passed |
| M3 | reminder after 90 days without a complete login | passed |
| M3 | check.sh passes from outside | passed |
| M3 | check.sh fails on another host key | passed |
| M3 | check.sh fails on another certificate name | passed |
| M3 | the example client refuses another certificate name | passed |
| M3 | check.sh in direct mode | passed |
| M3 | the start-up closes the permissions of /data | passed |
| R1 | init refuses a client key of another type | passed |
| R1 | sshd asks for a key of an accepted type, then a code | passed |
| R4 | init refuses an empty passphrase | passed |
| R6 | current code accepted | passed |
| R6 | same code refused the second time | passed |
| R6 | code typed with a space accepted | passed |
| R6 | code three steps old refused | passed |
| R6 | code three steps ahead refused | passed |
| R6 | empty code refused | passed |
| R6 | seven digits refused | passed |
| R6 | clock set back: accepted again | passed |
| R6 | clock set back: old lockout ignored | passed |
| R6 | locked: right code refused | passed |
| R6 | failures older than 15 minutes | passed |
| R6 | failures older than 15 minutes do not lock | passed |
| R6 | fifth failure | passed |
| R6 | fifth failure locks | passed |
| R6 | empty state: refused | passed |
| R6 | damaged state: refused | passed |
| R6 | the state is not evaluated | passed |
| R6 | no secret: refused | passed |
| R6 | every case was played | passed |
| R9 | read-only root, no new privileges, the six listed capabilities | passed |
| R9 | process and memory limits | passed |
| R10 | init refuses to print the secret outside a terminal | passed |
| R10 | no secret in the logs or notifications | passed |
| R10 | the log names the client key | passed |
| R10 | the bastion account reads neither /data, nor the TOTP state, nor the host key | passed |
| R10 | no key in the image | passed |
