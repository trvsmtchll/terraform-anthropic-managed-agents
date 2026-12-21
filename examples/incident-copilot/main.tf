# Incident copilot: an interactive on-call assistant with organizational memory.
#
# The agent reads your observability and paging systems through MCP, follows
# runbooks seeded into a memory store, and appends what it learns after every
# incident — so it gets better over time. Mutating actions are server-evaluated
# or held for human approval: this is the governance counterpoint to the
# autonomous examples.
#
# There is no deployment here. The `session_request` output is the request body
# your on-call tooling posts to the Sessions API when an incident opens.
#
# Prerequisites: bearer tokens for your Grafana and PagerDuty MCP endpoints
# (export TF_VAR_grafana_token=... TF_VAR_pagerduty_token=...).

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

variable "grafana_mcp_url" {
  description = "Your Grafana MCP endpoint."
  type        = string
  default     = "https://grafana.example.com/api/mcp"
}

variable "pagerduty_mcp_url" {
  description = "Your PagerDuty MCP endpoint."
  type        = string
  default     = "https://mcp.pagerduty.example.com/mcp"
}

variable "grafana_token" {
  type      = string
  sensitive = true
  ephemeral = true
}

variable "pagerduty_token" {
  type      = string
  sensitive = true
  ephemeral = true
}

variable "credentials_version" {
  description = "Bump after rotating either token."
  type        = number
  default     = 1
}

provider "anthropic" {
  organization_id = var.organization_id
}

module "environment" {
  source = "../../modules/environment"

  name                = "incident-copilot"
  description         = "Locked-down container; egress only to the agent's MCP servers."
  allow_mcp_servers   = true
  deletion_protection = false
}

module "vault" {
  source = "../../modules/vault"

  name = "incident-copilot"

  mcp_bearer_urls = {
    grafana   = var.grafana_mcp_url
    pagerduty = var.pagerduty_mcp_url
  }
  mcp_bearer_tokens = {
    grafana   = var.grafana_token
    pagerduty = var.pagerduty_token
  }

  credentials_version = var.credentials_version
  deletion_protection = false
}

# Organizational memory: runbooks the copilot reads before acting and extends
# with what each incident teaches. Seeded here; grows from there.
resource "anthropic_beta_memory_store" "runbooks" {
  name                = "incident-runbooks"
  description         = "Runbooks and post-incident lessons. Read before acting; append what you learn."
  deletion_protection = false
}

resource "anthropic_beta_memory" "triage" {
  memory_store_id = anthropic_beta_memory_store.runbooks.id
  path            = "/runbooks/triage.md"
  content         = <<-EOT
    # Triage order
    1. Check the error-rate and latency dashboards for the paged service.
    2. Correlate with the last deploy; a deploy in the previous 30 minutes is
       the prime suspect — recommend rollback before deeper debugging.
    3. Check upstream dependencies before blaming the service itself.
  EOT
}

resource "anthropic_beta_memory" "escalation" {
  memory_store_id = anthropic_beta_memory_store.runbooks.id
  path            = "/runbooks/escalation.md"
  content         = "Escalate to the secondary on-call after 20 minutes without a mitigation path. Database incidents page the DBA team immediately."
}

# The copilot. Balanced preset: reads run freely, bash/edit/write are
# server-evaluated ("auto"), and the custom escalation tool below always waits
# for a human.
module "copilot" {
  source = "../../modules/agent"

  name              = "incident-copilot"
  description       = "On-call assistant: triages alerts, proposes mitigations, writes the timeline."
  model_id          = "claude-opus-5-5"
  effort            = "high"
  permission_preset = "balanced"

  web_search = { enabled = false }
  web_fetch  = { enabled = false }

  mcp_servers = {
    grafana = {
      url            = var.grafana_mcp_url
      default_policy = "always_ask"
      # Read-only queries flow freely; anything mutating waits for a human.
      always_allow = ["query_prometheus", "get_dashboard", "list_alerts", "get_alert"]
    }
    pagerduty = {
      url            = var.pagerduty_mcp_url
      default_policy = "always_ask"
      always_allow   = ["get_incident", "list_oncalls"]
    }
  }

  custom_tools = [
    {
      name        = "page_team"
      description = "Page an engineering team. Your incident tooling executes this and returns the page ID."
      input_schema = jsonencode({
        type = "object"
        properties = {
          team   = { type = "string", description = "Team to page, e.g. 'dba', 'networking'." }
          reason = { type = "string", description = "One-line reason shown on the page." }
        }
        required = ["team", "reason"]
      })
    },
  ]

  system_prompt = <<-EOT
    You are the on-call incident copilot. When an incident opens:

    1. Read /mnt/memory/incident-runbooks before acting; follow the triage order.
    2. Pull the relevant dashboards and alert context via the Grafana and
       PagerDuty tools. State a working hypothesis with evidence.
    3. Propose the smallest safe mitigation. Never execute a mutating action
       without explicit approval in the session.
    4. Keep a running timeline in timeline.md.
    5. After resolution, append what this incident taught to the memory store
       so the next run starts smarter.
  EOT

  metadata = {
    use_case = "incident-copilot"
  }

  deletion_protection = false
}

# Your on-call tooling posts this to POST /v1/sessions when an incident opens:
#   terraform output -raw session_request > session.json
output "session_request" {
  description = "Request body for creating an incident session."
  value = jsonencode({
    title = "Incident triage"
    agent = {
      type    = "agent"
      id      = module.copilot.id
      version = module.copilot.version
    }
    environment_id = module.environment.id
    vault_ids      = [module.vault.id]
    resources = [
      {
        type            = "memory_store"
        memory_store_id = anthropic_beta_memory_store.runbooks.id
        access          = "read_write"
        instructions    = "Incident runbooks and lessons. Read /runbooks before improvising; append new lessons after resolution."
      },
    ]
  })
}

output "agent_id" {
  value = module.copilot.id
}
