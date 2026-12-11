#!/bin/bash
# Cosmo Home relay server setup (Debian 13). Safe to re-run.
# Installs: HAProxy (SNI router on 443), frps (relay), certbot, unattended-upgrades.
# No secrets in this file: the relay link token is generated on the server.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
CONNECT_HOST="${CONNECT_HOST:-connect.bmssi.ca}"
HOME_HOST="${HOME_HOST:-home.bmssi.ca}"
LE_EMAIL="${LE_EMAIL:?set LE_EMAIL to the contact address for certificate expiry notices}"

apt-get update -q
apt-get install -y -q haproxy certbot unattended-upgrades curl jq openssl

# frp server (latest release)
V=$(curl -fsSL https://api.github.com/repos/fatedier/frp/releases/latest | jq -r .tag_name | sed 's/^v//')
curl -fsSL "https://github.com/fatedier/frp/releases/download/v${V}/frp_${V}_linux_amd64.tar.gz" | tar xz -C /tmp
install -m755 "/tmp/frp_${V}_linux_amd64/frps" /usr/local/bin/frps
rm -rf /tmp/frp_*
echo "frps ${V} installed"

# Certificate for the relay's control address (port 80 is used only during issue/renewal)
systemctl stop haproxy || true
certbot certonly --standalone -n --agree-tos -m "$LE_EMAIL" -d "$CONNECT_HOST" \
  --deploy-hook 'systemctl restart frps'

# Link token (generated once, kept on the server)
mkdir -p /etc/frp
[ -s /etc/frp/token ] || openssl rand -hex 32 > /etc/frp/token
chmod 600 /etc/frp/token
TOKEN=$(cat /etc/frp/token)

cat > /etc/frp/frps.toml <<EOF
bindAddr = "127.0.0.1"
bindPort = 7000
proxyBindAddr = "127.0.0.1"
vhostHTTPSPort = 8443
auth.method = "token"
auth.token = "${TOKEN}"
transport.tls.force = true
transport.tls.certFile = "/etc/letsencrypt/live/${CONNECT_HOST}/fullchain.pem"
transport.tls.keyFile = "/etc/letsencrypt/live/${CONNECT_HOST}/privkey.pem"
EOF
chmod 600 /etc/frp/frps.toml

cat > /etc/systemd/system/frps.service <<'EOF'
[Unit]
Description=Cosmo Home relay (frps)
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=/usr/local/bin/frps -c /etc/frp/frps.toml
Restart=always
RestartSec=3
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF

# SNI router: only known hostnames get through; everything else is dropped.
cat > /etc/haproxy/haproxy.cfg <<EOF
global
  log /dev/log local0
  maxconn 4000

defaults
  mode tcp
  log global
  option tcplog
  timeout connect 5s
  timeout client 1h
  timeout server 1h

frontend tls_in
  bind :443
  tcp-request inspect-delay 5s
  tcp-request content accept if { req_ssl_hello_type 1 }
  use_backend frp_ctrl if { req_ssl_sni -i ${CONNECT_HOST} }
  use_backend frp_vhost if { req_ssl_sni -i ${HOME_HOST} }
  default_backend drop

backend frp_ctrl
  server frps 127.0.0.1:7000

backend frp_vhost
  server frps 127.0.0.1:8443

backend drop
  tcp-request content reject
EOF
haproxy -c -f /etc/haproxy/haproxy.cfg

# HAProxy only listens on 443, so certbot renewals can use port 80 at any time.

# Weekly update with backup and rollback (relay/update.sh), Mondays 09:30 UTC = 2:30 a.m. Edmonton.
mkdir -p /opt/cosmo-relay
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$HERE/update.sh" ]; then install -m755 "$HERE/update.sh" /opt/cosmo-relay/update.sh
else curl -fsSL -o /opt/cosmo-relay/update.sh https://raw.githubusercontent.com/benchmarkcanada/cosmo-home-addons/main/relay/update.sh && chmod 755 /opt/cosmo-relay/update.sh; fi
cat > /etc/systemd/system/cosmo-relay-update.service <<EOF
[Unit]
Description=Cosmo Home relay weekly update (backup, update frps, check, roll back)
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
Environment=CONNECT_HOST=${CONNECT_HOST} HOME_HOST=${HOME_HOST}
ExecStart=/opt/cosmo-relay/update.sh
EOF
cat > /etc/systemd/system/cosmo-relay-update.timer <<'EOF'
[Unit]
Description=Cosmo Home relay weekly update

[Timer]
OnCalendar=Mon *-*-* 09:30:00 UTC
Persistent=true

[Install]
WantedBy=timers.target
EOF

systemctl daemon-reload
systemctl enable --now frps
systemctl restart frps
systemctl enable haproxy
systemctl restart haproxy
systemctl enable --now unattended-upgrades
systemctl enable --now cosmo-relay-update.timer
systemctl is-active frps haproxy
echo "SETUP-DONE"
