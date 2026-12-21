# Competitive-intel digest

A web-research agent that fires every Monday, reads **only** the sources you
allowlist, and writes a weekly market digest. Spend is capped at $5 per run by a
platform-enforced budget.

**Why it demos well:** zero external credentials — just your organization ID.
`terraform apply` to a running, scheduled, budget-capped agent in under two minutes.

## The story to tell

1. **Deny-by-default**: the same `research_sources` list gates container egress
   (environment) *and* the `web_search`/`web_fetch` tools (agent) — defense in depth
   from one variable.
2. **Autonomous permission preset**: scheduled runs have no human, so nothing may
   block on approval.
3. **Budget**: `max_session_cost_usd = 5` becomes a hard list-price ceiling stamped
   onto every session.
4. **Workflows**: the agent can fan reading out to helper agents without filling
   its own context.

## Run it

```bash
export TF_VAR_organization_id="<org id>"   # `ant auth status` shows it
terraform init && terraform apply
terraform output upcoming_runs_at
```

To fire a session immediately instead of waiting for Monday, start one from the
Console (or `ant beta:sessions`) with the `agent_id` output.
