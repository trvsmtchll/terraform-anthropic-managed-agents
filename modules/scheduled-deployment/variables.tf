variable "name" {
  description = "Human-readable name for the deployment."
  type        = string
}

variable "description" {
  description = "What the deployment does."
  type        = string
  default     = null
}

variable "agent_id" {
  description = "ID of the agent to deploy."
  type        = string
}

variable "agent_version" {
  description = "Agent version to deploy. Pass the agent's version output to roll forward on apply; omit to pin the latest version at creation."
  type        = number
  default     = null
}

variable "environment_id" {
  description = "Environment defining the session container."
  type        = string
}

variable "schedule" {
  description = "Cron schedule. Omit for a deployment you fire manually."
  type = object({
    cron     = string # 5-field POSIX cron, e.g. "0 9 * * 1-5"
    timezone = optional(string, "UTC")
  })
  default = null
}

variable "prompt" {
  description = "Kickoff message for each session. Set exactly one of prompt or outcome."
  type        = string
  default     = null
}

variable "outcome" {
  description = <<-EOT
    Outcome-driven kickoff: a separate grader iterates the agent against the
    rubric until it passes or max_iterations is reached. Use when each run
    produces one checkable deliverable. Set exactly one of prompt or outcome.
  EOT
  type = object({
    description    = string
    rubric         = string # plain text or markdown; freeform for the grader
    max_iterations = optional(number, 5)
  })
  default = null
}

variable "max_session_cost_usd" {
  description = "Hard, platform-enforced spend ceiling per session, in USD at list price. Omit to leave sessions uncapped."
  type        = number
  default     = null

  validation {
    condition     = var.max_session_cost_usd == null || try(var.max_session_cost_usd > 0, false)
    error_message = "max_session_cost_usd must be positive."
  }
}

variable "vault_ids" {
  description = "Vaults of stored credentials available to sessions."
  type        = list(string)
  default     = []
}

variable "github_repos" {
  description = "GitHub repositories to mount into each session's container."
  type = list(object({
    url        = string
    branch     = optional(string)
    mount_path = optional(string)
  }))
  default = []
}

variable "github_token" {
  description = "GitHub token used to clone the repositories. Required for private repos. Ephemeral: never stored in state or plans."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "github_token_version" {
  description = "Set alongside github_token, and bump it after rotating the token so Terraform sends the new value."
  type        = number
  default     = null
}

variable "memory_store" {
  description = "Memory store to mount at /mnt/memory/<name> so the agent keeps learning across runs."
  type = object({
    id           = string
    access       = optional(string, "read_write")
    instructions = optional(string)
  })
  default = null
}

variable "metadata" {
  description = "Arbitrary key-value metadata."
  type        = map(string)
  default     = {}
}
