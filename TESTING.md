# Testing

[Documentation](DOCUMENTATION.md)

Run `npm test` for the complete gate: pure, randomized, manifest, migration,
crash-safety, strict QML lint, plugin archive validation and every canonical QML
runtime harness. In an ordinary checkout it runs `scripts/test-headless`, which
executes the Woodpecker `plugin` pipeline in its pinned container with rootless
Podman (or Docker): an owned headless labwc compositor and private PipeWire
registry, no network during validation, and no host display, audio, D-Bus or
runtime socket. Nothing is drawn on, or attached to, your desktop.

- `npm run test:portable` runs the Node, Python and contract checks only.
- `npm run test:headless -- all` adds the `repository` and `site` pipelines;
  `devenv` and `compatibility` are also selectable.
- `OMABAR_QML_TESTS=always` additionally runs the session harnesses on the
  current Wayland display. They are visible there; leave it unset otherwise.
- `OMABAR_LIVE_TESTS=always` drives the running App Drawer over IPC; the default
  is `OMABAR_LIVE_TESTS=never`.
- `OMABAR_STRESS_TESTS=always` enables the reversible concurrent stress suite.

Session and live checks never start automatically. Session harnesses terminate
only their exact temporary configuration path and must preserve the persistent
Quickshell inventory. If rootless Podman reports an invalid pause-process state,
run `podman system migrate` once.

CI validates against Omarchy v4.0.1. The weekly Woodpecker `compatibility`
pipeline runs the full gate against v4.0.1 and the current `quattro` branch.
The canary prepares `quattro` without the reviewed source pins
(`prepare-qml-imports.py --canary`), so it reports real upstream drift; a canary
failure does not fail the pipeline.

CI also runs ShellCheck, Actionlint, link checks, HTML and XML validation, and a
Lighthouse accessibility audit. The accessibility score must remain 1.00.

The isolated `RuntimeScopedHostTest.qml` harness covers settings reads, scoped saves, rejection, pending edits, and unrelated state preservation without modifying the desktop. `tests/host_config.test.js` covers the pure legacy/scoped adaptation contract.

## Capture visual evidence

Run the reversible capture check on an existing Omarchy Shell session:

```sh
scripts/capture-screenshots --verify
```

To retain the PNG and WebM files for review, pass an empty directory below
`/tmp`:

```sh
audit_dir=$(mktemp -d /tmp/app-drawer-audit.XXXXXX)
scripts/capture-screenshots --audit-dir "$audit_dir" --report "$audit_dir/report.json"
```

The script records each animation style at 60 frames per second. It restores
the appearance, each monitor's expanded state and interaction mode, and the
previously open settings panel. The script fails if restoration or Quickshell
process identity changes.

## Portable development gate

Run `bash tests/run_all.sh --portable` (`npm run test:portable`) for deterministic Node and container-adapter tests without Qt or a desktop installation. The git hooks use this mode. Without prepared imports, the full `npm test` hands off to `scripts/test-headless` before running any host check.

## Woodpecker plugin validation

[Woodpecker](https://woodpecker.bolens.dev/repos) runs the plugin archive,
ShellCheck, behavior, strict QML controls and complete canonical headless runtime
suite on pull requests and pushes to `main`. Its pinned toolchain and v4.0.1
imports also serve retained GitHub callers. Preparation runs
`bash scripts/woodpecker-plugin.sh --prepare` to fetch only immutable public
imports. Preparation fetches the pinned Omarchy revision with a blob-filtered
cone checkout of the complete `shell` and `bin` trees. It verifies the required
objects and working files before offline validation. Lazy fetching is disabled
during that validation. The required `--offline` phase runs as container user
10042 with networking disabled. The image supplies the Qt toolchain and plugin
test tools. Neither phase receives publishing secrets.

The required plugin check is `ci/woodpecker/pr/plugin`. Pull requests and
`main` are validated only by Woodpecker. The hosted `ci.yml` is a reusable
release gate: signed releases call it with `release_validation: true` before
publication. Pages, signed release publication, the CI toolchain image, Spec Kit
update proposals, labels and maintainer assignment keep their GitHub workflows,
because they need GitHub tokens. Native success does not prove live desktop
behavior. No release is created by validation CI.

The `devenv` pipeline runs `devenv test` in the pinned Nix image on every pull
request and push to `main`, returning early when no environment input changed
so the required status always reports. macOS devenv and the Docker development
and editor images need macOS or a Docker daemon, which the unprivileged native
agents lack; the non-required `Development environment (hosted platforms)`
workflow keeps those. Review native workflow image pins monthly and after
security releases; Dependabot's Dockerfile coverage does not discover
`.woodpecker/` image references.

## Woodpecker site accessibility

The native `site` workflow builds the existing Pages payload, runs its structure
tests, then runs `node scripts/audit-site.mjs` in the pinned official
Puppeteer/Chrome image. It requires an accessibility score exactly 1. The helper
awaits its own loopback HTTP listener and Chrome DevTools readiness, uses ephemeral
ports, and closes only its owned browser, profile, and server. It receives no
secrets or extra host capabilities.

Require `ci/woodpecker/pr/site` alongside the other native checks. The hosted
release gate retains its own browser audit. Forks still require native approval
and receive no publishing secrets. Review the browser-image digest pin alongside
the other native image pins; Dependabot does not update Woodpecker YAML.

The retained `Bar.qml` is migration and licensing reference, rather than a manifest
entry point. It stays in the source lint inventory. Its three inline `PanelWindow`
declarations have line-scoped `uncreatable-type` exceptions because Quickshell's
[static interface is deliberately abstract](https://github.com/quickshell-mirror/quickshell/blob/4f508be500dea6e5732cc3d50382a0048b17e7b1/src/window/panelinterface.hpp),
while its [Wayland overlay registers the concrete runtime type](https://github.com/quickshell-mirror/quickshell/blob/4f508be500dea6e5732cc3d50382a0048b17e7b1/src/wayland/init.cpp).
This matches the documented [upstream tooling issue](https://github.com/quickshell-mirror/quickshell/issues/543).
Each exception ends immediately after the declaration line. Property, type, signal
and binding checks in the component bodies remain enabled. These exceptions do
not establish legacy full-bar runtime acceptance; the active plugin entry points
and their existing behavior harnesses retain their own gates.

## Strict QML import preparation

Inside the qualified CI toolchain, use the same preparation entry point as the
native and retained hosted gates:

```sh
bash scripts/with-qml-imports.sh "$OMARCHY_PATH/shell" bash tests/run_all.sh
```

Use the clean `shell` subtree from Omarchy commit
`13f18b2cb7286fb54f87daf571a031aa6af3d8f0`. The source profile checks every one of
its 175 files, including Git blob hashes and executable modes, before copying it
into an owned temporary directory. It backports the upstream
[`b83d3df` palette qualification](https://github.com/omacom/omarchy/commit/b83d3df0840504299d3099ebf391eb8110527edd)
and gives the eleven existing anonymous token objects named component types.
Every field body and readonly slot is preserved. The installed shell is unchanged.
Unknown source contents fail preparation. Only the compatibility canary uses
`--canary`, which skips the source pins and palette backport, still names the
token groups, and marks its receipt `"reviewed": false`.

The tooling helper verifies the exact Quickshell/Qt package versions and all 72
Quickshell import files. Its private metadata copy resolves source-backed core
Margins, PopupAnchor, ObjectModel and flag typedefs; installed package files remain unchanged.
`QML_TOOLING_IMPORT_ROOT` selects that copy first with `qmllint --bare` and explicit
system imports. Runtime engines use the real installed package metadata.

The policy rejects warnings. Real-linter controls must accept a supported nested
font field and reject an invalid property, nested field and type with the expected
diagnostic. A successful subprocess with the wrong diagnostic does not pass.
Preparation, source lint and these controls are separate from the explicit QML
runtime suite; a static pass does not prove live desktop behavior. Run runtime
harnesses only with owned HOME/XDG roots and an isolated display appropriate to
the harnesses. Window tests require a real layer-shell compositor, not the
offscreen backend. See the QML warning validation feature's
[acceptance plan](specs/005-qml-warning-validation/plan.md).

If Qt 6.12 `qmllint` fails with empty text output, repeat its exact command with
`--json -` to read the structured diagnostics. Keep the same inputs, policy and
import arguments. Loop-analysis diagnostics can remain in the structured result
when Qt's text output is empty; an empty log never overrides a failing exit code.
Acceptance requires the complete target inventory and zero structured diagnostics.

The pinned Qt 6.12 linter misresolves the legacy bar's `ModuleSlot` forward
reference inside sibling inline components. Its declaration now precedes those
components; the component body and its four construction sites are unchanged.
The module-list Loader exposes its known Row/Column child through an `Item` view
before reading implicit dimensions. Neither workaround excludes the legacy file
from lint or establishes legacy-bar runtime acceptance.

## Required native QML validation

Woodpecker prepares only the immutable public Omarchy source in its first step.
The required plugin step then runs as container user 10042 with networking
disabled. It validates the source and tooling profiles, portable checks, strict
QML lint and real invalid controls before running every harness registered in
`tests/run_qml_runtime.sh` through `scripts/qml-runtime-fixture.py`. Optional
desktop-test selection variables do not skip this owned runtime gate.

Woodpecker 3.x reads `network_mode: none` as a direct step field; placing it
under `backend_options.docker` is ignored by the agent. Docker backend options
retain the ordinary `10042:10042` user. The server must accept the legacy
step-level field in its workflow schema. Verify the actual plugin container has
`HostConfig.NetworkMode=none` and no attached workflow network before claiming
offline acceptance; YAML lint and source assertions alone do not prove this.
Preparation and cloning retain their network access and public immutable inputs.

The fixture uses private HOME/XDG roots, canonical default typography and the
packaged font resolver. Window tests use a software headless compositor; Privacy
tests also use an isolated PipeWire registry without hardware nodes. Protocol
roundtrips establish readiness. Existing harness deadlines and natural exits
remain required; Privacy shutdown also checks the owned configuration is absent.
No host display, audio socket, device, Docker socket or privilege is required.

Each result retains its raw output in CI logs. Only exact, source-bound warnings
from explicitly asserted negative tests may pass; additional Qt, binding, type
or deprecation warnings fail. The palette contract checks all 87 declared token
fields plus eleven inherited object names, stable identities, readonly owners,
permitted child writes and reactive restoration. A missing harness, marker or
cleanup result fails validation.

## Native repository checks

The credential-free `repository` workflow adds the existing shared Source lint,
workflow security, changelog, HTML/XML and documentation-link policies on each
PR, main push and manual native run. It builds/tests the site for link discovery;
the separate `site` workflow retains the actual Lighthouse accessibility audit.
Privacy-specific issue-form, release metadata and docs checks remain mandatory
where applicable. Run `bash scripts/woodpecker-repository.sh` in the documented
Linux tooling container to reproduce the public-tool bootstrap and checks.

The GitHub Source lint, Changelog, Spec Kit validation and compatibility
workflows are retired in favor of these pipelines. Protected `main` requires
`ci/woodpecker/pr/plugin`, `ci/woodpecker/pr/site`,
`ci/woodpecker/pr/repository` and `ci/woodpecker/pr/devenv`. Preserve `ci.yml`'s
reusable release-validation interface and all release and Pages deployment
boundaries.

### Native workflow groups and local commands

| Workflow | Group | Local entrypoint | PR status |
|---|---|---|---|
| `plugin.yml` | Portable plugin, strict Qt/QML and owned runtime/IPC | `scripts/woodpecker-plugin.sh --prepare` then `--offline` in its qualified container | `ci/woodpecker/pr/plugin` |
| `site.yml` | Site build/test and real accessibility browser audit | `npm run build:site`, `npm run test:site`, `node scripts/audit-site.mjs` in its qualified browser container | `ci/woodpecker/pr/site` |
| `repository.yml` | Source/workflow policy, Spec Kit and document integrity | `scripts/woodpecker-repository.sh --policy` and `--documents`; default `--all` runs both | `ci/woodpecker/pr/repository` |
| `devenv.yml` | Native devenv shell | `scripts/woodpecker-devenv.sh` in the pinned Nix image | `ci/woodpecker/pr/devenv` |
| `compatibility.yml` | Omarchy v4.0.1 and `quattro` canary (cron `compatibility`, manual) | `scripts/woodpecker-compatibility.sh <ref>` | none (scheduled) |

`scripts/test-headless [PIPELINE|all]` runs these steps locally: it reads each
step's image, commands, environment, user, network and failure policy from
`.woodpecker/*.yml` with `scripts/woodpecker-steps.py`, so it cannot drift from
CI. `all` runs every pipeline that reports on pull requests.

The shared CI files (`test-headless`, the step reader, the compatibility and
devenv scripts, and QML import preparation) are vendored from
[bolens/.github `omarchy-plugin/`](https://github.com/bolens/.github/blob/65a002e76991d70133cfa26b27139b1f19c81113/docs/omarchy-plugin-ci.md).
The repository pipeline fails if a copy differs from the pinned tooling
revision; change them there, never here. Tagged `.woodpecker` image pins are
refreshed weekly by the `Woodpecker images` workflow; the qualified
`omarchy-plugin-ci` image is digest-only and changes only by qualification.

Workflow filenames own status identity; descriptive kebab-case step names group
checks within each workflow. The new repository group publishes no artifacts or
releases. Existing plugin/site status aliases and separate GitHub release/Pages
authorities stay unchanged. Run local commands from the repository root.

## Runner scheduling

The four required Woodpecker checks share two concurrent slots per repository.
On pull requests, plugin and site steps skip work only for recognized unrelated
paths. Mixed, missing or invalid file lists run the gate. Repository policy
always runs. The pinned Harbor layers seed devenv and policy wheels without
sharing writable directories. GitHub selects the remaining Docker and macOS
matrix directly by path. Manual runs exercise both platforms.

## Native platform qualification

The local-backend workflows use the dedicated Intel mac01 for the pinned
devenv test and build01 for the editor and development Docker images.
They run on main pushes. Review builds require an immutable packaging
promotion. Dispatch macOS on that ref with MAC01_QUALIFY=1. The Docker
workflow runs on the promotion push. Local container replay covers the
Docker-backend YAML files only. Keep the hosted matrix during qualification,
including Apple Silicon coverage. No direct PR event targets a local runner.
