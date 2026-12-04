# Single provider for the whole estate. Auth comes from a catocli profile
# (var.cato_profile / CATO_PROFILE); explicit token/account_id override it.
provider "cato" {
  # baseurl    = "https://api.catonetworks.com/api/v1/graphql2"
  # token      = var.cato_token
  # account_id = var.account_id
  profile = var.cato_profile
}
