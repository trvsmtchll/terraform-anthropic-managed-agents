output "id" {
  description = "The vault ID (vlt_...). Pass in a deployment's or session's vault_ids."
  value       = anthropic_beta_vault.this.id
}
