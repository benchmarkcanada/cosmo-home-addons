#!/bin/bash
# Cosmo Home relay: weekly update with backup first and automatic rollback. Safe to run any time, as root.
# Installed by setup.sh to /opt/cosmo-relay/update.sh and run by cosmo-relay-update.timer (Mondays 09:30 UTC).
#   1. Backs up /etc/frp, HAProxy config, the frps unit and binary, and /etc/letsencrypt (keeps the newest 8).
#   2. Updates frps to the newest frp release (checksum verified) if it is behind.
#   3. Checks home answers through the relay; if not, puts the previous frps back.
# Debian packages (HAProxy, certbot, OS) are updated daily by unattended-upgrades, not here.
set -euo pipefail
CONNECT_HOST="${CONNECT_HOST:-connect.bmssi.ca}"
HOME_HOST="${HOME_HOST:-home.bmssi.ca}"
BACKUPS=/var/backups/cosmo-relay
log() { echo "$(date -u +%FT%TZ) $*"; }

# Home answers through HAProxy → frps → the add-on, tried for up to 60 s (the add-on reconnects on its own).
home_ok() {
  for _ in $(seq 12); do
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 8 --resolve "${HOME_HOST}:443:127.0.0.1" "https://${HOME_HOST}/manifest.json" || true)
    [ "$code" = "200" ] && return 0
    sleep 5
  done
  return 1
}

# 1. Backup
mkdir -p "$BACKUPS"; chmod 700 "$BACKUPS"
STAMP=$(date -u +%Y%m%dT%H%M%SZ)
tar czf "$BACKUPS/relay-$STAMP.tgz" /etc/frp /etc/haproxy/haproxy.cfg /etc/systemd/system/frps.service /usr/local/bin/frps /etc/letsencrypt 2>/dev/null
chmod 600 "$BACKUPS/relay-$STAMP.tgz"
ls -1t "$BACKUPS"/relay-*.tgz | tail -n +9 | xargs -r rm -f
log "Backup: $BACKUPS/relay-$STAMP.tgz"

if ! home_ok; then log "HEALTH-BEFORE-FAILED: ${HOME_HOST} doesn't answer through the relay. Not updating; see docs/RUNBOOK.md."; exit 1; fi

# 2. frps version
CUR=$(/usr/local/bin/frps --version)
NEW=$(curl -fsSL https://api.github.com/repos/fatedier/frp/releases/latest | jq -r .tag_name | sed 's/^v//')
if [ -z "$NEW" ] || [ "$NEW" = "null" ]; then log "Couldn't read the newest frp release; nothing changed."; exit 1; fi
if [ "$CUR" = "$NEW" ]; then
  log "frps $CUR is the newest release."
else
  log "Updating frps $CUR -> $NEW"
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  F="frp_${NEW}_linux_amd64.tar.gz"
  curl -fsSL -o "$T/$F" "https://github.com/fatedier/frp/releases/download/v${NEW}/$F"
  curl -fsSL -o "$T/sums" "https://github.com/fatedier/frp/releases/download/v${NEW}/frp_sha256_checksums.txt"
  (cd "$T" && grep " ${F}\$" sums | sha256sum -c -) || { log "Checksum failed; nothing changed."; exit 1; }
  tar xzf "$T/$F" -C "$T"
  [ "$("$T/frp_${NEW}_linux_amd64/frps" --version)" = "$NEW" ] || { log "New binary didn't run; nothing changed."; exit 1; }
  cp -p /usr/local/bin/frps /usr/local/bin/frps.prev
  install -m755 "$T/frp_${NEW}_linux_amd64/frps" /usr/local/bin/frps
  systemctl restart frps
  # 3. Health after, rollback if broken
  if systemctl is-active --quiet frps && home_ok; then
    log "frps $NEW running, ${HOME_HOST} answers."
  else
    log "ROLLBACK: frps $NEW broke the link; putting $CUR back."
    install -m755 /usr/local/bin/frps.prev /usr/local/bin/frps
    systemctl restart frps
    home_ok && log "Rolled back to $CUR, ${HOME_HOST} answers." || log "STILL-BROKEN after rollback: see docs/RUNBOOK.md."
    exit 1
  fi
fi

haproxy -q -c -f /etc/haproxy/haproxy.cfg && log "HAProxy config OK ($(haproxy -v | head -1 | awk '{print $3}'))"
END=$(openssl x509 -enddate -noout -in "/etc/letsencrypt/live/${CONNECT_HOST}/fullchain.pem" | cut -d= -f2)
log "Relay certificate ends: $END (certbot.timer renews it)"
systemctl is-active frps haproxy
log "UPDATE-DONE"
