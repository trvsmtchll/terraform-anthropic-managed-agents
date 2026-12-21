output "id" {
  description = "The deployment ID."
  value       = anthropic_beta_deployment.this.id
}

output "status" {
  description = "active, or paused with the reason in paused_reason."
  value       = anthropic_beta_deployment.this.status
}

output "upcoming_runs_at" {
  description = "Up to 5 timestamps of upcoming scheduled runs (null when unscheduled)."
  value       = try(anthropic_beta_deployment.this.schedule.cron.upcoming_runs_at, null)
}
