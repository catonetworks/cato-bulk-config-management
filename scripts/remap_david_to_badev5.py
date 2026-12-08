#!/usr/bin/env python3
"""Remap the david export's rule references onto entities that exist on a target
dev tenant (badev5), so `terraform apply` succeeds on a replica.

A plain `catocli export` re-clobbers config_data with source-tenant references, so
this transform is idempotent and re-runnable after any re-export.

Transforms (all operate on data.policy.<family>.policy.rules[].rule, recursively):
  * user               -> Brian Anderson      (every individual-user ref; deduped)
  * usersGroup "...(deleted)" -> All Users     (only names flagged deleted; deduped)
  * dlpProfile.contentProfile "SSN content" -> Credit Cards
  * customCategory "WiFi Calling Hosts" -> dropped (also clears the custom-category/app
                                                    exclusivity error)
  * backhaulingSite "Azure-NJ-East2" -> DDLABHQ
Family-scoped:
  * cc   : device[] -> []            (device-posture profiles; none exist on target)
  * apc  : userNotification[] -> []  (templates not present on target)
  * wnw  : bandwidthPriority.name -> 50
  * tls  : host "COMP2" -> "COMP02"  (name typo; real static host is COMP02)
  * wf   : synthesize a "Default Section" when the policy has no sections (the WF
           bulk move-rule requires every rule's section to exist)

Run:  python3 scripts/remap_david_to_badev5.py [--config-dir exports/config_data_david]
"""

import argparse
import json
import os
import sys

DEFAULT_USER = "Brian Anderson"
DEFAULT_DLP = "Credit Cards"
DEFAULT_BANDWIDTH = "50"
DEFAULT_GROUP_FOR_DELETED = "ZTNA Corporate Access Only"
DEFAULT_BACKHAUL_SITE = "DDLABHQ"
DROP_CUSTOM_CATEGORY = "WiFi Calling Hosts"
MISSING_DLP = "SSN content"
MISSING_SITE = "Azure-NJ-East2"
HOST_TYPO = ("COMP2", "COMP02")
DEFAULT_SECTION = "Default Section"

# The IFW "RBI demo" rule uses the RBI action with an EMPTY destination, which the
# API rejects ("you can only select either a custom category or uncategorized/
# undefined categories when using the RBI action"). Assign an existing badev5
# custom category so the rule is valid.
# Rules dropped entirely (can't be replicated to the target as-is):
#   * wnw "Hairpin demo" - backhauls via source site DDLABBRANCH, which does not
#     have backhauling enabled on badev5 (operator chose to drop rather than enable).
#   * ifw "RBI demo" - the RBI action rejects BOTH an empty destination AND a custom
#     category ("Destination custom category list should be empty"); it requires the
#     uncategorized/undefined-categories target, which can't be set from this data.
#     Dropping it also clears the if-move "RBI demo not found" error. Re-create in CMA.
DROP_RULES = {
    "all_wnw_rules_and_sections.json": ["Hairpin demo"],
    "all_ifw_rules_and_sections.json": ["RBI demo"],
}

FAMILY_KEY = {
    "all_ao_rules_and_sections.json": "ztnaAlwaysOn",
    "all_apc_rules_and_sections.json": "applicationControl",
    "all_atr_rules_and_sections.json": "appTenantRestriction",
    "all_cc_rules_and_sections.json": "clientConnectivity",
    "all_ssia_rules_and_sections.json": "sdpStaticIpAllocation",
    "all_st_rules_and_sections.json": "splitTunnel",
    "all_wf_rules_and_sections.json": "wanFirewall",
    "all_wnw_rules_and_sections.json": "wanNetwork",
    "all_tls_rules_and_sections.json": "tlsInspect",
    "all_ifw_rules_and_sections.json": "internetFirewall",
    "all_lan_fw_rules_and_sections.json": "socketLan",
    "all_sb_rules_and_sections.json": "socketBypass",
    "all_rpf_rules_and_sections.json": "remotePortFwd",
    "all_amfh_rules_and_sections.json": "antiMalwareFileHash",
    "all_dia_rules_and_sections.json": "dynamicIpAllocation",
    "all_swp_rules_and_sections.json": "siteWebProxy",
    "all_ts_rules_and_sections.json": "terminalServer",
}


class Counter:
    def __init__(self):
        self.n = {}

    def hit(self, key):
        self.n[key] = self.n.get(key, 0) + 1


def _dedup_named(items):
    """Dedup a list of {name:...} refs, preserving first-seen order."""
    seen, out = set(), []
    for it in items:
        name = it.get("name") if isinstance(it, dict) else None
        if name in seen:
            continue
        seen.add(name)
        out.append(it)
    return out


def _is_named_ref(v):
    return isinstance(v, dict) and set(v.keys()) <= {"name", "id"} and "name" in v


def _is_named_ref_list(v):
    return isinstance(v, list) and all(_is_named_ref(x) for x in v) and len(v) > 0


def walk(node, c):
    """Recursively apply the name-specific, cross-family transforms."""
    if isinstance(node, dict):
        for k, v in list(node.items()):
            # user -> Brian Anderson (list or single object), deduped
            if k == "user" and _is_named_ref_list(v):
                target = [{"name": DEFAULT_USER}]
                if v != target:
                    node[k] = target
                    c.hit("user")
            elif k == "user" and _is_named_ref(v):
                if v.get("name") != DEFAULT_USER:
                    node[k] = {"name": DEFAULT_USER}
                    c.hit("user")
            # usersGroup: only "...(deleted)" -> All Users, deduped
            elif k == "usersGroup" and _is_named_ref_list(v):
                changed = False
                new = []
                for x in v:
                    nm = x.get("name", "")
                    if nm.strip().endswith("(deleted)"):
                        new.append({"name": DEFAULT_GROUP_FOR_DELETED})
                        changed = True
                    else:
                        new.append(x)
                if changed:
                    node[k] = _dedup_named(new)
                    c.hit("usersGroup_deleted")
            # dlp content profile: SSN content -> Credit Cards
            elif k == "contentProfile" and _is_named_ref_list(v):
                changed = False
                new = []
                for x in v:
                    if x.get("name") == MISSING_DLP:
                        new.append({"name": DEFAULT_DLP})
                        changed = True
                    else:
                        new.append(x)
                if changed:
                    node[k] = _dedup_named(new)
                    c.hit("dlp_contentProfile")
            # customCategory: drop the missing "WiFi Calling Hosts"
            elif k == "customCategory" and _is_named_ref_list(v):
                kept = [x for x in v if x.get("name") != DROP_CUSTOM_CATEGORY]
                if len(kept) != len(v):
                    node[k] = kept
                    c.hit("customCategory_dropped")
            # backhaulingSite: Azure-NJ-East2 -> DDLABHQ
            elif k == "backhaulingSite" and _is_named_ref_list(v):
                changed = False
                new = []
                for x in v:
                    if x.get("name") == MISSING_SITE:
                        new.append({"name": DEFAULT_BACKHAUL_SITE})
                        changed = True
                    else:
                        new.append(x)
                if changed:
                    node[k] = _dedup_named(new)
                    c.hit("backhaulingSite")
            else:
                walk(v, c)
    elif isinstance(node, list):
        for x in node:
            walk(x, c)


def family_scoped(fname, policy, c):
    """Drops / value-substitutions that are only correct for a specific family."""
    rules = policy.get("rules") or []
    if fname == "all_cc_rules_and_sections.json":
        for r in rules:
            rr = r.get("rule", {})
            if rr.get("device"):
                rr["device"] = []
                c.hit("cc_device_dropped")
    if fname == "all_wnw_rules_and_sections.json":
        for r in rules:
            rr = r.get("rule", {})
            bp = rr.get("bandwidthPriority")
            if isinstance(bp, dict) and bp.get("name") not in (None, DEFAULT_BANDWIDTH):
                rr["bandwidthPriority"] = {"name": DEFAULT_BANDWIDTH}
                c.hit("wnw_bandwidth_50")
    if fname == "all_apc_rules_and_sections.json":
        # userNotification lives under <subRule>.actionConfig.userNotification
        def drop_notif(n):
            if isinstance(n, dict):
                for k, v in n.items():
                    if k == "userNotification" and isinstance(v, list) and v:
                        n[k] = []
                        c.hit("apc_userNotification_dropped")
                    else:
                        drop_notif(v)
            elif isinstance(n, list):
                for x in n:
                    drop_notif(x)
        drop_notif(rules)


def fix_tls_host(policy, c):
    def fix(n):
        if isinstance(n, dict):
            for k, v in n.items():
                if k == "name" and v == HOST_TYPO[0]:
                    n[k] = HOST_TYPO[1]
                    c.hit("tls_host_COMP02")
                else:
                    fix(v)
        elif isinstance(n, list):
            for x in n:
                fix(x)
    fix(policy.get("rules") or [])


def prune_orphan_ris(policy, c):
    """Remove rules_in_sections rows whose rule_name has no definition in rules[]
    (an export inconsistency: the bulk move-rule references them and fails with
    "rule ... from rule_data not found in the policy"). Renumber per section."""
    rules = policy.get("rules")
    ris = policy.get("rules_in_sections")
    if not isinstance(rules, list) or not isinstance(ris, list):
        return
    defined = {(r.get("rule") or {}).get("name") for r in rules}
    kept = [row for row in ris if row.get("rule_name") in defined]
    if len(kept) != len(ris):
        counts = {}
        for row in kept:
            sec = row.get("section_name", "")
            counts[sec] = counts.get(sec, 0) + 1
            row["index_in_section"] = counts[sec]
        policy["rules_in_sections"] = kept
        c.hit("orphan_ris_pruned")


def drop_rules(fname, policy, c):
    """Remove named rules from rules[] and rules_in_sections[], then renumber
    index_in_section within each section so ordering stays gap-free."""
    names = set(DROP_RULES.get(fname, []))
    if not names:
        return
    rules = policy.get("rules")
    if isinstance(rules, list):
        kept = [r for r in rules if (r.get("rule") or {}).get("name") not in names]
        if len(kept) != len(rules):
            policy["rules"] = kept
            c.hit("rules_dropped")
    ris = policy.get("rules_in_sections")
    if isinstance(ris, list):
        kept_ris = [row for row in ris if row.get("rule_name") not in names]
        counts = {}
        for row in kept_ris:  # kept_ris preserves export order (= index order)
            sec = row.get("section_name", "")
            counts[sec] = counts.get(sec, 0) + 1
            row["index_in_section"] = counts[sec]
        policy["rules_in_sections"] = kept_ris


def synthesize_default_section(policy, c):
    """If a (move-rule) policy has no sections, create one and attach every rule."""
    secs = policy.get("sections")
    ris = policy.get("rules_in_sections")
    if secs == [] and ris:
        policy["sections"] = [
            {"section_index": 1, "section_name": DEFAULT_SECTION, "section_id": ""}
        ]
        for row in ris:
            if row.get("section_name", "") == "":
                row["section_name"] = DEFAULT_SECTION
        for r in policy.get("rules") or []:
            sec = r.get("rule", {}).get("section")
            if isinstance(sec, dict) and sec.get("name", "") == "":
                sec["name"] = DEFAULT_SECTION
        c.hit("wf_default_section")


def process(path, fname, c):
    with open(path, "r", encoding="utf-8") as fh:
        doc = json.load(fh)
    key = FAMILY_KEY.get(fname)
    policy = (((doc.get("data") or {}).get("policy") or {}).get(key) or {}).get("policy")
    if not isinstance(policy, dict):
        return
    drop_rules(fname, policy, c)
    prune_orphan_ris(policy, c)
    walk(policy.get("rules") or [], c)
    family_scoped(fname, policy, c)
    # Host "COMP2" is a stale/typo name in several rule files; the real static
    # host is "COMP02". Apply across every family, not just TLS.
    fix_tls_host(policy, c)
    if fname == "all_wf_rules_and_sections.json":
        synthesize_default_section(policy, c)
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(doc, fh, indent=2, ensure_ascii=False)
        fh.write("\n")


def backfill_allocated_ip_descriptions(config_dir, c):
    """Allocated IPs are matched cross-tenant by (description, PoP), not by the
    Cato-assigned IP. Backfill a blank description with the synthesized "<PoP> - <ip>"
    name so create/resolve is deterministic (mirrors the catocli export default)."""
    path = os.path.join(config_dir, "allocated_ips.json")
    if not os.path.exists(path):
        return
    data = json.load(open(path, encoding="utf-8"))
    if not isinstance(data, list):
        return
    changed = False
    for a in data:
        if isinstance(a, dict) and not (a.get("description") or "").strip():
            a["description"] = a.get("name") or "{} - {}".format(
                ((a.get("popLocation") or {}).get("name") or ""), a.get("ip") or "")
            changed = True
    if changed:
        with open(path, "w", encoding="utf-8") as fh:
            json.dump(data, fh, indent=2, ensure_ascii=False)
            fh.write("\n")
        c.hit("allocated_ip_descriptions_backfilled")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--config-dir", default="exports/config_data_david")
    args = ap.parse_args()
    c = Counter()
    for fname, _ in FAMILY_KEY.items():
        path = os.path.join(args.config_dir, fname)
        if os.path.exists(path):
            process(path, fname, c)
        else:
            print("  skip (not found): {}".format(fname))
    backfill_allocated_ip_descriptions(args.config_dir, c)
    print("Remap complete. Changes applied:")
    if not c.n:
        print("  (none - already remapped)")
    for k in sorted(c.n):
        print("  {:28s} {}".format(k, c.n[k]))


if __name__ == "__main__":
    sys.exit(main())
