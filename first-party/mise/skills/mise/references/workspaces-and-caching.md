# Workspaces And Task Caching

Use this reference for monorepo workspace inference, affected-task selection, and the artifact cache for tasks. Monorepo basics (`monorepo_root`, `[monorepo].config_roots`, `//path:task` syntax) are in [tasks.md](tasks.md).

The artifact cache (local and remote) is **experimental** and requires `[settings] experimental = true` (or `MISE_EXPERIMENTAL=1`). Since 2026.10.6 the workspace project graph, `mise tasks graph`, `--affected`, `[monorepo.task_defaults]`, `[monorepo.projects]`, and `task.auto_infer` are stable and need no experimental flag.

## Task Artifact Caching

Two different mechanisms:

| Mechanism | Compares | On a hit |
| --- | --- | --- |
| Freshness (`sources`/`outputs`) | Modification times | Leaves outputs in place, skips the task. |
| Artifact cache (`cache`) | Declared input contents and other key material | Restores declared outputs and replays captured logs. |

Artifact caching needs `experimental = true`, at least one matching `sources` entry, and either explicit `outputs` paths or `outputs = []`. `outputs = { auto = true }`, absolute outputs, and patterns escaping the task directory are unsupported.

```toml
[settings]
experimental = true

[tasks.build]
run = "npm run build"
sources = ["package.json", "src/**"]
outputs = ["dist"]
cache = { enabled = true, env = ["NODE_ENV"] }
```

`outputs = []` caches the result and logs without filesystem artifacts — right for lint, test, and typecheck. It asserts the task has no filesystem side effect a hit must reproduce.

### Key Composition

The key covers source contents, the task definition and arguments, resolved task environment, the values of variables named in `cache.env`, `cache.command_inputs` output, resolved tool versions, dependency artifact keys, and OS/arch. Ambient env vars are ignored unless named in `cache.env`. Since 2026.12.10 the key also holds a digest of each tool's options (`postinstall`, `install_env`, backend options such as `uvx_args`), so changing one reruns the task; options that only choose the version (`minimum_release_age`, `prerelease`, `version_order`), `os`, `depends`, `bump`, `skills`, `auto_update`, uninstall commands, and credentials such as `headers` are left out. A task's `enable_tools` (see [tasks.md](tasks.md)) keys it on only the tools it names.

- `cache.command_inputs = ["node --version"]` runs before lookup and hashes command text plus stdout/stderr. Commands must be fast, deterministic, side-effect free.
- `pass_through_env` (or `task_config.global_pass_through_env`) passes a value to the task **without** affecting the key — use it for short-lived credentials, never for anything that changes outputs.
- `task_config.global_env` adds ambient variable names to every enabled cache in scope.

Declare dependency manifests and lockfiles as inputs so dependency updates invalidate the cache:

```toml
[task_config]
global_inputs = ["@group:node-dependencies"]

[task_config.input_groups]
node-dependencies = ["package.json", "pnpm-lock.yaml"]
```

Scope defaults with `[task_config.cache]`; a task-local `cache` overrides them. Only tasks that already qualify inherit the default.

### Run Modes

```bash
mise run --task-cache read-only test    # use hits, never publish (untrusted PRs)
mise run --task-cache write-only build  # warm the cache, always execute
mise run --task-cache off --force build # diagnose without cache reads or writes
mise run --task-cache local-only build  # skip any configured remote
```

`read-write` is the default. `MISE_TASK_CACHE` is the env equivalent. These affect only the artifact cache; `--no-cache` is about remote task *definitions*.

### Inspect And Clear

```bash
mise run --task-cache-explain <task>
mise run --dry-run --task-cache-explain-json <task>
mise run --task-cache-stats <task>
mise cache task <task> [--json]
mise cache clear --task <task>
```

There is no `mise tasks cache` command group. Storage lives under `MISE_CACHE_DIR/task-artifacts/v2`; bound it with `task.cache_dir`, `task.cache_max_size`, and `task.cache_max_age`.

### Remote Cache

```toml
[settings]
experimental = true
task.cache.remote_url = "https://cache.example.com/mise/"
task.cache.remote_namespace = "acme/widgets"
task.cache.remote_mode = "read-write"
```

The namespace is routing metadata, not a secret. The client only permits remote writes from recognized protected-branch push jobs in GitHub Actions or GitLab; the server must enforce authorization itself. Credentials come from `MISE_TASK_CACHE_REMOTE_TOKEN`, then `MISE_TASK_CACHE_REMOTE_TOKEN_FILE`, then GitHub OIDC (`id-token: write` plus `MISE_TASK_CACHE_REMOTE_OIDC_AUDIENCE`). Prefer the env var over the global-only `task.cache.remote_token` setting.

### Correctness

Enabling `cache` is a correctness assertion: identical key material must yield equivalent logs and outputs. Do not cache tasks that depend on wall-clock time, randomness, mutable network responses, or undeclared files. Cache entries contain captured stdout/stderr and every declared output, so they are not secret-free. Give untrusted PR jobs read-only access and a separate namespace.

The key reaches other projects only through dependency tasks' keys; a workspace-graph edge adds nothing to it. When a task reads another project's files (e.g. a TypeScript client reading `../api/routes.json`), list them in its `sources`, or a cache hit restores a stale result.

A run is not stored when a source changed while it ran. Since 2026.12.4, with `task.source_freshness_hash_contents = true` a source rewritten with identical bytes (or changed and restored) no longer blocks storing. With the same setting (2026.12.6), a task in a uv workspace member that lists the workspace `uv.lock`/root `pyproject.toml` as `sources` is only made stale by lock entries that reach its own environment (the cache key still hashes both files whole).

On Linux, `cache = { enabled = true, audit = true }` uses `strace` to report undeclared reads/writes; it is advisory and needs `mise run --force` because cached tasks do not execute.

Since 2026.11.14 `cache = { enabled = true, sandbox = true }` enforces the declaration on Linux: the task runs in a sandbox derived from it (reads limited to `sources`, the defining config files, cached dependencies' outputs, and system paths; writes to its output directories plus a private `TMPDIR`; env limited to essentials, task `env`, `cache.env`, `global_env`, `pass_through_env`; no network). Undeclared access fails (`Permission denied`) instead of being cached. Outputs need a directory of their own (not shared with sources or the config file), or the task fails before starting. Widen with `allow_read`/`allow_write` (task keys or `--allow-read`/`--allow-write`; the paths, not contents, join the key) — tools mise did not install (e.g. `~/.cargo`) need an `allow_read`. `--task-cache off` does not disable it; on macOS and Windows mise warns and runs unsandboxed.

## Workspace Project Graph

mise can infer a provider-neutral project graph from ecosystem workspace metadata (node/pnpm/yarn/bun, cargo, uv, go, and since 2026.10.12 gradle). This is separate from `[monorepo].config_roots`: a project needs no `mise.toml` to appear in the graph.

```toml
monorepo_root = true

[monorepo]
config_roots = ["apps/*", "packages/*"]
```

```bash
mise tasks graph
mise tasks graph --explain   # which provider inferred each project, edge, and task
mise tasks graph --json
```

Since 2026.11.8 a root `package.json` with a `name` is a project for every package manager (npm and Bun too, not only pnpm/Yarn), so its `scripts` run like any other package's. Since 2026.12.6, with `node` in `task.auto_infer` and no workspace declared (no `pnpm-workspace.yaml` or `workspaces`), the root `package.json` and the `package.json` in each `[monorepo].config_roots` directory become projects, so their scripts run without adding `workspaces`; packages without a usable unique `name` are skipped with a warning. Imported scripts are never rendered as templates; one containing `{{`, `{%`, or `{#` is skipped with a warning.

Go edges (2026.12.1) come from `require` directives in a module's `go.mod` that name another `go.work` module (`// indirect` included); add imports without a `require` via overrides.

Override inferred values with `[monorepo.projects."node:@acme/web"]`; shared task defaults go in `[monorepo.task_defaults.<task>]`. `task.auto_infer` selects which ecosystems are inferred.

Gradle projects come from literal `include` directives in the root `settings.gradle(.kts)` (Gradle is never run); IDs are Gradle paths, so `:app` is `gradle::app` and the root project `gradle::`. Edges come only from literal `project(":lib")` references in a top-level `dependencies {}` block — add ones from `subprojects {}`, `allprojects {}`, or convention plugins with `depends_add`. Non-literal or conditional `include`s are an error.

If a provider cannot read its workspace (such as that Gradle error), `mise tasks graph` and `--affected` fail with it. Declaring any project in that provider's namespace under `[monorepo.projects]` (e.g. `[monorepo.projects."gradle::app"] root = "app"`) takes over: the error is ignored and the declared projects become the provider's whole contribution.

## Affected Tasks

```bash
mise run --affected build
mise run --affected --affected-base origin/main --affected-head HEAD test
mise run --affected --affected-explain --dry-run build
mise run --affected --affected-json build
mise run --affected --affected-committed build                          # ignore the working tree
mise run --affected --affected-uncommitted --affected-untracked build   # only what is not committed yet
```

mise selects projects owning changed paths, then follows reverse dependencies so downstream projects are included. Workspace-global paths and `task_config.global_inputs` select the whole workspace. Defaults are `HEAD~1`..`HEAD` locally; `MISE_AFFECTED_BASE`/`MISE_AFFECTED_HEAD` override, and GitHub Actions / GitLab MR metadata supply CI defaults.

Since 2026.10.6 a change is the committed `<base>...<head>` range **plus** staged/unstaged edits to tracked files and untracked, unignored files — the working tree counts only when the head revision is the checked-out commit. Naming any of `--affected-committed`, `--affected-uncommitted`, `--affected-untracked` (env `MISE_AFFECTED_COMMITTED`/`_UNCOMMITTED`/`_UNTRACKED`) limits selection to those sources; the working-tree flags error with a different `--affected-head`. Use `--affected-committed` in CI jobs that write untracked files before running `--affected`.

Selection refinements (2026.12.1):

- A changed file a project's config `include`s selects only the projects that include it (and nested ones).
- `[monorepo] affected_ignore = ["README.md", "LICENSE", "**/docs/**/*.md"]` (globs like `sources`, relative to the root) lists changed files that select no project; a file also in `task_config.global_inputs` still selects everything.
- A root workspace manifest that no project owns (`Cargo.toml`, `pyproject.toml`, `go.work`/`go.work.sum`, `package.json`/`pnpm-workspace.yaml`/`aube-workspace.yaml`) selects only that provider's projects (reason `workspace manifest`).
- `uv.lock` and `Cargo.lock` changes, like `pnpm-lock.yaml`, select only the members depending on a changed entry; if the change cannot be attributed, every project of that ecosystem is selected. Since 2026.12.6 freshness also ignores other members' lock changes for uv member tasks. When pnpm 11+ writes `pnpm-lock.yaml` as two YAML documents (2026.12.10), a change to the first one (pnpm itself and config dependencies) selects every Node project.
- `--affected-json` lists each task's transitive `dependencies` with their projects, so CI can restore caches or skip jobs another task already covers (empty with `--skip-deps`).

Since 2026.12.3 every task in an `--affected` run gets `MISE_AFFECTED=1`, `MISE_AFFECTED_BASE`, and `MISE_AFFECTED_HEAD` (the revision names, e.g. `origin/main`, not hashes) so a tool can narrow work itself (`vitest run --changed="$MISE_AFFECTED_BASE"`). A narrowed run looks like a full one, so give such tasks `outputs = []` and `cache = { enabled = false }`.

Since 2026.12.8 a matching task is also selected, whatever its project, when a task it `depends` on (directly or transitively) is affected — a test with `depends = ["//lib:build"]` runs after a change in `lib` — or when a changed file matches its `sources` (e.g. `../api/openapi.json`). Only files Git reports as changed match, so follow a generated or ignored file by listing its generating task in `depends`; `affected_ignore` files, attributed lockfiles and root manifests, and `sources` that use task arguments do not count. This selects the task and its dependents only, not the rest of its project; a config root with no manifest or `[monorepo.projects]` entry is not a project, but its tasks are selected the same way. In `--affected-json` such a task has an empty `projects` list and `reasons` (`changed-source`, `affected-dependency`, `changed-path`, `global-path`); `--affected-explain` prints the same.

Normal task dependencies expand after selection, so a selected task can still pull a prerequisite from an unchanged project.

## Upstream Dependencies

Inside a workspace, a `^` prefix in `depends` refers to the same task in upstream project dependencies. It is only valid in `depends`, not `depends_post` or `wait_for`. Missing upstream tasks are skipped.

```toml
[monorepo.task_defaults.build]
depends = ["^build"]
```

### Upstream Sources

A lockfile records a workspace member by path, not content, so listing `uv.lock`, `bun.lock`, or `Cargo.lock` in `sources` does not make a task stale when an upstream member's code changes: `--affected` selects the task and the up-to-date check then skips it. Since 2026.12.8 a `^` prefix on a `sources` glob applies it to every upstream project (direct and transitive); it needs `monorepo_root = true`:

```toml
[tasks.test]
run = "uv run --frozen pytest"
sources = ["src/**", "tests/**", "pyproject.toml", "../../uv.lock", "^src/**", "!^src/**/*_test.py"]
```

With upstream projects `packages/store` and `packages/model`, `^src/**` stands for `../store/src/**` and `../model/src/**` (`mise tasks info <task>` shows the expanded list). `!^` excludes from every upstream project and, like other exclusions, applies to the entries before it. Add entries such as `^lib/**` or `^pyproject.toml` for other layouts; one that matches nothing adds nothing. A project with no upstream projects drops its `^` entries (so templates and root task defaults can use them; if nothing is left in `sources` the task runs every time), and a change in which projects are upstream reruns the task. Not valid in `task_config.global_inputs` or `task_config.input_groups`.
