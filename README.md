# Cato Bulk Config Management

Infrastructure-as-code for managing a [Cato Networks](https://www.catonetworks.com/)
SASE tenant's **sites, policies, and shared objects in bulk** with Terraform.

This repo manages **each bulk module from a single JSON file** in `config_data/`.
One JSON file describes a whole policy (or object type); a matching Cato bulk
Terraform module turns it into live configuration. That JSON file is also your
**backup** — commit it after every export for a point-in-time, diffable,
restorable copy of the tenant.  

See [`config_data_example/`](config_data_example/) for a complete, generic,
working sample set (one file per module, all cross-references resolved).

---

## Modules & data structures

Each JSON file maps to one published Cato bulk module on the Terraform Registry.
Each module's page documents the exact **data structure** for its JSON.

<details>
<summary><strong>Registry modules (click to expand)</strong></summary>

| Config | Module |
|---|---|
| Sites (sockets, network ranges, WAN interfaces) | [socket-bulk-sites](https://registry.terraform.io/modules/catonetworks/socket-bulk-sites/cato/latest) |
| Internet Firewall | [bulk-if-rules](https://registry.terraform.io/modules/catonetworks/bulk-if-rules/cato/latest) |
| WAN Firewall | [bulk-wf-rules](https://registry.terraform.io/modules/catonetworks/bulk-wf-rules/cato/latest) |
| WAN Network | [bulk-wnw-rules](https://registry.terraform.io/modules/catonetworks/bulk-wnw-rules/cato/latest) |
| TLS Inspection | [bulk-tls-rules](https://registry.terraform.io/modules/catonetworks/bulk-tls-rules/cato/latest) |
| LAN Firewall | [bulk-lan-fw-rules](https://registry.terraform.io/modules/catonetworks/bulk-lan-fw-rules/cato/latest) |
| Application Control | [bulk-app-control-rules](https://registry.terraform.io/modules/catonetworks/bulk-app-control-rules/cato/latest) |
| Remote Port Forward | [bulk-rpf-rules](https://registry.terraform.io/modules/catonetworks/bulk-rpf-rules/cato/latest) |
| Socket Bypass | [bulk-sb-rules](https://registry.terraform.io/modules/catonetworks/bulk-sb-rules/cato/latest) |
| SDP Static IP Allocation | [bulk-ssia-rules](https://registry.terraform.io/modules/catonetworks/bulk-ssia-rules/cato/latest) |
| Split Tunnel | [bulk-st-rules](https://registry.terraform.io/modules/catonetworks/bulk-st-rules/cato/latest) |
| Site Web Proxy | [bulk-swp-rules](https://registry.terraform.io/modules/catonetworks/bulk-swp-rules/cato/latest) |
| Terminal Server | [bulk-ts-rules](https://registry.terraform.io/modules/catonetworks/bulk-ts-rules/cato/latest) |
| Anti-Malware File Hash | [bulk-amfh-rules](https://registry.terraform.io/modules/catonetworks/bulk-amfh-rules/cato/latest) |
| Always-On | [bulk-ao-rules](https://registry.terraform.io/modules/catonetworks/bulk-ao-rules/cato/latest) |
| App Tenant Restriction | [bulk-atr-rules](https://registry.terraform.io/modules/catonetworks/bulk-atr-rules/cato/latest) |
| Client Connectivity | [bulk-cc-rules](https://registry.terraform.io/modules/catonetworks/bulk-cc-rules/cato/latest) |
| Dynamic IP Allocation | [bulk-dia-rules](https://registry.terraform.io/modules/catonetworks/bulk-dia-rules/cato/latest) |
| Private Access | [bulk-private-access](https://registry.terraform.io/modules/catonetworks/bulk-private-access/cato/latest) |

</details>

Shared objects (global IP ranges, custom applications, FQDN/IP-range containers,
mailing lists, subscription groups, webhooks, DHCP relay groups, allocated IPs,
groups, app connectors, private apps) are managed as native resources from the
[`catonetworks/cato`](https://registry.terraform.io/providers/catonetworks/cato/latest)
provider (**>= 2.0.1**, resolves directly from the registry). Requires Terraform
**>= 1.7.0**.

---

## Authentication

Authenticate with **either an API key or a catocli profile**.

**Simplest — environment variables** (no code changes; the provider reads these
directly):

```bash
# Option A — API key
export CATO_TOKEN="your-api-key"
export CATO_ACCOUNT_ID="your-account-id"

# Option B — catocli profile (from ~/.cato/credentials)
export CATO_PROFILE="your-profile"
```

**Or in the provider block** (`providers.tf`) — the same two options:

```hcl
# Option A — API key
provider "cato" {
  token      = var.cato_token
  account_id = var.account_id
}

# Option B — catocli profile
provider "cato" {
  profile = var.cato_profile
}
```

Set the variables (`cato_token`, `account_id`, `cato_profile`) in
`terraform.tfvars` or via `TF_VAR_*`. `providers.tf` ships with the profile line
active and the token/account lines commented — uncomment whichever option you
use. An explicit `token`/`account_id` always overrides a profile.

> **Setting up catocli & multiple profiles:** the profile approach uses the Cato
> CLI, which stores named profiles in `~/.cato/credentials` (one per tenant).
> See the [catocli documentation](https://github.com/catonetworks/cato-cli) and
> its [profiles guide](https://github.com/catonetworks/cato-cli/blob/main/PROFILES.md).
> Quick start:
>
> ```bash
> pip install catocli
> catocli configure set --profile <name>   # add a profile (prompts for token + account id)
> catocli configure list                    # list configured profiles
> catocli configure use <name>              # select the active profile
> ```

---

## Deploy

**Plain Terraform** (works with either auth option above):

```bash
terraform init
terraform plan
terraform apply
```

**Or the bulk-apply script** (`scripts/deploy_all.py`, profile-based — one state,
one apply, with safety guards):

```bash
python3 scripts/deploy_all.py --profile <profile>               # plan (default)
python3 scripts/deploy_all.py --profile <profile> --mode apply  # apply
```

The script authenticates from a named catocli profile. If you only have an API
key (no profile), use the plain `terraform` commands above.

> Point either path at a different data set with `--config-dir <dir>` (script) or
> `-var config_data_dir=<dir>` (Terraform) — e.g. `config_data_example`.

---

## Exporting config from a tenant

Use `catocli` to export live config into `config_data/` — one type or everything:

```bash
catocli export all        # every type at once, into config_data/
catocli export <type>     # a single type (run `catocli export --help` to list types)
```

Commit the exported JSON to keep a versioned, restorable backup of the tenant,
and replay it into another tenant to replicate the configuration.
