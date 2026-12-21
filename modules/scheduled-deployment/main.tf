locals {
  repo_resources = [
    for repo in var.github_repos : {
      file         = null
      memory_store = null
      github_repository = {
        url        = repo.url
        mount_path = repo.mount_path
        checkout = repo.branch != null ? {
          branch = { name = repo.branch }
          commit = null
        } : null
        authorization_token_wo         = var.github_token
        authorization_token_wo_version = var.github_token_version
      }
    }
  ]

  memory_resources = var.memory_store != null ? [
    {
      file              = null
      github_repository = null
      memory_store = {
        memory_store_id = var.memory_store.id
        access          = var.memory_store.access
        instructions    = var.memory_store.instructions
      }
    }
  ] : []

  resources = concat(local.repo_resources, local.memory_resources)
}

resource "anthropic_beta_deployment" "this" {
  name           = var.name
  description    = var.description
  environment_id = var.environment_id

  agent = {
    agent = {
      id      = var.agent_id
      version = var.agent_version
    }
  }

  schedule = var.schedule != null ? {
    cron = {
      expression = var.schedule.cron
      timezone   = var.schedule.timezone
    }
  } : null

  initial_events = var.outcome != null ? [
    {
      user_message   = null
      system_message = null
      user_define_outcome = {
        description    = var.outcome.description
        max_iterations = var.outcome.max_iterations
        rubric = {
          file = null
          text = { content = var.outcome.rubric }
        }
      }
    }
    ] : [
    {
      user_define_outcome = null
      system_message      = null
      user_message = {
        content = [{ text = { text = var.prompt } }]
      }
    }
  ]

  # List-price ceiling, enforced by the platform per session.
  budget = var.max_session_cost_usd != null ? {
    limit = {
      max_list_cost = {
        amount   = format("%.0f", var.max_session_cost_usd * 100)
        currency = "USD"
      }
    }
  } : null

  vault_ids = length(var.vault_ids) > 0 ? var.vault_ids : null
  resources = length(local.resources) > 0 ? local.resources : null
  metadata  = length(var.metadata) > 0 ? var.metadata : null

  lifecycle {
    precondition {
      condition     = (var.prompt != null) != (var.outcome != null)
      error_message = "Set exactly one of prompt or outcome."
    }
  }
}
