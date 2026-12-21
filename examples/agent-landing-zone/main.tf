# Agent landing zone: the governance layer under every other example.
#
# Platform engineering for agents: a workspace per team with its own monthly
# spend limit, a CI service account scoped into each workspace, OpenTelemetry
# export for every workspace, and data sources that discover the organization
# and the model catalog so downstream stacks never hardcode either.
#
# Credential: an Admin API key or `org:admin` profile.
# Note: organization/workspace spend limits via API are in an early-access
# preview — enable_spend_limits defaults to false so the example applies cleanly
# everywhere.

terraform {
  required_version = ">= 1.11"

  required_providers {
    anthropic = {
      source  = "anthropics/anthropic"
      version = "~> 0.1"
    }
  }
}

variable "organization_id" {
  description = "Your organization's ID, from the Claude Console or `ant auth status`."
  type        = string
}

variable "teams" {
  description = "Teams that get an agent workspace, with a monthly spend limit in USD."
  type = map(object({
    display_color     = optional(string, "#6C5BB9")
    monthly_limit_usd = number
  }))
  default = {
    platform = { display_color = "#6C5BB9", monthly_limit_usd = 2000 }
    support  = { display_color = "#2E7D32", monthly_limit_usd = 500 }
  }
}

variable "enable_spend_limits" {
  description = "Create workspace spend limits. Requires the early-access preview; ask your Anthropic account team."
  type        = bool
  default     = false
}

variable "otlp_endpoint" {
  description = "OTLP/HTTP collector base URL for agent telemetry. Null disables export."
  type        = string
  default     = null
}

variable "enable_model_discovery" {
  description = "Query the model catalog. The Models API needs a workspace-scoped credential; disable with an unscoped organization key."
  type        = bool
  default     = true
}

variable "enable_ci_service_account" {
  description = "Create the CI service account. Needs an `org:admin` profile (`ant auth login --scope org:admin`); disable when authenticating with an API key."
  type        = bool
  default     = true
}

provider "anthropic" {
  organization_id = var.organization_id
}

# --- Discovery: never hardcode what the API can tell you -------------------

data "anthropic_organization" "current" {}

data "anthropic_models" "active" {
  count = var.enable_model_discovery ? 1 : 0

  model_lifecycle = ["active"]
}

locals {
  # Newest active Opus — the recommended default for agent workloads.
  opus_models = var.enable_model_discovery ? sort([
    for m in data.anthropic_models.active[0].items : "${m.created_at}|${m.id}" if m.line == "opus"
  ]) : []
  recommended_model = length(local.opus_models) > 0 ? split("|", local.opus_models[length(local.opus_models) - 1])[1] : "claude-opus-5-5"
}

# --- One workspace per team, tagged for cost attribution --------------------

resource "anthropic_workspace" "team" {
  for_each = var.teams

  name          = "agents-${each.key}"
  display_color = each.value.display_color

  tags = {
    team       = each.key
    managed_by = "terraform"
    purpose    = "managed-agents"
  }
}

# --- Monthly spend limit per workspace (early-access preview) ---------------

resource "anthropic_beta_spend_limit" "team" {
  for_each = var.enable_spend_limits ? var.teams : {}

  amount = format("%.0f", each.value.monthly_limit_usd * 100) # minor units
  period = "monthly"
  scope = {
    workspace = { workspace_id = anthropic_workspace.team[each.key].id }
  }
}

# --- CI identity: one service account, scoped into every team workspace -----

resource "anthropic_service_account" "agent_ci" {
  count = var.enable_ci_service_account ? 1 : 0

  name = "agent-platform-ci"
}

resource "anthropic_workspace_service_account" "agent_ci" {
  for_each = var.enable_ci_service_account ? var.teams : {}

  workspace_id       = anthropic_workspace.team[each.key].id
  service_account_id = anthropic_service_account.agent_ci[0].id
  workspace_role     = "workspace_developer"
}

# --- Telemetry: OTLP export for every workspace ------------------------------

resource "anthropic_beta_telemetry_destination" "otlp" {
  count = var.otlp_endpoint != null ? 1 : 0

  endpoint_url = var.otlp_endpoint
  workspaces   = { all = {} }
}

# --- Outputs: what team stacks consume ---------------------------------------

output "organization_name" {
  value = data.anthropic_organization.current.name
}

output "workspace_ids" {
  description = "Workspace ID per team; team agent stacks point their provider here."
  value       = { for k, ws in anthropic_workspace.team : k => ws.id }
}

output "ci_service_account_id" {
  value = try(anthropic_service_account.agent_ci[0].id, null)
}

output "recommended_model" {
  description = "Newest active Opus model, discovered from the catalog."
  value       = local.recommended_model
}

output "active_model_count" {
  value = var.enable_model_discovery ? length(data.anthropic_models.active[0].items) : null
}
