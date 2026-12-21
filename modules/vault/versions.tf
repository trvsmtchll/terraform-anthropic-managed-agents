terraform {
  # Write-only arguments (token_wo, secret_value_wo) need 1.11.
  required_version = ">= 1.11"

  required_providers {
    anthropic = {
      source  = "anthropics/anthropic"
      version = "~> 0.1"
    }
  }
}
