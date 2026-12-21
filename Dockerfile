# sshatch: break-glass SSH bastion. Status: beta, not reviewed.
FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

LABEL org.opencontainers.image.title="sshatch" \
      org.opencontainers.image.description="Break-glass SSH bastion for self-hosters. Beta, not reviewed." \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.source="https://github.com/ethan-puyaubreau/sshatch"

# ttyd is not packaged by Debian: official static binary, pinned by checksum.
ARG TTYD_VERSION=1.7.7

RUN apt-get update \
 && apt-get upgrade -y \
 && apt-get install -y --no-install-recommends \
      age ca-certificates curl oathtool openssh-client openssh-server qrencode tini \
 && apt-get clean && find /var/lib/apt/lists /etc/ssh -type f \( -path '*/lists/*' -o -name 'ssh_host_*' \) -delete \
 && case "$(uname -m)" in \
      x86_64)  sum=8a217c968aba172e0dbf3f34447218dc015bc4d5e59bf51db2f2cd12b7be4f55 ;; \
      aarch64) sum=b38acadd89d1d396a0f5649aa52c539edbad07f4bc7348b27b4f4b7219dd4165 ;; \
      *) echo "unsupported architecture" >&2; exit 1 ;; \
    esac \
 && curl -fsSL -o /usr/local/bin/ttyd "https://github.com/tsl0922/ttyd/releases/download/${TTYD_VERSION}/ttyd.$(uname -m)" \
 && echo "${sum}  /usr/local/bin/ttyd" | sha256sum -c - \
 && chmod 755 /usr/local/bin/ttyd \
 && groupadd -g 61234 hatch \
 && useradd -u 61234 -g hatch -M -d /run/sshatch/home -s /usr/local/lib/sshatch/shell -p '*' hatch

COPY rootfs/ /

# The root is read-only at run time and the account name is configurable: the entrypoint writes these files in /run.
RUN chmod 755 /usr/local/lib/sshatch/* \
 && chmod 644 /usr/local/lib/sshatch/common.sh /etc/ssh/sshd_config /etc/pam.d/sshd /usr/local/share/sshatch/* \
 && ln -s /usr/local/lib/sshatch/doctor /usr/local/bin/doctor \
 && for f in passwd group shadow; do \
      cp -p "/etc/$f" "/usr/local/share/sshatch/$f" && ln -sf "/run/sshatch/$f" "/etc/$f" || exit 1; \
    done

VOLUME ["/data"]
EXPOSE 2222

HEALTHCHECK --interval=60s --timeout=5s --start-period=10s \
  CMD ["/bin/bash", "-c", "exec 3<>/dev/tcp/127.0.0.1/2222 && head -c 4 <&3 | grep -q SSH-"]

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/lib/sshatch/entrypoint"]
