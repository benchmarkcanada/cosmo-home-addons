# Cosmo Home link runbook (Cosmo Connect add-on + relay)

How to install, update, back up, restore and fix the link that makes **https://home.bmssi.ca** work from anywhere.
Written so Cosmo or any Claude can follow it without asking. Listed at https://crm.bmssi.ca/maintenance as
"Cosmo Connect add-on and relay server" (weekly update job) and "Cosmo Home reachable through the relay"
(automatic daily check).

## How it fits together

```
phone/browser ──TLS──► relay VM :443 (HAProxy, routes by hostname only)
                           ├─ connect.bmssi.ca ─► frps :7000 (control link, relay's own Let's Encrypt cert)
                           └─ home.bmssi.ca ────► frps :8443 ─► frp tunnel ─► Cosmo Connect add-on (frpc) in HA
                                                                                └─► NGINX SSL proxy add-on :443 ─► HA
```

- The **relay never decrypts** home traffic: HTTPS for home.bmssi.ca ends at the NGINX SSL proxy add-on in Home
  Assistant. The relay only sees the hostname.
- The add-on dials **out** to the relay, so no ports are open at home (works behind Starlink CGNAT).
- Any hostname HAProxy doesn't know is dropped.

| Part | Where | Source |
| --- | --- | --- |
| Cosmo Connect add-on | Home Assistant → Settings → Add-ons → Cosmo Connect | `cosmo_connect/` (this repo) |
| Relay VM | Google Cloud, Debian 13, external IP 34.130.145.247 (also serves vpn.bmssi.ca) | `relay/setup.sh`, `relay/update.sh` |
| DNS | Cloudflare zone bmssi.ca: `connect` and `home` point at the relay VM's IP, **DNS only** (grey cloud) | |
| Link token | On the relay in `/etc/frp/token`; pasted into the add-on's Configuration tab | Key tracker: crm.bmssi.ca/settings/keys |

The token is a secret: never put it in this repo, a doc, a chat or a CRM note. Record only its name and where it
is kept in the Key tracker.

## Health checks

Automatic (CRM, daily): `cosmo_connect` in `src/lib/upkeep-checks.ts` of benchmark-crm. Passes when
`https://home.bmssi.ca/manifest.json` answers 200 and both certificates (home.bmssi.ca, connect.bmssi.ca) have 14+
days. A failure shows on the maintenance item and in the 7 a.m. email.

By hand, from any computer:

```bash
curl -s -o /dev/null -w '%{http_code}\n' https://home.bmssi.ca/manifest.json   # 200 = whole chain works
echo | openssl s_client -connect connect.bmssi.ca:443 -servername connect.bmssi.ca 2>/dev/null | openssl x509 -noout -enddate
echo | openssl s_client -connect home.bmssi.ca:443 -servername home.bmssi.ca 2>/dev/null | openssl x509 -noout -enddate
```

On the relay VM:

```bash
sudo systemctl is-active frps haproxy                      # both "active"
sudo journalctl -u frps -n 50 --no-pager                   # look for "new proxy [home]" / login errors
curl -s -o /dev/null -w '%{http_code}\n' --resolve home.bmssi.ca:443:127.0.0.1 https://home.bmssi.ca/manifest.json
sudo systemctl list-timers cosmo-relay-update.timer certbot.timer
```

In Home Assistant: Settings → Add-ons → Cosmo Connect → **Log**. A good start ends with
`Connecting home.bmssi.ca to connect.bmssi.ca` followed by frpc's `start proxy success`.

## Reach the relay VM

VM `cosmo-relay`, Google Cloud project `cosmo-home-516121` (Cosmo Home), zone `northamerica-northeast2-a`.
Port 22 is only open to Google's IAP range, so always add `--tunnel-through-iap`. No SSH client needed: open
Cloud Shell in the browser (https://shell.cloud.google.com/?project=cosmo-home-516121; first time, click Authorize),
then:

```bash
gcloud compute ssh cosmo-relay --zone northamerica-northeast2-a --tunnel-through-iap
```

One command without staying logged in: add `--quiet --command 'sudo /opt/cosmo-relay/update.sh'`.

## Install from scratch

Relay (new Debian 13 VM with a static IP, firewall open on tcp 80 and 443 only):

1. Point `connect.bmssi.ca` and `home.bmssi.ca` at the VM's IP in Cloudflare, DNS only.
2. On the VM, as root (the email gets Let's Encrypt expiry notices):

```bash
apt-get update && apt-get install -y git
git clone https://github.com/benchmarkcanada/cosmo-home-addons /opt/cosmo-home-addons
LE_EMAIL=<notices@yourdomain> bash /opt/cosmo-home-addons/relay/setup.sh
cat /etc/frp/token      # the link token: paste into the add-on, never anywhere else
```

`setup.sh` is safe to re-run. It installs HAProxy, frps (newest release), certbot, unattended-upgrades and the
weekly update timer, and ends with `SETUP-DONE`.

Home Assistant:

1. Settings → Add-ons → Add-on Store → ⋮ → Repositories → add `https://github.com/benchmarkcanada/cosmo-home-addons`.
2. Install **NGINX Home Assistant SSL proxy** (with a certificate for home.bmssi.ca) if it isn't there.
3. Install **Cosmo Connect** → Configuration: paste the token; keep server `connect.bmssi.ca`, domain
   `home.bmssi.ca`, local host `core-nginx-proxy`, port 443 → Save → Start, turn on **Start on boot** and **Watchdog**.
4. Check the log, then `https://home.bmssi.ca`.

## Weekly update (Justin's rule: check every 7 days, back up first, then update)

| What | How it updates | Backup first |
| --- | --- | --- |
| Debian, HAProxy, certbot on the relay | unattended-upgrades, daily, by itself | not needed (package updates) |
| frps on the relay | `cosmo-relay-update.timer` runs `/opt/cosmo-relay/update.sh` Mondays 09:30 UTC | the script tars `/etc/frp`, HAProxy config, frps unit + binary, `/etc/letsencrypt` to `/var/backups/cosmo-relay/` (newest 8), and keeps `/usr/local/bin/frps.prev` |
| Relay certificate | `certbot.timer`, twice a day; restarts frps after renewal | certbot keeps old certs |
| Cosmo Connect add-on (frpc) | bump `version` in `cosmo_connect/config.yaml` and merge; HA shows the update and the CRM's nightly HA auto-update installs it | HA backup (`update.install` with backup) |
| Home Assistant itself | CRM nightly auto-update (maintenance item "Home Assistant updates waiting") | HA backup |

Installed Dec 11 2026: the timer runs Mondays 09:30 UTC (2:30 a.m. Edmonton). The relay's Let's Encrypt account
has no email on file, so re-running `setup.sh` needs `LE_EMAIL=` set to a notices address; the daily CRM check
watches certificate expiry either way.

The weekly job "Cosmo Connect add-on and relay server" on /maintenance (done by Claude):

1. On the relay, run the update now and read its last lines (`UPDATE-DONE`, or what failed):
   ```bash
   sudo /opt/cosmo-relay/update.sh
   ```
   Or read the last automatic run: `sudo journalctl -u cosmo-relay-update -n 30 --no-pager`.
2. Add-on: the add-on downloads the newest frpc when it is built. If frps was updated to a new frp version since
   the add-on's last version bump, bump the add-on so it rebuilds:
   - `cosmo_connect/config.yaml`: `version` + 0.0.1, and a line in `cosmo_connect/CHANGELOG.md`.
   - PR, merge. Within a day HA lists the update; the nightly auto-update installs it with a backup.
   Update the relay **first**, then the add-on (newer frps accepts older frpc; not always the other way round).
3. Check the automatic item "Cosmo Home reachable through the relay" is green (or press Check now).
4. Log the frps version, add-on version and certificate end dates on the item.

## Backup and restore

- Relay config: `/var/backups/cosmo-relay/relay-<time>.tgz` (made by every update run). Restore:
  ```bash
  sudo tar xzf /var/backups/cosmo-relay/relay-<time>.tgz -C /
  sudo systemctl daemon-reload && sudo systemctl restart frps haproxy
  ```
  Restoring brings back the same token, so the add-on keeps working.
- Relay lost completely: build a new VM with **Install from scratch**. Either restore a backup tarball (same token)
  or paste the new `/etc/frp/token` into the add-on. Re-point DNS if the IP changed.
- Previous frps only: `sudo install -m755 /usr/local/bin/frps.prev /usr/local/bin/frps && sudo systemctl restart frps`.
- Home Assistant: Settings → System → Backups → pick one → Restore. The add-on's token is part of HA backups.
  Monthly copy off the box: maintenance item "Home Assistant backup copied off the box".

## Common failures

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| home.bmssi.ca times out, relay `frps` active, journal shows no `home` proxy | Add-on stopped or HA rebooting | HA → Add-ons → Cosmo Connect → Start; check Watchdog is on |
| Add-on log: `token in login doesn't match` / authorization failed | Token changed on the relay | Paste `/etc/frp/token` into the add-on, restart it |
| Add-on log: TLS / certificate error to connect.bmssi.ca | Relay cert expired or renewal failed | On relay: `sudo certbot renew` then `sudo systemctl restart frps`; port 80 must be open for renewal |
| Browser shows certificate error for home.bmssi.ca | HA's own cert expired (NGINX SSL proxy) | Renew in HA (the add-on that issues it), restart NGINX SSL proxy |
| Add-on log: `connection refused` to 127.0.0.1/core-nginx-proxy | NGINX SSL proxy add-on not running | Start it; confirm local_host/local_port in Cosmo Connect |
| `frps` not active after an update | New frp release broke something | `update.sh` rolls back itself; else the "Previous frps only" step above |
| `haproxy` fails to start | Config edited by hand | `sudo haproxy -c -f /etc/haproxy/haproxy.cfg`; restore the config from the backup tarball, or re-run setup.sh |
| Everything up but home.bmssi.ca still fails | Cloudflare proxy (orange cloud) turned on | Set both records to DNS only |
| Whole relay unreachable | VM stopped / GCP issue | Start the VM in Cloud console; if gone, Install from scratch |

## Change rules

- Never commit a token, password or key. The add-on's token field is a `password` option.
- Every add-on change bumps `version` in `cosmo_connect/config.yaml` and adds a CHANGELOG line, or HA won't offer it.
- Keep `relay/setup.sh` safe to re-run: the live relay is rebuilt from it.
