# Incident copilot

An **interactive** on-call assistant with organizational memory. No schedule —
the `session_request` output is the JSON body your paging webhook posts to the
Sessions API when an incident opens.

## What it shows

- **Memory stores**: runbooks seeded as `anthropic_beta_memory` resources; the
  agent reads them before acting and appends post-incident lessons, so it gets
  smarter run over run.
- **Graduated permissions**: read-only Grafana/PagerDuty tools flow freely,
  mutating MCP tools and the `page_team` custom tool wait for a human,
  bash/edit/write are server-evaluated (`auto`).
- **Custom tools**: `page_team` is executed by *your* incident tooling, which
  returns the result to the session.
- **Vault bearer credentials** matched to MCP servers by URL.

## Run it

```bash
export TF_VAR_organization_id="<org id>"
export TF_VAR_grafana_token="<token>" TF_VAR_pagerduty_token="<token>"
terraform apply \
  -var grafana_mcp_url="https://<your-grafana>/api/mcp" \
  -var pagerduty_mcp_url="https://<your-pd-mcp>/mcp"
terraform output -raw session_request > session.json
```

The default MCP URLs are placeholders — point them at your real endpoints (tool
names in `always_allow` should match your servers' actual tool names).
