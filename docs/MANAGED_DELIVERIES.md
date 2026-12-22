# Managed task delivery

Use [Autopilot](AUTOPILOT.md) to let BOSS schedule tasks, repair eligible
failures and integrate approved results. Use a task's **Start workflow**
for one immediate delivery or **Queue workflow** to wait for prerequisites
and capacity. Both task-level actions leave integration to you.

Each job goes through planning, implementation in an isolated worktree,
a Git snapshot, checks and fresh review. Multiple Implementers can work
on independent tasks at the same time. Integration runs exclusively.
Only successful publication, postchecks and retained checkout verification
at the approved commit allow **Done**. Manual Codex attempts, checks and
reviews remain advisory.

## Explicit retries from retained work

An explicit owner-local review retry is available through
`Boss.Deliveries.Retry.start(project_id, blocked_delivery_id, new_command_uuid)`
(alongside `Retry.start_candidate/5`, `Retry.start_timeout/4` and
`Retry.start_checkpoint/4`; these explicit retained-work retry entrypoints are
currently public Manager/console APIs, while the task drawer UI offers fresh
**Start workflow** / **Queue workflow**).
It derives the saved checks, pinned roles (`implementer`, `analytic`,
`reviewer`) and spec from the latest rejected review; callers and raw SQL
inserts cannot substitute evidence, pinned roles or a base commit. This creates
a new attempt and uses the configured provider account, so it requires fresh
explicit authorization. Ordinary **Start workflow** retains its existing
fresh-start behavior.
The ordinary review retry requires a current Blocked task with a final rejected
review. For a Failed delivery with an earlier rejection and a later passing
final check, the owner can explicitly call
`Boss.Deliveries.Retry.start_candidate(project_id, failed_delivery_id, new_command_uuid, full_commit_sha)`.
The seed must descend from the earlier reviewed commit in the registered
repository. A replay must specify the same SHA. The new workflow receives
the historical findings and fresh evidence from its own seed and stages.

The retry pins the parent's final committed task event, revalidates its retained
candidate and preserves every original acceptance string. A genuine new plan and
fresh snapshot/check precede implementation, which receives the complete saved
review plus fresh transient check output. Historical raw output is not invented
or persisted. The parent's saved policy retains its cycle and stage budget;
legacy retries stop sooner on unchanged repeated findings. Old deliveries, stages and approvals are
never reopened or copied as new success. Ready/Done still require new checks,
review and exact publication/postchecks through the usual gates.

## Workflow roles

Your assigned **Implementer** (`Codex`, `Claude Code`, `Cursor Agent` or
`OpenCode`) plans, implements and fixes, and **Analytic** diagnoses questions
and failed stages. Select an independent **Reviewer** (`Codex`, `Claude Code`,
`Cursor Agent` or `OpenCode`) before Start. The pinned roles are saved for the
whole workflow, including every fix cycle and explicit retry. Install/sign in to
the selected CLIs on BOSS's PATH; there is no automatic cross-provider fallback.
See [agent roles](AGENT_DETECTION.md) and [Claude review](CLAUDE_REVIEW.md).

## Task attention

A workflow stop records a short reason and recovery action on the task and its
transition event. An open project board announces new attention states with a
link to the task. The task note and history remain available after reconnect.
For older generic reasons, the task can show a concise explanation from its
saved review or check receipt without changing the historical event.

When repository sources cannot identify a deliverable or resolve a material
choice, the planner can return a single clarification question before any
implementation. Under autonomy version 1 the Analytic first tries to resolve
the question. A valid retry retains the previous plan's scope. Code defects
go through the repair cycle and a fresh review of the exact candidate.

## Inputs and stages

Admission saves the task's immutable source revision, current task version,
normalized check argv/config hash, reviewer and command UUID in an immediate transaction.
The persisted global capacity allows 1–3 managed workflows, default two. Predicted
file overlaps wait before implementation; unknown predictions are visibly flagged.
See [workflow scheduling](WORKFLOW_QUEUE.md). Manual execution and integration
remain globally exclusive; unknown cleanup blocks new execution until autonomy
version 1 releases a managed interrupted delivery after its worker exits (or a
fresh Autopilot admit releases eligible quarantines).
Identical request retries return the original delivery, including after completion;
changed input with the same UUID conflicts. A saved Ready result survives restart.
[Explicit source adoption](TASK_REVISIONS.md) retires an unintegrated Ready
approval and resets the task to New; the old plan/review remains historical.
Active/unknown execution, a pending queued request or an unfinished integration
intent prevents adoption.
New starts also require [dependency readiness](TASK_DEPENDENCIES.md) from the task's
pinned source. Only Done satisfies prerequisites; replay precedes that check.
A fresh explicit start after an external task cancellation retires the stale
Ready approval atomically; its review is never reused for the new workflow.

**Queue workflow** saves the same explicit inputs while waiting for capacity or
Done prerequisites. The queue does not change task state until actual admission.
Unstarted requests pause after restart and need explicit Resume. See the
[workflow queue](WORKFLOW_QUEUE.md) for cancellation, source pins and recovery.

The Implementer first works read-only and returns a bounded JSON plan with
a summary, implementation steps and unique acceptance criteria. The original
task revision stays intact. The implementation receives source and saved plan in
a fresh worktree. A private-index snapshot produces an immutable candidate commit
without modifying the implementation workspace or the user's checkout.
Planning and implementation also receive the saved check configuration, so they
can prepare for the exact command before the first check.

New documentation intake and replan require a trusted executable check.
The final task keeps the check and reviewer from intake. For an ordinary
task, leaving **Optional CLI check command** blank selects `spec_only`.
That policy verifies Git integrity and asks the Reviewer to assess the
criteria. BOSS runs no external command during checks or postchecks in this mode.

An entered command runs without implicit shell expansion, with the same saved
timeout and output bounds on every candidate. It must exit 0. HEAD, the ref,
index, files and actual tree must still match the candidate. Only a
normal process exit with both EOFs, confirmed group cleanup and complete UTF-8
output can produce passing checks or feedback for a fix.

If checks create unignored files (for example `_build/` in a new Mix project),
even exit 0 fails candidate verification. **Saved stages** shows the exit code and
explains the `candidate_changed` outcome, including historical receipts. Inspect
the retained worktree's Git status and add appropriate generated-artifact ignore
rules before a fresh workflow. Never ignore source/tests to make verification pass.
Raw check output is not retained and cannot be reconstructed from its hash.

A fresh review receives original source, saved plan, complete
original-base→candidate diff, check configuration/receipt, complete bounded check
stdout/stderr and previous feedback. Its structured acceptance set must exactly
match the plan. Approval requires all criteria passed and no issues. Candidate
identity and tree are verified before and after review. This is model assessment
plus the configured checks; its coverage is limited by the actual command and
criteria, not a general proof that arbitrary code is correct.
Codex and OpenCode can inspect the candidate read-only; Cursor Agent reviews in
ask/sandbox mode; Claude assesses only supplied evidence in an empty scratch
directory without model filesystem or shell tools.
All reviewer prompts specify the exact JSON fields, UTF-8 byte limits, and the required
relationship between criteria, issues and verdict. The top-level check receipt
and output apply to the current candidate. Previous feedback remains historical.

Check text is transient and sent to the selected reviewer and Implementer fixer; it is not stored in SQLite or browser
history. Persisted receipts contain sanitized counts/hashes, typed plan/review
reports, Git identity, exit/EOF/cleanup and stage links. Do not put secrets in
commands, source or output. Complete prompt input is limited to 1 MiB; reports
to 32 KiB. Oversized/incomplete input fails instead of silently truncating.

## Automatic fixes and Stop

A complete failed check or `changes_requested` review starts a fresh implementation
worktree at the exact rejected candidate, preserving previous workspaces. Source,
plan, full feedback and check receipt/output accompany the fix. The next review
still compares against the original base, so earlier changes remain in scope.

New admissions pin [autonomy policy version 1 and catalog routing version 2](AUTONOMY.md): up to **five
implementation/check/review cycles**, with a persisted read-only diagnosis before
repair. Codex routing alternates preferred implementation models. Planning
questions and review clarifications first go to the resolver. BOSS requests
a second opinion on a reported external prerequisite before owner attention.
Acceptance criteria remain fixed during the delivery. Invalid planning or
review reports with confirmed cleanup can also enter resolution.
Historical version 0 retains **three cycles** and its original immediate refusal
behavior. Exhausted budgets still retain an honest unfinished result. Changed
snapshots, truncated/non-UTF8 output, unknown cleanup and Stop do not authorize
automatic continuation.
Plan and each agent invocation have a 20-minute bound; checks retain their saved
command limits. No paid/provider smoke run is repeated automatically by development
verification.

Stop addresses the project-scoped live worker directly, bypassing Manager and Repo
mailboxes. Closing the drawer/browser does not own the run. Lost worker, Repo or
receipt interrupts/quarantines the delivery; restart never reuses saved PIDs,
respawns stages or retries publication. Unknown cleanup blocks further execution.
There is no owner force-unblock that invents stage success. Autonomy version 1 may
release managed unknown-cleanup quarantine after worker exit without replaying.

## Explicit integration and Done

After a per-task Start or Queue, Ready waits for **Integrate approved result**.
Autopilot already has permission to integrate. An unchanged target fast-forwards
to the **exact reviewed commit**. If the target advanced from the original base,
BOSS pins its current SHA and constructs a separate merge candidate with two
parents: that target and the originally approved candidate. It retains the
original approval, runs the saved checks on the merge, then requests a fresh
review from the saved reviewer (`Codex`, `Claude Code`, `Cursor Agent` or
`OpenCode`). The drawer shows both approvals and their distinct commit
identities.

When the target advanced, choosing Integrate invokes the saved reviewer again
and may consume provider quota or incur charges.

The fresh review receives the original source/plan, complete original-base and
current-target diffs, original approval and new complete check output/receipt.
Exact candidate/ref/parents/tree and target are verified around validation.
A clean Git merge alone is not approval. Legacy autonomy version 0 stops on
conflicts, rewritten target history, failed checks, review rejection or another
target change without retry. Autonomy version 1 repairs a merge conflict from
the current target, diagnoses and repairs a rejected merge review, retargets
up to twice if the target advances cleanly during merge review, merges onto a
rewritten tip that no longer descends from the saved base by pinning that base
as merge-tree's merge-base (or conflict-repairs when that merge conflicts), and
repairs once on top of a published commit if the first postcheck fails —
publishing only a newly checked and reviewed descendant while stopping on a
third known-clean target drift or a second failed postcheck (see
[autonomous delivery](AUTONOMY.md)). Legacy autonomy version 0 still rejects
rewritten history before merge effects.
Retained history remains available for inspection, and a request for
specification clarification becomes Needs input.

The target branch must be free of user worktrees before validation starts. Switch
your checkout to another branch before integrating; BOSS will not switch it for
you. Merge construction does not change the user index or files; executable Git
merge drivers are rejected before effects.

Publication intent saves the expected target SHA and approved candidate before
effects. An ordinary BOSS-owned worktree reserves the target branch. After
revalidating the task version, review lineage, candidate and checkout ownership,
Git compare-and-swap updates only the expected old target. BOSS populates its own
reserved checkout and reruns the saved checks against that published SHA.

After passing postchecks, BOSS detaches only its own publication checkout at the
same SHA, retaining all files and freeing the target for the next task. Final
identity verification plus persisted publication/postcheck receipts allow Done.
Only Done satisfies dependencies and allows an explicitly queued dependent to start.

Checked-out targets, drift, dirty/mismatched candidates or failed checks cannot
become Done. If failure or Stop occurs after publication, the target may already
contain the candidate: BOSS retains the checkout and reports attention, without
rolling back the branch. A lost publication receipt is an unknown outcome, not
proof that the target was untouched. Inspect retained work before starting a new
workflow. Integration requests replay with the same UUID; failed integrations do
not automatically retry or reuse an old approval for a new target.

Existing symbolic or symlink target refs are rejected. Git's OID CAS does not
atomically exclude a deliberately concurrent out-of-band symbolic-ref replacement
between verification and update; do not manipulate refs concurrently with BOSS.
Detached descendants remain outside the native process-group guarantee.

## Persistence and verification

Delivery identity/configuration/intents and completed stage receipts are immutable;
terminal delivery history cannot be changed or deleted. Rows begin before effects.
Ready/Done have database guards as well as context checks. The task change and its
versioned event are part of the same Repo-pinned transaction as delivery progress;
caller-provided verdicts/SHAs cannot directly command a terminal task state.

Tests use finite fake CLIs, real Git, native macOS transport and exclusively created
SQLite databases with real pools (`910 passed, 1 Linux-only skipped` on `0.1.0-rc.2`).
They cover rejection/fixes, full feedback, budget, Stop, restart/replay, source
preservation, target reservation, exact publication, merge/postcheck repair,
unknown-cleanup release, multi-agent role retries, configured capacity,
overlapping scopes and unknown receipt/Repo loss. Bounded opt-in real Codex
workflows (`rc.1` packaged smoke in `100.875s`; `rc.2` `2026-11-15` Autopilot
measurement in `~106s`) passed through verified Done. The later
[Minute Clock trial](../.worklog/2026-11-27.md#minute-clock-rerun-with-project-test-results)
covered three cards from a single brief. Broader multi-task and non-Codex
live provider acceptance, notarized clean-machine download and Linux
execution remain open. See [release evidence](RELEASE.md) and `.worklog/` for
exact scope/results.
