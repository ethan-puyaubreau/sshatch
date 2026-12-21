# Bench image: test runner, fake targets and notification sink.
FROM docker:29-cli AS docker
FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl expect oathtool openssh-client openssh-server openssl python3 python3-websocket \
 && mkdir -p /run/sshd /root/.ssh && chmod 700 /root/.ssh && ssh-keygen -A \
 && useradd -m -s /bin/bash -p '*' verbatim && install -d -o verbatim -m 700 /home/verbatim/.ssh \
 && printf '%s\n' 'PasswordAuthentication no' 'Match User verbatim' \
      '  ForceCommand printf %%s "$SSH_ORIGINAL_COMMAND" | base64 -w 0; echo' | sed 's/%%/%/' \
      > /etc/ssh/sshd_config.d/bench.conf
COPY --from=docker /usr/local/bin/docker /usr/local/bin/docker
COPY --from=docker /usr/local/libexec/docker/cli-plugins/docker-compose /usr/local/libexec/docker/cli-plugins/docker-compose
COPY . /repo
RUN chmod +x /repo/check.sh /repo/test/group /repo/test/*.exp /repo/test/*.py
WORKDIR /repo/test
