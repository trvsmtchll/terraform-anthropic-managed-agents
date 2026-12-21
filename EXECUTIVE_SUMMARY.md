# Executive summary — Managed Agents as Terraform-governed infrastructure

**Date:** 2026-12-05 · **Scope:** review of the `anthropics/anthropic` Terraform
provider (v0.1.x beta) and a proof-of-concept of four demo use cases built on
reusable modules.

## The one-paragraph pitch

Claude Managed Agents gives you server-hosted agents — Anthropic runs the loop
and a per-session sandbox — but an agent you can't govern is an agent you can't
ship. The Terraform provider closes that gap: the agent's identity, model,
tools, permission policies, credentials, network egress, schedule, spend
ceiling, and even its *definition of done* become reviewed, versioned,
auditable code. That turns "we have a cool agent demo" into "we have an agent
platform," and it's the story these examples are built to tell.

## Provider review

**Surface.** ~45 resources/data sources in two layers. The Managed Agents layer:
`beta_agent` (versioned agent configs with per-tool permission policies),
`beta_environment` (sandbox with deny-by-default networking and preinstalled
packages), `beta_deployment` (cron schedule + per-session **dollar budget** +
repo/file/memory mounts + outcome rubrics), `beta_vault`/`beta_vault_credential`
(secrets substituted at egress, never visible to the sandbox), `skill`,
`beta_memory_store`/`beta_memory`, webhooks, telemetry, tunnels, and a parallel
`beta_bedrock_*` family. The organization layer: workspaces, service accounts,
RBAC, spend limits, federation (OIDC for CI), compliance settings — plus rich
data sources (`anthropic_models` exposes the full model catalog with lifecycle
and capabilities).

**What's unusually good for a beta:**

- *Safety by default*: `deletion_protection = true` on destructive resources;
  destroying an agent archives it only after an explicit two-step opt-out.
- *Secrets done right*: write-only (`_wo`) arguments keep tokens out of state
  **and** plans, with explicit `_wo_version` rotation semantics; `ephemeral`
  variables complete the chain.
- *Version-aware wiring*: `beta_agent.version` increments on change, and a
  deployment can pin it — `agent_version = module.agent.version` gives you
  roll-forward-on-apply with a state history.
- *Beta pragmatism*: a per-resource `betas` escape hatch for new API headers
  without a provider release.

**What to watch (quirks, not blockers):** it's beta with breaking changes
possible (the repo's own `REVIEW.md` shows compatibility is taken seriously);
`model` is whole-object replacement on update (omitting `inference_geo` clears
it); spend-limit `scope`/`period` changes are delete-then-create, leaving a
brief unlimited window; org/workspace spend limits via API are early-access;
deeply nested single-key attribute objects (`{ bash = {...} }`) are verbose —
which is exactly why the module layer below exists.

## What was built

Four reusable modules (`agent` with supervised/balanced/autonomous permission
presets, `environment`, `vault`, `scheduled-deployment` with USD budgets and
prompt-or-outcome kickoffs) and four examples composed from them. All validate
against the live provider schema.

## The examples, graded

Criteria (1–5): demo-readiness, business value, provider-surface coverage, wow
factor, governance story.

| # | Example | What it proves | Total | Grade |
| - | --- | --- | :-: | :-: |
| 1 | **dependency-patrol** ★ | A *fleet* of scheduled coding agents (one per repo via `for_each`) that patch CVEs, run tests, and open PRs — each run graded against a rubric until it passes, under a $25 platform-enforced budget, with the GitHub token held write-only in a vault. | **23/25** | **A** |
| 2 | competitive-intel | Weekly market digest from allowlisted sources only; zero external credentials; applies live in ~2 minutes; $5/run cap. | 20/25 | A− |
| 3 | incident-copilot | Interactive on-call assistant: seeded memory store it keeps extending, graduated permissions (reads free, mutations wait for a human), custom tool executed by your incident tooling. | 19/25 | B+ |
| 4 | agent-landing-zone | Governance substrate: workspace-per-team with spend limits, shared CI service account, OTLP telemetry, model-catalog discovery via data sources. | 18/25 | B+ |

## Recommendation: dependency-patrol

**Why it wins:**

1. **It answers the question executives actually ask.** Not "can an agent do
   this?" but "how do I run fifty of them without an incident or a surprise
   bill?" Every control is visible in ~200 lines of HCL: autonomy level,
   network egress, credential scope, spend ceiling, schedule, definition of done.
2. **It uses the features only this stack has.** The outcome rubric
   (`user_define_outcome`) — a separate grader iterating the agent until the PR
   is real, tests green, CVEs listed — is the differentiator no "cron + API
   call" homebrew matches. Budgets are enforced by the platform, not promised
   by the prompt.
3. **It scales in one line.** `repositories = { new-service = { url = ... } }`
   → a new patrol with identical governance. That's the infrastructure-as-code
   punchline.
4. **The value is self-evident.** Everyone has unpatched dependencies; a PR
   with CVE IDs in the body is an artifact the audience can open and read.

**How the recommended demo flows (15 min):**

1. *Open live* with `competitive-intel` (no credentials): `terraform apply`,
   show `upcoming_runs_at`, fire one session from the Console. (~4 min)
2. *Walk* `dependency-patrol/main.tf` top to bottom: environment → vault
   (write-only token) → skill (house rules as versioned code) → agent
   (autonomous preset, web off) → the `outcome` rubric → the budget → the
   `for_each` fleet. (~7 min)
3. *Close* on governance: add a repo to the map, `terraform plan`, and point at
   the one-resource diff — "that's the change-review process for giving an AI
   agent access to a new codebase." (~4 min)

**Honest caveat:** it scored 3/5 on demo-readiness because a live run needs
two things beyond an org ID: a GitHub fine-grained PAT, and a target repo
with known-vulnerable pins *and a real test suite* (so the rubric's "tests
pass" criterion means something). The fastest path to both: fork
[`harbormaster-demo/dockside-api`](https://github.com/harbormaster-demo/dockside-api)
— it ships deliberately old `axios`/`lodash` pins with passing tests — scope
a PAT to your fork, and point the patrol at it. If you want zero setup for a
first apply, start with `competitive-intel` instead; it trades feature depth
for needing no credentials at all.
