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

### Export your tenant config

Export the live tenant into `config_data/` (the directory this root reads by default):

```bash
# export help menu
catocli export -h

# Export all with default settings
catocli export all

# Exporting all, overriding settings
catocli export all --no-account-suffix --output-directory config_data
```

---

## Deploy

Two ways to run it: **plain Terraform** (works with either auth option above) or
the **`scripts/deploy_all.py`** script (profile-based, with safety guards). It's
one Terraform root — one state, one apply.

### Apply everything

```bash
# Plain Terraform
terraform init
terraform plan

# Applying with auth set with env vars and default directory of config_data
terraform apply --auto-approve -parallelism=1

# Override auth by specifying cli profile name and overriding the config directory 
terraform apply --auto-approve -parallelism=1 -var cato_profile=your_cli_profile_here -var config_data_dir=config_data

# Or the script
python3 scripts/deploy_all.py --profile <profile>               # plan (default)
python3 scripts/deploy_all.py --profile <profile> --mode apply  # apply
```

### Apply one module (`-target`)

Scope a run to a single module. `-target` automatically pulls in that module's
dependencies through the tier gates (e.g. targeting a policy module also builds
the dependencies + sites it needs).

```bash
# Plain Terraform
terraform apply -target=module.if_rules          # Internet Firewall only
terraform apply -target=module.sites             # all sites
terraform apply -target=cato_group.this          # groups

# Or the script (repeat --target for more than one)
python3 scripts/deploy_all.py --profile <profile> --mode apply --target module.if_rules
python3 scripts/deploy_all.py --profile <profile> --mode apply --target module.sites --target module.wf_rules
```

**All targetable addresses**, grouped by tier (the order they apply in):

<details>
<summary><strong>Tier 0 — shared dependencies</strong></summary>

| Config | Target address |
|---|---|
| Global IP ranges | `cato_global_ip_ranges.this` |
| Custom applications | `cato_custom_application.this` |
| FQDN containers | `cato_fqdn_container.this` |
| IP-range containers | `cato_ip_address_range_container.this` |
| Mailing lists | `cato_mailing_list.this` |
| Webhooks | `cato_webhook.root` (and `cato_webhook.related`) |
| Subscription groups | `cato_subscription_group.this` |
| DHCP relay groups | `cato_dhcp_relay_group.this` |
| Allocated IPs | `cato_allocated_ip.this` |
| **Whole tier (gate)** | `terraform_data.dependencies_ready` |

</details>

<details>
<summary><strong>Tier 1 — sites & configs</strong></summary>

| Config | Target address |
|---|---|
| Socket sites (+ native/network ranges, WAN interfaces) | `module.sites` |
| vSocket sites | `cato_socket_site.vsocket` |
| vSocket network ranges | `cato_network_range.vsocket` |
| IPSec sites | `cato_ipsec_site.this` |
| Static hosts | `cato_static_host.this` |
| WiFi SSIDs | `cato_wifi_ssid.this` |
| Cloud interconnect sites | `cato_cloud_interconnect_site.this` |
| ZTNA app connectors | `cato_app_connector.this` |
| Private applications | `cato_private_app.this` |
| Groups | `cato_group.this` |
| **Whole tier (gate)** | `terraform_data.configs_ready` (pulls Tiers 0 + 1) |

</details>

<details>
<summary><strong>Tier 2 — policy families</strong></summary>

| Config | Target address | Config | Target address |
|---|---|---|---|
| Internet Firewall | `module.if_rules` | Application Control | `module.apc_rules` |
| WAN Firewall | `module.wf_rules` | Always-On | `module.ao_rules` |
| WAN Network | `module.wnw_rules` | Anti-Malware File Hash | `module.amfh_rules` |
| TLS Inspection | `module.tls_rules` | App Tenant Restriction | `module.atr_rules` |
| LAN Firewall | `module.lan_fw_rules` | Client Connectivity | `module.cc_rules` |
| Remote Port Forward | `module.rpf_rules` | Dynamic IP Allocation | `module.dia_rules` |
| Socket Bypass | `module.sb_rules` | Private Access | `module.pa_rules` |
| Split Tunnel | `module.st_rules` | SDP Static IP Allocation | `module.ssia_rules` |
| Terminal Server | `module.ts_rules` | Site Web Proxy | `module.swp_rules` |
| Private Access sections | `cato_private_access_section.this` | | |

</details>

### Destroy

```bash
# Plain Terraform — everything, or one module
terraform destroy
terraform destroy -target=module.if_rules

# Or the script (previewable: plans the destroy, then applies it)
python3 scripts/deploy_all.py --profile <profile> --mode destroy
python3 scripts/deploy_all.py --profile <profile> --mode destroy --target module.if_rules
```

> The script's `destroy` **hard-blocks a protected tenant** (from
> `cbcm.config.json` / `CBCM_PROTECTED_*`) with no override, and requires an
> interactive confirmation of the target account id.

> Point either path at a different data set with `--config-dir <dir>` (script) or
> `-var config_data_dir=<dir>` (Terraform) — e.g. `config_data_example`.

---

## Exporting config from a tenant

Use `catocli` to export live config into `config_data/` — one type or everything:

```bash
catocli export all --no-account-suffix   # every type at once, into config_data/
catocli export <type>                     # a single type (run `catocli export --help` to list types)
```

> Use `--no-account-suffix` so the files are named exactly what Terraform reads
> (e.g. `all_ifw_rules_and_sections.json`); without it `export all` appends the
> account id to each filename and the `file()` reads won't find them.

Commit the exported JSON to keep a versioned, restorable backup of the tenant,
and replay it into another tenant to replicate the configuration.

---

## Brownfield deployments

Adopting a tenant whose objects **already exist**? The repo ships
`migration.tf.parked` — native `import` blocks (ordered Tier 0 → 1 → 2) that
import every existing object into Terraform state **by id** instead of recreating
it. Your `config_data/*.json` must carry that tenant's own object ids.

```bash
mv migration.tf.parked migration.tf
terraform apply        # imports existing objects by id (expect "N to import, 0 to add/change/destroy")
rm migration.tf        # delete after the first successful apply
```

Any "to change" in the plan means a `config_data` export is stale — re-export
rather than let Terraform overwrite the live tenant.
