# BOSS software factory

Give BOSS a product brief, choose how to test the result and press **Start
Autopilot**. BOSS creates the tasks, runs the jobs, sends rejected work back
for repair and integrates approved changes into a local Git branch. You can
close the dashboard while BOSS is running.

The “dark factory” goal is to finish the brief without someone assigning jobs,
moving cards or approving each fix. Today you still set up the repository and
agents, supply the trusted check and authorize a brief or Backlog selection.
One Start covers an eligible second pass. Adding a file alone never starts
a model. Delivery ends on your Mac. Remote pushes
and deployment are separate decisions.

## Choose how to supply the specs

| What you have | What to select when adding the project | What BOSS creates |
| --- | --- | --- |
| A product brief or several related documents | **Plan tasks from documentation** | On Start, the Analytic compares the committed documents with the code. BOSS validates the plan and saves up to 32 tasks plus a final task covering the entire brief. |
| A separate Markdown file for each task | Clear **Plan tasks from documentation** | [Sync specs](../README.md#sync-specs) imports one card per working file. You can declare [dependencies](TASK_DEPENDENCIES.md). Autopilot works through the authorized cards. |

Choose the first option if you want BOSS to decide how to split the work.
In the second mode, leaving the check blank selects `spec_only`. BOSS checks
Git integrity and requests review. Supply a command if the check and
postcheck stages must run tests.

## Run a project from one brief

1. [Run BOSS on macOS](../README.md#run-locally) and [connect the agents](AGENT_DETECTION.md).
   Their local CLI accounts may send project data to a provider and incur charges.
2. [Commit your brief](../README.md#start-with-one-markdown-file) as `docs/product.md`
   in the project repository. Describe observable behavior, error cases and
   required tests. Keep unrelated Markdown outside the selected folder.
3. Under **Projects → Connect repository**, choose the repository, select
   **Plan tasks from documentation** and click **Add project**. A blank **Target
   branch** creates `boss/autopilot/<UUID>` at that commit. Leave the target
   free in every worktree. Your original checkout stays on its own branch.
4. Open **Roles & models**. The **Analytic** breaks down the brief and diagnoses
   failures. The **Implementer** plans each task and writes code and tests.
   The **Reviewer** assesses the result in a fresh session. New Codex-to-Codex
   reviews require a different model from the author. For other combinations,
   [choose distinct models yourself](AUTONOMY.md#model-policy).
5. Under **Autopilot → Controls**, enter the **Required executable check**.
   Keep **Auto-loop (up to 2 passes)** to allow spec refinement, then choose
   **Start Autopilot**. This authorizes local integration as well as execution.

### Example brief and check

The [one-file example](../test/boss/autopilot_native_test.exs) asks for a
Python program called `hello.py` at the repository root.

| Input | Expected result |
| --- | --- |
| `python3 hello.py` | Print `hello` and exit 0. |
| `python3 hello.py "Ada Lovelace"` | Print `hello, Ada Lovelace` and exit 0. |
| `python3 hello.py Ada Lovelace` | Print `usage: hello.py [name]` to stderr and exit 2. |

For this brief, enter `python3 "/absolute/path/to/boss/test/fixtures/greenfield_brief_check.py"`
using the actual path to the [checker in the BOSS source tree](../test/fixtures/greenfield_brief_check.py).
It runs from each candidate checkout and checks all three cases. Keep the
checker outside the project the agents edit.

For your own project, choose a command that works from a fresh checkout at
each stage. If the brief requires automated tests, include test discovery and
results in the command's normal output as soon as those tests are due.
[A live trial](../.worklog/2026-11-27.md#minute-clock-rerun-with-project-test-results)
shows why this matters.

## How BOSS decides what happens next

| Situation | Decision |
| --- | --- |
| A task is waiting on another task | BOSS runs independent work within the Implementer pool and worker capacity. Only **Done** unlocks a dependent task. |
| A check fails or the reviewer finds a defect | For a recoverable failure, the Analytic diagnoses it. The Implementer repairs the candidate in a fresh worktree. BOSS checks it again and requests a new review. This also works in **Single pass**. |
| A task still needs clarification or changes | [Auto-loop](AUTOPILOT.md#code-repair-and-spec-rework) can append findings to a new task revision, return the task to Backlog and run it again. The original Markdown and earlier evidence stay intact. |
| The reviewer approves every criterion with no open issues | The task is ready to integrate. BOSS integrates one result at a time, checks the published commit again and verifies the retained checkout before recording **Done**. |
| A decision requires outside action, the provider fails or a budget runs out | Open the affected card for the reason and saved stages. Independent work can continue after a local task failure. Shared provider failures stop dispatch. [Recovery and restart](RECOVERY.md) |

## Inspect the result

On a task, open **Saved stages** to see checks, reviews, model IDs where
recorded, **Publication** and **Post-integration checks**. For a repair, open
**Resolution and assumptions** to see what the Analytic recommended.

For a documentation project, follow the status link beside **Whole-brief
acceptance**. **Verify the complete project brief** waits for every planned
task to reach Done. If the planner returns an empty plan, verification starts
directly. This task can repair omissions. Its **Done** result identifies
the commit verified against the original brief. Individual completed cards
alone establish only their own scope.

To change the product after completion, commit the revised brief on the
registered target, free that branch and select **Replan changed documentation**.
For individual task files, [adopt a newer revision](TASK_REVISIONS.md) on an
eligible idle card or create a follow-up task for work already Done.

See the [execution diagram](ARCHITECTURE.md#the-execution-path),
[Autopilot controls](AUTOPILOT.md#watch-and-control) and
[delivery evidence](MANAGED_DELIVERIES.md) for the implementation details.
