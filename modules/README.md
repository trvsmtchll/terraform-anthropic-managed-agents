# Module library

Composable building blocks for Managed Agents stacks. Every variable is
documented in each module's `variables.tf`; the notes here are the design intent.

## `agent`

Wraps `anthropic_beta_agent`. The core idea is the **permission preset** — one
variable instead of eight nested policy objects:

| Preset | Built-in default | bash | edit/write | Use for |
| --- | --- | --- | --- | --- |
| `supervised` | always_ask | always_ask | always_ask | interactive sessions with a human |
| `balanced` | always_allow | auto | auto | copilots; server evaluates risky calls |
| `autonomous` | always_allow | always_allow | always_allow | **required** for scheduled deployments — no human is present to approve |

`mcp_servers` is one map that generates both halves the API requires (the
server entry *and* its `mcp_toolset`), with `default_policy` plus an
`always_allow` list for read-only tools. `workflows_enabled` turns on
multi-agent fan-out — remember to say in the system prompt *when* to use it.

## `environment`

Deny-by-default sandbox. `allowed_hosts` gates container egress **and** the
web tools (empty list + limited networking = no web). Listing `packages`
auto-enables package-manager egress.

## `vault`

Vault + credentials with the rotation story handled: tokens arrive through
`ephemeral` variables, land in write-only arguments (never state, never plans),
and one `credentials_version` knob resends everything after a rotation.
Supports MCP bearer tokens (matched to servers by URL) and egress-substituted
environment-variable secrets.

## `scheduled-deployment`

Deployment with cron, mounts, and two kickoff modes — set exactly one:

- `prompt` — fire-and-forget instruction per run.
- `outcome` — description + rubric; a grader iterates the agent until it passes
  (`max_iterations`).

`max_session_cost_usd` converts dollars to the API's minor-unit string and
becomes a platform-enforced per-session ceiling. `agent_version` pins the
deployment; pass the agent module's `version` output to roll forward on apply.
