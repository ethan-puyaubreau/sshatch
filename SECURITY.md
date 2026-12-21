# Security

sshatch gives access to root shells. It is in beta and has **not been reviewed** by anyone other than its author.

## Reporting a vulnerability

Please do not open a public issue. Use GitHub private vulnerability reporting: the "Security" tab of this repository,
then "Report a vulnerability". Say which version or commit, what an attacker needs beforehand, and how to reproduce it.

This is maintained by one person, without a guaranteed delay. A confirmed problem is fixed, then published as an
advisory that credits the reporter, unless they prefer otherwise.

## Supported versions

Only the `main` branch, until a first version is released.

## Scope

The threat model and the accepted limits are in [SPEC.md](SPEC.md), sections 4 and 5. Not covered: root on the Docker
host, a compromised client device during a session, denial of service, a compromised target.

A security review by someone else is wanted and is a condition of v0.1.0. The parts that matter most are
[`shell`](rootfs/usr/local/lib/sshatch/shell), [`totp`](rootfs/usr/local/lib/sshatch/totp),
[`entrypoint`](rootfs/usr/local/lib/sshatch/entrypoint) and [`sshd_config`](rootfs/etc/ssh/sshd_config).
