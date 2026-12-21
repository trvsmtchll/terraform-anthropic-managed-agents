# Competitive-intelligence digest: a web-research agent that runs every Monday,
# reads only the sources you allowlist, and produces a weekly market digest.
#
# This example needs no external credentials — only your organization ID — which
# makes it the fastest one to demo live.
#
# Demo teardown: resources are created with deletion_protection = false so
# `terraform destroy` works in one step. Flip to true for anything long-lived.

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

variable "topic" {
  description = "The market the digest covers."
  type        = string
  default     = "the AI developer-tooling market"
}

variable "research_sources" {
  description = "The only hosts the agent may search and read. Defense in depth: enforced at the network layer (environment) and the tool layer (agent)."
  type        = list(string)
  default = [
    "news.ycombinator.com",
    "techcrunch.com",
    "theverge.com",
    "arstechnica.com",
  ]
}

variable "digest_cron" {
  description = "When the digest runs (5-field cron, UTC by default)."
  type        = string
  default     = "0 13 * * 1" # Mondays, 13:00
}

provider "anthropic" {
  organization_id = var.organization_id
}

data "anthropic_organization" "current" {}

# The container: deny-by-default networking. The allowlist gates both container
# egress and the web_search/web_fetch tools.
module "environment" {
  source = "../../modules/environment"

  name                = "competitive-intel"
  description         = "Research sandbox; egress limited to the allowlisted sources."
  allowed_hosts       = var.research_sources
  allow_mcp_servers   = false
  deletion_protection = false
}

# The analyst. Autonomous permission preset: scheduled runs have no human to
# approve tool calls, so nothing may block. Workflows let it fan reading out
# across helper agents without filling its own context.
module "analyst" {
  source = "../../modules/agent"

  name              = "competitive-intel-analyst"
  description       = "Produces the weekly competitive-intelligence digest."
  model_id          = "claude-opus-5-5"
  effort            = "high"
  permission_preset = "autonomous"
  workflows_enabled = true

  web_search = { allowed_domains = var.research_sources }
  web_fetch  = { allowed_domains = var.research_sources }

  system_prompt = <<-EOT
    You are a competitive-intelligence analyst covering ${var.topic}.

    Each run, survey the allowed sources for news from the last 7 days and write
    digest.md in the working directory: 5-10 items, each with a one-paragraph
    summary, a "why it matters" line, and the source link. Lead with the single
    most consequential development. End your final message with the full digest
    so it is readable from the session transcript alone.

    When the reading fans out across many articles or sources, start a workflow
    run with helper agents to do the reading and synthesize their notes
    yourself. For a handful of pages, read them directly.
  EOT

  metadata = {
    use_case = "competitive-intel"
    owner    = data.anthropic_organization.current.name
  }

  deletion_protection = false
}

# The schedule and the blast-radius controls: every Monday, at most $5 of
# list-price spend per run, enforced by the platform.
module "weekly_digest" {
  source = "../../modules/scheduled-deployment"

  name           = "weekly-competitive-digest"
  description    = "Fires the analyst every Monday."
  agent_id       = module.analyst.id
  agent_version  = module.analyst.version # roll forward when the agent changes
  environment_id = module.environment.id

  schedule = {
    cron     = var.digest_cron
    timezone = "UTC"
  }

  prompt = "Produce this week's competitive-intelligence digest for ${var.topic}."

  max_session_cost_usd = 5
}

output "deployment_status" {
  description = "active, or paused with a reason."
  value       = module.weekly_digest.status
}

output "upcoming_runs_at" {
  description = "The next scheduled runs."
  value       = module.weekly_digest.upcoming_runs_at
}

output "agent_id" {
  value = module.analyst.id
}
