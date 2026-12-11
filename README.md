# Cosmo Home add-ons

Home Assistant add-ons and relay server setup for Cosmo Home by Benchmark Site Services.

- `cosmo_connect/` - Cosmo Connect add-on: outbound encrypted link to the relay.
- `relay/setup.sh` - sets up the relay server (HAProxy SNI router, frp server, Let's Encrypt, weekly update timer).
- `relay/update.sh` - weekly relay update: backup first, update frps, check, roll back if broken.
- **`docs/RUNBOOK.md`** - install, update, backup and restore, health checks and common failures. Start here.

This repository contains no passwords, keys or tokens.

Add to Home Assistant: Settings > Add-ons > Add-on Store > menu > Repositories > `https://github.com/benchmarkcanada/cosmo-home-addons`
