resource "anthropic_beta_vault" "this" {
  display_name        = var.name
  metadata            = length(var.metadata) > 0 ? var.metadata : null
  deletion_protection = var.deletion_protection
}

# Bearer tokens for MCP servers, matched to the agent's servers by URL.
resource "anthropic_beta_vault_credential" "mcp" {
  for_each = var.mcp_bearer_urls

  vault_id     = anthropic_beta_vault.this.id
  display_name = each.key

  auth = {
    static_bearer = {
      mcp_server_url   = each.value
      token_wo         = var.mcp_bearer_tokens[each.key]
      token_wo_version = var.credentials_version
    }
  }
}

# Secrets exposed as environment variables; substituted at egress so the
# sandbox never holds the real value.
resource "anthropic_beta_vault_credential" "env" {
  for_each = var.env_secrets

  vault_id     = anthropic_beta_vault.this.id
  display_name = each.key

  auth = {
    environment_variable = {
      secret_name             = each.value.secret_name
      secret_value_wo         = var.env_secret_values[each.key]
      secret_value_wo_version = var.credentials_version

      networking = {
        limited = { allowed_hosts = each.value.allowed_hosts }
      }

      injection_location = {
        header = true
        body   = false
      }
    }
  }
}
