# Dependency patrol: a fleet of scheduled coding agents, one per repository,
# that patch vulnerable dependencies and open pull requests — graded against a
# rubric until the work actually passes.
#
# This is the flagship example: it exercises the provider's most distinctive
# surface — scheduled deployments, per-session budgets, outcome rubrics,
# write-only secrets, vaults, repo mounts, a published skill — and scales to N
# repositories with one variable.
#
# Prerequisites:
#   - A GitHub fine-grained token with contents:read+write and pull_requests:write
#     on the target repositories (export TF_VAR_github_token=...).
#
# Demo teardown: deletion_protection = false everywhere so `terraform destroy`
# works in one step. Flip to true for anything long-lived.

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

variable "repositories" {
  description = "Repositories to patrol, keyed by a short name. stack picks the toolchain environment."
  type = map(object({
    url    = string
    branch = optional(string)
    stack  = optional(string, "node")
  }))
  default = {
    demo-api = { url = "https://github.com/your-org/demo-api", stack = "node" }
  }

  validation {
    condition     = alltrue([for r in var.repositories : contains(["node", "python", "go", "rust"], r.stack)])
    error_message = "stack must be one of: node, python, go, rust."
  }
}

variable "github_token" {
  description = "GitHub token used to clone repos and drive the GitHub MCP server."
  type        = string
  sensitive   = true
  ephemeral   = true
}

variable "github_token_version" {
  description = "Bump after rotating github_token so Terraform sends the new value."
  type        = number
  default     = 1
}

variable "patrol_cron" {
  description = "When each patrol runs (5-field cron)."
  type        = string
  default     = "0 2 * * 1" # Mondays, 02:00
}

variable "max_cost_per_run_usd" {
  description = "Platform-enforced list-price ceiling per session."
  type        = number
  default     = 25
}

variable "workspace_id" {
  description = "Workspace the Managed Agents resources live in. Required when authenticating with a credential that is not scoped to a workspace."
  type        = string
  default     = null
}

provider "anthropic" {
  organization_id = var.organization_id
  workspace_id    = var.workspace_id
}

locals {
  github_mcp_url = "https://api.githubcopilot.com/mcp/"

  # Per-ecosystem toolchains. The scanner is a commodity; the governance around
  # it (budget, rubric, vault, schedule) is identical for every stack. Each
  # scanner reaches its advisory database via package-manager egress, plus the
  # extra hosts listed here.
  stacks = {
    node = {
      packages      = { apt = ["jq"], npm = ["npm-check-updates"] } # npm audit ships with npm
      allowed_hosts = []
    }
    python = {
      packages      = { apt = ["jq"], pip = ["pip-audit"] }
      allowed_hosts = []
    }
    go = {
      packages      = { apt = ["jq"], go = ["golang.org/x/vuln/cmd/govulncheck@latest"] }
      allowed_hosts = ["vuln.go.dev"] # govulncheck's vulnerability database
    }
    rust = {
      packages      = { apt = ["jq"], cargo = ["cargo-audit"] }
      allowed_hosts = ["github.com"] # cargo-audit clones the RustSec advisory-db
    }
  }

  # Only build environments for stacks the repository map actually uses.
  stacks_in_use = toset([for r in var.repositories : r.stack])
}

# One toolchain container per stack in use: package managers allowed so the
# agent can bump and reinstall dependencies; MCP egress for the GitHub server;
# everything else blocked.
module "environment" {
  source   = "../../modules/environment"
  for_each = local.stacks_in_use

  name          = "dependency-patrol-${each.key}"
  description   = "${title(each.key)} toolchain for dependency upgrades and test runs."
  packages      = local.stacks[each.key].packages
  allowed_hosts = local.stacks[each.key].allowed_hosts

  deletion_protection = false
}

# The GitHub token lives in a vault, sent write-only: never in state or plans.
module "vault" {
  source = "../../modules/vault"

  name = "dependency-patrol"

  mcp_bearer_urls   = { github = local.github_mcp_url }
  mcp_bearer_tokens = { github = var.github_token }

  credentials_version = var.github_token_version
  deletion_protection = false
}

# House rules for the upgrades, published as a versioned skill. Editing the
# heredoc publishes a new version on the next apply.
resource "anthropic_skill" "upgrade_policy" {
  display_name = "Dependency upgrade policy"

  file {
    path    = "dependency-upgrades/SKILL.md"
    content = <<-EOT
      ---
      name: dependency-upgrades
      description: House rules for dependency upgrades and the PRs that ship them.
      ---

      - Patch and minor bumps only; never a major version without a human.
      - One PR per repository per run, titled "chore(deps): security patrol <date>".
      - The PR body lists each CVE fixed, its severity, and the version delta.
      - Run the full test suite before opening the PR; a red suite means keep
        working or report failure — never open a red PR.
    EOT
  }
}

# The patrol agent. Autonomous preset: scheduled runs have no human to approve
# tool calls. Web access off — everything it needs is mounted or reachable via MCP.
module "agent" {
  source = "../../modules/agent"

  name              = "dependency-patroller"
  description       = "Patches vulnerable dependencies and opens a PR, graded against a rubric."
  model_id          = "claude-opus-5-5"
  effort            = "high"
  permission_preset = "autonomous"

  web_search = { enabled = false }
  web_fetch  = { enabled = false }

  mcp_servers = {
    github = {
      url            = local.github_mcp_url
      default_policy = "always_allow"
    }
  }

  skills = [
    { custom_skill_id = anthropic_skill.upgrade_policy.id },
  ]

  system_prompt = <<-EOT
    You are the dependency patrol for this repository. Each run:

    1. Audit the mounted repository for dependencies with known vulnerabilities
       using the ecosystem's audit tool (npm audit, pip-audit, govulncheck,
       cargo audit) — it is preinstalled in your container.
    2. Apply the smallest safe upgrades, following the dependency-upgrades skill.
    3. Run the test suite. Fix fallout from the bumps; revert any bump you
       cannot make green.
    4. Push a branch and open one pull request via the GitHub tools.

    If there is nothing to patch, say so and stop — do not invent work.
  EOT

  metadata = {
    use_case = "dependency-patrol"
  }

  deletion_protection = false
}

# One scheduled deployment per repository. Each run is outcome-driven: a grader
# scores the session against the rubric and sends the agent back until it
# passes or max_iterations is reached.
module "patrol" {
  source   = "../../modules/scheduled-deployment"
  for_each = var.repositories

  name           = "dependency-patrol-${each.key}"
  description    = "Weekly dependency patrol for ${each.value.url}."
  agent_id       = module.agent.id
  agent_version  = module.agent.version
  environment_id = module.environment[each.value.stack].id
  vault_ids      = [module.vault.id]

  schedule = {
    cron     = var.patrol_cron
    timezone = "UTC"
  }

  github_repos = [
    {
      url    = each.value.url
      branch = each.value.branch
    }
  ]
  github_token         = var.github_token
  github_token_version = var.github_token_version

  outcome = {
    description    = "Patch every dependency with a known vulnerability in the mounted repository and open one pull request with the fixes, or determine that nothing needs patching."
    rubric         = <<-EOT
      Pass only if ALL of the following hold:
      - The dependency audit was actually run, and its findings are addressed or
        explicitly triaged in the final report.
      - Only patch/minor version bumps were applied.
      - The test suite was run after the changes and passes; otherwise the
        bumps were reverted and the failure explained.
      - Exactly one pull request was opened (or none, if the audit was clean),
        and its body lists each CVE fixed with severity and version delta.
      - The final report states repository, branch, PR URL (or "no PR needed"),
        and test results.
    EOT
    max_iterations = 5
  }

  max_session_cost_usd = var.max_cost_per_run_usd

  metadata = {
    repository = each.key
    stack      = each.value.stack
  }
}

output "patrol_status" {
  description = "Per-repository deployment status."
  value       = { for k, m in module.patrol : k => m.status }
}

output "upcoming_runs_at" {
  description = "Next scheduled runs per repository."
  value       = { for k, m in module.patrol : k => m.upcoming_runs_at }
}
