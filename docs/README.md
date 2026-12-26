# BOSS software factory

Give BOSS a product brief, choose how to test the result and press **Start
Autopilot**. BOSS creates the tasks, runs the jobs, sends rejected work back
for repair and integrates approved changes into a local Git branch. You can
close the dashboard while BOSS is running.

The “dark factory” goal is to finish the brief without someone assigning jobs,
moving cards or approving each fix. You configure the agents, choose a folder,
provide a trusted check and authorize a brief or Backlog selection.
One Start covers an eligible second pass. Adding a file alone never starts
a model. Delivery ends on your Mac. Remote pushes
and deployment are separate decisions.

## Choose how to supply the specs

| What you have | What to select when adding the project | What BOSS creates |
| --- | --- | --- |
| An idea for a new project | **New project** | BOSS commits your Markdown as `docs/product.md` in a new local repository. Start runs the same planning workflow as for committed documents. |
| A product brief or several related documents in Git | **Connect repository → Plan tasks from documentation** | On Start, the Analytic compares the committed documents with the code. BOSS validates the plan and saves up to 32 tasks plus a final task covering the entire brief. |
| A separate Markdown file for each task | Clear **Plan tasks from documentation** | [Sync specs](../README.md#sync-specs) imports one card per working file. You can declare [dependencies](TASK_DEPENDENCIES.md). Autopilot works through the authorized cards. |

Choose either documentation path if you want BOSS to split the work.
In the one-file-per-task mode, leaving the check blank selects `spec_only`. BOSS checks
Git integrity and requests review. Supply a command if the check and
postcheck stages must run tests.

## Run a project from one brief

1. [Run BOSS on macOS](../README.md#run-locally) and [connect the agents](AGENT_DETECTION.md).
   Their local CLI accounts may send project data to a provider and incur charges.
2. Under **Projects → New project**, choose an empty folder outside any Git
   repository. Its name becomes the project name. Hidden files count as
   content. Choose a path without symlinks.
3. Write or paste a Markdown brief of up to 64 KiB. Describe observable
   behavior, error cases and required tests. Click **Create project**.
   BOSS creates the first commit on `main` and a local delivery branch named
   `boss/autopilot/<UUID>`. It opens the project without running an agent.
4. Open **Roles & models**. The **Analytic** breaks down the brief and diagnoses
   failures. The **Implementer** plans each task and writes code and tests.
   The **Reviewer** assesses the result in a fresh session. New Codex-to-Codex
   reviews require a different model from the author. For other combinations,
   [choose distinct models yourself](AUTONOMY.md#model-policy).
5. Under **Autopilot → Controls**, choose or enter the **Required executable check**.
   Keep **Auto-loop (up to 2 passes)** to allow spec refinement, then choose
   **Start Autopilot**. This authorizes local integration as well as execution.
   Planning retries keep the selected Analytic runner. Codex may choose
   another eligible model from its saved catalog.

Already have a repository? [Commit your brief](../README.md#start-with-one-markdown-file)
in a subdirectory, then use **Connect repository → Plan tasks from documentation → Add project**.
Leave **Target branch** blank for a dedicated branch. Keep the delivery branch
free in every worktree. Your original checkout stays on its own branch.

If setup stops partway through, inspect the selected folder. BOSS leaves
created files in place. If the first commit succeeded but registration failed,
use **Connect repository** to register it.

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
each stage. The field suggests Python, Node.js, Elixir and Rust test runners.
For example, `python3 -B -m unittest discover -v` runs the Python tests BOSS
writes in your project. These commands can execute project code. Use a trusted
checkout and include any required setup in the check. If the brief requires
automated tests, make discovery and results visible in the command's normal
output as soon as those tests are due. Check that the suite exercises the brief.
[A live trial](../.worklog/2026-11-27.md#minute-clock-rerun-with-project-test-results)
shows why this matters.

### Run independent tasks together

Enable two Implementer bindings under **Roles & models** and set **Capacity**
to at least two before Start. To use two Codex models, select different
[supported strong models](AUTONOMY.md#model-policy) for those bindings.
Give each independent component its own source and test files. Specify which
components later tasks need. The pinned check must work on each component
in isolation and on the combined result. BOSS schedules eligible tasks
concurrently and integrates approved changes one at a time.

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

For a documentation project, the Autopilot panel counts completed implementation
tasks separately from **Whole-brief acceptance**. Follow its status link to
**Verify the complete project brief**. This task waits for every planned
task to reach Done. If the planner returns an empty plan, verification starts
directly. This task can repair omissions. Once it reaches **Done**, the panel
shows the published commit, check and postcheck result, the number of source
ranges covered by review and model IDs when recorded. A range can contain
several requirements. The result applies to that exact commit, even if the
branch moves later.

For a **New project**, the folder you picked can still show only the brief on
`main`. BOSS publishes to the local delivery branch and leaves your checkout
alone. To try the accepted version, copy the full published commit from
**Whole-brief acceptance**. From the project folder, replace `<published-SHA>`
below and choose an unused sibling directory.

```sh
git worktree add --detach ../verified-project <published-SHA>
cd ../verified-project
git rev-parse HEAD
```

Compare the printed commit with the panel, then run your check there.
This keeps the delivery branch available for later Autopilot work.

To change the product after completion, commit the revised brief on the
registered target, free that branch and select **Replan changed documentation**.
The panel follows the latest planning request. If replanning fails, open the
previous **Verify the complete project brief** card for its publication history.
For individual task files, [adopt a newer revision](TASK_REVISIONS.md) on an
eligible idle card or create a follow-up task for work already Done.

See the [execution diagram](ARCHITECTURE.md#the-execution-path),
[Autopilot controls](AUTOPILOT.md#watch-and-control) and
[delivery evidence](MANAGED_DELIVERIES.md) for the implementation details.
