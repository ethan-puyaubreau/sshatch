#!/usr/bin/env bash
# ShellCheck on every shell script, with no warning accepted. Needs Docker only.
# The files are placed as in the image, so that sourced files are followed.
cd "$(dirname "$0")/.." || exit 1
export MSYS_NO_PATHCONV=1
tar -cf - check.sh rootfs test | docker run --rm -i --entrypoint sh koalaman/shellcheck-alpine:v0.11.0 -c '
  mkdir /repo && cd /repo && tar -xf - && cp -r rootfs/usr/local/lib/sshatch /usr/local/lib/ || exit 2
  # The bench evaluates its conditions later, hence the two exclusions there.
  shellcheck -x /usr/local/lib/sshatch/* check.sh test/run.sh test/lint.sh test/scan.sh &&
  shellcheck -x -e SC2016,SC2034 test/group test/totp-cases.sh test/lib.sh test/groups/*.sh &&
  echo "shellcheck: no warning"'
