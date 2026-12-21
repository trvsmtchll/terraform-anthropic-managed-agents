variable "name" {
  description = "Human-readable name for the agent."
  type        = string
}

variable "description" {
  description = "What the agent does."
  type        = string
  default     = null
}

variable "system_prompt" {
  description = "System prompt for the agent."
  type        = string
}

variable "model_id" {
  description = "Model that powers the agent."
  type        = string
  default     = "claude-opus-5-5"
}

variable "effort" {
  description = "How hard Claude works on each inference call."
  type        = string
  default     = "high"

  validation {
    condition     = contains(["low", "medium", "high", "xhigh", "max"], var.effort)
    error_message = "effort must be one of: low, medium, high, xhigh, max."
  }
}

variable "permission_preset" {
  description = <<-EOT
    Permission posture for the built-in toolset:
    - supervised: every mutating call waits for human approval (interactive sessions).
    - balanced:   reads run freely; bash/edit/write are server-evaluated ("auto").
    - autonomous: everything auto-approved (required for scheduled deployments,
                  where no human is present to approve).
  EOT
  type        = string
  default     = "balanced"

  validation {
    condition     = contains(["supervised", "balanced", "autonomous"], var.permission_preset)
    error_message = "permission_preset must be supervised, balanced, or autonomous."
  }
}

variable "web_search" {
  description = "Web search configuration. allowed_domains limits results to those hosts."
  type = object({
    enabled         = optional(bool, true)
    allowed_domains = optional(list(string))
  })
  default = {}
}

variable "web_fetch" {
  description = "Web fetch configuration. allowed_domains limits fetchable hosts."
  type = object({
    enabled            = optional(bool, true)
    allowed_domains    = optional(list(string))
    max_content_tokens = optional(number)
  })
  default = {}
}

variable "mcp_servers" {
  description = <<-EOT
    MCP servers the agent connects to, keyed by server name. Each server gets an
    mcp_toolset automatically (the API requires one per server). default_policy
    applies to every tool from the server; tools listed in always_allow are
    auto-approved regardless.
  EOT
  type = map(object({
    url            = string
    default_policy = optional(string, "always_ask")
    always_allow   = optional(list(string), [])
  }))
  default = {}
}

variable "custom_tools" {
  description = "Tools your own application executes; results are sent back to the session."
  type = list(object({
    name         = string
    description  = string
    input_schema = string # JSON-encoded schema
  }))
  default = []
}

variable "skills" {
  description = "Skills available to the agent. Set exactly one of custom_skill_id or anthropic_skill_id per entry."
  type = list(object({
    custom_skill_id    = optional(string)
    anthropic_skill_id = optional(string)
    version            = optional(string)
  }))
  default = []

  validation {
    condition = alltrue([
      for s in var.skills :
      (s.custom_skill_id != null) != (s.anthropic_skill_id != null)
    ])
    error_message = "Each skill entry must set exactly one of custom_skill_id or anthropic_skill_id."
  }
}

variable "workflows_enabled" {
  description = <<-EOT
    Allow the agent to fan work out across phased workflow runs of helper agents.
    Workflows spend tokens quickly; enable only for reading-heavy or fan-out jobs,
    and say in the system prompt which tasks should use a workflow.
  EOT
  type        = bool
  default     = false
}

variable "metadata" {
  description = "Arbitrary key-value metadata (max 16 pairs)."
  type        = map(string)
  default     = {}
}

variable "deletion_protection" {
  description = "Refuse terraform destroy/replace. Keep true in production; set false for disposable demos."
  type        = bool
  default     = true
}
