output "id" {
  description = "The agent ID (agent_...)."
  value       = anthropic_beta_agent.this.id
}

output "version" {
  description = "The agent's current version. Pin deployments to this to roll forward on apply."
  value       = anthropic_beta_agent.this.version
}

output "name" {
  description = "The agent's name."
  value       = anthropic_beta_agent.this.name
}
