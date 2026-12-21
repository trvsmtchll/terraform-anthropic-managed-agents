# Managed Agents on Terraform — reference implementation

Reusable modules and four worked examples for running [Anthropic Managed
Agents](https://platform.claude.com/) (beta) as governed, reviewed
infrastructure with the
[`anthropics/anthropic`](https://registry.terraform.io/providers/anthropics/anthropic/latest)
Terraform provider. Every example passes `terraform validate` against the real
provider schema (v0.1.x), and the flagship example has been running in
production-style conditions — scheduled, unsupervised, budget-capped — since
2026-12-11.

**Live demo:** the [dependency-patrol](examples/dependency-patrol/) example patrols
[`harbormaster-demo/dockside-api`](https://github.com/harbormaster-demo/dockside-api),
a deliberately vulnerable repo. The full paper trail is in
[PR #1](https://github.com/harbormaster-demo/dockside-api/pull/1): the agent's
fix PR, its weekly re-verification comments, and the week it caught its own
bad package pick and said so in writing.

See **[EXECUTIVE_SUMMARY.md](EXECUTIVE_SUMMARY.md)** for the provider review
and the recommended demo explained end to end, and
**[CONTROL_CATALOG.md](CONTROL_CATALOG.md)** for the governance story: every
control the stack enforces, mapped to SOC 2 / ISO 27001 / NIST AI RMF, with
field evidence.

## Architecture

Two planes. You own the left one — plain Terraform in a reviewed repo.
Anthropic hosts the right one — there is **no agent runtime, scheduler, or
sandbox for you to stand up**. The numbers on the edges are section
references into [CONTROL_CATALOG.md](CONTROL_CATALOG.md), where each control
is documented with field evidence and SOC 2 / ISO 27001 / NIST AI RMF
mappings.

```mermaid
flowchart LR
    subgraph control["CONTROL PLANE — your repo, reviewed as code"]
        direction TB
        OP["Operator / CI"] -->|"terraform plan + apply<br/>reviewed change — 4.1"| TF["Terraform<br/>(anthropics/anthropic provider)"]
        TF --> ENV["Environment<br/>deny-by-default egress — 3.1"]
        TF --> VLT["Vault<br/>write-only secrets — 2.1"]
        TF --> AGT["Agent definition<br/>versioned + pinned — 4.2"]
        TF --> DEP["Scheduled deployment<br/>cron + USD budget cap — 5.1"]
    end

    subgraph runtime["RUNTIME PLANE — hosted by Anthropic, nothing to operate"]
        direction TB
        CRON["Cron fires"] --> SESS["Session in ephemeral sandbox — 9.1"]
        SESS -->|"credential substituted at egress — 2.2<br/>scoped fine-grained PAT — 1.2"| GH["GitHub repo"]
        SESS --> WORK["audit → patch → test"]
        WORK --> OUT["One PR or evidence comment"]
        OUT --> GRD["Independent grader vs. rubric — 7.1<br/>agent cannot self-approve — 6.3"]
        GRD -->|"not satisfied: iterate (max 5)"| SESS
        SESS --> LOG["Full session transcript — 8.1"]
    end

    DEP -.->|"schedule + budget"| CRON
    ENV -.->|"sandbox + allowlist"| SESS
    VLT -.->|"secret (never in sandbox)"| GH
    AGT -.->|"behavior + tools"| SESS
```

## Layout

```
modules/
  agent/                 Agent with permission presets (supervised|balanced|autonomous),
                         MCP servers + toolsets built from one map, skills, workflows
  environment/           Deny-by-default cloud sandbox: host allowlist, packages
  vault/                 Vault + bearer/env-var credentials, write-only secrets,
                         one version knob for rotation
  scheduled-deployment/  Deployment with cron, USD budget ceiling, prompt- or
                         outcome-driven kickoff, repo mounts, memory mounts
examples/
  competitive-intel/     Weekly market digest — zero credentials, fastest live demo
  dependency-patrol/     ★ CVE-patching agent fleet, outcome rubric, budgets  ★
  incident-copilot/      Interactive on-call assistant with organizational memory
  agent-landing-zone/    Workspaces, spend limits, service accounts, telemetry, data sources
```

## Prerequisites

1. **A Claude Console organization** with Managed Agents (beta) access and
   prepaid API credits. Note: a Claude subscription (Pro/Max) funds Claude.ai
   and Claude Code, *not* the API — budget ~$25–50 of Console credits to start.
2. **Terraform ≥ 1.11** (the modules use ephemeral variables and write-only
   arguments).
3. **An API key** for the workspace (`export ANTHROPIC_API_KEY=...`) and your
   organization ID (Console → Settings, or `ant auth status`).
4. For `dependency-patrol`: a **GitHub fine-grained PAT** scoped to only the
   target repos, with `contents:read+write` and `pull_requests:write`. This
   PAT is the agent's service identity — its actions are attributable on
   every commit and comment.

## Quickstart

```bash
export ANTHROPIC_API_KEY="<workspace api key>"
export TF_VAR_organization_id="<org id>"       # `ant auth status`

cd examples/competitive-intel                  # zero-credential starter
terraform init && terraform apply

# the flagship:
cd ../dependency-patrol
cp terraform.tfvars.example terraform.tfvars   # edit: your repos + PAT
terraform init && terraform apply
```

All demo resources set `deletion_protection = false` so `terraform destroy`
works in one step; flip to `true` (the provider default) for anything
long-lived. **State and plans contain your configuration in plain text** —
use remote state (HCP Terraform / encrypted S3) before any shared use, and
never commit `*.tfstate` (the bundled `.gitignore` enforces this).

## What it costs to run

Field data from the live patrol (two small repos, weekly cron, three
consecutive unsupervised weekends): first-contact runs $0.87–$2.32; steady
state — repo already patched, agent re-audits and re-verifies with evidence —
has settled at **~$0.70 per repo per week** (runs of $0.70, $0.71, $0.69,
1m46s–4m24s each). Every session runs under a $25 hard budget cap; nothing
has used 10% of it. Costs scale with repo size and finding count.

## Picking an example

Five criteria, 1–5 each (25 max):

| Example | Demo-ready | Biz value | Coverage | Wow | Governance | Total | Grade |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: |
| **[dependency-patrol](examples/dependency-patrol/)** | 3 | 5 | 5 | 5 | 5 | **23** | **A** |
| [competitive-intel](examples/competitive-intel/) | 5 | 4 | 3 | 4 | 4 | 20 | A− |
| [incident-copilot](examples/incident-copilot/) | 2 | 5 | 4 | 3 | 5 | 19 | B+ |
| [agent-landing-zone](examples/agent-landing-zone/) | 4 | 4 | 3 | 2 | 5 | 18 | B+ |

- **Demo-ready** — how little you need beyond an org ID to run it live.
- **Biz value** — how directly it maps to work someone is paid to do today.
- **Coverage** — how much of the provider's distinctive surface it exercises.
- **Wow** — does the audience see something they couldn't get another way.
- **Governance** — strength of the budgets/permissions/secrets/audit story.

**Recommendation: [`dependency-patrol`](examples/dependency-patrol/)** as the
centerpiece — highest business value, broadest feature coverage, and the
clearest "agents as governed infrastructure" narrative; its README has the
weekly decision flow, the field-evidence table, and the Dependabot
comparison. Open with [`competitive-intel`](examples/competitive-intel/) live
(it applies in ~2 minutes with no credentials), then walk `dependency-patrol`
as the production pattern. Full rationale in the executive summary.

## Provenance & license

A personal lab project by [Travis Mitchell](https://github.com/trvsmtchll) —
built on my own time, my own API credits, and the public provider. Not
affiliated with or endorsed by Anthropic. Licensed under
[Apache-2.0](LICENSE).
