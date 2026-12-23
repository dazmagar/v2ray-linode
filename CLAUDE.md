# v2ray-linode

Terraform for VPN servers (3x-ui + Xray + Caddy) on Linode. **One checkout manages several servers.** This repo is public: no addresses, domains, keys or panel paths in tracked files.

The live inventory (servers, addresses, what else runs on them, open tasks) is in `CLAUDE.local.md`, which is not in git. Read it before touching a server, and update it when something changes.

## How servers are separated

Each server has the same name in three places:

- Terraform workspace `<name>` (state in `terraform.tfstate.d/<name>/`)
- settings in `servers/<name>.tfvars`
- backups in `modules/backup/xui_backup/<name>/`

`common.auto.tfvars` holds the token, SSH user and key paths for all of them. All of this is gitignored and exists only on this machine.

## Commands

Always name the server twice, workspace and var file:

```bash
TF_WORKSPACE=<name> terraform plan -var-file=servers/<name>.tfvars
```

```powershell
$env:TF_WORKSPACE = "<name>"; terraform plan -var-file="servers/<name>.tfvars"
```

A mismatch fails with "These settings are for workspace ...". Do not work around that check.

## Rules

- Read the plan before every apply. `linode_instance` must not be replaced or destroyed on a live server: the address and the panel database go with it.
- An address change makes all provisioners rerun, which restarts 3x-ui and rewrites the Caddyfile.
- Take a backup before upgrades (README, "Manual backup").
- Clients live in the 3x-ui database of each server, not in Terraform.
