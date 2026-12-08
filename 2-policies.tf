# -------------------------------------------------------------------------
# Tier 2 — Policies: the 18 bulk policy-family modules (catonetworks/bulk-*/cato)
# Each module reads its rules from config_data and depends on configs_ready.
# -------------------------------------------------------------------------

# WAN-network / remote-port-forward / allocated-ips read through dedicated path
# vars so an allocated-IP-remapped staging copy can be injected per target. When
# those vars are null (the default) the paths FOLLOW config_data_dir, exactly like
# every other file -- so `-var config_data_dir=<dir>` (and --config-dir) redirects
# them too.
locals {
  rpf_rules_json_file_path     = coalesce(var.rpf_rules_json_file_path, "${var.config_data_dir}/all_rpf_rules_and_sections.json")
  wnw_rules_json_file_path     = coalesce(var.wnw_rules_json_file_path, "${var.config_data_dir}/all_wnw_rules_and_sections.json")
  allocated_ips_json_file_path = coalesce(var.allocated_ips_json_file_path, "${var.config_data_dir}/allocated_ips.json")
}

# -------------------------------------------------------------------------
# Always-On — bulk module (catonetworks/bulk-ao-rules/cato)
# -------------------------------------------------------------------------
module "ao_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-ao-rules/cato"
  version = "0.0.3"
  # source = "../terraform-cato-bulk-ao-rules"

  ao_rules_json_file_path = "${var.config_data_dir}/all_ao_rules_and_sections.json"

  # Carry the source policy's on/off state across (null = leave unmanaged).
  policy_enabled     = try(one(values(jsondecode(file("${var.config_data_dir}/all_ao_rules_and_sections.json")).data.policy)).policy.enabled, null)
  allow_empty_policy = true
}

# -------------------------------------------------------------------------
# Anti-Malware File Hash — bulk module (catonetworks/bulk-amfh-rules/cato)
# -------------------------------------------------------------------------
module "amfh_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-amfh-rules/cato"
  version = "0.0.3"
  # source = "../terraform-cato-bulk-amfh-rules"

  amfh_rules_json_file_path = "${var.config_data_dir}/all_amfh_rules_and_sections.json"

  # Carry the source policy's on/off state across (null = leave unmanaged).
  policy_enabled     = try(one(values(jsondecode(file("${var.config_data_dir}/all_amfh_rules_and_sections.json")).data.policy)).policy.enabled, null)
  allow_empty_policy = true
}

# -------------------------------------------------------------------------
# App Tenant Restriction — bulk module (catonetworks/bulk-atr-rules/cato)
# -------------------------------------------------------------------------
module "atr_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-atr-rules/cato"
  version = "0.0.3"
  # source = "../terraform-cato-bulk-atr-rules"

  atr_rules_json_file_path = "${var.config_data_dir}/all_atr_rules_and_sections.json"

  # Carry the source policy's on/off state across (null = leave unmanaged).
  policy_enabled     = try(one(values(jsondecode(file("${var.config_data_dir}/all_atr_rules_and_sections.json")).data.policy)).policy.enabled, null)
  allow_empty_policy = true
}

# -------------------------------------------------------------------------
# Application Control — bulk module (catonetworks/bulk-app-control-rules/cato)
# -------------------------------------------------------------------------
module "apc_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-app-control-rules/cato"
  version = "0.0.5"
  # source = "../terraform-cato-bulk-app-control-rules"

  apc_rules_json_file_path = "${var.config_data_dir}/all_apc_rules_and_sections.json"
  # Carry the source policy's on/off state across (null = leave unmanaged).
  policy_enabled = try(one(values(jsondecode(file("${var.config_data_dir}/all_apc_rules_and_sections.json")).data.policy)).policy.enabled, null)

  # Data Control sub-toggle (exported as "ENABLED"/"DISABLED" by catocli with the round-2 fix).
  policy_data_control_enabled = try(one(values(jsondecode(file("${var.config_data_dir}/all_apc_rules_and_sections.json")).data.policy)).policy.policy_data_control_enabled == "ENABLED", false)
  allow_empty_policy          = true
}

# -------------------------------------------------------------------------
# Client Connectivity — bulk module (catonetworks/bulk-cc-rules/cato)
# -------------------------------------------------------------------------
module "cc_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-cc-rules/cato"
  version = "0.0.3"
  # source = "../terraform-cato-bulk-cc-rules"

  cc_rules_json_file_path = "${var.config_data_dir}/all_cc_rules_and_sections.json"

  # Carry the source policy's on/off state across (null = leave unmanaged).
  policy_enabled     = try(one(values(jsondecode(file("${var.config_data_dir}/all_cc_rules_and_sections.json")).data.policy)).policy.enabled, null)
  allow_empty_policy = true
}

# -------------------------------------------------------------------------
# Dynamic IP Allocation — bulk module (catonetworks/bulk-dia-rules/cato)
# -------------------------------------------------------------------------
module "dia_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-dia-rules/cato"
  version = "0.0.3"
  # source = "../terraform-cato-bulk-dia-rules"

  dia_rules_json_file_path = "${var.config_data_dir}/all_dia_rules_and_sections.json"

  # Carry the source policy's on/off state across (null = leave unmanaged).
  policy_enabled     = try(one(values(jsondecode(file("${var.config_data_dir}/all_dia_rules_and_sections.json")).data.policy)).policy.enabled, null)
  allow_empty_policy = true
}

# -------------------------------------------------------------------------
# Internet Firewall — bulk module (catonetworks/bulk-if-rules/cato)
# -------------------------------------------------------------------------
module "if_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-if-rules/cato"
  version = "0.0.13"
  # source = "../terraform-cato-bulk-if-rules"

  ifw_rules_json_file_path = "${var.config_data_dir}/all_ifw_rules_and_sections.json"
}

# -------------------------------------------------------------------------
# Internet Firewall policy toggle — on/off carried from the export's policy.enabled (native resource; no bulk module for this type)
# -------------------------------------------------------------------------
# DISABLED: cato_if_policy is not yet published in the provider (ships in the
# next release after 2.0.1 / PR #241). Uncomment once that release is out.
# resource "cato_if_policy" "this" {
#   enabled    = try(one(values(jsondecode(file("${var.config_data_dir}/all_ifw_rules_and_sections.json")).data.policy)).policy.enabled, true)
#   depends_on = [module.if_rules]
# }

# -------------------------------------------------------------------------
# LAN Firewall — bulk module (catonetworks/bulk-lan-fw-rules/cato)
# -------------------------------------------------------------------------
module "lan_fw_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-lan-fw-rules/cato"
  version = "0.0.3"
  # source = "../terraform-cato-bulk-lan-fw-rules"

  lan_fw_rules_json_file_path = "${var.config_data_dir}/all_lan_fw_rules_and_sections.json"
  allow_empty_policy          = true
}

# -------------------------------------------------------------------------
# LAN Firewall policy toggle — on/off carried from the export's policy.enabled (native resource; no bulk module for this type)
# -------------------------------------------------------------------------
# DISABLED: cato_socket_lan_policy is not yet published in the provider (ships in
# the next release after 2.0.1 / PR #241). Uncomment once that release is out.
# resource "cato_socket_lan_policy" "this" {
#   enabled    = try(one(values(jsondecode(file("${var.config_data_dir}/all_lan_fw_rules_and_sections.json")).data.policy)).policy.enabled, true)
#   depends_on = [module.lan_fw_rules]
# }

# -------------------------------------------------------------------------
# Private Access — bulk module (catonetworks/bulk-private-access/cato)
# -------------------------------------------------------------------------
module "pa_rules" {
  # Depend on the sections (below) so ordering is sections-then-rules on create
  # and, crucially, rules-then-sections on DESTROY -- a section cannot be
  # deleted while it still holds rules ("Section is not empty"). PA is the only
  # family whose sections live at the root instead of inside the bulk module
  # (the 17 others wire cato_<fam>_rule depends_on cato_<fam>_section internally).
  depends_on = [terraform_data.configs_ready, cato_private_access_section.this]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-private-access/cato"
  version = "0.0.3"
  # source = "../terraform-cato-bulk-private-access"

  pa_rules_json_file_path = "${var.config_data_dir}/all_pa_rules_and_sections.json"

  policy_enabled     = try(one(values(jsondecode(file("${var.config_data_dir}/all_pa_rules_and_sections.json")).data.policy)).policy.enabled, null)
  allow_empty_policy = true
}

# -------------------------------------------------------------------------
# Private Access Sections — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  pa_sections = try(one(values(jsondecode(file("${var.config_data_dir}/all_pa_rules_and_sections.json")).data.policy)).policy.sections, [])
}

resource "cato_private_access_section" "this" {
  for_each = { for s in local.pa_sections : s.section_name => s }

  at      = { position = "LAST_IN_POLICY" }
  section = { name = each.value.section_name }

  # NOTE: the dependency is declared on module.pa_rules (rules depend on
  # sections), NOT here. Depending on the module from the section would reverse
  # the destroy order and delete non-empty sections first.
}

# -------------------------------------------------------------------------
# Remote Port Forward — bulk module (catonetworks/bulk-rpf-rules/cato)
# -------------------------------------------------------------------------
module "rpf_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-rpf-rules/cato"
  version = "0.0.6"
  # source = "../terraform-cato-bulk-rpf-rules"

  rpf_rules_json_file_path = local.rpf_rules_json_file_path

  policy_enabled      = try(one(values(jsondecode(file(local.rpf_rules_json_file_path)).data.policy)).policy.enabled, null)
  allow_empty_policy  = true
  allocated_ip_id_map = local.rpf_allocated_ip_id_map
}

# -------------------------------------------------------------------------
# Remote Port Forward Allocated-IP Resolution — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  rpf_allocated_ips_source = jsondecode(file(local.allocated_ips_json_file_path))

  rpf_alloc_identity_by_name = {
    for a in local.rpf_allocated_ips_source :
    a.name => {
      description = try(a.description, "")
      pop         = a.popLocation.name
    }
  }

  # Distinct external-IP display names actually referenced by the RPF rules.
  rpf_rules_doc = jsondecode(file(local.rpf_rules_json_file_path))
  rpf_referenced_alloc_names = toset(compact([
    for rw in try(local.rpf_rules_doc.data.policy.remotePortFwd.policy.rules, []) :
    try(rw.rule.externalIp.name, "")
  ]))

  # Only referenced names that have a known identity get a data-source lookup.
  rpf_alloc_lookups = {
    for name in local.rpf_referenced_alloc_names :
    name => local.rpf_alloc_identity_by_name[name]
    if contains(keys(local.rpf_alloc_identity_by_name), name)
  }
}

data "cato_allocatedIp" "rpf" {
  for_each = local.rpf_alloc_lookups

  # Deferred to apply when the allocations are still pending creation in
  # 0-dependencies (greenfield target), so a plan doesn't abort before they
  # exist; the postcondition still hard-enforces once they're created.
  depends_on = [cato_allocated_ip.this]

  description_filter  = [each.value.description]
  pop_location_filter = [each.value.pop]

  lifecycle {
    postcondition {
      condition = length(self.items) > 0
      error_message = format(
        "RPF rule references allocated IP %q, but no allocation with description %q in PoP %q exists on this tenant. Create/adopt the allocation (1-dependencies) before applying this policy.",
        each.key, each.value.description, each.value.pop,
      )
    }
  }
}

locals {
  rpf_allocated_ip_id_map = {
    for name, d in data.cato_allocatedIp.rpf :
    name => d.items[0].id
  }
}

# -------------------------------------------------------------------------
# SDP Static IP Allocation — bulk module (catonetworks/bulk-ssia-rules/cato)
# -------------------------------------------------------------------------
module "ssia_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-ssia-rules/cato"
  version = "0.0.3"
  # source = "../terraform-cato-bulk-ssia-rules"

  ssia_rules_json_file_path = "${var.config_data_dir}/all_ssia_rules_and_sections.json"

  # Carry the source policy's on/off state across (null = leave unmanaged).
  policy_enabled     = try(one(values(jsondecode(file("${var.config_data_dir}/all_ssia_rules_and_sections.json")).data.policy)).policy.enabled, null)
  allow_empty_policy = true
}

# -------------------------------------------------------------------------
# Site Web Proxy — bulk module (catonetworks/bulk-swp-rules/cato)
# -------------------------------------------------------------------------
module "swp_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-swp-rules/cato"
  version = "0.0.3"
  # source = "../terraform-cato-bulk-swp-rules"

  swp_rules_json_file_path = "${var.config_data_dir}/all_swp_rules_and_sections.json"

  # Carry the source policy's on/off state across (null = leave unmanaged).
  policy_enabled     = try(one(values(jsondecode(file("${var.config_data_dir}/all_swp_rules_and_sections.json")).data.policy)).policy.enabled, null)
  allow_empty_policy = true
}

# -------------------------------------------------------------------------
# Socket Bypass — bulk module (catonetworks/bulk-sb-rules/cato)
# -------------------------------------------------------------------------
module "sb_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-sb-rules/cato"
  version = "0.0.3"
  # source = "../terraform-cato-bulk-sb-rules"

  sb_rules_json_file_path = "${var.config_data_dir}/all_sb_rules_and_sections.json"

  # Carry the source policy's on/off state across (null = leave unmanaged).
  policy_enabled     = try(one(values(jsondecode(file("${var.config_data_dir}/all_sb_rules_and_sections.json")).data.policy)).policy.enabled, null)
  allow_empty_policy = true
}

# -------------------------------------------------------------------------
# Split Tunnel — bulk module (catonetworks/bulk-st-rules/cato)
# -------------------------------------------------------------------------
module "st_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-st-rules/cato"
  version = "0.0.3"
  # source = "../terraform-cato-bulk-st-rules"

  st_rules_json_file_path = "${var.config_data_dir}/all_st_rules_and_sections.json"

  # Carry the source policy's on/off state across (null = leave unmanaged).
  policy_enabled     = try(one(values(jsondecode(file("${var.config_data_dir}/all_st_rules_and_sections.json")).data.policy)).policy.enabled, null)
  allow_empty_policy = true
}

# -------------------------------------------------------------------------
# Terminal Server — bulk module (catonetworks/bulk-ts-rules/cato)
# -------------------------------------------------------------------------
module "ts_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-ts-rules/cato"
  version = "0.0.3"
  # source = "../terraform-cato-bulk-ts-rules"

  ts_rules_json_file_path = "${var.config_data_dir}/all_ts_rules_and_sections.json"

  # Carry the source policy's on/off state across (null = leave unmanaged).
  policy_enabled = try(one(values(jsondecode(file("${var.config_data_dir}/all_ts_rules_and_sections.json")).data.policy)).policy.enabled, null)

  # Greenfield family — no live rules yet; guard disabled deliberately.
  allow_empty_policy = true
}

# -------------------------------------------------------------------------
# TLS Inspection — bulk module (catonetworks/bulk-tls-rules/cato)
# -------------------------------------------------------------------------
module "tls_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-tls-rules/cato"
  version = "0.0.5"
  # source = "../terraform-cato-bulk-tls-rules"

  tls_rules_json_file_path = "${var.config_data_dir}/all_tls_rules_and_sections.json"
  allow_empty_policy       = true
}

# -------------------------------------------------------------------------
# TLS Inspection policy toggle — on/off carried from the export's policy.enabled (native resource; no bulk module for this type)
# -------------------------------------------------------------------------
# cato_tls_inspect_policy is not yet published in the provider (ships in the next
# release after 2.0.1 / PR #241).
# resource "cato_tls_inspect_policy" "this" {
#   enabled    = try(one(values(jsondecode(file("${var.config_data_dir}/all_tls_rules_and_sections.json")).data.policy)).policy.enabled, true)
#   depends_on = [module.tls_rules]
# }

# -------------------------------------------------------------------------
# WAN Firewall — bulk module (catonetworks/bulk-wf-rules/cato)
# -------------------------------------------------------------------------
module "wf_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-wf-rules/cato"
  version = "0.0.14"
  # source = "../terraform-cato-bulk-wf-rules"

  wf_rules_json_file_path = "${var.config_data_dir}/all_wf_rules_and_sections.json"
  allow_empty_policy      = true
}

# -------------------------------------------------------------------------
# WAN Firewall policy toggle — on/off carried from the export's policy.enabled (native resource; no bulk module for this type)
# -------------------------------------------------------------------------
# cato_wf_policy is not yet published in the provider (ships in the next release
# after 2.0.1 / PR #241).
# resource "cato_wf_policy" "this" {
#   enabled    = try(one(values(jsondecode(file("${var.config_data_dir}/all_wf_rules_and_sections.json")).data.policy)).policy.enabled, true)
#   depends_on = [module.wf_rules]
# }

# -------------------------------------------------------------------------
# WAN Network — bulk module (catonetworks/bulk-wnw-rules/cato)
# -------------------------------------------------------------------------
module "wnw_rules" {
  depends_on = [terraform_data.configs_ready]
  # TEMP (local-clone test until modules stabilize); restore the 2 lines below to publish:
  source  = "catonetworks/bulk-wnw-rules/cato"
  version = "0.0.5"
  # source = "../terraform-cato-bulk-wnw-rules"

  wnw_rules_json_file_path = local.wnw_rules_json_file_path

  policy_enabled      = try(one(values(jsondecode(file(local.wnw_rules_json_file_path)).data.policy)).policy.enabled, null)
  allow_empty_policy  = true
  allocated_ip_id_map = local.wnw_allocated_ip_id_map
}

# -------------------------------------------------------------------------
# WAN Network Allocated-IP Resolution — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  wnw_allocated_ips_source = jsondecode(file(local.allocated_ips_json_file_path))

  wnw_alloc_identity_by_name = {
    for a in local.wnw_allocated_ips_source :
    a.name => {
      description = try(a.description, "")
      pop         = a.popLocation.name
    }
  }

  # Distinct allocation display names referenced across all NAT rules.
  wnw_rules_doc = jsondecode(file(local.wnw_rules_json_file_path))
  wnw_referenced_alloc_names = toset(flatten([
    for rw in try(local.wnw_rules_doc.data.policy.wanNetwork.policy.rules, []) : [
      for ip in try(rw.rule.configuration.allocationIp, []) : try(ip.name, "")
    ]
  ]))

  wnw_alloc_lookups = {
    for name in local.wnw_referenced_alloc_names :
    name => local.wnw_alloc_identity_by_name[name]
    if name != "" && contains(keys(local.wnw_alloc_identity_by_name), name)
  }
}

data "cato_allocatedIp" "wnw" {
  for_each = local.wnw_alloc_lookups

  # Deferred to apply when the allocations are still pending creation in
  # 0-dependencies (greenfield target), so a plan doesn't abort before they
  # exist; the postcondition still hard-enforces once they're created.
  depends_on = [cato_allocated_ip.this]

  description_filter  = [each.value.description]
  pop_location_filter = [each.value.pop]

  lifecycle {
    postcondition {
      condition = length(self.items) > 0
      error_message = format(
        "WAN-network NAT rule references allocated IP %q, but no allocation with description %q in PoP %q exists on this tenant. Create/adopt the allocation (1-dependencies) before applying this policy.",
        each.key, each.value.description, each.value.pop,
      )
    }
  }
}

locals {
  wnw_allocated_ip_id_map = {
    for name, d in data.cato_allocatedIp.wnw :
    name => d.items[0].id
  }
}
