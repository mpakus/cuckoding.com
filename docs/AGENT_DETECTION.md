# Agent discovery and roles

On **Agents**, **Scan CLIs** checks Codex, Cursor Agent, Claude Code, Pi, Hermes and
OpenCode on the running BOSS process's PATH. If you install a CLI or change
PATH in another shell, restart BOSS from that environment. Cursor Agent uses
`agent` or its compatibility alias `cursor-agent`.

On macOS, open **+ Connect agent** if the panel is closed and select the
CLI. For a new sign-in, choose **Authorize in Terminal**. Complete sign-in
in that Terminal or its browser flow, then choose **Verify & load models**.
The Linux detector can check executable metadata.
Catalog refresh and the Terminal login launcher use the macOS runtime.

| Agent | Sign-in | Model choices |
| --- | --- | --- |
| [Codex](https://developers.openai.com/codex/cli/) | `codex login` | Models visible in the local CLI catalog and advertised reasoning levels |
| [Cursor Agent](https://cursor.com/docs/cli/overview) | `agent login` | CLI-listed IDs, including any effort variants as separate models |
| [Claude Code](https://code.claude.com/docs/en/setup) | `claude auth login` | Supported aliases and reference model IDs, with known efforts gated by CLI help |
| [Pi](https://pi.dev/docs/latest/cli) | Run `pi`, then `/login` | Provider/model IDs in the local offline model list with extensions disabled |
| [Hermes](https://hermes-agent.nousresearch.com/docs/getting-started/installation) | `hermes model` | Configured model when short status reports its provider as connected |
| [OpenCode](https://opencode.ai/docs/cli/) | `opencode auth login` | Models from configured providers visible in the local CLI catalog |

Sign-in and model choices describe local CLI evidence. Provider acceptance,
account entitlements and quota require a separate live check. Pricing shown is
catalog or reference pricing. When an installed CLI has no supported evidence,
BOSS displays the incomplete check or unknown sign-in state.

## Assign a role model

Under **Orchestration roles**, choose an authorized agent, an enabled model
and a reasoning effort where supported. Bind the first choice for each role
and use **+ Add binding** for more choices. Changes save automatically.
The **Connected CLI agents** section controls which models appear in the
selectors. Managed workflows support Codex, Claude Code, Cursor Agent and
OpenCode. Pi and Hermes are available for discovery only in this workflow.

Open **Roles & models** on the project to select the active bindings.

| Role | Work |
| --- | --- |
| Analytic | Compare the brief with the code, propose tasks and diagnose questions and failures. |
| Implementer | Plan a task, write code and tests and repair defects. Enable several bindings in the pool to allow [parallel jobs](AUTOPILOT.md#how-jobs-are-scheduled). |
| Reviewer | Assess a checked candidate against each acceptance criterion. Autopilot shows the project reviewer. A direct task workflow has its own selector. |

An explicit project Analytic takes precedence. Without one, BOSS prefers an
assigned runner different from the Implementer when available. For new managed
work where Codex implements and reviews, the [model policy](AUTONOMY.md#model-policy)
excludes the author’s model from ordinary and merge review. Other combinations
can share a model even when the roles differ.

## Probe boundary

BOSS runs fixed metadata commands from exclusively created scratch directories
outside projects. It persists normalized status, capabilities, model metadata
and fixed error codes in SQLite. BOSS runs no inference during detection and
retains no raw probe output, auth files, credentials or Terminal I/O. Sign-in
opens only after an explicit action. Project-specific provider settings can
differ from the local probe.

The supervised detector handles one version/help/status scan at a time. Each
command has a five-second deadline and a 64 KiB retained-output limit. The
scan has a 30-second deadline and monitors its requester. On cancellation or
failure it cleans up its tracked direct child. Catalog probes use the native
runner with separate per-command time and output bounds. Catalog results are
saved with their observation start so an earlier scan finishing late cannot
overwrite newer evidence. A transient catalog failure can retain the previous
catalog for the same recognized executable and version.

See the [verification worklog](../.worklog/2026-11-11.md).
