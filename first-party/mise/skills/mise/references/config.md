# Configuration

Use this reference when editing `mise.toml`, deciding file locations, debugging precedence, or using config environments.

## Config Files

Project paths, highest precedence first:

- `mise.local.toml`: local overrides; do not commit.
- `mise.toml`: normal project config.
- `mise/config.toml`
- `mise/conf.d/*.toml`
- `.mise/config.toml`
- `.mise/conf.d/*.toml`
- `.config/mise.toml`
- `.config/mise/mise.toml`
- `.config/mise/config.toml`
- `.config/mise/conf.d/*.toml`

All non-hidden TOML files in a `conf.d/` directory load in alphabetical order. Dotted fragment names such as `x.base.toml` are deprecated — rename them with hyphens before mise 2027.8.10, when the suffix after the first dot starts selecting an environment.

A folder inside any `conf.d/` (global, system, or project) is also a fragment: mise reads only its `mise.toml`, `mise.local.toml`, `mise.<env>.toml`, and `mise.<env>.local.toml` (not recursively), and the folder is the config root for its relative paths, `{{ config_root }}`, and tasks. Folder fragments load after single-file fragments in the same directory. It replaces the deprecated `[bootstrap].config_roots` (move `bundles/git` to `mise/conf.d/git`, or symlink it).

`include` merges another config fragment into the including file, ranked just below it (later entries override earlier ones):

```toml
include = [
  "./config/tools.toml",   # local path (2026.10.6+), relative to the including file or absolute
  "git::https://github.com/myorg/platform.git//mise.toml?ref=v1.4.0",
  "oci::ghcr.io/myorg/platform-config@sha256:<digest>",
  "zip::https://example.com/platform-config-1.4.0.zip",   # 2026.11.4: a zip with mise.toml at its root
]
```

Pin remote includes to a tag, a full commit sha, or an OCI digest. A branch (`?ref=main`) lets whoever can push to it change your config, and the change is applied on the next load under the trust you already gave.

Included files cannot nest `include`, set `[settings]` or monorepo keys, or define `[tasks]` (use `task_config.includes`). Since 2026.10.5 they may declare `[bootstrap]`, merged key by key below the including file. They follow the including file's trust; paranoid mode requires a full commit sha or OCI digest and rejects local includes (their content is not covered by the trust hash). Fetched fragments are cached under `MISE_CACHE_DIR`; local includes are read on every load.

Dot-prefixed forms such as `.mise.toml` are also accepted. Use the CLI for the installed version's exact resolution:

```bash
mise cfg
mise config
mise config explain [key] [--file <f>|-g] [--json]   # each key the file sets, its line and meaning; flags unknown and deprecated keys with a suggestion
```

Editors can run `mise lsp` (2026.10.18), a language server for mise config files only (not `Cargo.toml` etc.): diagnostics for unknown/deprecated keys, wrong types, unknown task names and dependency cycles, key and tool-name completion, hover docs, formatting like `mise fmt`, and task go-to-definition/rename. It only parses, so opening untrusted config is safe. An older mise runs a task named `lsp` instead; check `mise help lsp` prints `Usage: mise lsp`.

### Global Override Files

Global config normally loses to project config. Since 2026.10.14, `config.override.toml` (and `config.<env>.override.toml` for an active `MISE_ENV`) in `MISE_CONFIG_DIR` outranks **all** project config, `mise.local.toml` included, for every section (`[env]`, `[tools]`, `[settings]`, `[tasks]`, …); keys it does not mention still come from the project:

```toml
# ~/.config/mise/config.override.toml
[env]
AWS_PROFILE = "personal"
```

It is never a default write target: pass `--override` (on `use`, `unuse`, `set`, `unset`, `settings set|add|unset`, `config get|set`; conflicts with `--global`/`--path`). `mise config ls` marks it in a `Tier` column. A tool declared there is resolved on its own and locked in the global `mise.lock`, not the project's. `MISE_GLOBAL_CONFIG_FILE` turns override files off, and (like `MISE_SYSTEM_CONFIG_FILE`) loads no `MISE_ENV` variants or `.local` files beside it as global config — point it at the variant file itself to use one. It replaces only the global config: a project under `~` still loads `~/.config/mise/config.toml` as a project config while walking up; add that path to `ignored_config_paths` to skip it. Unrelated to `MISE_OVERRIDE_CONFIG_FILENAMES`.

### Where `~` Points

`MISE_TILDE_HOME` (2026.12.6; absolute path, otherwise ignored with a warning) sets the directory `~/` expands to in paths mise reads (`[env]` paths, `[dotfiles]` targets, `MISE_DATA_DIR=~/mise`) and the home `mise dot` deploys to and tracks. Defaults to `$HOME` (the user profile on Windows). Use it under MSYS2/Cygwin (`export MISE_TILDE_HOME="$(cygpath -w "$HOME")"`), or set it once in the login profile so a project `[env]` that changes `HOME` does not move `~`. mise's own default config/data/cache/state dirs and `.netrc` still follow the real home. After it moves, dotfiles history refuses to save until the files are copied over and `mise dot save --rehome` runs (see [dotfiles.md](dotfiles.md)).

## Hierarchy And Merge Behavior

mise walks up from the current directory, finds config files, and merges broad parent config with more specific child config. Closer config wins on conflicts.

Merge behavior:

- `[tools]`: additive, with child values overriding matching tools.
- `[env]`: additive, with child values overriding matching keys.
- `[tasks]`: task definitions replace by task name. A metadata-only definition overlays an existing task instead of replacing its command.
- `[settings]`: additive, with overrides. Since 2026.12.8 `aqua.registries` and `url_replacements` are combined across config files instead of replaced, so a project can add a registry or rule while keeping the global and system ones: the higher-precedence file's registries are searched first and its rules run first (its value wins for a key both set). `MISE_AQUA_REGISTRIES` / `MISE_URL_REPLACEMENTS` replace the combined value. Since 2026.12.16 `idiomatic_version_file_enable_tools` lists are combined too (`[]` drops the lower ones).

## Target File For Writes

`mise use`, `mise set`, and `mise unset` write to the **lowest-precedence file in the highest-precedence directory**. With both `mise.toml` and `mise.local.toml` present, writes go to `mise.toml`. Agents get this wrong often.

```bash
mise use node@22              # writes mise.toml
mise use --env local node@20  # writes mise.local.toml
mise use --path ./sub/mise.toml node@22
```

`mise config unset tools.python` (2026.12.16; `-f <file>`, `-g`, `--override`, `--system`) removes a key or a whole table from one file and errors when it is absent. To drop one list item use `mise config set --remove`; to also uninstall a tool, `mise unuse`.

`mise config get` / `mise config set` / `mise config unset` instead default to the highest-precedence loaded TOML file, which can be `mise.local.toml`; use their `-f`/`--file` flag to pick one. `mise set`/`mise unset` also take `--file`, and `mise unuse` takes `--path` (aliased `--file`) and defaults to the first loaded config declaring the tool. `mise use` is the exception: it has only `-p`/`--path` — `-f` there is `--force`.

To split global config by section, set the global-only `write_targets`; new `mise use -g` tools, `mise bootstrap packages use|import --global` packages, and `mise dot add`/`edit` (and since 2026.11.15 `mise dot track`) entries go to those files, while existing entries stay where they are declared (an ambiguous write needs `--path`):

```toml
# ~/.config/mise/config.toml
[settings.write_targets]
tools = "~/.config/mise/conf.d/10-tools.toml"
packages = "~/.config/mise/conf.d/20-packages.toml"
dotfiles = "~/.config/mise/conf.d/30-dotfiles.toml"
```

A target must be a file mise loads from the global config directory. Since 2026.10.16 it may also be relative to the setting file's `config_root` (your home directory for global config) or templated, e.g. `tools = "{{ config_source | dirname }}/tools.toml"`.

## Core Sections

```toml
[tools]
node = "22"
python = { version = "3.12", os = ["macos", "linux"] }

[env]
NODE_ENV = "development"

[tasks.test]
description = "Run tests"
run = "npm test"

[settings]
lockfile = true
```

Use `[plugins]` only when pinning or overriding plugin repositories for future plugin installs:

```toml
[plugins]
elixir = "https://github.com/my-org/mise-elixir.git"
"vfox-backend:myplugin" = "https://github.com/jdx/vfox-npm"
```

`[plugins]` replaces `settings.shorthands_file` / `MISE_SHORTHANDS_FILE`, **removed in 2026.12.0** (the setting is now ignored). Move its `shortname = "backend-or-url"` rows here; a row whose value starts with a plugin type moves the type to the key (`foo = "vfox:packslip:github.com/example/tool"` becomes `"vfox:foo" = "packslip:github.com/example/tool"`). Use `mise plugin install <name> <url>` for one-off local installs. Since 2026.12.4, when several config files name the same plugin the closest wins, so a project entry replaces a global one.

Use `[tool_alias]` for version aliases and `[shell_alias]` for shell aliases. The old `[alias]` spelling still works but is deprecated:

```toml
[tool_alias.node.versions]
lts = "22"

[shell_alias]
dev = "mise run dev"
```

## Config Environments

Use environment-specific config files for variants such as development, test, production, or CI:

```text
mise.toml
mise.development.toml
mise.test.toml
mise.ci.toml
mise.local.toml
mise.test.local.toml
```

Activate them with:

```bash
mise -E test run test
MISE_ENV=ci mise install
```

Or set early config in `.miserc.toml`:

```toml
env = ["development"]
```

`MISE_ENV` cannot be set in `mise.toml` because it decides which config files are loaded. Multiple environments can be comma-separated, with later ones taking precedence.

For a personal selection, use an untracked `.miserc.local.toml` in the project (add it to your global git ignore), or `miserc.local.toml` in `MISE_CONFIG_DIR` for the whole machine. Local files override only the fields they set (`env` replaces the list; `env = []` clears it). Lookup order: each directory upward (`.miserc.local.toml`, `.miserc.toml`, `.config/miserc.toml`), then `~/.config/mise/miserc.local.toml`, `~/.config/mise/miserc.toml`, `/etc/mise/miserc.toml`. `-E`/`MISE_ENV` still win, and `--no-config` skips miserc discovery. With `-C <dir>` or `MISE_CD`, that directory's miserc files are read (2026.12.18). Since 2026.11.0 a project miserc file (which loads without trust) can add environments but can no longer drop or reorder ones the system or global miserc files select — so a security baseline loaded from a global environment cannot be switched off by a repository. Since 2026.11.15 a project miserc file is narrowed further (since 2026.12.2 the environments it selects load the matching global/system `config.<env>.toml` too, as well as project files — keep settings such as `yes` out of global environment files whose names a project could select; a project can turn `auto_env` on but not off); environment names may use only letters, digits, `_`, `-`, `.` (others are ignored with a warning); `ignored_config_paths` only adds to the inherited list; override filenames must be bare names ending in `.toml` / `tool-versions`; and only the first 64 entries of `env` and each override list (64 `env_sets` environments in total) are used. Put anything else in `~/.config/mise/miserc.toml`, `-E`, or `MISE_ENV`.

A miserc file can name sets of environments (2026.11.1); `env`, `-E`, and `MISE_ENV` expand a set name one level (order kept, duplicates dropped; a name that is not a set is an ordinary environment). A project miserc cannot redefine a global set. `mise bootstrap -E workstation --save-env` writes the selection to `miserc.local.toml`:

```toml
# miserc.toml (shared)
[env_sets]
workstation = ["workstation", "ssh", "raycast"]

# ~/.config/mise/miserc.local.toml (this machine)
env = ["workstation"]
```

Precedence for env-specific local files:

1. `mise.<env>.local.toml`
2. `mise.local.toml`
3. `mise.<env>.toml`
4. `mise.toml`

### conf.d Environments

Environment suffixes inside `conf.d/` are opt-in until mise 2027.8.10. Enable with `env_conf_d = true` in a `.miserc.toml` (or `MISE_ENV_CONF_D=true`) — it controls config discovery, so setting it in `mise.toml` is too late:

```text
mise/conf.d/tools.toml                    # always loaded
mise/conf.d/tools.local.toml              # always loaded, usually gitignored
mise/conf.d/tools.development.toml        # MISE_ENV=development
mise/conf.d/tools.development.local.toml  # MISE_ENV=development, gitignored
```

Set `env_conf_d = false` explicitly to keep the old behavior without the deprecation warning.

Since 2026.12.4, with `env_conf_d` on, a single-file `<name>.local.toml` fragment loads with the directory's other local files: `tools.local.toml` overrides `tools.toml`, `config.toml`, and `tools.development.toml`, but not `tools.development.local.toml`. Without `env_conf_d`, all fragments load alphabetically before the directory's own config.

### Platform Environments

With `auto_env` enabled, mise treats `{os_family}` (`unix`), `{os}` (`linux`/`macos`/`windows`), and `{os}-{arch}` (`macos-arm64`, `linux-x64`, …) as active environments, loading `mise.macos-arm64.toml` and selecting the matching lockfile. Since 2026.12.16 also the Linux distro family (`alpine`, `arch`, `debian`, `fedora`, `suse`; Ubuntu is `debian`, Rocky is `fedora`) and `wsl`. Precedence is `unix` < `{os}` < distro < `wsl` < `{os}-{arch}` < explicit `MISE_ENV`. An environment you already use as a role under one of those names (`debian`, `arch`, …) now loads on every matching machine: rename its files.

`auto_env` is disabled by default, warns about newly loadable platform files from 2026.12.0, and becomes default-on in 2027.6.0. Like `MISE_ENV`, it must be set in `.miserc.toml` or via `MISE_AUTO_ENV`. Platform environments affect only config/lockfile discovery — they are not added to `MISE_ENV` or `{{ mise_env }}`.

## Version Requirements

Use `min_version` when config depends on newer mise behavior:

```toml
min_version = "2026.5.0"
# or
min_version = { hard = "2026.5.0", soft = "2026.9.0" }
```

A plain string or a soft-only table (`{ soft = "2026.9.0" }`) is also valid. A soft minimum warns and continues; a hard minimum errors. Use hard requirements sparingly; they block older clients.
