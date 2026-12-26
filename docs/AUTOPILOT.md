# Autopilot

Use the [software factory guide](README.md) to choose between a product brief
and one spec per task. **Create project** initializes and registers a new
repository. **Add project** registers an existing one. **Start
Autopilot** authorizes the batch to run jobs and integrate their results
automatically. Open **Controls** if the panel is collapsed.

## Start from project documentation

For a new repository use **New project** to commit your brief. For an existing
repository use **Plan tasks from documentation**. BOSS suggests
this mode for a repository with a `docs/` folder. Choose another committed
documentation directory with the folder picker if needed. Leaving the target
blank creates a local BOSS publication branch at the current commit. The project
page opens the Autopilot panel with that target. Confirm the project's Reviewer,
enter a trusted executable check and press **Start Autopilot**. The command
runs on task candidates, whole-brief acceptance and after publication. A blank
command prevents planning. Start saves the [loop choice](#code-repair-and-spec-rework)
and whether to run independent jobs in parallel before planning begins.

The target commit must contain [at least one Markdown file](../README.md#start-with-one-markdown-file)
under the selected folder. Intake reads up to 64 regular UTF-8 `.md` files,
64 KiB per file and 256 KiB in total. Include only material you want the final
reviewer to assess. Uncommitted edits in your working directory are invisible
to this planner.

A read-only planner using your assigned **Analytic** agent (`Codex`, `Claude
Code`, `Cursor Agent` or `OpenCode`) compares committed Markdown with the code
at the saved Git base and returns up to 32 outstanding tasks. Planning version 1
allows at most three attempts under one 20-minute deadline. New Starts and
replans save the Analytic runner at authorization. Codex can retry with a
different eligible model from the saved catalog. Claude, Cursor and OpenCode
keep the selected runner, model and effort settings on a retry. A CLI default
still means that CLI chooses the model. Cursor retains its existing fallback
to `auto` if the selected model is unavailable. Later role edits apply to future
planning requests. Historical requests without a planner pin keep their old
routing rules, which allowed another assigned non-Codex Analytic on retry.
BOSS records the source commit and Codex model or other runner ID before each attempt.
The panel shows the attempts. Receipts retain validation codes, error classes
and response size without raw model output. BOSS validates the source paths
and dependency graph, then saves the generated task specifications and batch
in one transaction. The same Start dispatches the first eligible task. An empty
plan still creates a final task to verify or repair the application against the whole brief. Original Markdown stays
on disk and generated specifications are stored with their source paths and SHA.

The whole response is limited to 32 KiB of UTF-8 JSON, with at most 4,000 bytes per
task specification. The prompt and schema describe the task, field and list limits.
Recovery receives the original documents, trusted checks and a fixed diagnosis; it
cannot truncate a rejected response into acceptance. Only the latest successful
attempt's validated plan hash can authorize task and batch creation.

Stop, uncertain cleanup, source/target drift, authentication, quota and provider
protocol errors halt planning. Two distinct Codex models failing during generic startup
also stop further calls. Historical planning version 0 keeps its single attempt;
failed historical requests remain immutable. Replaying a Start returns its saved
request and does not launch another model. A fresh Start is a new request.

Use **Stop planning** to withdraw an active intake. A changed target, invalid
plan or stopped planner prevents the handoff. After a coordinator restart,
interrupted planning retains unknown cleanup and requires inspection.

### Change a brief after delivery

While cards remain unfinished, a fresh task-based Start uses the eligible
cards already on the board. If the selection includes the final acceptance
task, BOSS restores the original check and reviewer. Queue and direct Start
enforce the same saved values.

Once **Verify the complete project brief** has a verified publication and
every non-reference task is Done, commit the changed Markdown on the registered
target. Keep the previous publication in its history and switch off the target
in every worktree. Choose **Replan changed documentation** with a trusted
executable check. BOSS compares the new documents with the code and creates
a separate plan and final task. Unchanged documents do not trigger inference.
The previous tasks and their evidence remain intact.

### Correct a project imported in the wrong mode

If a documentation bundle was registered as task specifications, instruction files
such as `SKILL.md` or `AGENTS.md` may have become cards. Use **Plan from documentation**
on the idle project to preserve those cards as reference history and enable the
documentation planner. This action does not call a model or start work. Root,
documentation directory and publication target stay unchanged.

Conversion saves an immutable receipt and the exact imported task/revision/version
membership in one transaction. Old task states, events, source revisions and run
receipts remain unchanged and readable. Reference cards leave the execution board
and cannot receive new workflow, manual, check, review, source-adoption or integration
commands; an identical historical command UUID still replays its saved receipt.
Active work, unknown cleanup or retained publication intent prevents conversion.

Then use **Start Autopilot** with a trusted check command. This separate Start pins
the committed Git source, derives executable tasks and dispatches the first one.
Generated IDs, dependencies and synthetic paths are namespaced by the intake UUID
so a planner's `bootstrap` cannot overwrite an old imported `bootstrap` task.
Invalid planning leaves the reference history intact and creates no partial tasks
or batch. The existing check, independent review and exact-commit publication gates
still determine Done.

## Start from existing task specifications

On a project page, open **Autopilot**. The panel shows the project's bound
Reviewer. Configure it in **Roles & models**. Supply an executable command
under **CLI check** to run tests. Leaving it blank selects `spec_only`, which
checks the candidate's Git identity and relies on the Reviewer for acceptance.
The check and postcheck stages run no external command in that mode. Tests
the Implementer may run during development are separate from these stages.

**Start Autopilot** authorizes a fresh snapshot of up to 256 eligible present
tasks in New, Failed, Blocked or Needs input. Previously failed tasks receive new workflow UUIDs;
old receipts remain immutable and Done tasks are excluded. Tasks with active work,
unknown cleanup or unfinished integration are ineligible. The list must still
match when saved; larger or changed selections are refused, never truncated.
Historical routing-version-1 batches retain their original New-only snapshot.

The saved batch pins each task's revision/version, check configuration, reviewer,
workflow UUID and integration UUID before effects. A retry of an uncertain Start
uses the same inputs and UUID. It returns the saved batch even if tasks or sources
have changed since admission. For a Backlog Start, those inputs include the
choice of a second pass and whether parallel work was enabled. The dashboard
keeps the submitted settings through a retry, even after a role edit. Reusing
the UUID with either setting changed returns an idempotency conflict. A
historical batch without a loop record is sequential and single pass.

## How jobs are scheduled

Only Done satisfies a prerequisite. With one Implementer, BOSS works on one
task at a time. With parallel work enabled, independent tasks can run up to
the smaller of the enabled Implementer pool and global **Capacity** (1–3 workers,
default 2). [Overlapping predicted file scopes](WORKFLOW_QUEUE.md#parallel-work-and-integration)
can delay implementation. Once a candidate is ready, Autopilot waits for
active peers to settle and integrates one result at a time. The Manager waits
for the previous worker to exit before starting integration with the same
delivery ID. If one task advanced the branch while its peer was coding,
BOSS checks and reviews the combined commit before publishing it.

The pool counts distinct agent, model and effort choices. Editing one choice
to match another already enabled in a project keeps the existing destination
slot. An admitted delivery retains its original binding. Check **Saved stages**
for the model used on each attempt, including any fallback after a provider
rejection. See [model selection](AUTONOMY.md#model-policy).

A Failed, Blocked or Needs input task with verified cleanup and no
integration intent keeps its saved reason while independent tasks continue.
A shared model/CLI failure stops the batch before another task is admitted;
unstarted tasks retain their states. This includes typed catalog/provider failures
and exhausted legacy strong-model routes. Repeated clean startup failures across
two distinct strong models before any successful plan are also shared evidence;
invalid reports and rejected code are not classified as provider failures.
When no runnable tasks remain, the batch reports outstanding work. Cancellation,
a third known-clean target drift and failed integration can still stop the batch.
Autonomy version 1 releases managed unknown-cleanup quarantine after the owned
worker exits so later members can continue; the interrupted task stays blocked.

The target branch must be free of user checkouts. An early read-only preflight
refuses a checked-out or unavailable target before any model call. Publication
checks that condition again. BOSS does not switch your checkout automatically.
An advanced target requires a fresh candidate, checks and review. Only exact
publication, passing postchecks and a verified retained checkout satisfy the
[delivery gates](MANAGED_DELIVERIES.md#explicit-integration-and-done).

## Code repair and spec rework

**Within a task**, both loop choices allow repairs. A recoverable check failure
or rejected review goes to the Analytic for diagnosis. A fresh implementation
starts from the rejected candidate, keeps the original criteria and must pass
checks and review again. [Autonomy version 1](AUTONOMY.md) allows up to five
implementation cycles and 48 saved stages per delivery. Historical requests
retain their original budgets.

**Between passes**, **Single pass** stops with any remaining blockers.
**Auto-loop (up to 2 passes)** permits one additional batch once runnable
work settles. BOSS can refine a Blocked or Needs input task with confirmed
cleanup, current source and no integration intent or recorded failure code.
It appends review findings, evidence and issues, a planning question or
diagnostic guidance to a new task revision. It records the change in task
history, adopts that revision and returns the card to Backlog. This uses
saved feedback and leaves the owner's Markdown and frontmatter intact.

The next pass may include only the refined cards and waiting tasks from
the original selection. It reuses the reviewer, check arguments and configuration
hash. A changed selection requires a fresh Start. A changed source or a
refinement exceeding 24,000 bytes prevents automatic adoption. A confirmed
external action stays in Needs input. Failed and Done cards do not get
automatic spec revisions. The final whole-brief task can repair code within
its delivery, but its original requirements stay fixed across passes.

## Watch and control

The Autopilot panel shows **Plan**, **Diagnose**, **Write**, **Check**,
**Review** and **Integrate**. Hover over a task square to follow its current
status, or open its link to inspect the plan, reviewer findings and saved
stages. A task needing attention can show a diagnostic from its latest failed
or interrupted stage. The readout drops that message when work resumes. Open
**Previous batch** to inspect a completed run.

The diagram respects reduced motion preferences. The counts and task links
also work without WebGL. Active and paused batches reopen their controls after
a browser reload. Closing the browser leaves the workers running.

If the Start reply cannot be confirmed, BOSS keeps the original request and its
inputs. A current read of that exact saved batch confirms admission and restores
the controls for its saved status without launching another workflow. Unrelated or stale reads keep the
request uncertain; retry uses its saved inputs and UUID.

- **Pause Autopilot** lets the admitted workflow finish through review approval;
  it prevents the next task or integration from starting. An integration already
  admitted may finish. Pause does not suspend a CLI in the middle of its work.
- **Resume Autopilot** continues the saved authorization, with version checks.
- **Stop Autopilot** signals its live worker directly and cancels remaining
  requests. Retained files, prior results and already published commits remain.
  A stale Stop still withdraws this batch; it cannot stop a different batch.
- After a server restart, unstarted work pauses and needs explicit Resume.
  Interrupted workers are quarantined, never respawned from saved PIDs or status.
  Connected pages receive the persisted pause even when only the coordinator restarts.

Running Autopilot reserves global dispatch for its batch. The ordinary
workflow capacity setting stays unchanged. Existing manual Start/Queue requests
do not gain automatic integration. Paused requests still reserve their tasks;
unknown process cleanup remains a global admission barrier.
Waiting or restarting does not clear it; see [recovery behavior](RECOVERY.md).

Checks use the installed tools from the PATH that launched BOSS; the bundled
runtime runs BOSS itself. The project still needs its own compatible toolchain.
A corrected runner does not retry an old blocked batch: inspect its task details
and explicitly start a fresh workflow. Previous failed receipts stay unchanged.

Your assigned **Implementer** (`Codex`, `Claude Code`, `Cursor Agent` or
`OpenCode`) plans, implements and fixes, **Analytic** diagnoses questions and
failures, and the selected **Reviewer** (`Codex`, `Claude Code`, `Cursor Agent`
or `OpenCode`) receives the saved evidence. These calls use configured local
accounts and may incur charges. Development acceptance uses finite fake CLIs; it
does not establish real-provider quality or Linux support. No raw CLI transcript
or check output is retained; fixed diagnostics and sanitized receipts explain
failures.

## Recover a checked-out target

When the panel reports “The integration target branch is checked out”, inspect
`git worktree list --porcelain` in the registered repository. Find every checkout
whose branch matches the project's saved integration target, often `main`.
For a clean checkout, explicitly switch it to a new observer branch at the same
commit; for example, with a new unused branch name:

```sh
rtk proxy git -C /path/to/checkout status --short
rtk proxy git -c core.hooksPath=/dev/null -C /path/to/checkout switch --no-track -c codex/boss-observe
rtk proxy git -C /path/to/checkout worktree list --porcelain
```

Inspect dirty work before changing it; do not force/reset/stash it as part of
this repair. Verify unchanged HEAD, target ref and working files, and no checkout
still attached to the target. Keep the observer branch checked out while Autopilot
runs: its files stay at the original commit while BOSS advances the target in its
own integration worktree. Switching back to the target restores the blocker.

This early refusal blocks the batch and cancels its unstarted requests. After
repair, use a **new Start Autopilot** with the current Backlog and trusted checks;
Resume or replaying the old Start UUID does not create a fresh workflow. Historical
blocked/cancelled entries remain truthful. The repair itself starts no model calls.


## Verify a retried task before continuing the Backlog

For an explicitly requested retry of a stopped task, open its details and choose
**Start workflow** with the selected reviewer and trusted check command. Preserve
the stopped delivery and its evidence. Follow the new plan/check/review stages;
**Ready** still requires **Integrate approved result** for this manual workflow.
Verify exact publication, postchecks and **Done**, then start a new Autopilot for
the current Backlog. The task just completed is excluded from that snapshot.
A terminal refusal stops this sequence; it does not authorize another fresh retry.

`bin/boss start_iex` keeps a local console attached without enabling
distribution/RPC; never capture its Terminal I/O.

The 2026-10-31 owner-authorized Task1 run reached a passing check on candidate
`03e93ae0c0715d0d875b17d9a0057fd351376e0a`, then stopped Blocked at the
three-cycle limit. Review returned `changes_requested`: independent egress
enforcement, Oban resend prevention, production-adapter security regressions and
broader IP property tests remained incomplete (10/14 criteria passed). Earlier
check failures were missing Req in fresh check worktrees; the final test setup
excludes Req from the test environment, so passing fake-transport tests do not
establish production-adapter coverage. No result was integrated and the remaining
45 New tasks were not admitted to Autopilot. This is failure-path evidence,
not full Task1-to-Done or full-Backlog acceptance.

In specs mode a blank base branch uses the current checkout. In documentation mode a blank target creates a dedicated local publication branch.
Choose the intended integration target explicitly when registering from an
observer branch. Keep the registered target free across all worktrees before
starting Autopilot. A direct workflow that is already active holds admission
until its execution settles.
