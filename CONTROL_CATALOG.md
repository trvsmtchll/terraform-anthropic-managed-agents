# Control catalog — Managed Agents under Terraform

**Purpose.** This catalog maps the controls implemented by this stack — Claude
Managed Agents governed by the `anthropics/anthropic` Terraform provider — to
the language of common assurance frameworks, with the evidence an auditor or
security reviewer can request for each. Every control listed is *deployed and
demonstrated* in this repository, not aspirational: evidence pointers cite the
actual Terraform resources, platform features, and artifacts from the first
production-shaped runs (2026-12-11).

**How to read it.** Framework references (SOC 2 Trust Services Criteria,
ISO/IEC 27001:2022 Annex A, NIST AI RMF) are indicative starting points for an
engagement's own mapping exercise, not certification claims. Controls are
grouped by domain; each states the mechanism, where it lives in code, and its
evidence.

**Scope boundary.** The agent loop and execution sandbox are operated by
Anthropic (see Anthropic's own compliance posture for the platform layer);
this catalog covers the *customer-configurable* control plane — what your
organization decides, reviews, and can prove about its agents.

---

## 1. Identity & access management

### 1.1 Credential-to-workspace binding (fail-closed)

Managed Agents resources can only be managed by a credential that belongs to
the workspace they live in. An organization-scoped credential paired with a
workspace pin is **rejected outright** by the provider; a workspace credential
cannot reach other workspaces. Blast radius per credential is structural, not
procedural.

- **Implemented:** provider `workspace_id` pin + workspace-scoped API key.
- **Observed:** three distinct scope violations each failed closed with an
  actionable error during initial deployment (2026-12-10).
- **Evidence:** provider configuration in `examples/dependency-patrol/main.tf`;
  Console API-keys page showing key scope column; the provider's refusal
  messages in apply logs.
- **Mappings:** SOC 2 CC6.1, CC6.3 · ISO 27001 A.5.15, A.8.3 · NIST AI RMF GOVERN 1.3

### 1.2 Least-privilege third-party tokens

The GitHub credential is a fine-grained PAT scoped to a dedicated demo
organization, to named repositories only, with only Contents and Pull-requests
permissions, and a 90-day expiry. Organization settings require administrator
approval for member tokens.

- **Observed:** a token created read-only produced 403s on write and was
  upgraded in place without redeployment — permissions are enforced by GitHub
  per call, not assumed at setup.
- **Evidence:** GitHub org token-policy page; PAT configuration; session
  transcript showing 403 → recovery.
- **Mappings:** SOC 2 CC6.1, CC6.2 · ISO 27001 A.5.16, A.5.17 · NIST AI RMF MANAGE 3

## 2. Secrets management

### 2.1 Secrets never enter state, plans, or chat

All tokens flow through Terraform **ephemeral variables** into **write-only
(`_wo`) arguments**: they are sent to the platform once and are absent from
state files, plan output, and version control. Local secret material lives in
one `chmod 600` env file.

- **Evidence:** `modules/vault/variables.tf` (`ephemeral = true`),
  `token_wo`/`secret_value_wo` arguments; a state-file grep showing no token
  material; a `chmod 600` local env file for the operator's own tokens.
- **Mappings:** SOC 2 CC6.1 · ISO 27001 A.5.17, A.8.12 · NIST AI RMF MANAGE 3

### 2.2 Egress-substituted credentials (sandbox never holds secrets)

Vault `environment_variable` credentials are substituted by the platform at
network egress, only in request headers, and only toward an allowlisted host
set. The agent's sandbox holds a placeholder; a prompt-injected or buggy agent
cannot exfiltrate what it never possessed.

- **Evidence:** `modules/vault/main.tf` (`networking.limited.allowed_hosts`,
  `injection_location`).
- **Mappings:** SOC 2 CC6.1, CC6.7 · ISO 27001 A.8.12 · NIST AI RMF MANAGE 3

### 2.3 Auditable rotation

Rotation is a two-line reviewed change: update the secret source, bump
`credentials_version`. The bump appears in the plan diff and the git history —
rotation events are inherently recorded.

- **Evidence:** `credentials_version` variable; git log of the bump.
- **Mappings:** SOC 2 CC6.1 · ISO 27001 A.5.17

## 3. Network security

### 3.1 Deny-by-default egress per environment

Sandbox containers run under `limited` networking: all outbound traffic is
blocked except explicitly allowed hosts, package registries (only when
packages are declared), and the agent's configured MCP servers. The same
allowlist gates the web_search/web_fetch tools — one list, two enforcement
layers.

- **Evidence:** `modules/environment/main.tf`; per-stack `allowed_hosts` in
  `examples/dependency-patrol/main.tf` (e.g. Go patrols may reach only
  `vuln.go.dev` beyond registries).
- **Field evidence (2026-12-14 scheduled runs):** session transcripts show
  `api.osv.dev` requests erroring inside the sandbox — OSV was not on the
  allowlist — while allowed hosts (github.com, registries) succeeded; the
  agent adapted its advisory lookups to allowed sources and completed the
  rubric. The control is observable per-request in the session transcript.
- **Mappings:** SOC 2 CC6.6, CC6.7 · ISO 27001 A.8.20, A.8.22 · NIST AI RMF MANAGE 3

### 3.2 Tool-level domain filtering

Where web tools are enabled (research agents), `allowed_domains` restricts
them to named sources; where they are not needed (the patrol), they are
disabled entirely.

- **Evidence:** `modules/agent/main.tf` web tool configs;
  `examples/competitive-intel/main.tf` (`research_sources` used in both layers).
- **Mappings:** SOC 2 CC6.6 · ISO 27001 A.8.23

## 4. Change management

### 4.1 Agent access changes are reviewed infrastructure changes

Granting an agent access to a repository, credential, host, or tool is a
Terraform diff — subject to the same review, approval, and history as any
infrastructure change. Removing access is the same diff in reverse.

- **Evidence:** `terraform plan` output for adding a repository to
  `var.repositories` (one deployment resource); git history of the examples.
- **Mappings:** SOC 2 CC8.1 · ISO 27001 A.8.32 · NIST AI RMF GOVERN 1.4

### 4.2 Versioned agent definitions with pinned deployments

Every agent modification increments an immutable version; deployments pin a
version explicitly. What configuration an autonomous run used is always
answerable, and rollback is re-pinning.

- **Evidence:** `anthropic_beta_agent.version` output wired to
  `agent_version` in `modules/scheduled-deployment`; Console agent version
  history.
- **Mappings:** SOC 2 CC8.1 · ISO 27001 A.8.9, A.8.32 · NIST AI RMF MAP 2.3

### 4.3 Deletion protection

Destructive operations on agents, environments, vaults, skills, and memory
stores require a deliberate two-step opt-out (`deletion_protection = false`
applied first). Demo stacks disable it explicitly and say so in code review.

- **Evidence:** `deletion_protection` defaults in module variables.
- **Mappings:** SOC 2 CC6.5, A1.2 · ISO 27001 A.8.10

## 5. Financial control

### 5.1 Platform-enforced per-session budgets

Each deployment stamps a hard, list-price spend ceiling onto every session.
Enforcement is by the platform, not the prompt: a runaway session is cut off
at the cap. Observed: runs at $2.32 and $0.87 against a $25 cap.

- **Evidence:** `budget.limit.max_list_cost` in
  `modules/scheduled-deployment/main.tf`; session cost display vs. cap in the
  Console.
- **Mappings:** SOC 2 CC9.1 (risk mitigation) · NIST AI RMF MANAGE 1.3, 2.4

### 5.2 Workspace spend limits and cost attribution

All agent workloads run in a dedicated workspace with a monthly spend limit;
usage and cost reporting is attributable per workspace, key, and model.

- **Evidence:** `agents-harbormaster` workspace limit (Console); Usage/Cost
  pages filtered by workspace; prepaid credits with auto-reload off as an
  outer bound.
- **Mappings:** SOC 2 CC9.1 · ISO 27001 A.5.9 (inventory/attribution)

## 6. Execution control (agent autonomy)

### 6.1 Declared, tiered autonomy per tool

Every tool carries a permission policy — `always_allow`, `always_ask` (a human
must approve each call), or `auto` (platform-evaluated per call). Autonomy is
a reviewed configuration choice with named presets (supervised / balanced /
autonomous), not an emergent behavior. Scheduled agents must be explicitly
marked autonomous; interactive copilots hold mutating calls for approval.

- **Evidence:** `permission_preset` mapping in `modules/agent/main.tf`;
  per-tool `always_allow` lists on MCP toolsets (read-only tools free,
  mutating tools gated) in `examples/incident-copilot/main.tf`.
- **Mappings:** SOC 2 CC6.1, CC6.3 · ISO 27001 A.8.2 · NIST AI RMF GOVERN 3.2, MANAGE 2.4 · EU AI Act Art. 14 (human oversight) posture

### 6.2 Human-in-the-loop interruption and recovery

Live sessions accept operator messages; a human can redirect, correct, or stop
an agent mid-run. Demonstrated in production: a credential fix was applied
mid-session and the agent completed on instruction.

- **Evidence:** Console session transcript (2026-12-11), 403 recovery arc.
- **Mappings:** NIST AI RMF MANAGE 2.4 · EU AI Act Art. 14 posture

### 6.3 Agents do not self-approve outcomes with side effects

The patrol opens pull requests; merge authority remains exclusively human.
The agent's write path ends at a reviewable artifact.

- **Evidence:** repository branch protection options; PR #1/#1 on the demo
  repos opened, not merged, by the agent.
- **Mappings:** SOC 2 CC8.1 · ISO 27001 A.8.32 · NIST AI RMF GOVERN 3.2

## 7. Output quality assurance

### 7.1 Machine-checked definition of done (outcome rubrics)

Autonomous runs are graded by a separate evaluator against a written rubric
(audit actually run; constraints honored; tests green; exactly one PR or a
justified none) with bounded retries (`max_iterations`). Work that fails the
rubric is not reported as done.

- **Evidence:** `outcome` block in `examples/dependency-patrol/main.tf`;
  grader verdicts in session Events; observed refusal of a major-version bump
  the ecosystem's auto-fixer recommended, per the house-rules skill.
- **Mappings:** NIST AI RMF MEASURE 2.5, 2.9 · ISO 27001 A.8.29 (testing) analog

### 7.2 Behavioral policy as versioned code (skills)

House rules (bump limits, PR format, "never open a red PR") are published as a
versioned skill attached to the agent — reviewable, diffable, and consistent
across the fleet.

- **Evidence:** `anthropic_skill.upgrade_policy` with content in HCL; skill
  version history.
- **Mappings:** SOC 2 CC5.3 · ISO 27001 A.5.37 · NIST AI RMF GOVERN 1.2

## 8. Audit & observability

### 8.1 Complete session audit trail

Every session persists its full transcript — each tool call with inputs and
timing, each permission evaluation, model reasoning summaries, grader
verdicts, spend — reviewable in the Console until deliberately deleted, with
per-fire run records on each deployment.

- **Evidence:** Console session viewer and Events tab for the runs of
  2026-12-11; deployment run history.
- **Mappings:** SOC 2 CC7.2, CC7.3 · ISO 27001 A.8.15 · NIST AI RMF MEASURE 2.8

### 8.2 Exportable telemetry

Sessions and API usage can stream to the organization's own observability
stack via an OTLP telemetry destination managed as code; usage and cost are
queryable via the Analytics API for continuous reporting.

- **Evidence:** `anthropic_beta_telemetry_destination` in
  `examples/agent-landing-zone/main.tf` (gated on `otlp_endpoint`).
- **Mappings:** SOC 2 CC7.1, CC7.2 · ISO 27001 A.8.15, A.8.16

## 9. Isolation

### 9.1 Ephemeral per-session execution

Each run executes in a fresh, single-purpose container built from a declared
environment (pinned packages, declared networking), discarded after the
session. No state leaks between runs except what is deliberately persisted
(memory stores, git).

- **Evidence:** environment definitions; session lifecycle in the Console.
- **Mappings:** SOC 2 CC6.6 · ISO 27001 A.8.25, A.8.31

### 9.2 Workload segregation by workspace

Agent workloads are segregated into dedicated workspaces with their own keys,
limits, and reporting — the landing-zone pattern extends this to
workspace-per-team.

- **Evidence:** `agents-harbormaster` workspace;
  `examples/agent-landing-zone/main.tf`.
- **Mappings:** SOC 2 CC6.3 · ISO 27001 A.8.2, A.8.3

---

## Known gaps / engagement items

Stated plainly, because a catalog that hides gaps fails its first audit:

1. **Org-level IaC requires a team/enterprise organization** — on an
   individual Console org, workspace and service-account management fall back
   to the Console UI (observed 2026-12-10). Engagements should run on
   team/enterprise orgs with Admin keys or `org:admin` federation.
2. **State security is the operator's job** — Terraform state contains
   non-secret configuration in plaintext; engagements must use an encrypted,
   access-controlled backend (Tier-2 item).
3. **Workspace spend limits via API are early-access** — set in the Console UI
   until GA; the Terraform resource exists and is gated behind a variable.
4. **The platform layer is Anthropic's** — sandbox isolation, data retention,
   and model-level safety inherit from Anthropic's compliance posture and
   terms; include their documentation in vendor review.
5. **Rubrics are quality controls, not safety guarantees** — they bound
   outcomes, not every intermediate action; pair with the autonomy tiers and
   network controls above, which do bound actions.

---

*Field evidence dates: 2026-12-10 through 2026-12-21.*
