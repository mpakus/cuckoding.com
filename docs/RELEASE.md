# BOSS macOS beta

## GitHub release candidates

`v0.1.0-rc.3` is the first version prepared for [GitHub Releases](https://github.com/mpakus/cuckoding.com/releases). Use the release page for downloadable files, their signing status and SHA-256 checksums. Task execution and packaging currently target macOS on Apple Silicon.

### Release from a Git tag

1. Update the application version in `mix.exs` and add its section to `CHANGELOG.md`. Push the reviewed commit to `main` and tag that commit with `v` followed by the same version.
2. The [release workflow](../.github/workflows/release.yml) looks up the successful macOS candidate build for that exact commit. It verifies the archive checksum and packaged version and source commit before preparing the GitHub Release.
3. For a signed DMG, configure `MACOS_CERTIFICATE_BASE64`, `MACOS_CERTIFICATE_PASSWORD`, `APPLE_API_KEY_BASE64`, `APPLE_API_KEY_ID` and `APPLE_API_ISSUER` in the BOSS repository's Actions secrets. Select the Developer ID Application certificate with `DEVELOPER_ID_APPLICATION` or the existing `APPLE_SIGNING_IDENTITY`. The certificate secret contains the exported signing identity and private key in PKCS#12 format. Supply the certificate and key only through GitHub's secret settings.
4. The signing job uses a temporary Keychain, signs a copy of the verified archive's contents, checks the signed payload and submits the DMG to Apple. Verify Apple's Accepted result, stapling and Gatekeeper assessment before publishing the signed download. If a submission outcome is uncertain, reconcile the saved ID and original DMG before another upload.

For an explicitly approved **archive-only prerelease**, set the repository Actions variable `BOSS_ARCHIVE_ONLY_TAG` to that single RC tag before starting the release. Its download is an unsigned macOS archive. Remove the variable after publication. The release page identifies the format and signing status.

If a signed release stops, inspect the draft and the failed run:

- An empty draft after a missing-secret error can resume on the same tag after the repository secrets are set. Rerun the failed job.
- A notarization intent records the hash of the submitted DMG. If the run lost Apple's response, reconcile that digest, the retained DMG and the Apple account history before proceeding.
- With a saved submission UUID, use `notarytool info` or `wait` for that UUID. Staple a copy of the retained matching DMG only after Apple reports `Accepted`, then validate the ticket, assess it with Gatekeeper and generate checksums of the final bytes. A new run must preserve the original submission.

## Previous local candidate (0.1.0-rc.2)

Clean local `main` commit `e757fa1b9777f65ac51a748828a3431c880badf3` passed the
local release gates recorded in
[`.worklog/2026-11-15.md`](../.worklog/2026-11-15.md) and
[`.worklog/evidence/2026-11-15-release-gates.json`](../.worklog/evidence/2026-11-15-release-gates.json):

- Isolated source-built runtime `_build/release-runtime-20261115`: OTP `28.5.0.8`,
  ERTS `16.4.0.7`, static OpenSSL `3.5.9` (`crypto.so` SHA256
  `856eca12659511b963dc8088048bd4279da7f1df1056da66f91af4c68aef5b96`).
- Audits & checks: `mix hex.audit` (0 advisories, including Ecto `3.14.3` for
  CVE-2026-118391, Bandit `1.14.1`, Phoenix.HTML `4.4.0+`), `npm --prefix assets
  audit --audit-level=high` (0 vulnerabilities), `mix compile --warnings-as-errors`,
  `rel/test_package.exs` (9 passed), runtime/signing Python tests (5 + 4 passed),
  `scripts/check_site.py` (44 links/assets) and Node motion/flow suites (12 passed).
- Full macOS regression: **910 passed, 1 Linux-only skipped** (seed `1511`).
- Unpacked smoke & archive: `_build/prod/boss-0.1.0-rc.2.tar.gz` (`17,248,342`
  bytes, SHA256 `ce82ba4e6e959f705ae003c6d9de2041c006739dbe967f03e72d3edffd36d758`)
  passed `scripts/smoke_release.py`.
- Developer ID signing & signed-payload smoke: signed with certificate
  `8652753D50EE045DC63F725BB5B1D3E914F657A1` (Team `G4HV2FL5N2`, 24 native images,
  hardened runtime, `beam.smp`-only `allow-jit`) into
  `_build/prod/boss-0.1.0-rc.2-signed-e757fa1/boss.dmg` (SHA256
  `4837245cc0ad576e69f7385b447d16a4112c616696f6a2ec177031d8e3fb4d9a`).
- Live paid Codex Autopilot measurement (`2026-11-15`): one-task repository in an
  isolated data root reached verified `Done` (`plan → implement → snapshot →
  check → review → publish → post_check`) in **~106s** with zero mid-run owner
  intervention on Codex `0.166.0`.
- Open gates for `0.1.0-rc.2`:
  1. Any source or migration commit after `e757fa1` requires rebuilding a clean
     `boss-0.1.0-rc.2.tar.gz` and re-running `scripts/sign_macos_release.py` so
     `BUILD_INFO` and `SIGNING_INFO.json` bind the exact distributed commit.
  2. **Notarization & stapling (`BOSS-018e`)**: Keychain profile preflight on
     `2026-11-15` and `2026-11-16` ([evidence](../.worklog/evidence/2026-11-16-notarization-preflight.json))
     returned exit `69` (`No Keychain password item found for profile`); no upload
     has been submitted yet.
  3. **Quarantined clean-machine macOS download**, **remote CI on current `rc.2`
     head**, **multi-task/non-Codex live provider acceptance**, and **Linux
     process-guardian/packaging support** remain separate open gates.

## Previous candidate (0.1.0-rc.1)

Reviewed source `1ef9f9533896465669ed32ed7d2083acfdc292e1` passed the complete
[macOS14 CI40980336307](https://github.com/mpakus/cuckoding.com/actions/runs/40980336307):
594 application tests passed,1 skipped (765.7s), plus48 early native/workflow
cases,5 runtime-builder tests,9 package tests and4 signing fixtures. Audits,
format/compile, package assembly, unpacked smoke and artifact upload all passed.

The actual tested merge and packaged `BUILD_INFO` pin
`5cbe5906d32f667613e9a00572ba287f17a0cd39`, whose complete tree equals the reviewed
PR head. Artifact12945386437 was independently downloaded and reviewed: ZIP digest,
inner tar checksum, static OpenSSL3.5.9 provenance, native closure and45 license
files verified. All24 native images are arm64 with a minimum macOS14.0 header.
The downloaded archive also passed startup/auth/assets/guardian/persistence/restart
smoke on the development host. This is separate from clean-machine acceptance.

The CI archive has now been locally signed with the approved Developer ID and
packaged as `boss.dmg`; the signed payload passed unpacked smoke. Independent
strict Apple-anchor/signature and mounted-payload review approved the exact image.
Notarization, stapling/Gatekeeper, a quarantined
clean-machine download, fresh provider and Linux acceptance remain open. No stable
release or tag was created for rc.1. Historical signed5570d3f is held because its
OpenSSL3.6.3 predates upstream fixes; its signatures do not clear that gate.

[Draft RC PR #1](https://github.com/mpakus/cuckoding.com/pull/1) remains on a separate
branch; remote main and the marketing site are preserved. Exact source, test,
artifact and signing identities are recorded in the sanitized
[acceptance evidence](../.worklog/evidence/2026-10-29-release-acceptance.json) and
[worklog](../.worklog/2026-10-29.md). Local acceptance-documentation commits do not
change the frozen RC or its artifact source.

Historical baseline regression passed585 tests with1 platform-specific skip
(seed329391,018a). Original archive9596162 passed native-helper execution, private
browser authentication/assets, connected board/Autopilot/drawer and durable restart.
The new Git-runtime fix passed49 related cases and640 concurrent adds; combined
workspace/dependency verification passed32. The rebuilt5570 package passed unsigned
and signed-payload smoke, but its native crypto now blocks distribution. Public
distribution requires a corrected package and the remaining gates below.

One explicitly authorized real Codex0.146.0 packaged workflow passed in100.875s
with3 CLI invocations: plan, implement, checks, independent Codex review, exact
publication and postchecks reached Done. Review passed5/5 criteria with0 issues;
all process receipts confirmed exit0, both EOFs and group cleanup. Independent
target inspection found only the exact `hello.txt` addition and preserved the
original `user-work` checkout. This tiny smoke covers the selected Codex reviewer;
it does not establish arbitrary task, Claude-provider or clean-machine acceptance.
Sanitized [receipts and usage](../.worklog/evidence/2026-10-29-codex-rc-smoke.json)
exclude model/tool text and report prose. They pin archive build9596162 and
SHA256a958c8d8ee81b22eb77413f0dc01defd34db3fc67c08a32ce119753e15bff57f.
Fresh provider acceptance of the subsequent Git-registration runtime change remains
a separate opt-in gate. No second paid workflow was started.

BOSS uses Apache-2.0, selected by the project owner. The archive
includes the unchanged project license as `LICENSES/BOSS-LICENSE`, bundled
frontend asset notices (`Tailwind-LICENSE`, `Three-LICENSE`), and dependency
notices retaining their original licenses.

## Build and inspect

Release builds require native macOS arm64, Python3.12+, Xcode Command Line Tools,
Git, Node20+ with npm and Elixir1.20.3 compiled for OTP28. Build the pinned
OTP28.5.0.8/OpenSSL3.5.9 runtime in an exclusively new prefix; this does not change
Homebrew or asdf installations. Existing output directories are refused and failed
outputs are retained with their build logs. Choose a new output name for another
build. Runtime dependencies must be built on the intended OS/architecture.

```sh
rtk proxy python3 -B scripts/test_build_release_runtime.py
rtk proxy python3 -B scripts/build_release_runtime.py --output "$PWD/_build/release-runtime" --jobs 3
export PATH="$PWD/_build/release-runtime/otp/bin:$PATH"
rtk proxy elixir --version
rtk proxy elixir rel/test_package.exs
rtk proxy mix setup
rtk proxy mix hex.audit
rtk proxy npm --prefix assets audit --audit-level=high
rtk proxy mix format --check-formatted
rtk proxy mix format --check-formatted rel/package.exs rel/test_package.exs
rtk proxy mix compile --warnings-as-errors
rtk proxy mix test
rtk proxy env MIX_ENV=prod mix release.build
rtk proxy python3 -B scripts/smoke_release.py _build/prod/boss-0.1.0-rc.2.tar.gz
rtk proxy shasum -a 256 _build/prod/boss-0.1.0-rc.2.tar.gz
```

The selected Elixir must be1.20.3-otp-28; put that installation's `bin` after the
new OTP `bin` if PATH chooses another Elixir. On this host that is
`/Users/mpak/.asdf/installs/elixir/1.20.3-otp-28/bin`. The effective `erl` must stay
inside the new prefix for every build/test command; do not silently revert to the
Homebrew/asdf default Erlang. The packaging gate verifies the actual runtime,
exact crypto NIF bytes and source manifest. CI applies the same prefix before
installing dependencies and running the complete suite.

Inspect the archive's `BUILD_INFO` and `LICENSES` before distribution. The package
contains ERTS, Elixir/application code, native guardian, compiled assets, migrations
and bundled non-system native libraries. Its recorded source SHA/dirty flag,
OS/architecture and runtime versions describe that artifact, not another build.
Never label an archive built from a dirty tree as the verified tagged source.
The current development host is macOS27.0.1 arm64; its native minimum-OS headers
do not establish compatibility with older macOS versions. CI-built archives have
their own provenance and require acceptance on their intended machines.

This RC accepts only the pinned source-built static OpenSSL runtime. Assembly
rejects stale/unsupported versions, a changed crypto NIF, missing notices and
external non-system native dependencies, including hidden images and escaping
loader paths. `RUNTIME_INFO.json` records source/archive hashes, configure options,
actual versions and genuine notice hashes; `BUILD_INFO` pins that manifest.
OTP's separate builtin MD5-only OpenSSL3.6.1 source component is recorded distinctly
from the effective full OpenSSL3.5.9 crypto library. System zlib is provided by
macOS. Build signatures do not provide Developer ID trust or Apple notarization.

Historical5570 archive inspection found26 arm64 native images: guardian
requires macOS27.0,24 images require26.0 and Exqlite requires14.0. This archive
therefore requires macOS27.0 or later; a different CI build needs its own inspection.

## Explicit macOS distribution preparation

The rc.1 CI candidate5cbe590 was signed using the explicitly approved certificate
`8652753D50EE045DC63F725BB5B1D3E914F657A1`, TeamG4HV2FL5N2. The signed payload
passed startup/auth/assets/native-helper/persistence/restart/stop smoke; the signer
verified all24 hardened native images, BEAM-only allow-jit and the signed DMG.
The immutable input tar SHA256 is
`23f3b8a3942e6330b6f6e2e4a45aee0751b1e4cd231e806d8f92cbaaeb12a0a8`.
The pre-notarization DMG SHA256 is
`266d4abd590e59b5dd2061219bdd16bb3575c40d93dae97308deeab47ce03043`.
Independent strict Apple-anchor verification approved all25 signatures, including
the exact certificate, timestamps, hardened runtime and BEAM-only entitlement.
All1,772 original non-native CI files are byte-identical. The signed image also
contains the signing receipt and two explicitly inspected benign Finder metadata
files (container and payload `.DS_Store`); neither contains path/account/alias
records. Their hashes and parsed record types are retained in the acceptance
JSON. The image was mounted read-only, normally detached and remained unchanged.
Later distribution gates remain distinct.

Historical local candidate5570d3f has independent strict verification of its DMG and all26
arm64 native images under the selected Developer ID TeamG4HV2FL5N2, with secure
timestamps, hardened runtime and only BEAM allow-jit. The signed payload passed
unpacked startup/auth/assets/native-helper/restart smoke. See sanitized
[signing evidence](../.worklog/evidence/2026-10-29-signed-macos-rc.json).
This is historical signing evidence; OpenSSL3.6.3 blocks its distribution.
Notarization, quarantined download/Gatekeeper, clean-machine and fresh provider
acceptance of the corrected runtime remain open.


The optional signing step requires a maintainer-approved Developer ID Application
identity and private-key access. Inspect available public identity metadata with
`security find-identity -v -p codesigning`; select the exact40-character certificate
fingerprint, rather than automatically using the first identity. Signing uses
Apple's secure timestamp service. From a reviewed clean source checkout:

```sh
python3 -B scripts/sign_macos_release.py /absolute/boss-0.1.0-rc.2.tar.gz \
  --identity CERTIFICATE_SHA1 --output /absolute/new-boss-distribution
```

The output directory must not already exist. The step preserves the input archive,
signs each native file with hardened runtime and the same Developer ID Team, grants
only `com.apple.security.cs.allow-jit` to `beam.smp`, verifies the signatures and
runs the existing unpacked smoke on the signed payload. It then creates and signs
a read-only UDZO `boss.dmg` containing a copyable `boss/` folder. The completed
output includes `SIGNING_INFO.json` and `SHA256SUMS`. The original `BUILD_INFO`
describes assembly; `SIGNING_INFO.json` records the subsequent signing step.
Failure may leave a partial output directory; preserve it for diagnosis and use
a different fresh destination after correcting the cause.

This step does not submit anything for notarization. Its fixture tests verify
command selection and failure handling; real Developer ID smoke remains a separate
acceptance gate. An ad-hoc hardened-runtime experiment failed macOS library
validation while loading crypto: ad-hoc images have no common signing Team.
That failure does not justify disabling library validation or widening entitlements.
The unmodified local archive's earlier successful smoke is separate evidence.

The prior upload authorization applies to the exact rc.1 DMG from candidate
5cbe590, identified by the pre-notarization SHA256 above. Credential preflight on
2026-10-29 returned exit69: the requested profile could not be resolved in the
available Keychain. No submission/upload occurred; the original signed image is
unchanged. The owner must supply the correct existing profile or configure it
locally. Preserve this authorization; do not select another account automatically.
See [preflight evidence](../.worklog/evidence/2026-10-29-notarization-preflight.json).
Nine read-only checks of five owner-supplied selectors have returned the same
missing-item error. The latest user-named profile also failed in both service and
user Terminal contexts; both see `login.keychain-db` under the artifact owner.
All three completed interactive setup attempts exited1; the owner reported401.
No profile is confirmed ready. These are credential/profile failures before
submission, not an Apple verdict on BOSS. The owner has now confirmed that the
earlier supplied name is an Apple Account App-Specific Passwords label. Its next
private Terminal setup also exited1. The latest claimed local profile remains
unresolved; a safe save-confirmation line or an explicit separate Keychain location
is now required. A confirmation line alone must still be followed by a live
selected-profile authentication check. No upload has occurred.

Set up credentials privately using Apple's interactive `notarytool
store-credentials` prompt in a real user Terminal. The private helper must inherit
all three Terminal streams and never capture/log terminal input or output.
Our RTK probe showed stdin remained a TTY while stdout/stderr became pipes;
keep RTK around helper preparation/launch, then invoke Apple's CLI directly inside
the user Terminal. This observation does not establish the cause of the first
exit1. The corrected helper verified all three TTYs but also exited1.
Create an app-specific password using [Apple's instructions](https://support.apple.com/en-us/102654)
if needed; enter it only into Apple's prompt. Keep credential values out of
repository files and chat, and personal account addresses out of public evidence.

Then validate that explicitly selected profile with `notarytool history` before
submitting. A Developer ID signing identity is distinct from a notarization
Keychain credential profile. After authorization and successful profile setup,
submit the signed DMG once using the approved profile. No passwords, API keys or
credential files belong in this repository, command history or logs:

```sh
rtk proxy xcrun notarytool submit /absolute/new-boss-distribution/boss.dmg \
  --keychain-profile APPROVED_PROFILE --no-wait --output-format json
```

Durably save the returned submission ID before polling that ID with `info` or
bounded `wait` calls; require final `Accepted` status. Timeout or lost output
does not prove rejection or cancellation: reconcile the same submission
through `notarytool info`/`wait` (or account history if its ID was lost), rather than
submitting again. An `Invalid` result requires diagnosis from that submission's
log and a newly reviewed artifact with fresh explicit upload authorization before
another submission. The current authorization covers one upload of the exact
approved bytes. After `Accepted`, retain the submitted
signed original unchanged. Create a byte-identical copy in a different, exclusively
new private output directory; stop on any error or pre-staple hash mismatch:

```sh
rtk proxy python3 - <<'PYTHON'
from pathlib import Path
import hashlib, shutil
source = Path("/absolute/new-boss-distribution/boss.dmg")
target = Path("/absolute/new-boss-notarized/boss.dmg")
expected = "266d4abd590e59b5dd2061219bdd16bb3575c40d93dae97308deeab47ce03043"
assert hashlib.file_digest(source.open("rb"), "sha256").hexdigest() == expected
target.parent.mkdir(mode=0o700)  # Refuse an existing destination directory.
with source.open("rb") as incoming, target.open("xb") as outgoing:
    shutil.copyfileobj(incoming, outgoing)
assert hashlib.file_digest(source.open("rb"), "sha256").hexdigest() == expected
assert hashlib.file_digest(target.open("rb"), "sha256").hexdigest() == expected
PYTHON
```

Only after the copy matches the approved submitted hash, staple and assess it:

```sh
rtk proxy xcrun stapler staple /absolute/new-boss-notarized/boss.dmg
rtk proxy xcrun stapler validate /absolute/new-boss-notarized/boss.dmg
rtk proxy spctl -a -vv -t open --context context:primary-signature /absolute/new-boss-notarized/boss.dmg
```

Stapling changes the copy's delivered bytes: regenerate and verify its own
`SHA256SUMS` afterward; preserve the original's signing receipt and checksums.
Keep notarization/submission evidence separate from the pre-upload signing record.
Test the actual quarantined download on a supported clean Mac, copy `boss/` out of
the mounted image and follow the launch instructions below, including native
folder selection and an authorized provider workflow. Local signatures or an
online Gatekeeper lookup alone do not prove a stapled offline delivery works.
Do not remove quarantine or disable Gatekeeper to pass this gate.

## Install and run locally

Download the files listed in `SHA256SUMS` from the same release into a fresh directory, then run `shasum -a 256 -c SHA256SUMS`. For a DMG, open the verified image and copy the `boss` folder to a writable location before starting BOSS.

Extract into a new application folder; keep the archive/checksum and avoid
overwriting a running version. From the extracted directory:

```sh
bin/boss start
```

The launcher works from another current directory when invoked by its full path.
Open `http://127.0.0.1:4000` directly. Keep the terminal open; use Ctrl-C or send TERM to the
foreground process to stop. Distribution is disabled, so `rpc`, `remote` and the
distribution-based `bin/boss stop` command are not the shutdown interface.
The release disables BEAM crash-dump files because they can include private
in-memory agent output; this setting does not control host OS core-dump policy.

Git and the selected agent CLIs (`Codex`, `Claude Code`, `Cursor Agent` or
`OpenCode`) must be installed, authenticated and available
on the launching terminal's PATH. A desktop session is required for native folder
dialogs. Agent accounts can incur charges. Elixir, Node and a C compiler belong to
the build setup; an accepted bundled archive should not need them at runtime.
The public signing/notarization gate must be completed before promising a normal
download-and-open experience; do not disable Gatekeeper to pass acceptance.

For an isolated first launch use a fresh data directory and unused port:

```sh
BOSS_DATA_DIR=/absolute/private/boss-rc-data PORT=4010 /absolute/boss/bin/boss start
```

Use a real new private directory, not production data, for smoke acceptance.
The reusable smoke checks only local fixtures; provider acceptance stays opt-in.

## Update and recover data

1. Pause scheduling, stop active work and confirm known cleanup. Unknown outcomes
   require the existing recovery investigation; restarting does not clear them.
2. Stop BOSS before making a consistent backup. Preserve the entire private data
   directory (default `~/.boss`), including retained worktrees, together with each
   registered repository and its Git common directory/refs at the same point.
   Use a filesystem snapshot or private backup that preserves permissions and paths.
3. Extract the new version into a separate folder. Start it against the intended
   data directory; startup obtains the ownership lock and migrates before HTTP starts.
4. Verify unlock, saved projects/specs/tasks, retained evidence and native chooser.
   Start a harmless task only when its actual provider call is authorized.

Do not delete the ownership lock or run `mix ecto.*` against a running instance.
Do not downgrade only the executable after a schema upgrade. If rollback is needed,
stop BOSS and restore a matching complete data/repository snapshot with the matching
previous binary. Preserve the failed version and newer history for diagnosis; a
restore must not silently discard work created after the backup.

## Publication gates

| Gate | Required evidence |
|---|---|
| Full regression | All application tests pass on the final source/dependency tree (`0.1.0-rc.2` `e757fa1`: 910 passed, 1 Linux-only skipped; rerun after newer source/migration commits). |
| Package | Actual unpacked startup, unlock/assets, native helper, host-tool PATH handoff and durable restart with bundled runtime; checksum and provenance (`e757fa1` verified). |
| Dependency audit | Hex and npm audits must pass without suppressing findings. The [December 24 refresh](../.worklog/2026-12-24.md#dependencies) pins Ecto and Ecto SQL `3.15.0`, Ecto SQLite3 `0.27.0`, Exqlite `0.44.0`, Bandit `1.16.0`, Tailwind `4.3.5` and Three.js `0.188.0`. Keep the existing Phoenix, LiveView, Plug, DBConnection, Phoenix.HTML and YAML Elixir security floors. |
| Clean-machine macOS | Supported architecture/OS acceptance from a stapled quarantined download with user-installed Git and CLI; actual folder chooser and provider workflow (**open**). |
| Provider | `rc.1` `9596162` passed one packaged Codex smoke (`100.875s`); `rc.2` (`2026-11-15`) passed one live paid Codex `0.166.0` Autopilot task through `Done` (`~106s`). Multi-task/intake and non-Codex paid provider runs remain separate opt-in gates. |
| Distribution | Apache-2.0 and 45+ third-party notices (`Tailwind-LICENSE`, `Three-LICENSE`, OTP/OpenSSL/Hex) included; local Developer ID signing and signed-payload smoke verified on `rc.2` `e757fa1`. Notarization (`Accepted`), copy-only stapling and Gatekeeper acceptance remain **open** (`BOSS-018e`). |
| Remote CI | Pinned macOS workflow runs successfully on the published commit (`rc.1` `1ef9f95` passed run `40980336307`; rerun on final `rc.2` head). |
| Linux stable support | Linux process-group/subreaper guardian, catalog/login helpers, release packager, native `zenity` chooser and complete workflow acceptance (**open**; current runner rejects non-macOS execution). |

The [candidate workflow](../.github/workflows/release-candidate.yml) tests, audits,
assembles and smoke-checks a host-specific artifact with a checksum. It has read-only
repository permissions and does not create a GitHub Release or change Latest.
Stable and prerelease artifacts must remain distinct; the local RC is not a stable
release. Existing recovery limits remain in [RECOVERY.md](RECOVERY.md).

Use Phoenix.HTML 4.4.0 or later in the 4.x series. Rebuild release artifacts
from the audited dependency lock to include the fix.
[EEF advisory CVE-2026-117645](https://cna.erlef.org/cves/CVE-2026-117645.html).

Implementation references: [Mix release](https://mix.hexdocs.pm/Mix.Tasks.Release.html),
[setup-beam](https://github.com/erlef/setup-beam),
[Bandit fixed-version advisory](https://github.com/mtrudel/bandit/security/advisories/GHSA-cpx7-qf6w-jc63).
Signing references: [Apple distribution packaging](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution/),
[Apple silicon JIT](https://developer.apple.com/documentation/apple-silicon/porting-just-in-time-compilers-to-apple-silicon).

### Independent local build and launch — 2026-10-29

A clean local build from `3d2a24944604add37d55c9d3bc567c2ad3429a01`
uses Elixir1.20.3, OTP28.5.0.8/ERTS16.4.0.7 and static OpenSSL3.5.9.
The archive is retained under
`_build/local/boss-0.1.0-rc.1-3d2a249/boss-0.1.0-rc.1-3d2a249-macos27-arm64.tar.gz`,
16,326,479 bytes, SHA256
`e3e47f22ad2219d237341f1a7a2cde510f7a26311efbdca46e7dd63edbd9be53`.
This host build is labeled macOS27/arm64; it is separate from the macOS14 CI
artifact and the approved signed DMG. It has no Developer ID signature or
notarization. Source/runtime provenance remains in its `BUILD_INFO`.

Actual unpacked-release smoke passed runtime/guardian, login/assets, persisted
state, restart and graceful stop. The extracted local build runs on
`http://127.0.0.1:4001` with a separate private `local-data` directory alongside
the archive; the unlock page returned HTTP200. It uses the owner Terminal for
bootstrap output without retaining that output. No task/model call was launched
as part of packaging or startup. The previous server/data were left in place.
See `.worklog/evidence/2026-10-29-local-build.json` for the sanitized snapshot;
this is local-host evidence, not clean-machine or provider acceptance.


### Host tools from a packaged BOSS

Erlang prepends its private ERTS directory to the VM's PATH. The release captures
the incoming host PATH before that happens; BOSS restores it before discovery
and worker startup. This keeps a project's Mix/Elixir/erl on its selected host
toolchain instead of resolving a descendant `erl` inside the application package.
The packaged smoke includes a separate finite host-tool probe; the ordinary
build-tool-free startup check remains unchanged. Real provider acceptance is
still separate. See the dated worklog for verification and exact build identity.
