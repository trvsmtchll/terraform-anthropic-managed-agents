# Agent landing zone

The governance layer under every other example — the "platform engineering for
agents" story. Creates, per team: a tagged workspace with an optional monthly
spend limit, plus one CI service account scoped into every workspace as
`workspace_developer`, and (optionally) OTLP telemetry export covering all
workspaces.

Also the data-source showcase: `anthropic_organization` discovers the org,
`anthropic_models` discovers the catalog and outputs the newest active Opus as
`recommended_model`, so team stacks never hardcode a model ID.

## Run it

Needs an **Admin API key** or `org:admin` profile.

```bash
export TF_VAR_organization_id="<org id>"
terraform apply
terraform output workspace_ids recommended_model
```

Optional flags:

- `-var enable_spend_limits=true` — workspace spend limits via API are an
  early-access preview; ask your Anthropic account team first.
- `-var otlp_endpoint="https://collector.example.com"` — turn on telemetry export.

Team agent stacks consume `workspace_ids` (point their provider at the team
workspace) and `recommended_model`.
