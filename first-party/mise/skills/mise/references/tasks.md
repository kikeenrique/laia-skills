# Tasks

Use this reference when defining, running, debugging, or optimizing mise tasks.

## Define Tasks

Simple inline tasks:

```toml
[tasks]
build = "npm run build"
test = "npm test"
```

Expanded task form:

```toml
[tasks.build]
description = "Build the project"
run = "npm run build"
```

Standalone file tasks can live in `mise-tasks/`, which is useful for real shell scripts with syntax highlighting and linting:

```text
mise-tasks/build
mise-tasks/test
```

A `[tasks.<name>]` block for a file task (`hello` matches `hello.sh` and `hello.js`; `"hello.sh"` matches one) adds metadata like `description`, `env`, `depends` and keeps the script. Adding `run`, `run_windows`, or `file` **replaces** the script: the file task stops existing under its own name.

## Task Templates

`[task_templates.<name>]` holds shared fields (`run`, `tools`, `env`, `depends`, `usage`, …); a task opts in with `extends` and overrides what differs. Templates alone are not runnable.

```toml
[task_templates.rust]
tools = { rust = "1.90" }
env = { RUST_BACKTRACE = "1" }
usage = 'flag "--release"'      # concatenated before the task's own usage

[tasks.check]
extends = "rust"
run = "cargo check"
```

File tasks use a header: `#MISE extends="rust"` (the script stays the command; the template's `run` is ignored).

Since 2026.10.14 `#MISE` headers accept every `[tasks.<name>]` property (now including `timeout`, `vars`, and the `deny_*`/`allow_*` sandbox keys) except `run`, `run_windows`, `file`, and `usage` (use `#USAGE` lines), which warn and are ignored. A property with the wrong type warns and is dropped, but a bad `confirm` or `deny_*` value is an error. In paranoid mode every project task file needs its own content-bound `mise trust <file>`.

Share usage flags across tasks with a `.usage.kdl` flagset: `#USAGE include file="../shared.usage.kdl"` then `#USAGE use "common"`. In file tasks, relative include paths resolve from the task file's directory, and `$NAME`/`${NAME}` env refs work (inherited env, `MISE_CONFIG_ROOT`, `MISE_PROJECT_ROOT`, `MISE_TASK_DIR`, `MISE_TASK_FILE` — not task `env`). TOML tasks use `include file="{{ config_root }}/shared.usage.kdl"`.

Lua file tasks (`#!/usr/bin/env lua`) use `--MISE` and `--USAGE` comment headers (2026.11.8).

Keep `#USAGE` lines in one block (only `#USAGE`, `#MISE`, and empty `#` lines); since 2026.12.5 a `#USAGE` line after a blank line, other comment, or code is ignored with a warning, so declare all subcommands there, above their functions.

Trust (2026.11.16): for a project task, listing, completion, `--help`, `mise tasks info/deps/validate` read the files a usage spec `include`s (or an `output`'s `schema file=`) only once the project is trusted, never in safe mode; `mise run` still reads them. Shell completion never prompts for trust and leaves out commands in a `file` script's `#USAGE` spec (`complete run=`, `choices env=`) until the project (in paranoid mode, the script itself) is trusted. Since 2026.12.9 a config file trusted only because `mise use` or `mise set` wrote it does not make the project trusted for templated task files or ones listing `secrets` (run `mise trust`), and for an untrusted project mise fetches an HTTP(S) remote task file without the netrc login (`git::` files use Git's own credentials).

## Run Tasks

```bash
mise run build
mise r test
mise run --all              # interactive selector across the whole monorepo
mise run --multi            # checklist picker (2026.11.6): Space checks, / filters, Enter runs them as with :::
mise run --no-global        # picker without global-config/~/.config/mise/tasks tasks; --global lists only them (2026.11.14, also with --all/--multi)
mise run --global fmt       # 2026.12.8: the flags also pick which task a name means (and what completion offers); put them before the name
mise tasks                  # task.ls_global = false (2026.11.16) hides global tasks here; --include-global shows them
mise tasks -a               # --all (2026.10.15); `mise tasks list` is an alias for ls
mise tasks deps --compact
mise tasks validate
mise tasks plan [--json] build       # experimental (2026.12.8): every task call a run would make; runs nothing
mise --jobs 1 run test
mise run --timeout 5m build
mise run --tag lint                  # every task tagged lint (2026.11.2); also `mise tasks ls --tag lint`
mise run --report-file report.json test   # JSON result per task (2026.11.2)
mise run --at main test              # run at another git revision (2026.11.2)
mise tasks history --summary [--json]     # runs, failures, median duration per task (2026.11.3)
mise run --retry 2 test              # experimental (2026.12.9): rerun a failed task's commands, see Retry, Shard, Matrix
mise run --shard 2/4 test            # experimental (2026.12.10): one slice of the task's `shard` files
mise run --matrix node=20,22 test    # experimental (2026.12.9): once per tool version; put it before the task name
mise run --on devbox build           # experimental (2026.12.10): run the commands on another machine over SSH
```

`mise run` activates tools and env vars from mise config before executing.

- **Tags**: `tags = "lint"` or `tags = ["test", "slow"]` on a task (`#MISE tags=[...]` in file tasks; templates add theirs). `--tag` with no task name picks from every task; with a name or pattern it keeps matching tagged tasks and fails when none match. Repeat `--tag` for OR. Put it before the task name; in a monorepo add a pattern such as `'//...:**'`. `mise tasks ls --json` includes `tags`.
- **Run report**: `--report-file <path>` (or `MISE_TASK_REPORT_FILE`) writes JSON when the run ends — passed, failed, Ctrl-C, or `--timeout` — with each task's `status` (`passed`, `failed`, `cancelled`, `skipped`, `cached`, `not_run`, and since 2026.12.9 `flaky` for a task that failed and then passed on a retry), `exit_code`, and timings; top-level `status` is `passed`/`failed`/`cancelled`/`timed_out`. Not with `--dry-run`. Since 2026.12.9 each task also has `lock_wait_ms` (time spent waiting for its `lock`, included in `duration_ms`; `0` when it did not wait, `null` when it never started) and `attempts` (how many times its commands started; `null` for a skipped or cached task); a matrix cell has a `matrix` object such as `{ "node": "20" }`.
- **`--at REV`** checks the revision out into a temporary detached git worktree, runs the tasks there with that revision's config and tools, and removes it afterwards. Ignored files (`node_modules/`, `.env`) are absent; prepare them with `--at-setup 'cp -R "$MISE_RUN_AT_SOURCE/node_modules" .'`. It needs the main checkout trusted and never trusts the config at REV itself (always refused in paranoid mode). Since 2026.11.15 the worktree lives under mise's state directory (readable only by the user), config above the worktree does not apply, and REV's submodules are initialized only when the directory run from (or a parent in the repo) is trusted in the main checkout — never in paranoid mode.
- **History**: each task run's arguments (redacted), duration, and outcome are kept per project under `$MISE_STATE_DIR/task-history/` (`task.history = false` stops recording; `task.history_limit`, default 20 per task). The median helps pick which checks are cheap enough to run. Since 2026.11.7 the same summary is the `history` field of `mise tasks info <task> --json` and of each task in `mise tasks ls --json` (`null` if never run), e.g. `.history | {median_ms, last_status}`. Since 2026.11.10 `mise tasks ls --json` also includes each task's `cache`, `lock`, and `skip_if`.
- **Global scope** (2026.12.8): `mise run --global <task>` runs the global task even when the project has one of the same name; `mise run --no-global <task>` fails if the project has none. Only the name lookup changes (dependencies resolve as usual), and after the task name `--global` is an argument to the task. Handy as aliases: `alias mrp='mise run --no-global'`.
- **Plan** (2026.12.8, needs `experimental = true`): `mise tasks plan <task> [args]… [::: <task> …]` takes what `mise run` takes and prints each call the run would make — the task, its `depends`, and the tasks its `run` starts — with `dir`, rendered `sources` (plus the files they match now), and `outputs`. Unlike `mise tasks deps` it knows the arguments, so `{{usage.*}}` templates are rendered. No task runs and no tool is installed, but config loads as usual (`[env]` and templates are evaluated). It does not check freshness: tasks the run would skip are listed too. `--json` gives `version` (`1`), `config_files`, `roots`, `tasks` (`id`, `name`, `args`, `env`, `phase`, `skipped`, `config_source`, `dir`, `sources`, `outputs`, `unresolved`), and `edges` (`from`, `to`, `kind` = `depends`/`depends_post`/`wait_for`/`run`); check that every `unresolved` list is empty before relying on the plan being complete.
- **Task CRUD**: `mise tasks add` (`--env local`, `--global`, `--path` pick the file), `mise tasks set` (change fields), and `mise tasks rm` (2026.10.25) all take `--json` and `--dry-run`. Replacing an existing task with `tasks add` should pass `--force`; without it, it warns from 2027.5.0 and is refused from 2028.5.0.

## Output Style vs Verbosity

These are two independent axes:

- **Style** — `task.output` setting, `--output`, `MISE_TASK_OUTPUT`, or a per-task `output`. Values: `prefix` (default), `interleave`, `keep-order`, `replacing`, `timed`, `summary`.
- **Verbosity** — `task.quiet`/`task.silent` settings, `--quiet`/`--silent`, or per-task `quiet`/`silent`.

They combine: `--output prefix --quiet` keeps task-name prefixes while hiding mise's own messages. `--quiet` no longer forces un-prefixed output — use `--output interleave --quiet` for that. `--jobs 1` already forces `interleave`.

```toml
[settings]
task.output = "interleave"
task.quiet = true
```

The default style is chosen once per run, from the tasks named and their dependencies: `prefix` when they run in parallel, `interleave` for a single task. Tasks a `run` step starts (`{ task = ... }`, `{ tasks = [...] }`, `{ parallel = [...] }`) do not count, so `mise run ci` with `run = [{ tasks = ["lint", "test"] }]` prints their lines unlabelled and mixed. To label them, pass `--output prefix`, set `task.output = "prefix"`, or set `output = "prefix"` on `lint` and `test` (`output` on `ci` reaches only its own `parallel` scripts, not the named tasks it starts).

`summary` (2026.11.2) holds each task's output until it ends, then prints `[test] passed in 2.1s` for a pass or everything it printed for a failure (last 64 KiB per task). It suits CI logs and coding agents — set `MISE_TASK_OUTPUT=summary` in an agent's environment. Long-running tasks (dev servers, watchers) print nothing until they exit; give them `output = "interleave"`.

`task.logs = true` (2026.11.3; `MISE_TASK_LOGS=1`, off by default) keeps each task's last combined output (up to 4 MiB, redacted) so output hidden by `replacing`, `timed`, `silent`, or `summary` can be read without rerunning: `mise tasks log test` (`--path` prints the location). `raw`/`interactive` tasks, and `interleave` tasks with nothing to redact, leave no log.

The `quiet` *value* of `output` is deprecated (warns from mise 2026.9.3, removed 2027.9.3); combine `interleave` with a quiet option instead. All flat `task_*` settings are deprecated in favour of the `task.*` table.

## Task Shell

Set a config-scoped default shell without touching global settings:

```toml
[task_config]
shell = "bash -c"
cascade = true    # also apply to descendant config roots
```

A task's own `shell` wins. When the shell is PowerShell, mise passes `-NoProfile` so a profile cannot shadow the task's tools; `windows_powershell_no_profile = false` opts out.

`shell = "mise"` (2026.12.10, needs `experimental = true`) runs the script with mise's built-in shell (`deno_task_shell`), so one sh-style script works on Windows, macOS, and Linux without bash. Set it on a task, in `[task_config]`, as `#MISE shell="mise"` in a file task, or for one run with `mise run --shell mise build`; the value is exactly `mise`, and the `*_default_inline_shell_args` settings do not accept it.

```toml
[tasks.build]
shell = "mise"
run = "rm -rf dist && mkdir -p dist && FOO=1 cargo build && cp target/*.wasm dist"
```

It is a subset of `sh`: `;`, `&&`, `||`, `&`, pipes, one redirect per command, `NAME=value`, `export`, `$NAME`, `$(...)`, globs, subshells, `set -e`, `set -o pipefail`, and its own `cat`, `cd`, `cp -r`, `echo`, `head -n`, `mkdir -p`, `mv`, `pwd`, `rm -rf`, `sleep`, `test`, `xargs`. Anything else (`ls`, `grep`, `sed`, `touch`) must be a program on `PATH`. `if`/`case`/`for`/`while`, here-documents, `$$`/`$#`/`$*`, and two redirects on one command are parse errors; `${NAME}` and `${NAME:-default}` stay literal text (write `$NAME`), `$@`/`$1` are not set (arguments are appended to the script), and `$((…))` and `name() {…}` do not work. Use `shell = "bash -c"`, a shebang, or a file task for scripts that need those.

## Dependencies

```toml
[tasks.build]
run = "npm run build"

[tasks.test]
depends = ["build"]
run = "npm test"
```

Dependencies can include args or env:

```toml
[tasks.test]
depends = [
  { task = "setup", env = { NODE_ENV = "test" } }
]
run = "npm test"
```

A shared dependency runs once only when name, arguments, and `env` all match: `build` and `build --release` are separate runs, even when `mise run build --release` meets another task's plain `build`. Forward the arguments to get one run: `depends = ['build {% if usage.release %}--release{% endif %}']`.

Depend on every loaded task with a tag (2026.11.10; also in `depends_post` and `wait_for`). A list matches any of the tags; with `task` as well, only matching tasks that have the tag. It fails when nothing matches unless `optional = true`, does not load other monorepo projects, and a task never depends on itself:

```toml
[tasks.ci]
depends = [{ tag = "lint" }, { tag = ["test", "slow"] }]
```

Use `depends_post` for follow-up tasks and `wait_for` for optional coordination with tasks that may already be running. Since 2026.12.3, when a run fails mise still runs the whole `depends_post` cleanup owed by every task that started, at any depth, to the end; a cleanup task whose own `depends` fail is skipped (unless `--continue-on-error`).

Set `optional = true` on a structured dependency so a name or pattern that matches nothing is not an error (an invalid pattern still is):

```toml
[tasks.test]
depends = [{ task = "//...:test", optional = true }]
```

The object form of `confirm` can relabel the answers (templated like the message; piped `y`/`n` and `--yes` still work):

```toml
[tasks.deploy]
confirm = { message = "Deploy to production?", yes = "Deploy", no = "Cancel", default = "no" }
```

`lock` (2026.11.0) makes runs that share a resource take turns — useful when several agents or terminals run tasks in separate worktrees:

```toml
[tasks.test]
run = "pytest"
lock = "shop-test-db"                  # a name is shared machine-wide, across projects: make it specific

[tasks."e2e:ios"]
lock = ["ios-simulator", "shop-test-db"]
run = "./scripts/e2e-ios.sh"

[tasks.migrate]
lock = true                            # one run at a time across this repo's worktrees
run = "./scripts/migrate.sh"
```

Locks are taken after dependencies finish and only when the task actually runs (not when skipped or cached), held until its last command ends, and released even if mise is killed. A waiting task gives up its `--jobs` slot and reports the holder. Limit the wait with `task.lock_timeout` or `mise run --lock-timeout 5m`; `timeout` starts once the locks are held. Commands see them in `MISE_TASK_LOCKS`. `false` or `[]` turns off a lock a template sets. Since 2026.11.10 lock names render templates, so `lock = "{{config_root}}/package-lock.json"` is shared only within that project.

Locks with several slots (2026.11.10) model a limited resource such as CPU: size the pool once per machine in the global config (runs that disagree on the size can exceed the smaller one), and let each task take `count` slots, all or none:

```toml
# ~/.config/mise/config.toml   (or: mise settings set task.lock_pools.cpu 8; MISE_TASK_LOCK_POOLS=cpu=8,gpu=1)
[settings.task.lock_pools]
cpu = "8"                              # whole numbers as strings

# mise.toml
[tasks.test]
lock = [{ name = "cpu", count = 4 }, "test-db"]
```

`MISE_TASK_LOCKS` then lists each held slot (`cpu,cpu:2,cpu:5,cpu:6`), so a task can pick a per-slot database or port. A `count` above the pool takes all of it; waiters are not queued, so a stream of small tasks can starve a large one. A nested task needing more slots than its parent holds fails. `{ name = "xcode", if_pool = true }` (2026.11.11; combines with `count`) takes the lock only on machines whose `task.lock_pools` declares that name and runs without it elsewhere, so other machines don't serialize on an exclusive lock. A locked non-`interactive` task cannot prompt for secrets; prefer per-worktree daemons when each worktree can have its own copy of the resource.

`confirm` guards only the task's own `run` command. Dependencies run before the confirmation prompt unless you model them as `run = [{ task = "..." }]` or put `confirm` on the dependency tasks too.

## Structured Runs

Use `run` arrays to combine commands and task references:

```toml
[tasks.ci]
run = [
  { task = "lint" },
  { tasks = ["test:unit", "test:integration"] },
  "echo done"
]
```

`{ parallel = [...] }` (2026.12.0) runs scripts in parallel without a task each; they share the task's dir, `env`, `tools`, `shell`, `secrets`, `usage`, sandbox, and `sources`/cache entry, are named `[check#1]` (the label is printed only in styles that label lines, such as `prefix`; see [Output Style vs Verbosity](#output-style-vs-verbosity)), are limited by `jobs`, and one failure stops the others (unless `--continue-on-error`). Task arguments without a `usage` spec are appended to the last plain script only, never to parallel ones:

```toml
[tasks.check]
run = [
  { parallel = ["cargo fmt --check", "cargo clippy"] },
  { parallel = ["cargo test", "cargo doc"] },
]
```

## Task Env And Tools

Task-specific env does not automatically pass to dependencies:

```toml
[tasks.test]
env.NODE_ENV = "test"
tools.node = "22"
run = "npm test"
```

`enable_tools = ["shellcheck"]` on a task (2026.12.10) runs it with only those tools of `[tools]` on `PATH` (plus its own `tools`, its matrix tools, and `mise run --tool`), and only they enter its cache key, so a new version of a tool the task does not use leaves its cached result valid. Name tools as `[tools]` does (`shellcheck` does not match `aqua:koalaman/shellcheck`; mise warns on a name that matches none), list a runtime another backend needs (`node` for `npm:prettier`), and keep the versions in another file than the one defining the task (a `conf.d` file, `.tool-versions`), because the defining file is part of the key. It does not apply to dependencies, and a tool reachable through shims or the inherited `PATH` can still run.

`mise_env = "test"` on a task (2026.12.17; comma-separate several, not a template) gives it the `env`, `vars`, and `tools` of `mise.test.toml` without passing `-E`. It replaces an environment selected with `-E`/`MISE_ENV`, does not reach dependencies, and does not apply tasks or `[settings]` from that file. Setting `MISE_ENV` in the task's `env` does not do this: the config files are already chosen by then.

A parent config's task with `dir = "{{ cwd }}"` gets the `[env]` of the project it is invoked from, as `mise env` shows there. Before 2026.12.20 it got the parent's when invoked from a subdirectory without a config of its own.

To keep tools that only global or system config declares out of a project's tasks, so a script that needs an undeclared tool fails for everyone alike (2026.12.16; the closest project config that sets it wins, daemons are not limited, no effect in global config):

```toml
[task_config]
project_tools_only = true
```

`packages = { sqlite = "*" }` on a task (2026.12.15, experimental) gives it native libraries, and `mise run --flake <task>` runs it in a local Nix flake's dev shell (`[flake]` in `mise.toml` does so for every task, 2026.12.19); see Nix Tools, Flakes, And Native Libraries in [dev-tools.md](dev-tools.md).

## Retry, Shard, Matrix

All three are experimental (`experimental = true` or `MISE_EXPERIMENTAL=1`).

```toml
[tasks.test]
run = "cargo test"
retry = 2                                   # 2026.12.9: up to 3 attempts in all

[tasks.e2e]
shard = ["tests/**/*_test.py", "!tests/fixtures/**"]   # 2026.12.10: patterns like `sources`
run = "pytest $MISE_SHARD_FILES"

[tasks.unit]
run = "npm test"
matrix = { node = ["20", "22", "24"] }      # 2026.12.9: one run (cell) per combination of tool versions
```

- **`retry`**: each attempt reruns every command from the first with the same env, secrets, and `lock`; `timeout` applies per attempt, `mise run --timeout` to all of them. A task that fails then passes is `flaky`: it counts as passed, mise prints which attempt passed and lists flaky tasks at the end. `mise run --retry N` replaces every task's `retry` for one run (`--retry 0` turns retries off). Not retried: a task stopped by Ctrl-C, `--timeout`, or another task's failure; an `interactive` task; and a task whose `run` starts other tasks (those retry by their own `retry`).
- **`shard`**: `mise run --shard K/N test` gives the task its slice in `MISE_SHARD_FILES` (one path per line, relative to the task's dir) and `MISE_SHARD` (`2/4`). Files are sorted by path and dealt out in turn, so every CI job computes the same slices (not balanced by duration). An empty slice skips the task; patterns matching no file at all fail the run. Tasks without `shard` (dependencies included) run in full in every shard. A shard run ignores source freshness and the artifact cache. It composes with `--affected`. An unquoted `$MISE_SHARD_FILES` also splits on spaces: for such paths use `printf '%s\n' "$MISE_SHARD_FILES" | tr '\n' '\0' | xargs -0 pytest`. Without `--shard` the variable is unset and the task runs as usual.
- **`matrix`**: cells run as separate tasks (parallel up to `--jobs`, labelled `[unit node@20]`), each with the task's tools and the cell's versions in place; versions are requests as in `[tools]` and missing ones are installed first. Each cell gets `MISE_TASK_MATRIX` (`node@20 pnpm@9`) and its own cache entry; cells share the working directory, so name written files per cell or use `--jobs 1`. Dependencies run once, before any cell. `mise run --matrix node=22 unit` reruns one cell, replaces the listed versions, or gives a task without `matrix` one (repeat the flag for more tools; it applies to the named tasks, not their dependencies). `mise run --matrix-json unit` prints `{"include":[{"node":"20"},…]}` for GitHub Actions' `strategy.matrix`, each job then running `mise run --matrix node=${{ matrix.node }} unit`. In a template, a task's `matrix` replaces the template's.

## Remote Execution

Experimental (2026.12.10, `experimental = true`): `mise run --on <host> build` runs the task's commands on another machine over SSH. `<host>` is a `[bootstrap.remote.hosts]` inventory name or an SSH destination (`ci@build.example.com`); the local machine must be Linux or macOS, the host a POSIX system (no Windows).

- mise sends only the files the task's `sources` select, the loaded project config files and their `mise.lock` (with its `.mise/locks/` graphs since 2026.12.11), and the direct dependencies' declared `outputs`, into a temporary directory removed when the run ends; it brings back the task's declared `outputs` (replacing them locally). Every task of the run, dependencies included, needs `sources`; a file the task reads but does not declare is missing on the host.
- The host's mise (uploaded for the run unless the inventory host sets `install_mise` and friends) installs the project's tools there, honoring the lockfile, and runs `[deps]` providers from the sent files. Global-config tools are not available.
- The shell environment is not sent, except variables named in `cache.env`; `[env]` and templates are rendered on the host; secrets and `pass_through_env` are not forwarded.
- Freshness, the artifact cache, `skip_if`, and `confirm` are checked locally first, so an up-to-date or cached task opens no connection; a result from the host is not stored in the artifact cache. On a host with another OS or architecture mise warns once: the outputs that come back are the host's.
- Refused before connecting: tasks with `raw`, `interactive`, `secrets`, `matrix`, `daemons`, or a `run` entry that starts tasks or `parallel` scripts (make them dependencies); global tasks or sources outside the project; a dependency given env (`depends = ["MODE=release build"]`); and `--raw`, `--secrets`, `--shell`, `--tool`, `--flake` (or `MISE_FLAKE`), and the `--allow-*`/`--deny-*` flags. A project's `[flake]` shell is prepared on the host from the files sent. `--dry-run` connects to nothing.

## Daemons

Experimental (`experimental = true`, and [pitchfork](https://pitchfork.jdx.dev/) must be installed). `[daemons]` declares long-running processes — service presets such as PostgreSQL or Redis, a `run` command, or an existing `task` — and a task can require them:

```toml
[daemons]
postgres = "18"            # preset; exports DATABASE_URL and keeps data between runs

[daemons.api]
run = "exec npm run dev"
ready_port = 3000

[tasks.dev]
daemons = "postgres"
run = "npm run dev"
```

Presets: `postgres`, `redis`, `cockroachdb`, `nats`, `spicedb` (local-development auth only). Useful keys:

```toml
[daemons.postgres]
preset = "postgres"
version = "18"
port = "auto"               # default port in the main checkout, derived offset in linked worktrees
data_dir = ".data/postgres" # per-checkout data instead of $MISE_STATE_DIR (gitignore it)

[daemons.db]                # share one server across checkouts, separate database each
provider = "local-postgres" # defined in global config as [daemon_providers.local-postgres]
```

Named preset ports are exported as `<DAEMON>_<PORT_NAME>` (e.g. `CRDB_HTTP_PORT`). Since 2026.10.24 a named port can be allocated per worktree with its own base, `ports.http_port = { auto = true, base = 27000 }` (omit `base` for the preset's default; `stride` defaults to 1); keep each daemon's and port's base at least 512 apart, since overlapping ranges can still collide across checkouts (starting a daemon does check its ports, named ones included, against daemons other checkouts are running, and the error names the checkout holding the port).

Since 2026.11.6 custom `run`/`task` daemons can declare named ports too (each allocated one needs a `base`); they are exported as `<DAEMON>_<NAME>_PORT` before the daemon starts, so `mise env`/`mise exec` see them:

```toml
[daemons.stack]
run = "docker compose up"
ports.app = { auto = true, base = 8080 }   # STACK_APP_PORT
ports.db = { auto = true, base = 5432 }    # STACK_DB_PORT

[env]
DB_PORT = "{{ env.STACK_DB_PORT }}"
```

A daemon the proxy does not serve (`proxy = false`, no `port`, or a hostname collision) can declare its address with `url` (2026.11.14, pitchfork 2.36.0+), a template seeing only `port`, `ports`, and `name`; mise exports it as `<NAME>_URL`:

```toml
[daemons.cache]
run = "exec redis-server --port $PORT"
port = 6380
proxy = false
url = "redis://127.0.0.1:{{ port }}/0"   # exports CACHE_URL
```

`--quiet`/`--silent` on `mise daemons start` or `mise run` hide a daemon's startup log lines (2026.11.7).

Container daemons (2026.10.24) run an image with Docker or Podman instead of a tool mise installs; `image` cannot be combined with `run`, `task`, or `preset`:

```toml
[daemons.postgres]
image = "postgres:18"
port = { auto = true, base = 5432 }    # host port follows the worktree; container keeps 5432
env = { POSTGRES_PASSWORD = "dev" }
data_mount = "/var/lib/postgresql"
ready_cmd = "{{ runtime }} exec {{ container }} pg_isready -U postgres"
proxy = false                          # not HTTP
```

Other keys: `command`, `container_port`, `ports`, `volumes`, `data_dir`, `runtime` (`auto`/`docker`/`podman`), `runtime_args`. Global providers support the postgres, cockroachdb, and nats presets and are managed with `mise daemons providers ls/start/stop/restart <name>`.

Since 2026.12.4 mise uses a pitchfork already on `PATH` (or in an installed tool's bin dir) and installs the latest only when there is none, unless `[tools]` requests a version. A preset now gives up after 5 minutes of failing `ready_cmd` (set `ready_cmd = { run = "...", timeout = "15m" }`; providers use `ready_timeout = "15m"`); a custom daemon's check has no deadline unless given one. `mise daemons prune` also drops the PostgreSQL/CockroachDB database a shared provider created for a deleted checkout (not ones with an explicit `resource`; the provider must be running and, for PostgreSQL, have no client connected). In a monorepo, a daemon's `task` is named as `mise run` would in its project (`dev:core`, `//other/project:dev:core`).

`main_checkout = true` (2026.12.8) on a daemon runs one instance for all of a repository's Git worktrees, in the main checkout — for a daemon too expensive to run per worktree, such as a database with a large restored dataset:

```toml
[daemons.postgres]
preset = "postgres"
version = "18"
port = "auto"
main_checkout = true        # linked worktrees use the main checkout's daemon: one process, port, data dir
```

In a linked worktree, `mise daemons start/stop/restart/status/logs` act on that shared daemon (so `stop` stops it for every worktree), the worktree gets the same variables (`PGPORT`, `DATABASE_URL`), and `depends`, a task's `daemons`, and `[daemon_groups]` name it as usual. The declaration that runs is the main checkout's (its `mise.local.toml` included): it must declare a daemon of the same name and its config must be trusted. `mise daemons prune` leaves it running; a worktree of a bare repository has no main checkout, so mise warns and runs the daemon per worktree. Keep each worktree's data apart yourself (database or key prefix), or use a shared provider, which does that.

A daemon removed from config stays in `mise daemons ls` while pitchfork still knows it: stop it, run `mise daemons register`, then `pitchfork clean` (its data is kept).

Daemons that share keys can extend a template (2026.12.16), from the project, a parent, or global config. The daemon's keys replace the template's, while `env`, `ports`, and `options` merge by key; `extends`, `project`, `provider`, and `resource` are not allowed in a template. A container's `init` commands can use `{{ runtime }}`, `{{ container }}`, and `{{ image }}`:

```toml
[daemon_templates.registry]
port = { auto = true, base = 5432 }
proxy = false
ready_cmd = "{{ runtime }} exec {{ container }} pg_isready -U postgres"

[daemons.db]
extends = "registry"
image = "registry.example.com/team/db:3"
```

- `hooks = { on_ready = "mise run seed" }` passes through to pitchfork and runs each time the daemon becomes ready.
- `proxy = "@"` (2026.12.17, pitchfork 2.39.0+) serves a daemon at its checkout's own address, with no daemon label in the hostname. `[daemons_settings] label = "billing"` (pitchfork 2.41.0+) in several projects puts their daemons under one hostname (`api.billing.localhost`).
- Since 2026.12.16 `depends` may name a daemon inherited from a parent config, and a worktree inside the main checkout no longer inherits that checkout's daemons, except `main_checkout = true` ones.

`mise run dev` starts and waits for the daemon, which keeps running after the task exits. To stop it when the run ends (2026.12.16; older mise rejects the table form), write `daemons = [{ name = "api", stop = "after" }, "postgres"]`: `api` stops after the whole run, `depends_post` included, but only if a run started it for that (one you started yourself stays up) and nothing else still needs it. Since 2026.12.20 overlapping runs that ask for `stop = "after"` share the daemon, also across worktrees with `main_checkout`, and the last to finish stops it; before, the run that started it stopped it under the others. An overlapping run that requires it without `stop = "after"` keeps it up. All the runs need 2026.12.20 or later. A task with `daemons` and no `run` only starts them (`[tasks."db:start"] daemons = ["postgres", "redis"]`; `mise tasks validate` accepts it since 2026.12.10). Manage them with `mise daemons ls/start/stop/logs/urls`. See the Daemons doc in [sources.md](sources.md) for presets, `[daemon_groups]`, `[daemons_settings]`, and per-worktree URLs.

## Incremental Tasks

Use `sources` and `outputs` to skip work when inputs did not change:

```toml
[tasks.build]
run = "npm run build"
sources = ["src/**/*.ts", "!src/**/*.test.ts", "package.json"]
outputs = ["dist/**"]
```

If a dependency with `sources` reruns because its inputs changed, dependent tasks rerun too. Since 2026.12.6 that holds even when the dependency ran in an earlier `mise run` (the first run after upgrading reruns such tasks once), and with `task.source_freshness_hash_contents = true` a task whose `sources` cover all of a dependency's `outputs` is judged by those files' contents instead: a dependency that rewrites identical bytes leaves it fresh. Since 2026.12.4 that setting also lets the artifact cache store a run whose sources were rewritten unchanged.

A config file that only provides an inherited `[env]` value does not make a task stale: a task in `packages/api/mise.toml` that depends on the root's `[env]` needs `"../../mise.toml"` in its `sources`.

`sources` and `outputs` can use parsed usage values, resolved per invocation: with `usage = 'arg "<target>"'`, write `sources = ["src/{{usage.target}}/**"]` and `outputs = ["dist/{{usage.target}}"]`.

Source exclusions use the same `!` convention as gitignore and watchexec. Entries are evaluated in order, so later positive entries can re-include a path. Escape a literal leading bang as `"\\!important.txt"` in TOML.

The entry `!@gitignore` (2026.11.10) drops what git ignores from the entries before it; later entries can re-include, e.g. `sources = ["pkg/**", "!@gitignore", "pkg/dist/**"]`. It reads the repo's `.gitignore` files and `.git/info/exclude`, not the global `core.excludesFile`; tracked files stay sources, and outside a git work tree it excludes nothing. Since 2026.12.10 mise does not walk into a directory git ignores when no positive entry follows `!@gitignore`, so `["**/*.png", "!@gitignore"]` stays fast next to a large `node_modules`; with a positive entry after it (or on older mise) ignored directories are still walked, so add `!**/node_modules/**` for large ones.

`{{ task_source_files(only_changed=true) }}` narrows a run to sources written since mise last considered the task up to date — useful for linters. A failing run does not advance the baseline, and the filter never narrows to nothing.

For state no file records, `skip_if` (2026.10.10) runs a shell command before the task (after `depends`, before `confirm`, in the task's dir/shell/env/sandbox, no stdin, output discarded, no `secrets`); exit 0 skips the task as successful, anything else runs it. It takes templates and task args, works in file tasks as `#MISE skip_if="..."`, is bypassed by `mise run --force`, and a command that cannot start or times out fails the task. A skipped task does not count as having done work, so dependents with fresh `sources` still skip.

```toml
[tasks.setup]
skip_if = "examplectl workspace show"
run = "examplectl workspace init"
```

Outside a monorepo root, `mise run --affected 'test:*'` (2026.11.3) runs only the matching tasks whose `sources` include a file changed in Git (same `--affected-base`/`--affected-head` defaults, `HEAD~1`..`HEAD` plus uncommitted and untracked files); a change to the task's config file or `file` script also counts, and a task without `sources` always runs. `--affected-explain --dry-run` shows why each task was or was not picked; `--affected-json` prints the reasons. Under `monorepo_root = true` it still selects projects instead (see [workspaces-and-caching.md](workspaces-and-caching.md)).

For content-addressed reuse of results across input switches and deleted outputs, see the experimental artifact cache in [workspaces-and-caching.md](workspaces-and-caching.md).

## Monorepo Tasks

Basic monorepo tasks are stable. Declare the root and its project directories:

```toml
monorepo_root = true

[monorepo]
config_roots = ["packages/frontend", "packages/backend", "services/*"]
```

```bash
mise //packages/frontend:build
mise //...:test
mise '//packages/frontend:*'
mise :build          # current config root
```

Shorten a deep root with `[monorepo.path_aliases]`, e.g. `"123" = "foo/bar/baz/abc/123"`, so `mise run //123:build` works (single segment, must point at a listed config root; the full path stays canonical).

Dependency paths starting with `./` resolve relative to the task that declares them, so `depends = [{ task = "./...:test", optional = true }]` matches the current project and its descendants. The workspace graph, `--affected`, and upstream `^` dependencies are in [workspaces-and-caching.md](workspaces-and-caching.md).

## Watch

Use `mise watch` for rebuild loops. Add explicit `sources` to make watching and incremental checks precise.

```bash
mise watch build
mise watch build --glob 'src/**/*.ts'
mise watch serve --watch src --exts ts --restart
```

`mise watch` uses task `sources` by default and follows dependency sources for watched tasks. `--no-vcs-ignore`, `--no-project-ignore`, and `--no-global-ignore` widen what is watched. Extra flags are passed through to watchexec, so check `mise watch --help` for the installed version. Tasks joined with `:::` share one watcher: a change to any of their sources reruns all of them (each still up-to-date checked); run a separate `mise watch` per task to watch them independently.

For scripts and agents that must block until a file changes, `mise watch test --once` (2026.10.25) runs nothing at start, waits for a source change, runs the task once, and exits with its status (implies `--postpone`; exits 1 if watchexec stops first). To keep watching but stop at the first failure, use `--exit-on-error` without `--once`.

## OpenTelemetry

Experimental. Export traces of `mise run` (a root span with setup such as tool installs, plus per-task and monorepo-root spans) to any OTLP collector:

```toml
[settings]
otel.enabled = true   # MISE_OTEL_ENABLED
otel.logs = true      # optional: also ship task stdout/stderr as OTLP logs (privacy boundary)
```

Since 2026.12.4 task spans on Linux and macOS carry `mise.task.cpu.user_time`, `mise.task.cpu.system_time` (seconds), and `mise.task.memory.peak_rss` (bytes, the largest single process); compare CPU time with span duration to tell waiting from computing. Configure the endpoint with standard variables such as `OTEL_EXPORTER_OTLP_ENDPOINT=http://localhost:4318`; without `otel.enabled`, mise ignores them. Since 2026.10.5 exporting requires `experimental = true`, as do `git::` remote task files (`file = "git::..."`) and `git::`/`oci::` entries in `task_config.includes`: `mise run` refuses them, while `mise tasks ls/info` show the task with a warning, and gated includes are skipped. Since 2026.10.11 a remote task file (`file = "https://..."` or `git::`) whose `#MISE` headers contain template syntax needs the naming config trusted before `mise tasks ls/info/validate` render it; untrusted, they fail with `Config files in … are not trusted`. Plain headers still list without trust.

Since 2026.11.4 `task_config.includes` (and config `include`) also accept `zip::https://…/shared-tasks-1.0.0.zip`: the archive is unpacked and loaded like a local task directory (shebang files made executable). Use a versioned URL — a cached download is reused for the same URL unless `task.remote_no_cache` is set.

## Secrets

Experimental (`experimental = true`, fnox 1.39.0+). A project names [fnox](https://github.com/jdx/fnox) as its secrets source, and each task receives only the keys it lists, only while it runs; output is redacted:

```toml
[secrets.fnox]          # project config only; optional profile = "dev"

[tasks.deploy]
depends = ["build"]                          # build receives nothing
secrets = ["DEPLOY_KEY", "DATABASE_URL"]     # also #MISE secrets=[...] in file tasks
run = "./deploy.sh"                          # read $DEPLOY_KEY; never put secrets in run

[tasks.migrate]
env.PGURL = "postgres://app:{{ secrets.DB_PASSWORD }}@db/app"   # only allowed in task env values
run = 'psql "$PGURL" -f schema.sql'
```

```bash
mise secrets ls [--json]                     # keys, scopes, and granted tasks; never values
mise run --secrets STRIPE_KEY deploy         # one-off grant to the named tasks, not their deps
mise run --secrets-all deploy
mise x --secrets GH_TOKEN -- gh release list # nothing is injected without the flag
```

Tasks that list secrets need trusted config, ignore `raw` (unless `raw`/`interactive` is set on the task, which disables redaction), are not artifact-cached, cannot be remote tasks, and are refused from hooks, daemons, `mise bootstrap`, and safe mode. Since 2026.11.12 tasks in global config may list secrets too, and a task that names a key from your own fnox config (`~/.config/fnox/config.toml`, a `fnox.toml` in or above home) receives it; `--secrets-all` still leaves such personal keys out. `[secrets.fnox]` itself is still read from project config only. `secrets` needs `min_version = "2026.10.4"`; older mise rejects the field. A user task named `secrets` now needs `mise run secrets`.

## Windows

Use `run_windows` when a task needs different commands on Windows:

```toml
[tasks.build]
run = "cargo build"
run_windows = "cargo build --features windows"
```

Since 2026.10.18 `run_windows = []` skips the task on Windows. Since 2026.12.6 `mise tasks validate` warns when a `run` uses POSIX-only syntax (`${VAR:-default}`, single-quoted arguments) that `cmd` cannot run and the task has neither `run_windows` nor `shell`.

## Troubleshooting

- Use `mise tasks` to check discovery.
- Use `mise tasks deps <task>` to inspect the task graph, or the experimental `mise tasks plan <task> [args]` (2026.12.8) to see what a run with those arguments would call.
- Use `mise tasks validate` before committing larger task refactors.
- Use `mise --jobs 1 run <task>` when parallel output hides the real failure; it forces `interleave`.
- If output is confusing, set the style and verbosity separately: `mise run --output interleave --quiet <task>`.
- Check `sources` and `outputs` when tasks unexpectedly skip or rerun; with artifact caching on, use `--task-cache off --force`.
- Deprecation warnings about `task_output`, `task_timeout`, and friends mean the flat setting names — move them under the `task.` table.
- Prefer file tasks for long shell logic instead of large TOML strings.
