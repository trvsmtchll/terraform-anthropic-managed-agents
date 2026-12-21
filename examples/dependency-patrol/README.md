# Dependency patrol (flagship)

A **fleet** of scheduled coding agents — one deployment per repository from a
single map variable — that audit dependencies for known CVEs, apply the smallest
safe upgrades, run the tests, and open a pull request. Each run is
**outcome-driven**: a grader scores the session against a rubric and sends the
agent back until it passes (up to 5 iterations).

## What it exercises

| Provider feature | Where |
| --- | --- |
| Scheduled deployments | `module.patrol` cron |
| Outcome + rubric (`user_define_outcome`) | `outcome` block — "keep working until it's actually done" |
| Per-session budget | `max_session_cost_usd = 25`, platform-enforced |
| Write-only secrets | GitHub token: never in state, never in plans |
| Vault + MCP bearer credential | `module.vault` → GitHub MCP |
| Repo mounts | `github_repos` with branch checkout |
| Versioned skills | `anthropic_skill.upgrade_policy` house rules |
| Fleet scaling | `for_each = var.repositories` — add a repo, get a patrol |
| Polyglot stacks | `stack = "node" \| "python" \| "go" \| "rust"` per repo picks the toolchain environment (npm audit / pip-audit / govulncheck / cargo-audit); environments are created only for stacks in use |

## Run it

```bash
export TF_VAR_organization_id="<org id>"
export TF_VAR_github_token="<fine-grained PAT: contents rw, pull_requests rw>"
terraform apply -var='repositories={
  "my-api"     = { url = "https://github.com/me/my-api" }               # node (default)
  "ml-service" = { url = "https://github.com/me/ml-service", stack = "python" }
  "gateway"    = { url = "https://github.com/me/gateway",    stack = "go" }
}'
terraform output patrol_status
```

After rotating the token, bump `-var github_token_version=2` — Terraform cannot
see write-only values change, so the version bump is what resends it.

## The money line for the demo

> "Adding a repository to the patrol is one line of HCL. The agent's autonomy,
> spend ceiling, credentials, and definition of done are all code-reviewed,
> versioned, and auditable — that's what it takes to run agents in production."
