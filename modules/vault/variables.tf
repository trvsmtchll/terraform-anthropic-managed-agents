variable "name" {
  description = "Human-readable name for the vault."
  type        = string
}

variable "metadata" {
  description = "Arbitrary key-value metadata, e.g. the external user the vault belongs to."
  type        = map(string)
  default     = {}
}

variable "mcp_bearer_urls" {
  description = "Bearer-token MCP credentials: credential name => MCP server URL. A session matches credentials to the agent's MCP servers by URL."
  type        = map(string)
  default     = {}
}

variable "mcp_bearer_tokens" {
  description = "Token for each entry in mcp_bearer_urls, by the same key. Ephemeral: never stored in state or plans."
  type        = map(string)
  default     = {}
  sensitive   = true
  ephemeral   = true
}

variable "env_secrets" {
  description = <<-EOT
    Environment-variable credentials: credential name => config. The sandbox sees
    only a placeholder; Anthropic substitutes the real value at egress, and only
    in request headers to the listed hosts.
  EOT
  type = map(object({
    secret_name   = string       # e.g. "NPM_TOKEN"
    allowed_hosts = list(string) # hosts the secret may be sent to
  }))
  default = {}
}

variable "env_secret_values" {
  description = "Secret value for each entry in env_secrets, by the same key. Ephemeral: never stored in state or plans."
  type        = map(string)
  default     = {}
  sensitive   = true
  ephemeral   = true
}

variable "credentials_version" {
  description = "Terraform cannot see write-only values change. Bump this number after rotating any token to send the new values."
  type        = number
  default     = 1
}

variable "deletion_protection" {
  description = "Refuse terraform destroy/replace. Keep true in production; set false for disposable demos."
  type        = bool
  default     = true
}
