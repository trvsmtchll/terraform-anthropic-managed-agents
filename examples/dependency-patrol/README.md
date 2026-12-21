# Dependency patrol (flagship)

A **fleet** of scheduled coding agents — one deployment per repository from a
single map variable — that audit dependencies for known CVEs, apply the smallest
safe upgrades, run the tests, and open a pull request. Each run is
**outcome-driven**: a grader scores the session against a rubric and sends the
agent back until it passes (up to 5 iterations).

## What a weekly run decides

This is the observed decision flow — every branch below has executed in the
live patrol (evidence table underneath).

```mermaid
flowchart TB
    FIRE(["Weekly cron fires"]) --> AUDIT["Audit main<br/>(npm audit / pip-audit)"]
    AUDIT --> VULN{"Vulnerabilities<br/>found?"}
    VULN -->|"none"| CLEAN["Final report: nothing to patch"]
    VULN -->|"yes"| DERIVE["Independently derive the fix:<br/>smallest clean patch/minor bumps,<br/>build + test in sandbox"]
    DERIVE --> MAJOR{"Fix requires a<br/>major bump?"}
    MAJOR -->|"yes"| FLAG["Flag for human approval<br/>(do not apply)"]
    MAJOR -->|"no"| EXIST{"Does a patrol PR<br/>already exist?"}
    EXIST -->|"no"| OPEN["Open ONE PR:<br/>per-CVE table, severity,<br/>version delta, test results"]
    EXIST -->|"yes"| CMP{"Is the open PR still<br/>the complete, correct fix?"}
    CMP -->|"yes"| VERIFY["Re-verify the PR branch:<br/>clean install, audit = 0,<br/>tests pass, merges clean vs. main"]
    CMP -->|"my own pick was worse"| SELF["Delete own branch,<br/>endorse the PR instead"]
    SELF --> VERIFY
    VERIFY --> COMMENT["Comment the evidence on the PR<br/>(no duplicate PR)"]
    CLEAN --> GRADE
    FLAG --> GRADE
    OPEN --> GRADE
    COMMENT --> GRADE
    GRADE["Independent grader scores the run<br/>against the rubric (max 5 iterations)"]
```

### Every branch above is field-tested

| Branch | Observed | Where to look |
| --- | --- | --- |
| Open ONE PR with per-CVE table | 2026-12-11, both patrolled repos | [dockside-api PR #1](https://github.com/harbormaster-demo/dockside-api/pull/1) |
| Major bump → flag for human | every python run (pytest CVE-2025-71176 needs a 9.x major) | PR comments, cargo-manifest |
| PR exists → verify, comment, no duplicate | 2026-12-14 and 2026-12-21, both repos | re-verification comments on PR #1 |
| Own pick was worse → delete own branch | 2026-12-14: agent's lodash 4.18.0 was npm-flagged "Bad release"; the PR's 4.18.1 was correct | PR #1 comment thread |
| Merge-clean check after `main` moved | 2026-12-21: `git merge-tree` run; stale-merge-base diff artifact diagnosed in writing | PR #1, 2026-12-21 comment |
| Blocked egress → adapt | 2026-12-14: OSV.dev API not on the environment allowlist; agent fell back to github.com advisory pages | session transcript |

Steady state — repo already patched, open PR still the complete fix — has
settled at **~$0.70 per repo per week** (three consecutive weeks: $0.70,
$0.71, $0.69; 1m46s–4m24s), under a $25 hard per-session cap.

## How this relates to Dependabot

Complementary, not a replacement — Dependabot's alerts can even be an input
the agent consumes. The difference is where each pipeline stops and what
still lands on a human's desk:

```mermaid
flowchart LR
    subgraph lane2["This patrol"]
        direction LR
        B1["Advisory<br/>published"] --> B2["Weekly audit<br/>of main"] --> B3["Agent selects versions,<br/>writes the rationale"] --> B4["Builds + tests + smoke-tests<br/>in a sandbox"] --> B5["ONE PR, per-CVE table,<br/>re-verified weekly<br/>with evidence"] --> H2{{"Human: review<br/>one PR, merge"}}
    end
    subgraph lane1["Dependabot alone"]
        direction LR
        A1["Advisory<br/>published"] --> A2["Alert raised"] --> A3["Version-bump PR<br/>(per dependency,<br/>or grouped)"] --> A4["CI runs"] --> H1{{"Human: triage alerts,<br/>judge version picks,<br/>assess compatibility,<br/>merge N PRs"}}
    end
```

Both lanes end at a human — nothing here merges itself (the agent's PAT can
open PRs, and the grader cannot approve side effects; see
[CONTROL_CATALOG §6.3](../../CONTROL_CATALOG.md)). What changes is the shape
of the human's work: Dependabot hands you alerts and version-bump PRs to
evaluate; the patrol hands you one argued, tested, continuously re-verified
PR per repo. The "Bad release" catch in the table above is the concrete
version of that difference — version *selection with reasoning* is exactly
the step Dependabot leaves to the human.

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

Need a safe target with real (old) vulnerabilities and a passing test suite?
Fork [`harbormaster-demo/dockside-api`](https://github.com/harbormaster-demo/dockside-api),
scope your PAT to the fork, and point the patrol at it.

## The money line for the demo

> "Adding a repository to the patrol is one line of HCL. The agent's autonomy,
> spend ceiling, credentials, and definition of done are all code-reviewed,
> versioned, and auditable — that's what it takes to run agents in production."
