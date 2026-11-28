ARG BUILD_FROM
FROM ${BUILD_FROM}
ARG BUILD_ARCH
# frp client, latest release, downloaded from the official GitHub releases
RUN apk add --no-cache curl jq ca-certificates \
 && case "${BUILD_ARCH}" in amd64) A=amd64 ;; aarch64) A=arm64 ;; *) echo "unsupported arch ${BUILD_ARCH}"; exit 1 ;; esac \
 && V=$(curl -fsSL https://api.github.com/repos/fatedier/frp/releases/latest | jq -r .tag_name | sed 's/^v//') \
 && curl -fsSL "https://github.com/fatedier/frp/releases/download/v${V}/frp_${V}_linux_${A}.tar.gz" | tar xz -C /tmp \
 && install -m755 "/tmp/frp_${V}_linux_${A}/frpc" /usr/bin/frpc \
 && rm -rf /tmp/frp_*
COPY run.sh /run.sh
RUN chmod a+x /run.sh
CMD ["/run.sh"]
