# -------------------------------------------------------------------------
# Tier 0 — Dependencies: account-level objects the policies reference 
# Native resources; simple to parse, no bulk modules exist for these types.
# -------------------------------------------------------------------------

# -------------------------------------------------------------------------
# Global IP Ranges — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  global_ip_ranges = [
    for r in jsondecode(file("${var.config_data_dir}/global_ip_ranges.json")) : r
    if !contains(var.global_ip_ranges_exclude, r.name)
  ]
}

resource "cato_global_ip_ranges" "this" {
  count = length(local.global_ip_ranges) > 0 ? 1 : 0

  ranges = [
    for r in local.global_ip_ranges : {
      name        = r.name
      ip_range    = r.ipRange
      description = try(r.description, null)
    }
  ]
}

# State from before `count`: the same singleton, now instance [0]. No change in the account.
moved {
  from = cato_global_ip_ranges.this
  to   = cato_global_ip_ranges.this[0]
}

locals {
  managed_global_ip_ranges = try(cato_global_ip_ranges.this[0].ranges, [])
}

# -------------------------------------------------------------------------
# Custom Applications — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  custom_applications = jsondecode(file("${var.config_data_dir}/custom_applications.json"))
}

resource "cato_custom_application" "this" {
  for_each = { for a in local.custom_applications : a.name => a }

  name        = each.value.name
  description = try(each.value.description, null)

  category = length(try(each.value.category, [])) > 0 ? [
    for c in each.value.category : {
      id   = c.id
      name = c.name
    }
  ] : null

  criteria = [
    for c in each.value.criteria : {
      protocol   = c.protocol
      port       = [for p in try(c.port, []) : tostring(p)]
      port_range = [for pr in try(c.portRange, []) : { from = tostring(pr.from), to = tostring(pr.to) }]
      destination = try(c.destination, null) == null ? null : {
        domain = try(c.destination.domain, [])
        fqdn   = try(c.destination.fqdn, [])
        # Omit destination_ip when it has no addresses/subnets/ranges -- the provider
        # rejects an empty destination_ip, and exports may include an all-empty block.
        destination_ip = length(concat(
          try(c.destination.destinationIp.ip, []),
          try(c.destination.destinationIp.subnet, []),
          try(c.destination.destinationIp.ipRange, []),
          )) == 0 ? null : {
          ip       = try(c.destination.destinationIp.ip, [])
          subnet   = try(c.destination.destinationIp.subnet, [])
          ip_range = [for r in try(c.destination.destinationIp.ipRange, []) : { from = r.from, to = r.to }]
        }
      }
    }
  ]
}

# -------------------------------------------------------------------------
# FQDN Containers — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  fqdn_containers = jsondecode(file("${var.config_data_dir}/fqdn_containers.json"))

  # Cross-tenant: resolve URL-sync notification destinations by NAME when a name
  # is present (exported ids are source-tenant-specific and invalid on the target;
  # the container API resolves these refs by name). INLINE containers have no sync.
  fqdn_container_sync = {
    for c in local.fqdn_containers : c.name => (
      try(c.sync_data, null) == null ? null : {
        url           = c.sync_data.url
        time_interval = c.sync_data.time_interval
        time_unit     = c.sync_data.time_unit
        notifications = {
          mailing_list       = [for r in try(c.sync_data.notifications.mailing_list, []) : try(r.name, "") != "" ? { id = null, name = r.name } : { id = try(r.id, null), name = null }]
          subscription_group = [for r in try(c.sync_data.notifications.subscription_group, []) : try(r.name, "") != "" ? { id = null, name = r.name } : { id = try(r.id, null), name = null }]
          webhook            = [for r in try(c.sync_data.notifications.webhook, []) : try(r.name, "") != "" ? { id = null, name = r.name } : { id = try(r.id, null), name = null }]
        }
      }
    )
  }
}

resource "cato_fqdn_container" "this" {
  for_each = { for c in local.fqdn_containers : c.name => c }

  # URL-synced containers resolve notification destinations by name at create
  # time, so every notification target must exist first.
  depends_on = [
    cato_mailing_list.this,
    cato_subscription_group.this,
    cato_webhook.root,
    cato_webhook.related,
  ]

  name        = each.value.name
  mode        = each.value.mode
  description = try(each.value.description, "")

  values    = each.value.mode == "INLINE" ? try(each.value.values, []) : null
  file_type = try(each.value.file_type, null)
  sync_data = local.fqdn_container_sync[each.key]
}

# -------------------------------------------------------------------------
# IP Address Range Containers — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  ip_range_containers = jsondecode(file("${var.config_data_dir}/ip_range_containers.json"))

  # Cross-tenant: resolve URL-sync notification destinations by NAME when a name
  # is present (exported ids are source-tenant-specific and invalid on the target;
  # the container API resolves these refs by name). INLINE containers have no sync.
  ip_range_container_sync = {
    for c in local.ip_range_containers : c.name => (
      try(c.sync_data, null) == null ? null : {
        url           = c.sync_data.url
        time_interval = c.sync_data.time_interval
        time_unit     = c.sync_data.time_unit
        notifications = {
          mailing_list       = [for r in try(c.sync_data.notifications.mailing_list, []) : try(r.name, "") != "" ? { id = null, name = r.name } : { id = try(r.id, null), name = null }]
          subscription_group = [for r in try(c.sync_data.notifications.subscription_group, []) : try(r.name, "") != "" ? { id = null, name = r.name } : { id = try(r.id, null), name = null }]
          webhook            = [for r in try(c.sync_data.notifications.webhook, []) : try(r.name, "") != "" ? { id = null, name = r.name } : { id = try(r.id, null), name = null }]
        }
      }
    )
  }
}

resource "cato_ip_address_range_container" "this" {
  for_each = { for c in local.ip_range_containers : c.name => c }

  # URL-synced containers resolve notification destinations by name at create
  # time, so every notification target must exist first.
  depends_on = [
    cato_mailing_list.this,
    cato_subscription_group.this,
    cato_webhook.root,
    cato_webhook.related,
  ]

  name        = each.value.name
  mode        = each.value.mode
  description = try(each.value.description, "")

  values = each.value.mode == "INLINE" ? [
    for v in try(each.value.values, []) : { from = v.from, to = v.to }
  ] : null
  file_type = try(each.value.file_type, null)
  sync_data = local.ip_range_container_sync[each.key]
}

# -------------------------------------------------------------------------
# Mailing Lists — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  mailing_lists = jsondecode(file("${var.config_data_dir}/mailing_lists.json"))
}

resource "cato_mailing_list" "this" {
  for_each = {
    for m in local.mailing_lists : m.name => m
    if length(try(m.address, [])) > 0 || length(try(m.admin, [])) > 0
  }

  name    = each.value.name
  address = length(try(each.value.address, [])) > 0 ? each.value.address : null
  # The createMailingList API requires administrators by ID (admin-by-name is
  # rejected), and the admin display name is server-computed (the API returns it
  # empty). Reference admins by id ONLY and leave name computed -- supplying both
  # pins a name the API will not echo, which Terraform rejects as an inconsistent
  # result after apply. Admin ids are tenant-specific, so the exported id must be
  # the TARGET account's admin id (see scripts/scim_sync.py / admin provisioning).
  admin = length(try(each.value.admin, [])) > 0 ? [
    for a in each.value.admin : { id = a.id, name = null }
  ] : null
}

# -------------------------------------------------------------------------
# Webhooks — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  webhooks       = jsondecode(file("${var.config_data_dir}/webhooks.json"))
  webhooks_by_id = { for w in local.webhooks : w.id => w.name if try(w.id, null) != null }

  webhook_secret_names = nonsensitive(keys(var.webhook_secrets))

  # The related ("create" of a create/update pair) webhook NAME each webhook
  # points at, or null. Source relatedWebhookId -> source name via webhooks_by_id;
  # names are tenant-stable so this is what we re-link by on the target.
  webhook_related_name = {
    for w in local.webhooks : w.name => try(local.webhooks_by_id[w.relatedWebhookId], null)
  }

  # Split so Terraform orders creation correctly. Both webhooks of a pair live in
  # one cato_webhook resource otherwise, and Terraform treats all for_each
  # instances as a single graph node -- so the "update" webhook can be created
  # before the "create" it references, failing with "Related webhook not found".
  #   root    = webhooks that reference no other (the "create" webhooks + standalone)
  #   related = webhooks that reference a root; they read cato_webhook.root[...].id,
  #             which both establishes the dependency AND uses the reliable by-ID
  #             path (the provider's by-NAME relatedWebhookRef resolver is flaky).
  webhook_roots   = { for w in local.webhooks : w.name => w if local.webhook_related_name[w.name] == null }
  webhook_related = { for w in local.webhooks : w.name => w if local.webhook_related_name[w.name] != null }
}

# Root webhooks: no related_webhook_ref. `body` is read straight from the export
# (the notification API returns the payload template on read, so
# scripts/export_webhooks.py captures it). When the source data has no body (e.g.
# a stock `catocli export webhooks`, which omits it), the webhook is still created
# with an empty body -- the validator warns about these. auth secrets are the only
# thing the API withholds; those come from webhook_secrets / webhook_default_auth.
resource "cato_webhook" "root" {
  for_each = local.webhook_roots

  name           = each.value.name
  url            = each.value.url
  enabled        = try(each.value.enabled, true)
  request_method = try(each.value.requestMethod, null)
  body           = try(each.value.body, null) != null ? each.value.body : ""

  auth = contains(local.webhook_secret_names, each.key) ? {
    basic  = try(var.webhook_secrets[each.key].basic, null)
    bearer = try(var.webhook_secrets[each.key].bearer, null)
    custom = try(var.webhook_secrets[each.key].custom, null)
    } : {
    basic  = try(var.webhook_default_auth.basic, null)
    bearer = try(var.webhook_default_auth.bearer, null)
    custom = try(var.webhook_default_auth.custom, null)
  }

  header = length(try(each.value.header, [])) > 0 ? [
    for h in each.value.header : { name = h.name, value = h.value }
  ] : null
  response_mapping = length(try(each.value.responseMapping, [])) > 0 ? [
    for r in each.value.responseMapping : {
      key   = r.key
      value = startswith(r.value, "$.") ? r.value : "$.${r.value}"
    }
  ] : null

  related_webhook_ref = null
}

# Related webhooks: identical to root, but related_webhook_ref points at the
# root webhook by ID -- cato_webhook.root[<name>].id -- so Terraform creates the
# referenced ("create") webhook first and resolution never depends on a flaky
# by-NAME lookup.
resource "cato_webhook" "related" {
  for_each = local.webhook_related

  name           = each.value.name
  url            = each.value.url
  enabled        = try(each.value.enabled, true)
  request_method = try(each.value.requestMethod, null)
  body           = try(each.value.body, null) != null ? each.value.body : ""

  auth = contains(local.webhook_secret_names, each.key) ? {
    basic  = try(var.webhook_secrets[each.key].basic, null)
    bearer = try(var.webhook_secrets[each.key].bearer, null)
    custom = try(var.webhook_secrets[each.key].custom, null)
    } : {
    basic  = try(var.webhook_default_auth.basic, null)
    bearer = try(var.webhook_default_auth.bearer, null)
    custom = try(var.webhook_default_auth.custom, null)
  }

  header = length(try(each.value.header, [])) > 0 ? [
    for h in each.value.header : { name = h.name, value = h.value }
  ] : null
  response_mapping = length(try(each.value.responseMapping, [])) > 0 ? [
    for r in each.value.responseMapping : {
      key   = r.key
      value = startswith(r.value, "$.") ? r.value : "$.${r.value}"
    }
  ] : null

  related_webhook_ref = {
    by    = "ID"
    input = cato_webhook.root[local.webhook_related_name[each.key]].id
  }
}

# -------------------------------------------------------------------------
# Subscription Groups — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  subscription_groups = jsondecode(file("${var.config_data_dir}/subscription_groups.json"))
}

resource "cato_subscription_group" "this" {
  for_each = { for s in local.subscription_groups : s.name => s }

  depends_on = [cato_mailing_list.this, cato_webhook.root, cato_webhook.related]

  name = each.value.name
  mailing_list = length(try(each.value.mailing_list, [])) > 0 ? [
    for m in each.value.mailing_list : { id = null, name = m.name }
  ] : null
  integration = length(try(each.value.integration, [])) > 0 ? [
    for i in each.value.integration : { id = null, name = i.name }
  ] : null
}

# -------------------------------------------------------------------------
# DHCP Relay Groups — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  dhcp_relay_groups = jsondecode(file("${var.config_data_dir}/dhcp_relay_groups.json"))
}

resource "cato_dhcp_relay_group" "this" {
  for_each = { for d in local.dhcp_relay_groups : d.name => d }

  name   = each.value.name
  server = each.value.server
}

# -------------------------------------------------------------------------
# Allocated IPs — parsing config_data into a local + for_each (native resources; no bulk module for this type)
# -------------------------------------------------------------------------
locals {
  allocated_ips = jsondecode(file("${var.config_data_dir}/allocated_ips.json"))
}

resource "cato_allocated_ip" "this" {
  for_each = { for a in local.allocated_ips : a.name => a if !contains(var.allocated_ips_exclude, a.name) }

  pop_location_name = each.value.popLocation.name
  description       = try(each.value.description, null)
}

# Gate: everything above is built before Tier 1 starts.
resource "terraform_data" "dependencies_ready" {
  depends_on = [
    cato_global_ip_ranges.this,
    cato_custom_application.this,
    cato_fqdn_container.this,
    cato_ip_address_range_container.this,
    cato_mailing_list.this,
    cato_subscription_group.this,
    cato_webhook.root,
    cato_webhook.related,
    cato_dhcp_relay_group.this,
    cato_allocated_ip.this,
  ]
}
