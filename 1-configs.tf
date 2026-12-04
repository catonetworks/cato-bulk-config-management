# -------------------------------------------------------------------------
# Tier 1 — Configs: sites, app connectors, private apps, groups
# Sites use the socket-bulk-sites module; the rest are native resources.
# -------------------------------------------------------------------------

# -------------------------------------------------------------------------
# Socket Sites — bulk module (catonetworks/socket-bulk-sites/cato)
# -------------------------------------------------------------------------
module "sites" {
  depends_on = [terraform_data.dependencies_ready]
  source     = "catonetworks/socket-bulk-sites/cato"
  version    = "0.0.14"
  # Local dev override (uncomment to use a local module clone):
  # source = "../../../catonetworks/terraform-cato-socket-bulk-sites"
  # version = "0.0.14"

  sites_json_file_path = "${var.config_data_dir}/socket_sites.json"
}

# -------------------------------------------------------------------------
# vSocket Sites — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  vsocket_sites_data = try(jsondecode(file("${var.config_data_dir}/vsocket_sites.json")).sites, [])

  # snapshot ProtoType -> creatable SiteConnectionTypeEnum
  cloud_connection_type_map = {
    "VSOCKET_VGX_AWS"   = "SOCKET_AWS1500"
    "VSOCKET_VGX_AZURE" = "SOCKET_AZ1500"
    "VSOCKET_VGX_ESX"   = "SOCKET_ESX1500"
    "VSOCKET_VGX"       = "SOCKET_ESX1500"
    "SOCKET_AWS1500"    = "SOCKET_AWS1500"
    "SOCKET_AZ1500"     = "SOCKET_AZ1500"
    "SOCKET_GCP1500"    = "SOCKET_GCP1500"
    "SOCKET_ESX1500"    = "SOCKET_ESX1500"
  }
}

resource "cato_socket_site" "vsocket" {
  for_each = { for s in local.vsocket_sites_data : s.name => s }

  name            = each.value.name
  description     = try(each.value.description, "")
  connection_type = local.cloud_connection_type_map[each.value.connection_type]
  site_type       = each.value.type

  native_range = {
    native_network_range = each.value.native_range.subnet
    local_ip             = try(each.value.native_range.local_ip, cidrhost(each.value.native_range.subnet, 1))
  }

  site_location = {
    country_code = each.value.site_location.countryCode
    timezone     = each.value.site_location.timezone
    state_code   = try(each.value.site_location.stateCode, "") != "" ? each.value.site_location.stateCode : null
    city         = try(each.value.site_location.city, "") != "" ? each.value.site_location.city : null
  }

  lifecycle {
    prevent_destroy = false
  }
}

output "vsocket_sites" {
  description = "Map of cloud/vSocket placeholder sites by name -> site id."
  value       = { for name, s in cato_socket_site.vsocket : name => s.id }
}

# -------------------------------------------------------------------------
# vSocket Network Ranges — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  vsocket_network_ranges = merge({}, [
    for s in local.vsocket_sites_data : {
      for nr in flatten([for li in try(s.lan_interfaces, []) : try(li.network_ranges, [])]) :
      "${s.name}:${nr.name}" => merge(nr, { site_name = s.name })
      # A range flagged native_range is the site's own native range, which
      # cato_socket_site.vsocket already creates. Some exports list it here too.
      if try(nr.native_range, false) != true
    }
  ]...)
}

resource "cato_network_range" "vsocket" {
  for_each = local.vsocket_network_ranges

  site_id         = cato_socket_site.vsocket[each.value.site_name].id
  interface_index = try(each.value.interface_index, null)
  name            = each.value.name
  range_type      = each.value.range_type
  subnet          = each.value.subnet
  gateway         = try(each.value.gateway, "") != "" ? each.value.gateway : null
  local_ip        = try(each.value.local_ip, "") != "" ? each.value.local_ip : null
  vlan            = try(each.value.vlan, null) != null && try(each.value.vlan, "") != "" ? tonumber(each.value.vlan) : null
  # identity translation (translated == subnet) is a no-op and is rejected on
  # tenants with Static Range Translation disabled
  translated_subnet = try(each.value.translated_subnet, "") != "" && try(each.value.translated_subnet, "") != each.value.subnet ? each.value.translated_subnet : null
  internet_only     = try(each.value.internet_only, null)
  # the provider rejects mdns_reflector on Routed ranges, even when false
  mdns_reflector = each.value.range_type == "Routed" ? null : try(each.value.mdns_reflector, null)
  dhcp_settings = try(each.value.dhcp_settings.dhcp_type, null) != null ? {
    dhcp_type              = each.value.dhcp_settings.dhcp_type
    ip_range               = try(each.value.dhcp_settings.ip_range, null)
    relay_group_id         = try(each.value.dhcp_settings.relay_group_id, null)
    relay_group_name       = try(each.value.dhcp_settings.relay_group_name, null)
    dhcp_microsegmentation = try(each.value.dhcp_settings.dhcp_microsegmentation, null)
  } : null
}

output "vsocket_network_ranges" {
  description = "Network ranges inside vSocket placeholder sites, \"<site>:<range>\" -> id."
  value       = { for k, r in cato_network_range.vsocket : k => r.id }
}

# -------------------------------------------------------------------------
# IPSec Sites — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  ipsec_sites_data = [
    for s in try(jsondecode(file("${var.config_data_dir}/ipsec_sites.json")).sites, []) : s
    if !contains(var.ipsec_sites_exclude, s.name)
  ]
}

resource "cato_ipsec_site" "this" {
  for_each = { for s in local.ipsec_sites_data : s.name => s }

  name                 = each.value.name
  description          = try(each.value.description, "") # Required by the resource
  site_type            = each.value.type
  native_network_range = each.value.native_range.subnet

  site_location = {
    country_code = each.value.site_location.countryCode
    timezone     = each.value.site_location.timezone
    state_code   = try(each.value.site_location.stateCode, "") != "" ? each.value.site_location.stateCode : null
    city         = try(each.value.site_location.city, "") != "" ? each.value.site_location.city : null
  }

  ipsec = merge(
    {
      primary = try(each.value.ipsec.primary, null) == null ? {
        destination_type  = null
        public_cato_ip_id = null
        } : {
        destination_type  = try(each.value.ipsec.primary.destination_type, "IPv4")
        public_cato_ip_id = try(local.ipsec_public_cato_ip_id_by_name[each.value.ipsec.primary.public_cato_ip_name], null)
      }
    },
    try(each.value.ipsec.secondary, null) != null ? {
      secondary = {
        destination_type  = try(each.value.ipsec.secondary.destination_type, "IPv4")
        public_cato_ip_id = try(local.ipsec_public_cato_ip_id_by_name[each.value.ipsec.secondary.public_cato_ip_name], null)
      }
    } : {}
  )

  lifecycle {
    precondition {
      condition = can(each.value.ipsec)
      error_message = format(
        "IPSec site %q has no ipsec block in config_data/ipsec_sites.json, so its endpoints are unknown. Export it again with a catocli that records them (scripts/export_source.py does).",
        each.key,
      )
    }
    precondition {
      condition = try(each.value.ipsec.primary, null) == null || !(
        try(each.value.ipsec.primary.destination_type, "IPv4") == "IPv4" &&
        try(local.ipsec_public_cato_ip_id_by_name[each.value.ipsec.primary.public_cato_ip_name], null) == null
      )
      error_message = format(
        "IPSec site %q: primary endpoint is an IPv4 destination with no resolvable publicCatoIp. Set ipsec.primary.public_cato_ip_name in config_data/ipsec_sites.json to an allocated-IP display name that exists on this tenant (create it in 0-dependencies / 0-allocated-ips first), or set ipsec.primary.destination_type to \"FQDN\".",
        each.key,
      )
    }
    precondition {
      condition = try(each.value.ipsec.secondary, null) == null || !(
        try(each.value.ipsec.secondary.destination_type, "IPv4") == "IPv4" &&
        try(local.ipsec_public_cato_ip_id_by_name[each.value.ipsec.secondary.public_cato_ip_name], null) == null
      )
      error_message = format(
        "IPSec site %q: secondary endpoint is an IPv4 destination with no resolvable publicCatoIp. Set ipsec.secondary.public_cato_ip_name in config_data/ipsec_sites.json to an allocated-IP display name that exists on this tenant, or set ipsec.secondary.destination_type to \"FQDN\".",
        each.key,
      )
    }
  }
}

output "ipsec_sites" {
  description = "Map of IPSec placeholder sites by name -> site id."
  value       = { for name, s in cato_ipsec_site.this : name => s.id }
}

# -------------------------------------------------------------------------
# IPSec Allocated-IP Resolution — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  ipsec_allocated_ips_source = try(jsondecode(file("${var.config_data_dir}/allocated_ips.json")), [])

  ipsec_alloc_identity_by_name = {
    for a in local.ipsec_allocated_ips_source :
    a.name => {
      description = try(a.description, "")
      pop         = a.popLocation.name
    }
  }

  # Distinct allocation display names referenced by IPSec site endpoints
  # (primary + secondary across all sites in ipsec_sites.json).
  ipsec_referenced_alloc_names = toset(compact(flatten([
    for s in local.ipsec_sites_data : [
      try(s.ipsec.primary.public_cato_ip_name, ""),
      try(s.ipsec.secondary.public_cato_ip_name, ""),
    ]
  ])))

  ipsec_alloc_lookups = {
    for name in local.ipsec_referenced_alloc_names :
    name => local.ipsec_alloc_identity_by_name[name]
    if name != "" && contains(keys(local.ipsec_alloc_identity_by_name), name)
  }
}

data "cato_allocatedIp" "ipsec" {
  for_each = local.ipsec_alloc_lookups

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
        "IPSec site references allocated IP %q (description %q, PoP %q), but no such allocation exists on this tenant. Create/adopt the allocation (1-dependencies cato_allocated_ip) before applying 0-sites.",
        each.key, each.value.description, each.value.pop,
      )
    }
  }
}

locals {
  # IDs (not names): resolve each referenced allocation name to its target-tenant
  # allocated-IP id for public_cato_ip_id.
  ipsec_public_cato_ip_id_by_name = {
    for name, d in data.cato_allocatedIp.ipsec :
    name => d.items[0].id
  }
}

# -------------------------------------------------------------------------
# Static Hosts — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  managed_site_names = toset(concat(
    [for s in jsondecode(file("${var.config_data_dir}/socket_sites.json")).sites : s.name],
    [for s in local.vsocket_sites_data : s.name],
  ))
  all_static_hosts     = jsondecode(file("${var.config_data_dir}/static_hosts.json"))
  static_hosts         = [for h in local.all_static_hosts : h if contains(local.managed_site_names, h.site_name)]
  skipped_static_hosts = [for h in local.all_static_hosts : "${h.site_name}:${h.name}" if !contains(local.managed_site_names, h.site_name)]
}

resource "cato_static_host" "this" {
  for_each = { for h in local.static_hosts : "${h.site_name}:${h.name}" => h }

  depends_on = [module.sites, cato_network_range.vsocket]

  site_name   = each.value.site_name
  name        = each.value.name
  ip          = each.value.ip
  mac_address = try(each.value.mac_address, null)
}

output "static_host_ids" {
  description = "Map of '<site name>:<host name>' => Cato host ID."
  value       = { for key, h in cato_static_host.this : key => h.id }
}

output "static_hosts_skipped_unmanaged_site" {
  description = "Hosts omitted because their site_name is not in socket_sites.json (cloud/unmanaged sites)."
  value       = local.skipped_static_hosts
}

# -------------------------------------------------------------------------
# Wi-Fi SSIDs — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  wifi_ssids = merge({}, [
    for s in try(jsondecode(file("${var.config_data_dir}/socket_sites.json")).sites, []) : {
      for w in try(s.wifi_ssids, []) : "${s.name}:${w.name}" => merge(w, { site_name = s.name })
    }
  ]...)
  wifi_ssid_passkey_names = nonsensitive(keys(var.wifi_ssid_passkeys))
}

resource "cato_wifi_ssid" "this" {
  for_each = local.wifi_ssids

  site                      = { id = module.sites.socket_sites[each.value.site_name].id }
  name                      = each.value.name
  network_interface_id      = each.value.network_interface_id
  band                      = each.value.band
  category                  = each.value.category
  enabled                   = try(each.value.enabled, true)
  visible                   = try(each.value.visible, true)
  internet_only             = try(each.value.internet_only, false)
  subnet                    = each.value.subnet
  local_ip                  = each.value.local_ip
  mdns_enabled              = try(each.value.mdns_enabled, false)
  microsegmentation_enabled = try(each.value.microsegmentation_enabled, false)
  dhcp                      = try(each.value.dhcp.dhcp_subnet, null) != null ? { dhcp_subnet = each.value.dhcp.dhcp_subnet } : null

  security = {
    mode                 = each.value.security.mode
    auth_protocol        = each.value.security.auth_protocol
    track_authentication = try(each.value.security.track_authentication, null)
    psk                  = each.value.security.mode == "PSK" ? { passkey = lookup(var.wifi_ssid_passkeys, each.key, "CHANGE_ME") } : null
  }

}

# Non-blocking (warning) check: a PSK SSID with no supplied passkey applies with a
# placeholder. Unlike the allocated-IP lookups, depends_on can't defer this -- it's
# a missing tfvars secret, not a pending resource -- so it's a warning here rather
# than a plan-aborting precondition.
check "wifi_ssid_passkeys" {
  assert {
    condition = alltrue([
      for k, v in local.wifi_ssids :
      v.security.mode != "PSK" || contains(local.wifi_ssid_passkey_names, k)
    ])
    error_message = "One or more PSK Wi-Fi SSIDs have no entry in var.wifi_ssid_passkeys and will apply with a placeholder passkey (\"CHANGE_ME\"). Cato never exports passkeys; supply real ones in a gitignored *.tfvars before production use."
  }
}

output "wifi_ssids" {
  description = "Wi-Fi SSIDs by \"<site>:<ssid>\" -> id."
  value       = { for k, w in cato_wifi_ssid.this : k => w.id }
}

# -------------------------------------------------------------------------
# Cloud Interconnect Sites — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  interconnect_sites_data = try(jsondecode(file("${var.config_data_dir}/interconnect_sites.json")).sites, [])
}

resource "cato_cloud_interconnect_site" "this" {
  for_each = { for s in local.interconnect_sites_data : s.name => s }

  name        = each.value.name
  description = try(each.value.description, null)
  site_type   = each.value.type

  site_location = {
    country_code = each.value.site_location.countryCode
    timezone     = each.value.site_location.timezone
    state_code   = try(each.value.site_location.stateCode, "") != "" ? each.value.site_location.stateCode : null
    city         = try(each.value.site_location.city, "") != "" ? each.value.site_location.city : null
  }
}

output "interconnect_sites" {
  description = "Map of Cloud Interconnect placeholder sites by name -> site id."
  value       = { for name, s in cato_cloud_interconnect_site.this : name => s.id }
}

# -------------------------------------------------------------------------
# App Connectors — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  app_connectors_data = jsondecode(file("${var.config_data_dir}/app_connectors.json"))
  app_connectors      = try(local.app_connectors_data.connectors, [])
}

resource "cato_app_connector" "this" {
  depends_on = [terraform_data.dependencies_ready]
  for_each   = { for c in local.app_connectors : c.name => c }

  name        = each.value.name
  description = try(each.value.description, null)
  group_name  = each.value.groupName
  type        = each.value.type

  location = {
    address      = try(each.value.location.address, null)
    city_name    = each.value.location.cityName
    country_code = each.value.location.countryCode
    state_code   = try(each.value.location.stateCode, null)
    timezone     = each.value.location.timezone
  }

  preferred_pop_location = try(each.value.preferredPopLocation, null) == null ? null : {
    automatic      = try(each.value.preferredPopLocation.automatic, null)
    preferred_only = try(each.value.preferredPopLocation.preferredOnly, null)
    primary = try(each.value.preferredPopLocation.primary, null) == null ? null : {
      name = each.value.preferredPopLocation.primary.name
    }
    secondary = try(each.value.preferredPopLocation.secondary, null) == null ? null : {
      name = each.value.preferredPopLocation.secondary.name
    }
  }
}

# -------------------------------------------------------------------------
# Private Applications — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  private_applications = jsondecode(file("${var.config_data_dir}/private_applications.json"))
}

resource "cato_private_app" "this" {
  depends_on = [terraform_data.dependencies_ready, cato_app_connector.this]
  for_each   = { for p in local.private_applications : p.name => p }

  name                 = each.value.name
  description          = try(each.value.description, null)
  internal_app_address = each.value.internalAppAddress
  allow_icmp_protocol  = try(each.value.allowIcmpProtocol, false)
  probing_enabled      = try(each.value.probingEnabled, false)
  published            = try(each.value.published, false)

  private_app_probing = try(each.value.privateAppProbing, null) == null ? null : {
    type                 = each.value.privateAppProbing.type
    interval             = each.value.privateAppProbing.interval
    fault_threshold_down = each.value.privateAppProbing.faultThresholdDown
  }

  protocol_ports = [
    for pp in try(each.value.protocolPorts, []) : {
      protocol = pp.protocol
      ports    = try(pp.port, null)
      port_range = try(pp.portRange, null) == null ? null : {
        from = pp.portRange.from
        to   = pp.portRange.to
      }
    }
  ]

  published_app_domain = try(each.value.publishedAppDomain, null) == null ? null : {
    published_app_domain = each.value.publishedAppDomain.publishedAppDomain
    connector_group_name = each.value.publishedAppDomain.connectorGroupName
  }
}

# -------------------------------------------------------------------------
# Groups — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  groups_all = jsondecode(file("${var.config_data_dir}/groups.json"))

  managed_socket_site_names = toset([for s in jsondecode(file("${var.config_data_dir}/socket_sites.json")).sites : s.name])
  placeholder_site_names = toset(concat(
    [for s in try(jsondecode(file("${var.config_data_dir}/vsocket_sites.json")).sites, []) : s.name],
    [for s in try(jsondecode(file("${var.config_data_dir}/ipsec_sites.json")).sites, []) : s.name],
    [for s in try(jsondecode(file("${var.config_data_dir}/interconnect_sites.json")).sites, []) : s.name],
  ))
  site_scoped_types = ["SITE", "SITE_NETWORK_SUBNET", "HOST", "NETWORK_INTERFACE", "FLOATING_SUBNET"]

  placeholder_site_host_keys = toset([
    for h in try(jsondecode(file("${var.config_data_dir}/static_hosts.json")), []) : "${h.site_name}|${h.name}"
    if contains(local.placeholder_site_names, h.site_name)
  ])

  placeholder_site_subnet_names = toset(flatten([
    for s in try(jsondecode(file("${var.config_data_dir}/vsocket_sites.json")).sites, []) : [
      for nr in flatten([for li in try(s.lan_interfaces, []) : try(li.network_ranges, [])]) :
      "${s.name} \\ ${try(nr.interface_index, s.native_range.interface_name)} \\ ${nr.name}"
    ]
  ]))

  group_deployable = {
    for g in local.groups_all : g.name => alltrue([
      for m in try(g.members, []) :
      !contains(local.site_scoped_types, m.type) ? true : (
        # member's owning site
        contains(local.managed_socket_site_names, split(" \\ ", try(m.name, ""))[0]) ||
        # placeholder site: a whole-SITE reference, or a subnet that
        # 1-sites/vsocket_network_ranges.tf builds inside it
        (m.type == "SITE" && contains(local.placeholder_site_names, try(m.name, ""))) ||
        (m.type == "SITE_NETWORK_SUBNET" && contains(local.placeholder_site_subnet_names, try(m.name, ""))) ||
        (m.type == "HOST" && contains(local.placeholder_site_host_keys, "${split(" \\ ", try(m.name, ""))[0]}|${replace(element(split(" \\ ", try(m.name, "")), length(split(" \\ ", try(m.name, ""))) - 1), "/ \\([^)]*\\)$/", "")}"))
      )
    ])
  }
  groups         = [for g in local.groups_all : g if local.group_deployable[g.name]]
  skipped_groups = [for g in local.groups_all : g.name if !local.group_deployable[g.name]]
}

resource "cato_group" "this" {
  depends_on = [terraform_data.dependencies_ready, module.sites]
  for_each   = { for g in local.groups : g.name => g }

  name        = each.value.name
  description = try(each.value.description, null)

  members = [
    for m in try(each.value.members, []) : {
      type = m.type
      name = try(m.name, null)
      id   = try(m.name, null) == null ? try(m.id, null) : null
    }
  ]
}

# -------------------------------------------------------------------------
# Gate: everything above is built before Tier 2 starts.
# -------------------------------------------------------------------------
resource "terraform_data" "configs_ready" {
  depends_on = [
    module.sites,
    cato_socket_site.vsocket,
    cato_network_range.vsocket,
    cato_ipsec_site.this,
    cato_static_host.this,
    cato_wifi_ssid.this,
    cato_cloud_interconnect_site.this,
    cato_app_connector.this,
    cato_private_app.this,
    cato_group.this,
  ]
}
