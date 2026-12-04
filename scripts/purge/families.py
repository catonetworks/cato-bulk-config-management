"""Declarative registry of every purgeable type.

One PolicyFamily per rules-and-sections policy (18) plus one DepType per
dependency object type (4). The catocli payload shapes are uniform across
families (verified against catocli models/ and parser READMEs):

  removeRule:    {"<family>PolicyMutationInput": {},
                  "<family>RemoveRuleInput": {"id": "<rule-id>"}}
  removeSection: {"<family>PolicyMutationInput": {},
                  "policyRemoveSectionInput": {"id": "<section-id>"}}
  publish:       {"<family>PolicyMutationInput": {},
                  "policyPublishRevisionInput": {...}}

The lone irregular family is socketLan (LAN firewall): its export nests
firewall rules under network rules (`network_rules[].firewall_rules[]`),
and firewall-rule removal uses the nested subcommand
`mutation policy socketLan firewall removeRule` with
`socketLanFirewallRemoveRuleInput`. engine.py special-cases it via
`nested_firewall=True`. socketLan ALSO carries sub-policies
(`policy.sub_policies[]`), whose scope rules can reference dependency objects
(e.g. global IP ranges); these are enumerated for nested_firewall families and
removed via `mutation policy socketLan removeSubPolicy` with
`socketLanRemoveSubPolicyInput` -- without this the sub-policy (and anything its
scope references) is never purged.

Export JSON shape (all policy families): rules under
`data.policy.<family>.policy.rules[]` as `{"audit", "rule": {...},
"properties"}` wrappers (socketLan: `network_rules`), sections flat under
`...policy.sections[]` as `{"section_index","section_name","section_id"}`.
"""
from dataclasses import dataclass


@dataclass(frozen=True)
class PolicyFamily:
    key: str           # wrapper-script / --only name
    export_type: str   # catocli export <type>
    family: str        # GraphQL family segment (also the export JSON key)
    nested_firewall: bool = False  # socketLan only

    @property
    def mutation_path(self):
        return ["mutation", "policy", self.family]

    @property
    def wrapper_key(self):
        return f"{self.family}PolicyMutationInput"

    @property
    def remove_rule_key(self):
        return f"{self.family}RemoveRuleInput"

    @property
    def remove_sub_policy_key(self):
        # internetFirewallRemoveSubPolicyInput / wanFirewallRemoveSubPolicyInput /
        # socketLanRemoveSubPolicyInput -- the per-family removeSubPolicy input.
        return f"{self.family}RemoveSubPolicyInput"


@dataclass(frozen=True)
class DepType:
    key: str
    export_type: str
    # engine.py dispatches on key for the (non-uniform) delete payloads.
    # list_key: when the export nests its array under a top-level key instead of
    # being a flat list (sites -> {"sites":[...]}); None = flat list / {"data":[...]}.
    list_key: str = None


POLICY_FAMILIES = [
    PolicyFamily("internet_firewall", "if_rules", "internetFirewall"),
    PolicyFamily("wan_firewall", "wf_rules", "wanFirewall"),
    PolicyFamily("wan_network", "wnw_rules", "wanNetwork"),
    PolicyFamily("tls_inspection", "tls_rules", "tlsInspect"),
    PolicyFamily("lan_firewall", "lan_fw_rules", "socketLan", nested_firewall=True),
    PolicyFamily("application_control", "apc_rules", "applicationControl"),
    PolicyFamily("remote_port_forward", "rpf_rules", "remotePortFwd"),
    PolicyFamily("socket_bypass", "sb_rules", "socketBypass"),
    PolicyFamily("split_tunnel", "st_rules", "splitTunnel"),
    PolicyFamily("terminal_server", "ts_rules", "terminalServer"),
    PolicyFamily("always_on", "ao_rules", "ztnaAlwaysOn"),
    PolicyFamily("client_connectivity", "cc_rules", "clientConnectivity"),
    PolicyFamily("dynamic_ip_allocation", "dia_rules", "dynamicIpAllocation"),
    PolicyFamily("private_access", "pa_rules", "privateAccess"),
    PolicyFamily("app_tenant_restriction", "atr_rules", "appTenantRestriction"),
    PolicyFamily("anti_malware_file_hash", "amfh_rules", "antiMalwareFileHash"),
    PolicyFamily("sdp_static_ip_allocation", "ssia_rules", "sdpStaticIpAllocation"),
    PolicyFamily("site_web_proxy", "swp_rules", "siteWebProxy"),
]

# Teardown is the EXACT REVERSE of the create order in the consolidated single
# root (cato-bulk-config-management), which applies in three dependency tiers:
#   0-dependencies.tf  -- account-level objects (global IP ranges, custom apps,
#                         containers, mailing lists, webhooks, subscription
#                         groups, DHCP relay groups, allocated IPs)
#   1-configs.tf       -- sites (socket -> vsocket -> ipsec -> interconnect),
#                         then app connectors -> private apps -> groups
#   2-policies.tf      -- the 18 policy families
# (SCIM users/groups are a non-Terraform manual gate and aren't torn down here.)
# So the purge order is its strict reverse:
#   2-policies (18 families)      first  -- reference everything
#   1-configs reverse             groups -> private_apps -> app_connectors ->
#                                 all site types (interconnect/ipsec/vsocket/
#                                 socket) -- cascade-removes ranges/if/wifi/hosts,
#                                 and frees the public IPs IPSec sites pin
#   0-dependencies reverse        allocated_ips ... global_ip_ranges (last)
# This mirror MUST stay in lock-step with the root's create order: if a resource
# moves tiers or a new type is added, move its DepType to the matching tier here.

# Tier 2: groups (3-groups). Site-scoped members -> deleted before sites, and
# 3-groups is created after 2-app-connectors -> deleted before app connectors.
GROUP_TYPES = [
    DepType("groups", "groups"),
]

# Tier 3: app connectors + private apps (2-app-connectors). Created after
# 1-sites, so in reverse they are deleted BEFORE sites (not lumped with the
# account-level deps). Intra-folder: private apps reference connector groups
# (created implicitly by connectors), so apps delete first, then connectors --
# the reverse of app_connectors-before-private_apps on create.
APP_CONNECTOR_TYPES = [
    DepType("private_apps", "private_apps"),
    DepType("app_connectors", "app_connectors", list_key="connectors"),
]

# Sites (1-configs.tf; removeSite cascades ranges/interfaces/wifi/static hosts).
# ALL site types are purged here, in the exact reverse of their create order in
# 1-configs.tf (socket -> vsocket -> ipsec -> interconnect), i.e. interconnect
# first, socket last. This whole tier runs BEFORE the account-dependency tier so
# that sites release the public IPs they hold -- an IPSec site pins its
# allocated_ip ("IP is used by IPSec site"), so the site must go before the IP.
# Each per-type export nests its array under "sites"; removeSite deletes any
# site type by id.
SITE_TYPES = [
    DepType("interconnect_sites", "interconnect_sites", list_key="sites"),
    DepType("ipsec_sites", "ipsec_sites", list_key="sites"),
    DepType("vsocket_sites", "vsocket_sites", list_key="sites"),
    DepType("sites", "socket_sites", list_key="sites"),
]

# Account-level dependency objects (0-dependencies.tf -- created first, so torn
# down last). This list is the EXACT reverse of the create order in
# 0-dependencies.tf:
#   create: global_ip_ranges -> custom_apps -> fqdn_containers ->
#           ip_range_containers -> mailing_lists -> webhooks ->
#           subscription_groups -> dhcp_relay_groups -> allocated_ips
# so teardown is allocated_ips first, global_ip_ranges last. Notes:
#   - subscription_groups reference mailing_lists + webhooks (integration[]), so
#     the referrer deletes before its children -- satisfied by the reverse order.
#   - global_ip_ranges go LAST: policy references (e.g. Dynamic IP Allocation)
#     must be gone first, and deleteGlobalIpRangeBulk is atomic (one surviving
#     reference blocks all ranges).
#   - allocated_ips go FIRST here, but only AFTER the sites tier above -- an
#     IPSec site pins its allocated IP, so sites must already be gone.
#   - `catocli export webhooks` returns a flat id+name list (the stock minimal
#     query, not the auth-selecting one that errors on CustomHeadersAuth).
DEP_TYPES = [
    DepType("allocated_ips", "allocated_ips"),
    DepType("dhcp_relay_groups", "dhcp_relay_groups"),
    DepType("subscription_groups", "subscription_groups"),
    DepType("webhooks", "webhooks"),
    DepType("mailing_lists", "mailing_lists"),
    DepType("ip_range_containers", "ip_range_containers"),
    DepType("fqdn_containers", "fqdn_containers"),
    DepType("custom_applications", "custom_apps"),
    DepType("global_ip_ranges", "global_ip_ranges"),
]

# Everything-but-policies, in teardown order (exact reverse of FOLDER_SEQUENCE):
# groups (3) -> app connectors (2) -> sites (1) -> account deps (0).
NON_POLICY_TYPES = GROUP_TYPES + APP_CONNECTOR_TYPES + SITE_TYPES + DEP_TYPES

ALL_KEYS = [f.key for f in POLICY_FAMILIES] + [d.key for d in NON_POLICY_TYPES]


def lookup(key):
    for item in POLICY_FAMILIES + NON_POLICY_TYPES:
        if item.key == key:
            return item
    raise KeyError(f"unknown purge type {key!r} (known: {', '.join(ALL_KEYS)})")
