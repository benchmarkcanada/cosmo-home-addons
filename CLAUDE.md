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

## Before adding any service (protocol, Justin Dec 12 2026)
Applies to every new service, account, API key, SDK for a paid service, trial, subscription or domain.
1. Call the CRM connector tool `get_stack` (or open https://crm.bmssi.ca/settings/spend#stack) and find the job.
2. Use the approved pick and its EXISTING account. Never open a second account at a company we already use.
3. Nothing fits: tell Justin why, with the cost, and wait for his OK. No trial or sign-up before that.
4. Same piece of work: add it to the Key tracker (https://crm.bmssi.ca/settings/keys) with job, stack role, project, cost,
   renew/expiry date and where the key is kept (never the value); add any upkeep to https://crm.bmssi.ca/maintenance.
5. Found waste (duplicate, unused, oversized plan)? Log it with `log_saving` (Savings log, Digital Spend). Never cancel
   or downgrade a paid service yourself: list it for Justin.
AI order for every app: Cosmo on local Qwen, then Claude (Justin's desktop subscription), then the Claude API (two orgs,
US$200/month cap each), then Gemini. The weekly Stack review flags keys and card charges that aren't on the Stack.

## Claude permissions (Justin, Jan 1 2027)
`.claude/settings.json` is the shared allow/deny list, identical in every benchmarkcanada repo. Change it in
cosmo-dev `claude-permissions/project-settings.json` first, then copy it here. PCs run auto mode with our rules from
`claude-permissions/user-settings.json`. Runbook: cosmo-dev `claude-permissions/README.md`.
