# Cosmo Home add-ons: rules for Claude and Cosmo

Runbook: **docs/RUNBOOK.md** (how the link works, install, weekly update, backup/restore, health checks, fixes).
Upkeep is tracked at https://crm.bmssi.ca/maintenance ("Cosmo Connect add-on and relay server", weekly; "Cosmo Home
reachable through the relay", automatic daily check in benchmark-crm `src/lib/upkeep-checks.ts`).

- Never commit a token, password or key. The relay link token lives only in `/etc/frp/token` on the relay and in the
  add-on's Configuration tab; the Key tracker (crm.bmssi.ca/settings/keys) records its name and place, never the value.
- Any add-on change: bump `version` in `cosmo_connect/config.yaml` and add a line to `cosmo_connect/CHANGELOG.md`.
- Keep `relay/setup.sh` and `relay/update.sh` safe to re-run; check them with `bash -n` before pushing.
- Update the relay before the add-on. Updates back up first and roll back on failure (Justin's update rule).
- Before adding any service, account or subscription, check the CRM's stack (https://crm.bmssi.ca/settings/spend#stack; Claude: CRM connector tool
  `get_stack`) and use the approved pick; anything new needs Justin's OK and goes in the Key tracker.
- Don't change Home Assistant itself from here; HA updates run from the CRM with HA backups first.
