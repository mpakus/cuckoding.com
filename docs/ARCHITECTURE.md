# How BOSS delivers a project from Markdown

The [software factory guide](README.md) walks through the owner’s setup. On macOS, Phoenix LiveView accepts the owner's Start, SQLite records the authorized work, and a supervised Manager drives installed agent CLIs and Git. Closing the dashboard leaves admitted work running. The delivery destination is a **local Git branch**. The owner's checkout can stay at its original commit.

## Where the work starts

| Starting material | What registration and Start do |
| --- | --- |
| Empty folder and a Markdown brief | **New project** uses the native picker. `Boss.Projects.Bootstrap` checks the folder, initializes local `main`, writes `docs/product.md` exclusively and verifies the first commit before registering the repository. Registration creates a separate delivery branch. |
| Nonempty directory, unborn Git branch, or a brief only at the repository root | **Connect repository** requires a local branch with a commit and an existing source directory strictly inside the working tree. Prepare the repository and commit the source there first. |
| One committed product brief such as `docs/product.md` | Choose **Plan tasks from documentation**. A blank target creates `boss/autopilot/<UUID>` at the current commit. Start reads the Markdown blobs from the selected target commit, so commit the brief **before registration**. |
| One independently executable task per Markdown file | Use specs mode. The importer reads the working files into immutable task revisions. New file imports can add Backlog cards. A blank base uses the current branch, so select an existing, unchecked-out target before running Autopilot. |

## The execution path

```mermaid
flowchart TD
    N["New project in an empty folder"] -->|Commit docs/product.md| D["Committed documentation"]
    D -->|Start Autopilot with a check| I["Analytic plans tasks from the pinned Git tree"]
    I -->|Validated or empty plan| G["Add final acceptance task depending on every planned task"]
    G --> B["Save authorized batch and task dependencies"]
    S["Task files in specs mode"] --> T["Sync task revisions"]
    T -->|Start Autopilot| B
    B --> M["Manager admits a dependency-ready task"]
    M --> W["Implementer plans and writes in an isolated worktree"]
    W --> C["Snapshot candidate and apply saved check policy"]
    C -->|Passed| R["Reviewer checks diff and task acceptance criteria"]
    C -->|Recoverable failure| E{"Repair budget left?"}
    R -->|Changes requested| E
    E -->|Yes| F["Analytic diagnoses the problem"]
    E -->|No| L["Blocked"]
    L -->|Eligible for Auto-loop after first pass| S2["Adopt a derived task spec"]
    S2 --> B
    F -->|Repair within budget| W
    F -->|External action required| H["Needs input"]
    R -->|Approved| P["Ready to integrate"]
    P --> J["Integrate one approved result on the local target"]
    J --> V["Apply postcheck and verify retained checkout"]
    V -->|Unresolved failure| A["Retain publication and report the problem"]
    V -->|Passed at published SHA| Z["Record Done and release dependent tasks"]
```

The diagram follows one task inside Autopilot. If a task remains blocked,
[Auto-loop](AUTOPILOT.md#code-repair-and-spec-rework) can start a second
batch with a revised task spec and the original waiting dependents. A
per-task **Start workflow** or **Queue workflow** instead waits at Ready
for **Integrate approved result**. [Manual runs](MANUAL_RUNS.md) produce
advisory evidence outside this state machine.

| Owner in the code | What it controls |
| --- | --- |
| [Projects](../lib/boss/projects.ex) and [Repository](../lib/boss/projects/repository.ex) | Validate the selected paths and Git base. Documentation registration can create a publication ref without switching the user's checkout. |
| [Intake](../lib/boss/projects/intake.ex) and [Planner](../lib/boss/projects/intake/planner.ex) | Pin the source commit, loop choice and parallel setting. Allow up to three planning attempts in 20 minutes. Validate source references and the dependency graph, then save up to 32 planned tasks, one final acceptance task and their batch atomically. |
| [Whole-brief acceptance](../lib/boss/projects/brief_acceptance.ex) | Creates the final task, pins its source and coverage, and verifies that the selected review belongs to the authorized brief before publication. |
| [Manager](../lib/boss/runs/manager.ex) and [Autopilot](../lib/boss/deliveries/autopilot.ex) | Own workers and admission. A prerequisite must reach Done. The parallel scheduler admits eligible independent work up to the available implementer pool and saved capacity. Integration is exclusive. |
| [Delivery worker](../lib/boss/deliveries/worker.ex) and [check configuration](../lib/boss/checks/command.ex) | Pin task criteria, workspace, check configuration and reviewer evidence. Documentation intake requires an executable command. Ordinary task workflows can use `spec_only` for Git integrity and reviewer assessment without running a project command. |
| [Spec rework](../lib/boss/deliveries/spec_rework.ex) | Use saved feedback to derive and adopt a revision for an eligible unfinished task. Preserve the owner’s source and exclude the final acceptance task from refinement. |
| [Integration worker](../lib/boss/deliveries/integration_worker.ex) | Publish the approved SHA, or check and review a merge candidate if the target moved. Reapply the saved check policy after publication and verify the retained checkout before recording Done. A failed postcheck can leave a published commit requiring attention. |

## Whole-brief acceptance

The final task, **Verify the complete project brief**, depends on every task the planner produced. An empty plan still creates this task. SQLite binds it to the intake, original source revision and committed documents. BOSS groups every nonblank source line into at most 20 ranges. The final task plan must retain all ranges. The reviewer receives the original Markdown, the cumulative diff from the intake commit and actual check output for the candidate. Approval must cover every range, including when an advanced target requires a fresh merge review. Missing evidence can trigger the normal bounded repair cycle. The whole-brief result applies to the exact published SHA after its postcheck.

On a replan the cumulative diff starts at the new intake commit. Features already present at that commit may have no diff. The check should exercise retained behavior too, especially for a reviewer that can only see supplied evidence.

The owner supplies an executable check for a new documentation Start. That command also runs on intermediate candidates, so choose one that can verify the project incrementally. A broad brief can contain usability or deployment requirements beyond what local execution establishes. The reviewer must flag missing evidence. Ordinary specs-mode workflows still support specification-only review.

- **First Start and replay.** BOSS saves the loop choice and parallel setting before planning. Single pass disables a second spec-rework pass. Multiple implementers affect concurrency. Replaying the same authorization keeps those choices.
- **Later changes to the brief.** Once a versioned project finishes, commit revised documentation on its registered target and choose **Replan changed documentation**. The target must still contain the previous verified publication. The new intake keeps its own source, tasks and verification. Unchanged documents do not authorize a new planner call. Historical requests retain their saved behavior.
- **Rework of task files.** Reviewer feedback becomes a derived database revision linked to the last observed file. The source file and its frontmatter remain intact. The importer still detects later edits and moves against that file observation.
- **Blocked work.** When an eligible Blocked or Needs input prerequisite holds up the final task, Auto-loop can use its remaining pass to refine that prerequisite and requeue its waiting dependents. Single pass and exhausted repair budgets leave unresolved work blocked. Provider failure, uncertain cleanup or a server restart can also require attention. [Autopilot controls](AUTOPILOT.md) · [Recovery](RECOVERY.md)

When both coding and review use Codex on a new request, BOSS selects a reviewer from the saved catalog that differs from the model that wrote the checked candidate. After rejection, the Analytic receives the findings and check evidence. A replacement implementer works from the rejected candidate, then BOSS runs the check and a fresh review. The task history records the return from Review to Planning and Implementation. See [model selection and historical policies](AUTONOMY.md).

The [Paradev engineering review](PARADEV.md) maps prompt context, workspace readiness and agent activity to these delivery stages.

## Acceptance evidence

In the [Shiftbook trial](../.worklog/2026-12-25.md#shiftbook-run-setup),
one documentation Start on macOS produced four implementation tasks and one
whole-brief task. Sol implemented the CSV parser while Astra implemented
interval analysis. Their implementation stages overlapped for 118 seconds.
Each model reviewed the other's work. BOSS published the parser, checked
and reviewed a two-parent merge, then ran the dependent report and CLI tasks.

The whole-brief task found a CSV field limit that rejected valid long team
names. It fixed the parser and added tests. All 13 nonempty brief lines
passed review, and whole-brief Done took 23 minutes 15 seconds from Start.
The published commit passed 98 independent cases and 52 generated tests in
a separate checkout. This was one Autopilot pass with no injected failures.

In [five live Codex trials](../.worklog/2026-12-24.md#live-results) on
macOS, each project started with one committed Markdown brief and one
explicit Start through the application API. All six implementation tasks and
five whole-brief tasks reached Done. The duration CLI depended on a separate
parser task. A one-time failure injected by the external color checker
triggered diagnosis, a second implementation cycle and review by a different
model. The first candidate had already passed the product assertions. This
exercised recovery within a delivery. No project needed a second Autopilot pass.
Fresh checkouts of the five published commits passed 93 independent cases
and 50 generated tests. These trials used the source build at `42432ba`.

In the [TinySpan live run](../.worklog/2026-12-23.md#tinyspan-live-acceptance)
on macOS, a single dashboard Start produced one implementation task and one
whole-brief task. Codex used `gpt-6.1-sol` for planning and implementation
and `gpt-6-astra` for both reviews. The final task reached Done after
7 minutes 35 seconds without owner intervention. A fresh checkout of the
published commit passed 41 CLI cases and six generated tests. A separate
in-process check exercised all 2,073,600 valid time pairs. Both reviews
approved the first candidate. The repair cases below use controlled responses.

The native macOS test starts with an empty folder. The same bootstrap used by **New project** creates exactly one committed file, `docs/product.md`. It specifies a greeting CLI with a default greeting, a name containing a space, and an error for extra arguments. A trusted check outside the repository asserts exit status, stdout and stderr for all three. The test runs that check in a fresh checkout of the exact published SHA and inspects the independent review, postcheck and retained checkout.

`Boss.Projects.BriefResult` counts implementation tasks in the original authorized batch, even during a later pass. For a completed brief it follows the final postcheck back to publication, the approved review and its check. The panel shows the saved SHA and source coverage only when the evidence agrees. The repair fixture starts with a passing one-test suite. After review and reimplementation, Python discovers three passing tests and the independent checker verifies the same published commit.

Companion scenarios cover an empty plan and a CLI that passes a narrow check while missing two requirements. In one case an external action is needed and the project stays blocked. In another the reviewer identifies both missing behaviors, the Analytic returns repair steps, and the replacement implements them. The test checks model IDs at the CLI boundary, the task's backward and forward transitions, and all three behaviors in a detached checkout of the published commit. The finite CLI supplies controlled model responses. Git, process supervision, Python execution, SQLite and the delivery gates are real.

```sh
rtk proxy asdf exec mix test test/boss/autopilot_native_test.exs --only greenfield
```

See the [executable acceptance cases](../test/fixtures/greenfield_brief_check.py) and [native end-to-end test](../test/boss/autopilot_native_test.exs). Live-model quality and deployment require separate evidence.

In the [first Minute Clock trial](../.worklog/2026-11-27.md#live-one-brief-trial--minute-clock), two implementation cards reached Done. The final reviewer twice requested evidence that the project's tests had run because the original command omitted test discovery. The trial deadline stopped that card during rework. In the [live Codex rerun](../.worklog/2026-11-27.md#minute-clock-rerun-with-project-test-results) the check reported the test results as the project grew. All three cards reached Done in 9 minutes 3 seconds. A fresh checkout passed 16 CLI cases and eight project tests. This measures one project on macOS.

The [Minute Clock intake check](../test/fixtures/minute_clock_check.py) runs the CLI cases and verbose unittest discovery from the candidate root. It prints the passing test names and count on its default invocation. To reproduce the trial, supply `python3 -B /absolute/path/to/minute_clock_check.py` at documentation intake, with the script outside the generated project. Use the same command with `--final` in a fresh checkout for a strict independent check. The reviewer receives both captured streams. Its saved check ID and output digest identify the exact results used for approval.
