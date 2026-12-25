# Autonomous delivery

The owner-directed priority from 2026-11-02 is to complete work from the initial
specification with as little intervention and delay as possible. A question or
failed attempt should first produce a diagnosis by another model and a fresh
implementation attempt. The desired outcome is a verified integrated change.

## Model policy

New workflow admissions retain autonomy version 1 (five implementation cycles,
forty-eight stages) and pin routing version 2 together with the assigned
`Implementer`, `Analytic` and `Reviewer` runners (`Codex`, `Claude Code`,
`Cursor Agent` or `OpenCode`; see [agent discovery and roles](AGENT_DETECTION.md)).
Earlier saved deliveries, queued requests, intakes and Autopilot batches keep
their original policy and pinned roles. Explicit review, candidate, timeout and
checkpoint retries preserve their parent's routing, catalog and pinned role
runners; a fresh Start uses the current role assignments and routing policy.
Replay never expands an old authorization. See the [software factory guide](README.md)
for setup and [Autopilot](AUTOPILOT.md#code-repair-and-spec-rework) for the
difference between repairing code and refining a task specification.

When any pinned role on a workflow uses Codex, BOSS runs the fixed metadata command
`codex --config 'model_provider="openai"' debug models` outside the project before
the first agent stage, with a 12-second execution bound, bounded cleanup and a
1 MiB output limit. It validates visible supported models and reasoning levels,
then persists a reduced immutable catalog. Stage routing follows the exact role
assigned to that stage (`Implementer` owns `:plan` and `:implement`, `Analytic`
owns `:resolve` and documentation `:intake`, and `Reviewer` owns `:review` and
`:merge_review`), so a non-Codex `Implementer` paired with a Codex `Analytic`
still pins and validates the Codex resolver profile on `:resolve`. Workflows
whose pinned `Implementer`, `Analytic` and `Reviewer` are all non-Codex (`Claude
Code`, `Cursor Agent`, `OpenCode`) skip Codex catalog discovery (`model_catalog`
stays `{}`) and use the configured role settings. The project's **Roles & models**
choices take precedence over global assignments. Cursor Agent defaults to
`--model auto` and falls back once to `auto` on `model_unavailable`.
A catalog entry alone cannot establish
account entitlement or a successful inference.

| Work | Codex routing version 2 |
| --- | --- |
| Task planning | Saved primary, with Sol and high reasoning preferred for automatic selection |
| Codex review and merge review | Prefer the saved primary. With peer review enabled, select a different available model when the candidate was implemented by Codex. |
| First implementation, explicitly small plan | Explicitly assigned strong model under implementer policy 1. Automatic selection prefers an available Luna at medium effort, then the primary. |
| First implementation, ordinary plan | Primary coding model |
| Diagnosis / second opinion | Prefer Astra or Terra and xhigh for diagnosis. A second opinion must use a different eligible strong model from the first opinion. |
| Subsequent implementations | Alternate the saved resolver and primary strong model |

New routing-version-2 admissions also pin `peer_review_version: 1`. When Codex implements and reviews a candidate, both ordinary review and review after a merge exclude the model that implemented that cycle. The remaining eligible model comes from the saved catalog. If none qualifies, the delivery stops for model availability. A replacement implementation gets its own fresh review. Each stage records the selected profile before invoking the CLI.

The policy follows a documentation intake into its batch, queued requests and deliveries. A second Auto-loop pass or explicit retry inherits its originating policy. Historical admissions use peer review version 0 and retain their original reviewer selection.

New authorizations also pin `implementer_policy_version: 1`. Each delivery
uses its saved Codex Implementer binding to select its primary model for
task planning and the first implementation. Choose a supported strong model
(Sol, Astra or Terra from the list below) and an advertised medium, high or
xhigh effort, or leave effort automatic. If that exact selection is missing
from discovery, the delivery stops before inference. A binding without a
model retains automatic routing. A missing model in the pool is different
from a typed provider rejection during execution, which can still trigger
the saved fallback policy. Version 0 keeps the original catalog defaults.

For Claude Code, Cursor Agent and OpenCode, separate sessions can still use the
same underlying model. Choose distinct bindings when model separation matters.
The [author exclusion](../lib/boss/deliveries/peer_review.ex) applies specifically
to Codex implementing and reviewing the same cycle.

Supported Codex identities are `gpt-6.1-sol`, `gpt-6-astra`, `gpt-6-luna`,
`gpt-5.6-sol`, `gpt-5.6-terra` and `gpt-5.6-luna`. Requested 6-series roles are
preferred where advertised; an installed CLI advertising only the supported
5.6-series uses those exact IDs. Hidden models, unknown aliases and CLI defaults
are not substitutes. At least two distinct supported strong models are required.
BOSS saves the selected Codex model and effort before execution.

The planner may classify a task as small only when its change is narrow and
straightforward. Model choice does not change filesystem permissions, the selected
account, check configuration or original specification. An explicitly selected
Claude reviewer stays Claude. Every call uses a fresh session; diagnosis is guidance,
not approval. A replacement executor must reproduce the failure, make a focused
experiment, implement its result and run the saved checks.

Routing version 2 excludes a model only after a typed `model_unavailable` error,
natural process exit, both stream EOFs and known group cleanup. A generic nonzero
exit does not establish model unavailability. Auth, quota/rate, request-schema and
transport/protocol failures receive fixed sanitized diagnoses and stop another
model call. An unfavorable review or failed project check does not exclude a model.
Raw CLI messages and metadata are never persisted.

Historical autonomy1/routing1 retains its fixed Sol 6 / Astra 6 / Luna 6 profiles
and original nonzero-exit exclusion rule. Earlier autonomy0/routing1 keeps its
original CLI defaults and budget. Existing evidence is not rewritten.

## Resolve before asking

A resolver receives the original specification, saved plan, exact candidate,
structured findings and complete available check output. It inspects read-only,
identifies the cause, chooses ordinary engineering defaults and returns bounded
steps and assumptions. Its persisted report explains the decision; raw transcripts
and check output remain transient.

An initial planner question is followed by resolution and a fresh plan. Once
acceptance criteria exist, a replan must preserve their exact strings. A failed
check or rejected review retains its candidate and complete transient feedback;
the next implementation starts in a fresh worktree and is checked and reviewed
again. Version 1 can continue after repeated failures within budget. Codex
routing alternates preferred models. Other Implementers can reuse their binding.

A confirmed implementation-process failure retains its workspace, including
partial edits. Diagnosis uses a new read-only workspace at that attempt's saved
base commit; the replacement implementation uses another fresh workspace at the
same base. Partial failed output never becomes an accepted candidate implicitly. Routing version 2
also recognizes a typed semantic error with natural exit zero; exit zero alone is
not successful delivery.

Version 1 allows at most five implementation cycles and forty-eight persisted stages.
A recoverable diagnosis can receive a second opinion. Independent eligible
tasks can still proceed when a task exhausts its budget with known cleanup.
Legacy version 0 keeps its original three-cycle/twenty-stage behavior.

The resolver cannot change acceptance criteria, fabricate credentials, invent
infrastructure evidence or mark a task Done. Owner Stop, uncertain process cleanup,
unresolved storage effects and candidate tampering retain their existing handling.
After both opinions, a genuinely unavailable external action is reported precisely.
The workflow remains unfinished when intervention is required.

This recovery loop covers managed delivery planning, implementation, checks and
review. New documentation intakes separately pin planning version 1 with up to
three read-only attempts under one 20-minute deadline. BOSS saves the source
commit, selected model or runner and validation receipts. After a recoverable
failure Codex chooses a different eligible strong model. The nested planner
policy (version 1) binds new documentation planning attempts to the original
runner. Non-Codex attempts reuse its configured model and effort, including
explicit CLI defaults. Older requests without that pin retain their original
retry selection rules.
The original documents and fixed failure diagnosis guide the replacement plan.
The latest valid plan hash binds task creation; historical planning version 0 and
failed requests are unchanged. Stop, unknown cleanup, drift and shared provider
failures halt this bounded loop. See [Autopilot](AUTOPILOT.md).

If a task needed an ordinary review repair, later integration follows the saved approval for the repaired candidate. After target drift, the new merge uses the original review named by the interrupted merge review. A failed postcheck follows the publication back to its approving review and plan. Earlier rejected reviews remain available in history.

A merge conflict on an autonomy version 1 delivery keeps the original approval.
The Implementer repairs from the current target in a fresh worktree. If the
merge reviewer requests changes, the Analytic diagnoses them and the
Implementer repairs the merge. The new candidate must pass fresh checks
and a new review before publication. Publication
still uses compare-and-swap from the recorded target, and only the new commit
can move the branch. If the target moves during review (at most twice) and still
descends from the saved base, integration merges again against that new tip.
If the target history was rewritten so it no longer descends from the saved
base, autonomy version 1 still merges onto that tip by pinning the saved base as
merge-tree's merge-base (or enters the existing conflict-repair loop when that
merge conflicts); only the new approved descendant can move the branch. A third
known-clean drift and an exhausted cycle budget still stop. Autonomy version 1 may
release managed unknown-cleanup quarantine after the owned worker exits so Autopilot
can continue other tasks; the interrupted evidence stays blocked and is never
replayed.
Legacy autonomy version 0 still rejects rewritten history before merge effects. A failed
postcheck keeps the published commit and repairs on top of it; only the new
approved descendant can move the branch. A postcheck that fails again stops.
A published commit is not rolled back. Real-provider acceptance remains separate.

## Continue retained work after an implementation timeout

`Boss.Deliveries.Retry.start_timeout/4` admits an explicit new request from a
terminal managed implementation timeout. It pins `execution_recovery_version: 1`,
the source implementation and terminal task event, original specification and
acceptance criteria, original Git base, check configuration, pinned `implementer`,
`analytic` and `reviewer` roles (enforced in both Elixir and SQLite triggers),
and model catalog (`{}` when Codex is unused; `model_profile: nil` is accepted on
non-Codex parent `:implement` steps). Historical and ordinary requests retain
version 0. Replaying the same command returns the saved request; it never reopens
the failed delivery.

The first stage validates and adopts the exact retained plan. Its typed
`retained_plan` outcome is source provenance, with no invented model, process exit,
EOF or approval. A saved snapshot intent precedes capture of the retained files
through a private Git index. A fresh check worktree runs the original command.
Complete check evidence and the captured commit go to the Analytic for
resolution before a fresh implementation workspace is created at that commit.
For a timed-out Codex implementation, the first replacement excludes the
original model. Timeout does not establish that a model is unavailable.

Within this policy, another confirmed implementation timeout can preserve progress
through the same snapshot/check/resolution path. Five implementation cycles and
48 stages remain the limit. Stop, unknown cleanup, missing stream closure and
unverified source identity do not qualify. A check timeout is not a passing check
or a complete failed-check report. Source files, locked dependencies, full original
acceptance and original-base review remain required; no generated path or adapter
is excluded to manufacture a pass.

A retained plan or partial snapshot does not authorize Ready or Done. Independent
review, exact-commit publication, postchecks and retained checkout verification
still apply. A direct timeout retry requires explicit integration when Ready;
it does not restart the old Autopilot batch or authorize subsequent tasks.

## Checkpoint recovery and dependency access

`Boss.Deliveries.Retry.start_checkpoint/4` creates a fresh, explicit recovery
request from an eligible terminal retained implementation/checkpoint. It saves
`checkpoint_recovery_version: 1`, the immutable source check when present, and
`implementation_network_version: 1`. Historical requests remain unchanged. The
same command UUID replays the saved child without another execution.

The source candidate is revalidated, captured into a fresh worktree, and checked
again before the Analytic diagnoses it. A check timeout is eligible only with
actual termination, both stream closures, known process-group cleanup and a fresh
unchanged-candidate verification. Its receipt stays a timeout with incomplete
output. Diagnosis receives no fabricated output or hash. This new policy also
permits diagnosis of such later check timeouts within its existing cycle/stage
budget. Changed candidates, Stop, unknown cleanup and output-limit failures remain
closed. A diagnostic timeout never satisfies review, publication or Done gates.

Only implementation receives the saved network policy: workspace-write remains in
force, public traffic uses a fixed package-host allowlist, and local binding is
enabled for local development services. The local option permits broader local
and private network access; it is not a PostgreSQL-port-specific exception. No host
settings are modified. Read-only planning, resolution and review retain their
existing network policy. The model receives the implementation policy as context,
but this capability is not evidence that dependency installation or tests passed.

Resolution reports retain the 32,768-byte total and decoded UTF-8 field limits.
The schema and prompt now state both budgets; invalid output is never truncated.
A rejected report records only a fixed validation code and byte count in its
summary, which the next resolver receives without raw private output.

## Acceptance

The acceptance target is an initial question or rejected implementation proceeding
through model escalation to passing checks, independent review, publication and
postchecks without an intervening owner action. Verification must use finite local
CLIs first and keep real-provider acceptance separate.

Track accepted results without intervention, total owner time including setup,
elapsed delivery time, model cost per accepted result and defects found afterwards.
Do not improve these numbers by weakening tests or renaming unfinished work Done.

Implementation and verification results are recorded in `tasks/todo.md` and the
dated worklogs. Finite native CLI acceptance covers planning questions,
rejected changes, unavailable model exits, partial implementations, merge/postcheck
repairs, unknown-cleanup release, multi-agent role retries, Stop and Repo loss.
On `2026-11-15`, the complete macOS `0.1.0-rc.2` application regression passed
**910 tests with 1 Linux-only skip** (seed `1511`), and an explicitly authorized
live paid Codex `0.166.0` Autopilot measurement on a fresh repository and data
root completed `plan → implement → snapshot → check → review → publish →
post_check → Done` in **~106s** with zero mid-run owner intervention (while a
prior Claude Code `2.1.142` attempt verified typed `provider_rate_limit` fast-stop
in ~3s on `$0` credit balance; see [`.worklog/2026-11-15.md`](../.worklog/2026-11-15.md)).
The [November 27 live Codex rerun](../.worklog/2026-11-27.md#minute-clock-rerun-with-project-test-results)
completed two dependent tasks and whole-brief acceptance from one committed
document. Broader workload and non-Codex live measurements remain opt-in.

Project commands run without the four launcher-owned defaults `MIX_ENV`, `PORT`,
`PHX_SERVER` and `BOSS_DATA_DIR`. Explicit per-child environment overrides still
win; PATH and the project's CLI/toolchain remain unchanged. This prevents a local
BOSS launch from making `mix test` select development mode or bind BOSS's port.
It does not select test mode for arbitrary commands or rewrite earlier receipts.

### Explicit continuation after a provider rate limit

A shared provider failure stops the current workflow before another model call.
A fresh checkpoint command can recover the latest implementation if its receipt
classifies a natural nonzero exit as a rate limit and proves both EOFs and empty
process group cleanup. The new request pins `provider_recovery_version: 1`,
the terminal task event, original model catalog and saved workspace. Existing
requests retain their original policy.

The worker saves capture intent, snapshots the retained workspace and executes
the original check. The Analytic diagnoses the fresh result. The next
implementation starts from that commit. Fresh review, exact publication and
post-publication checks still govern Done. A repeated provider failure stops
dispatch.

Resolver and implementation prompts keep earlier advice subordinate to the saved
requirements. Package advisories need evidence about the affected configuration
and reachable code, plus any verified mitigation and residual risk. Required
security checks remain binding. Models can reuse relevant same-task commits
after checking their provenance and diff and running fresh verification.
