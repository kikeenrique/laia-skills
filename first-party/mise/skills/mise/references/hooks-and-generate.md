# Hooks And Generate

Use this reference when configuring lifecycle hooks, file watchers, or generated support files for CI, devcontainers, docs, and stubs.

## Hooks

Hooks are configured in `mise.toml`. Most hooks require `mise activate`; `preinstall`, `postinstall`, `preuninstall`, and `postuninstall` also run without shell activation.

```toml
[hooks]
enter = "echo entering project"
leave = "echo leaving project"
cd = "echo directory changed"
preinstall = "echo before install"
postinstall = "echo after install"
```

Use hooks sparingly. They run code automatically, so treat them as trust-sensitive and prefer explicit tasks for complex setup.

Rules that catch agents out:

- `run` and `run_windows` must be **strings**. `run = ["echo one", "echo two"]` is not supported — use multiple hook entries, or one multiline `run` string for a single subprocess.
- Every matching hook from every loaded config runs, highest-precedence config first (so `conf.d/c.toml` before `conf.d/a.toml`). Put order-dependent hooks in one array.
- Add `shell = "bash -c"` to a `run` table to pick the inline shell; the value must include the eval argument.

```toml
[hooks]
postinstall = { run = "pwd", run_windows = "cd" }
```

On Windows mise uses `run_windows` when set; elsewhere a hook with only `run_windows` is skipped.

## Tool-Level Postinstall

Run a command immediately after a specific tool installs:

```toml
[tools]
node = { version = "22", postinstall = "corepack enable" }
```

Tool-level postinstall commands receive:

- `MISE_TOOL_NAME`
- `MISE_TOOL_VERSION`
- `MISE_TOOL_INSTALL_PATH`
- `MISE_CONFIG_FILE`, `MISE_CONFIG_ROOT`, `MISE_PROJECT_ROOT`, and the tool's `install_env`

The string form runs only on a fresh install or repair. To run it on every explicit `mise install`, even when the version is already installed, use `postinstall = { run = "npm install -g corepack", when = "always" }`.

Project-level `postinstall` receives `MISE_INSTALLED_TOOLS` as a JSON array of `{name, version, requested_version, backend, install_path}` — `requested_version` is the selector before resolution (`latest`, `20`, `lts`, `ref:main`), `backend` the canonical id such as `core:node`. It also runs when `mise install` finds nothing to install, with `MISE_INSTALLED_TOOLS="[]"` — guard on that if the hook should only act on real installs.

`preinstall`/`postinstall` run with the project root as cwd; the invocation directory stays in `MISE_ORIGINAL_CWD`.

Since 2026.12.17 spawned hooks get the active environments in `MISE_ENV`, and a `mise` command a hook (or a tool's own `postinstall`) starts uses the same environments, including ones selected with `-E`.

## Uninstall Hooks

Since 2026.12.3 `preuninstall` and `postuninstall` run (without shell activation) when mise removes installed versions: `mise uninstall`, `mise prune`, `mise unuse` that removes a version, and versions `mise upgrade` replaces (immediately with `--prune`, otherwise when they are pruned after `upgrade.prune_after`). They do not run for removing a tool from config, `mise install --force`, or `mise plugins uninstall --purge`. Each runs once per batch with `MISE_UNINSTALLED_TOOLS`, a JSON array of `{name, version, backend, install_path}` (`install_path` is already gone in `postuninstall`). Use them to clean up what a `postinstall` created outside the install dir:

```toml
# ~/.config/mise/config.toml — removals can happen from any directory
[hooks]
postuninstall = '''
echo "$MISE_UNINSTALLED_TOOLS" | jq -r '.[] | "\(.name)-\(.version)"' |
  while read -r id; do rm -f "$HOME/.local/share/bash-completion/completions/$id"; done
'''
```

A project's uninstall hooks run only when the current directory is inside it. A failing `preuninstall` warns and does not stop the removal; `--dry-run` prints the hooks it would run.

For one tool, use its `preuninstall` / `postuninstall` options (2026.12.9) instead: command strings (no `when`) that run once per removed version of that tool, between the global `preuninstall` and `postuninstall` hooks:

```toml
[tools]
node = { version = "24", postinstall = 'node --version > ~/.node-"$MISE_TOOL_VERSION"', postuninstall = 'rm -f ~/.node-"$MISE_TOOL_VERSION"' }
```

mise records the commands with the installed version, so unlike `[hooks]` they run even when the version is removed from outside the project, or after `mise unuse` took the tool out of config — but only while the config file that declared them is still trusted (otherwise mise warns and removes the version without running them). They start in that file's config root with its environment plus `MISE_TOOL_NAME`, `MISE_TOOL_VERSION`, `MISE_TOOL_INSTALL_PATH`, `MISE_CONFIG_ROOT`, and `MISE_PROJECT_ROOT` (not the tool's `install_env`). A failing command only warns; safe mode skips them and records none; `mise install --force` does not run them. `--no-hooks`, `MISE_NO_HOOKS=1`, and the `no_hooks` setting do not affect per-tool `postinstall`/`preuninstall`/`postuninstall`.

## Task Hooks

Prefer task references when hook logic belongs in the task system:

```toml
[tasks.setup]
run = "echo setting up project"
depends = ["install-deps"]

[hooks]
enter = { task = "setup" }
```

Arrays can mix inline scripts and task references:

```toml
[hooks]
enter = ["echo entering", { task = "setup" }]
```

A task hook's `mise run` does not auto-trust: an untrusted config, or an untrusted task the hook would run or depend on, makes the hook fail with a warning. A global task hook runs inside a project only once that project's config and task dirs are trusted; until then it runs in the global config root.

A project's spawned `enter`/`leave` hooks (and `run` entries) run with the project root as cwd, even from a subdirectory; `cd` hooks and global hooks run in the directory the shell changed to. `MISE_ORIGINAL_CWD` holds the shell's directory in every hook.

## Watch Files

Run a script or task when files change during an activated session:

```toml
[[watch_files]]
patterns = ["src/**/*.rs"]
run = "cargo fmt"

[[watch_files]]
patterns = ["uv.lock"]
task = "sync-deps"

[[watch_files]]
patterns = ["scripts/*.sh"]
run = "shellcheck scripts/*.sh"
shell = "bash -c"
```

Each `[[watch_files]]` entry should set either `run` or `task`, not both. Watch hooks receive `MISE_WATCH_FILES_MODIFIED` (`:`-separated, `:` in names escaped as `\:`). Since 2026.10.12 they also get `MISE_WATCH_FILES_GIT_REWRITTEN=1` when every changed file predates git's last HEAD move (checkout, pull, rebase — not a commit or `git stash pop`; moves that leave HEAD on the same commit, such as `git checkout -b` or `git branch -m`, are ignored), so a formatter can skip files you did not edit:

```toml
[[watch_files]]
patterns = ["**/*.go"]
run = '[ -n "$MISE_WATCH_FILES_GIT_REWRITTEN" ] || { IFS=:; hk fix $MISE_WATCH_FILES_MODIFIED; }'
```

## Shell Hooks

Shell hooks execute in the current shell:

```toml
[hooks.enter]
shell = "bash"
script = ['source "$MISE_PROJECT_ROOT/completions.sh"', "export PROJECT_READY=1"]
```

Here `shell` is a shell **name** (`bash`, `zsh`, `fish`), not an inline shell command, and `script`/`scripts` may be arrays. mise only emits the script when the active `mise activate` shell matches. The script runs in the shell's current directory, which may be a subdirectory, so reach project files through `$MISE_PROJECT_ROOT`. Only `enter`, `leave`, and `cd` can be current-shell hooks.

On the install and uninstall hooks, `script`/`scripts` are deprecated legacy aliases for `run`, and a `shell` set alongside them is ignored with a warning. Use `run = "..."` with `shell = "bash -c"` there.

Do not use shell hooks for state that must be cleaned up on leave. Use `[env]` when mise should manage environment changes.

## Generate

`mise generate` creates files for related tools and services:

```bash
mise generate install-script --write ./bin/mise
mise generate install-script -l -w            # localize state under .mise/, write ./bin/mise
mise generate install-script --write ./bin/mise --windows
mise generate config --dry-run
mise generate devcontainer
mise generate git-pre-commit
mise generate github-action
mise generate task-docs
mise generate task-stubs
mise generate tool-stub ./bin/my-tool --url https://example.com/tool.tar.gz
mise generate tool-stub ./bin/my-tool --lock
mise generate tool-stub ./bin/bootstrap-tool --url https://example.com/tool.tar.gz --bootstrap --bootstrap-version 2026.10.5
```

`mise generate install-script` writes a committable wrapper that downloads mise for contributors who do not have it. It was renamed from `mise generate bootstrap`; the old name still works but is deprecated and removed in mise 2027.9.0.

It is **not** `mise bootstrap`, which is declarative machine setup — see [bootstrap.md](bootstrap.md). `--windows` additionally writes a `<WRITE>.cmd` launcher (requires `--write`, generated on any host). `-l/--localize` keeps mise's binary, tools, cache, and state under `.mise/`; gitignore that directory.

Use `--dry-run` when available before writing generated files. Review generated CI/devcontainer files for project-specific paths, shells, and lockfile expectations. Since 2026.12.7 `mise generate devcontainer` emits `"waitFor": "postCreateCommand"` so clients do not connect before `mise install` finishes; add it by hand to a file generated earlier. `mise generate github-action` emits `jdx/mise-action@v5` and `actions/checkout@v7` (since 2026.10.5); workflows generated by older mise pin `@v3` and need bumping (see [github-actions.md](github-actions.md)). `mise generate github-action --upgrade-pr [--task <verify-task>] --write` (2026.12.9) instead writes `.github/workflows/mise-upgrade.yml`, a weekly workflow that keeps upgrade pull requests open with a bare `mise upgrade --pr`: one per built-in or `[upgrade_prs]` group, or a single one when `--task` is given; `--deps`, `--token-secret`, and `--daily-group` adjust it (see [dev-tools.md](dev-tools.md)).

For HTTP tool stubs, `mise generate tool-stub` can download archives to detect checksums and binary paths, append platform-specific URLs to existing stubs, fetch missing checksum data with `--fetch`, embed locked platform data with `--lock`, and choose `--checksum-algorithm sha256` instead of the default `blake3`.
