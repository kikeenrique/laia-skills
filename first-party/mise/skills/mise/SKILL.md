---
name: mise
description: "Manage mise-en-place (`mise`): dev tool versions and backends, project config (`mise.toml`, `.mise.toml`, `.tool-versions`, `.miserc.toml`, `config.override.toml`), shell activation and shims, env vars and config environments, agent skills (`[skills]`, `mise skills add`), tasks (writing, debugging, caching, `mise run --affected`), hooks, generated files (install scripts, CI, devcontainers, tool stubs), plugins, dependency providers, lockfiles (`mise.lock`, `mise lock --bump`), trust and `MISE_SAFE`, MCP and LSP, machine bootstrap and dotfiles (`mise bootstrap`/`mise bs`, `[bootstrap.*]`, `[dotfiles]`, `packslip`), CI including GitHub Actions via `jdx/mise-action`, and asdf migration. Use when the user mentions mise, any of these files, settings, or `mise` subcommands, or is setting up, writing tasks for, or troubleshooting a mise-managed dev environment."
---

# mise

Use this skill to work with mise as a unified dev-tool manager, environment loader, and task runner. Prefer the repo's existing `mise.toml`, `mise.lock`, tasks, and local conventions before adding new structure.

This skill is agent-neutral. Keep operational guidance in `SKILL.md` and `references/*.md`; do not rely on vendor-specific sidecar metadata for essential behavior.

## First Checks

Start with local state before changing files:

```bash
mise --version
mise status      # 2026.12.11+: tools, tasks, env names; read-only, never loads untrusted config
mise doctor
mise config
mise ls --current
mise tasks
```

If a command option matters, verify with `mise <subcommand> --help` because mise changes quickly. For current docs, use the official pages linked in [references/sources.md](references/sources.md).

## Decision Tree

| User need | Read |
| --- | --- |
| Install mise, activate shells, or get a project started | [getting-started.md](references/getting-started.md) |
| Choose between `mise activate`, shims, `mise exec`, `mise env`, and `mise run`; shell completions for tools (`[completions]`) | [activation.md](references/activation.md) |
| Edit `mise.toml`, config precedence, local files, global `config.override.toml`, config environments, `mise config explain`, or the `mise lsp` editor server | [config.md](references/config.md) |
| Manage tool versions, backends, registry tools, upgrades and pruning, upgrade pull requests (`mise upgrade --pr`, `[upgrade_prs]`), Nix tools and flakes (`mise nix`, `[flake]`, `--flake`), native libraries (`[packages]`), vulnerability checks (`mise audit`), SBOMs (`mise sbom`), tool auto-updates, agent skills (`[skills]`, `mise skills`), Java vendors, or `.tool-versions` migration | [dev-tools.md](references/dev-tools.md) |
| Add env vars, dotenv loading, templates, prompted `[vars]`, or exported env output | [environments.md](references/environments.md) |
| Define, run, debug, or optimize `mise run` tasks, including monorepo targets, retries, shards, version matrices, runs over SSH (`mise run --on`), `[daemons]`, and fnox task secrets | [tasks.md](references/tasks.md) |
| Cache task artifacts, infer a workspace graph, or run only affected projects | [workspaces-and-caching.md](references/workspaces-and-caching.md) |
| Set up a whole machine: OS packages, shell activation, repos, services, macOS defaults | [bootstrap.md](references/bootstrap.md) |
| Track, link, copy, template, merge, group, or sync dotfiles | [dotfiles.md](references/dotfiles.md) |
| Install or author plugins; choose plugins vs packslip/aqua/github/backends | [plugins.md](references/plugins.md) |
| Create backend, tool, environment, or package plugins | [plugin-development.md](references/plugin-development.md) |
| Add hooks, watch files, install scripts, CI files, or generated docs/stubs | [hooks-and-generate.md](references/hooks-and-generate.md) |
| Apply Node.js, Python, or Ruby cookbook patterns | [language-cookbooks.md](references/language-cookbooks.md) |
| Set up mise in GitHub Actions with `jdx/mise-action` (inputs, caching, lockfiles, v5 upgrade) | [github-actions.md](references/github-actions.md) |
| Lockfiles, verifying installed tools, release-age policy, trust, safe mode, sandboxing, CI, monorepo roots, MCP, project dependencies (`mise deps`, `mise deps upgrade`) | [advanced.md](references/advanced.md) |

## Working Rules

- Use `mise use <tool>@<version>` when the user wants to update project or global config and install the tool in one step.
- Use `mise install` when config already exists and tools need to be installed without changing config.
- Use `mise exec -- <command>` or `mise x -- <command>` when shell activation is unavailable or a one-off command should run inside the mise environment.
- Use `mise run <task>` for project workflows; it activates mise tools and env vars before running the task.
- Keep committed project config in `mise.toml`; put developer-local overrides in `mise.local.toml` and gitignore local config and local lockfiles.
- Prefer exact or major versions that match the repo's existing conventions. Use `latest` only when the project already accepts moving versions.
- Prefer `packslip` when the vendor publishes signed manifests, then aqua, then github/gitlab, then language backends, and only then asdf-style plugins. Plugins carry more trust and maintenance risk.
- Treat templates, env directives, and `path:` plugin versions as trust-sensitive. Safe config (only `min_version`, plain `[tools]`, template-free `[tasks]`) loads without trust, and `mise run/install/exec/watch` auto-trust the active config (since 2026.11.15 so does any mise command typed in a terminal with stdin/stdout/stderr all on it, unless paranoid `config` is on), so check `mise trust --show` before telling users to trust anything else.
- For untrusted config — bots, pull-request branches, anything the user did not write — run under `MISE_SAFE=1`. In a checkout you have not seen before, run `mise trust --show` before the first `mise install`, `mise run`, `mise exec`, or `mise watch`: those auto-trust the config they load. If it is untrusted and the user has not reviewed it, use `MISE_SAFE=1` or ask first.
- For `npm:` tools, keep lifecycle scripts denied by default unless the user explicitly accepts the install-time code execution risk. Use the backend-neutral `allow_builds = ["<pkg>"]` tool option for reviewed dependency builds; `aube_args` is ignored by the default embedded installer. Use `npm_args = "--ignore-scripts=false"` only when broad lifecycle-script execution is intended.
- `minimum_release_age` already defaults to `24h`; raise it (e.g. `"7d"`) and pair it with lockfiles when the user cares about supply-chain safety and reproducible CI.
- `mise bootstrap` is destructive machine setup, not a project command. Always review the config (hooks, `[tasks.bootstrap]`, remote includes) → `mise trust` → `mise bootstrap --dry-run` → `mise bootstrap plan` → apply. Never add `--yes` or `--force-dotfiles` without the user's explicit approval.
- Keep machine setup in `[bootstrap.*]` and `[dotfiles]`; keep project tools in `[tools]`.

## Common Edits

Create a project config:

```toml
[tools]
node = "22"
python = "3.12"

[env]
NODE_ENV = "development"

[tasks.test]
description = "Run tests"
run = "npm test"
```

Add task dependencies and incremental rebuild checks:

```toml
[tasks.build]
description = "Build the project"
run = "npm run build"
sources = ["src/**/*.ts", "!src/**/*.test.ts", "package.json", "tsconfig.json"]
outputs = ["dist/**"]

[tasks.test]
depends = ["build"]
run = "npm test"
```

Use config environments:

```bash
mise -E test run test
MISE_ENV=ci mise install
```

with files such as:

```text
mise.toml
mise.test.toml
mise.ci.toml
mise.local.toml
```

Enable reproducible installs:

```toml
[settings]
lockfile = true
```

Then run:

```bash
mise lock
mise install --locked
mise lock --bump --dry-run    # re-resolve fuzzy selectors without touching mise.toml
mise lock --check             # CI: fail when mise.lock is behind mise.toml (offline, writes nothing)
```

Set npm backend install policy:

```toml
[settings]
minimum_release_age = "7d"

[tools]
"npm:some-tool" = { version = "latest", allow_builds = ["esbuild"] }
```

Defer installing a rarely used tool until first invocation:

```toml
[tools]
node = { version = "24", lazy = true }
"github:example/acme" = { version = "1.2.3", lazy = true, lazy_bins = ["acme"] }
```

Declare machine setup (see [bootstrap.md](references/bootstrap.md)):

```toml
[bootstrap.packages]
"brew:ripgrep" = "latest"

[bootstrap.mise_shell_activate]
zprofile = "shims"
zshrc = "activate"

[dotfiles]
"~/.zshrc/activate" = { block = 'eval "$(mise activate zsh)"' }
```

Create a lazy project-local executable:

```bash
mise generate tool-stub ./bin/rg \
  --platform-url https://github.com/BurntSushi/ripgrep/releases/download/14.0.3/ripgrep-14.0.3-aarch64-apple-darwin.tar.gz
mise generate tool-stub ./bin/rg --lock
```

## Troubleshooting

- If the wrong tool version is active, run `mise config` and `mise ls --current` from the exact directory where the command fails.
- If activation does not work, inspect shell setup and prefer `mise exec -- <command>` as a reliable temporary path.
- If task output is confusing under parallel execution, remember style and verbosity are separate axes: `mise run --output interleave --quiet <task>`, or set `task.output` and `task.quiet`. `--jobs 1` already forces interleave. For agents and CI logs, `--output summary` (or `MISE_TASK_OUTPUT=summary`) prints only what failed; see [tasks.md](references/tasks.md).
- If an install fails with ``option `x` is not used by the <backend> backend``, or config keys seem ignored, run `mise config explain` to spot unknown or deprecated keys; backends reject options they do not read.
- If mise warns about a deprecated setting, check for flat `task_*` names (move them under `task.*`). Since 2026.12.0 `env.mise.*` directives and `value`/`values` in `_.file`/`_.path`/`_.source` fail to parse (use `env._.*` and `path`), and `shorthands_file` is ignored (use `[plugins]`).
- If installs hit GitHub rate limits, configure GitHub authentication or use `mise.lock` so resolved URLs are reused.
- If config is ignored or prompts for trust, run `mise trust --show` and `mise doctor`. Remember safe files load untrusted and `mise run/install/exec/watch` auto-trust; `mise trust --all` covers subdirectories too. Do not blanket-trust unknown config without reviewing it.
- If env vars are missing, compare `mise env --json`, `mise env --dotenv`, and the shell's activation state.
- If `npm:` installs fail provenance verification (on by default) or `mise install --locked` reports a missing lockfile checksum (required in locked mode), see [dev-tools.md](references/dev-tools.md) and [advanced.md](references/advanced.md) before turning either check off.
- If `npm:` installs fail because a package needs lifecycle scripts, identify the package that needs a build and add it to `allow_builds` before opting into all npm scripts.

## Validation

After changing mise config (`install` and `run` auto-trust it, so this assumes config the user wrote or reviewed):

```bash
mise config
mise install --dry-run
mise tasks
mise run <changed-task>
```

When `[bootstrap.*]` or `[dotfiles]` changed:

```bash
mise bootstrap --dry-run
mise bootstrap plan
mise bootstrap status --missing
```

For CI changes, prefer `mise install --locked` when a complete `mise.lock` is committed. On GitHub Actions, `jdx/mise-action@v5` does this automatically; see [github-actions.md](references/github-actions.md).
