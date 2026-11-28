#!/usr/bin/with-contenv bashio
# Writes the frp client config from the add-on options and starts the link.
set -e
SERVER=$(bashio::config 'server')
DOMAIN=$(bashio::config 'domain')
TOKEN=$(bashio::config 'token')
LOCAL_HOST=$(bashio::config 'local_host')
LOCAL_PORT=$(bashio::config 'local_port')

if [ -z "${TOKEN}" ]; then
  bashio::exit.nok "Paste the relay link token into the add-on Configuration tab, then start again."
fi

umask 077
cat > /tmp/frpc.toml <<CFG
serverAddr = "${SERVER}"
serverPort = 443
loginFailExit = false
auth.method = "token"
auth.token = "${TOKEN}"
transport.tls.enable = true
transport.tls.serverName = "${SERVER}"
transport.tls.trustedCaFile = "/etc/ssl/certs/ca-certificates.crt"
transport.tls.disableCustomTLSFirstByte = true

[[proxies]]
name = "home"
type = "https"
localIP = "${LOCAL_HOST}"
localPort = ${LOCAL_PORT}
customDomains = ["${DOMAIN}"]
CFG

bashio::log.info "Connecting ${DOMAIN} to ${SERVER} (forwarding to ${LOCAL_HOST}:${LOCAL_PORT})"
exec frpc -c /tmp/frpc.toml
