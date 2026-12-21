variable "name" {
  description = "Human-readable name for the environment."
  type        = string
}

variable "description" {
  description = "What the environment is for."
  type        = string
  default     = null
}

variable "unrestricted_networking" {
  description = "Allow all outbound traffic. Default is limited networking (deny by default)."
  type        = bool
  default     = false
}

variable "allowed_hosts" {
  description = "Hosts the container can reach under limited networking. Also gates the web_search/web_fetch tools: an empty list blocks both."
  type        = list(string)
  default     = []
}

variable "allow_mcp_servers" {
  description = "Permit egress to the agent's configured MCP servers under limited networking."
  type        = bool
  default     = true
}

variable "allow_package_managers" {
  description = "Permit egress to public package registries. Forced to true when packages are listed."
  type        = bool
  default     = false
}

variable "packages" {
  description = "Packages to preinstall in the container, per manager."
  type = object({
    apt   = optional(list(string), [])
    npm   = optional(list(string), [])
    pip   = optional(list(string), [])
    gem   = optional(list(string), [])
    go    = optional(list(string), [])
    cargo = optional(list(string), [])
  })
  default = {}
}

variable "metadata" {
  description = "Arbitrary key-value metadata."
  type        = map(string)
  default     = {}
}

variable "deletion_protection" {
  description = "Refuse terraform destroy/replace. Keep true in production; set false for disposable demos."
  type        = bool
  default     = true
}
