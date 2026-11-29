# Bootstrap

Use this reference when mise should set up a whole machine — OS packages, shell activation, repos, services, macOS defaults — not just a project's `[tools]`.

`mise bootstrap` (alias `bs`) is stable and is **not** the same as `mise generate install-script` (the old `mise generate bootstrap`, which only emits a script that downloads mise). See [hooks-and-generate.md](hooks-and-generate.md) for that generator.

`mise bootstrap` is declared `Effect: destructive`. It only runs when invoked explicitly; nothing here happens during `mise install` or `mise run`.

## Safety Workflow

Always in this order. Before trusting, read the config you are about to apply: its `[bootstrap.*]` hooks, `[tasks.bootstrap]`, `[dotfiles]`, remote `include` entries, and any `--from` repository. Bootstrap can install packages, add package repositories, write system files with `sudo`, and run those hooks, so trust is consent to all of it. Never run `mise trust` on config you have not reviewed with the user.

```bash
# 1. review the config (above), then:
mise trust
mise bootstrap --dry-run
mise bootstrap plan
mise bootstrap
mise bootstrap status
```

- A dry run inspects state and prints proposed actions; hooks and the `bootstrap` task do not execute.
- `--yes` skips confirmation prompts for unattended runs. As an agent, never add `--yes`, `--force-dotfiles`, or `--prune-dotfiles` on your own: show the user the plan and let them approve those flags explicitly.
- Bootstrap is a sequence, not a transaction. If a later phase fails, earlier changes stay applied; fix and re-run.
- Declarative parts converge, but hooks and `[tasks.bootstrap]` run on every apply, so make them idempotent.
- Dotfile conflicts are refused by default; `--force-dotfiles` replaces conflicting whole-file targets. `--prune-dotfiles` (2026.10.15) removes orphaned group files at the end of the dotfiles phase, like `mise dot apply --prune`.
- The `bootstrap` task runs only when it and every task it reaches come from global config or a trusted project (a task-only project file loads untrusted but could shadow it by name). Otherwise trust the project, run from another directory, or `--skip task`.

## Minimal Dev Machine

```toml
[bootstrap.mise_shell_activate]
zprofile = "shims"
zshrc = "activate"

[bootstrap.packages]
"brew:ripgrep" = "latest"
"brew-cask:firefox" = { os = "macos" }

[tools]
node = "24"

[tasks.bootstrap]
run = "node --version"
```

Machine-wide software goes in `[bootstrap.packages]`; per-project, version-switched tools stay in `[tools]`. Bootstrap packages get no shims and are not swapped when changing directories.

## Section Map

| Config | Use for |
| --- | --- |
| `[bootstrap.packages]` | OS packages, keyed `"manager:package"` (or unprefixed since 2026.11.6) |
| `[bootstrap.apt.sources]` | Extra apt repositories and PPAs (2026.10.9) |
| `[bootstrap.plugins]` | Package-manager plugins (register before their packages) |
| `[bootstrap.repos]` | Git repos cloned before dotfiles apply |
| `[dotfiles]` | Dotfiles — top level, not under `[bootstrap]`; see [dotfiles.md](dotfiles.md) |
| `[bootstrap.mise_shell_activate]` | Activation snippets in shell startup files |
| `[bootstrap.settings.macos]` (`defaults`, `defaults_entries`, `dock`, `finder`, `keyboard`, `trackpad`, `login_items`), `[bootstrap.macos.launchd.agents]`, `[bootstrap.macos.launchd.daemons]` (2026.11.15) | macOS preferences and Open-at-Login apps; LaunchAgents; LaunchDaemons |
| `[bootstrap.settings.git]` (2026.11.15) | Keys in the global Git config (`git config --global`), e.g. `user.email`, `safe.directory` |
| `[bootstrap.settings.<plugin>]` | Desktop/app settings applied by a bootstrap settings plugin (experimental, 2026.11.8) |
| `[bootstrap.linux.systemd.units]`, `[bootstrap.linux.firewall]` | Linux user units and host firewall |
| `[bootstrap.files]`, `[bootstrap.directories]` | Managed paths, content, ownership, permissions |
| `[bootstrap.users]`, `[bootstrap.groups]` | Linux service accounts and groups |
| `[bootstrap.services]`, `[bootstrap.compose]` | User services (including `builtin = "history-watch"` / `"tool-update"`); Docker Compose projects |
| `[bootstrap] dotfile_groups` | Which `[dotfile_groups.*]` this machine applies; see [dotfiles.md](dotfiles.md) |
| `[bootstrap.secrets]` | Names of secret inputs used by managed file templates |
| `[bootstrap.user]` | Current-user settings such as `login_shell` |
| `[bootstrap.hooks]` | Commands at named bootstrap phases |
| `[tasks.bootstrap]` | Imperative setup that no declarative section covers |

`[system.*]` and `mise system` were 2026.6.4 spellings and no longer exist. Never emit them; mise now warns on legacy command spellings.

Since 2026.10.5 a config `include` (`git::`/`oci::` fragment) may carry `[bootstrap]`: it ranks below the including file key by key (lists get the shared entries first) and runs with the including file's trust. Under `MISE_SAFE=1`, project `[bootstrap]` and `[dotfiles]` are ignored.

## Packages

Entries are `"manager:package" = "<version>"`; `"latest"` accepts an already-installed version rather than upgrading. Table form adds `os` (same names as `[tools]`) and, for some managers, `state = "absent"`.

```toml
[bootstrap.packages]
"apt:build-essential" = "latest"
"brew:postgresql@17" = "latest"
"brew-cask:font-jetbrains-mono" = { os = ["linux", "macos"] }
"winget:BurntSushi.ripgrep.MSVC" = { os = "windows" }
```

Managers: `apk`, `apt`, `aur`, `choco` (2026.10.20), `dnf`, `zypper`, `pacman`, `brew`, `brew-cask`, `macos-app`, `flatpak`, `flatpak-user`, `nix`, `macports` (2026.11.11), `mas`, `scoop`, `snap` (2026.10.10), `winget`, plus package plugins. Entries for a manager unavailable on the current platform are skipped, so one config works everywhere. `macports`, `pacman`, `scoop`, `snap`, and `zypper` support `state = "absent"`.

`macports:` needs MacPorts already installed (`port` on `PATH` or in `/opt/local/bin`; install it from a `pre-packages` hook) and runs `port` through sudo. Use plain port names: variants (`+name`) and `@version` selectors are rejected, and a pin is only checked against the installed port (a mismatch shows in `status`, `apply` skips it). It is not in the unprefixed-key order unless listed in `system_packages.prefer`.

Since 2026.11.6 a key without a `manager:` prefix installs through exactly one manager, so one config serves machines with different package managers: the first available of the distro's own (`apt`, `dnf`, `pacman`, `zypper`, `apk`), then `brew`, `winget`, `scoop`, `choco`, minus any excluded by `system_packages.managers`. `system_packages.prefer = ["brew", "apt"]` changes the order and limits the candidates. `names` gives a per-manager package name; the choice depends only on which managers are available, and a failed install does not fall back to the next one. A prefixed key always keeps its manager (and wins, with a warning, over an unprefixed key resolving to the same package); with no candidate available the entry is skipped. Pin versions only when every candidate accepts the same string; `MISE_DEBUG=1` logs the selection.

```toml
[bootstrap.packages]
git = "latest"
openssl = { names = { apt = "libssl-dev", dnf = "openssl-devel" } }
```

`snap` needs snapd (mise does not install it) and uses sudo. snapd refreshes snaps itself, so version pins are skipped with a warning; set `channel` (`"<track>/<risk>"`, e.g. `"22/stable"`; drift is fixed with `snap refresh --channel`) and `classic = true` for classic-confinement snaps: `"snap:node" = { channel = "22/stable", classic = true }`. Commands land in `/snap/bin`, not mise shims.

`choco:` needs Chocolatey already installed and `apply`/`upgrade` run from an elevated terminal (mise never bypasses UAC; `status` needs no elevation). Use the exact package ID; a pin is passed as `--version` (with `--allow-downgrade`). No `state = "absent"`, `import`, or `prune` — uninstall with `choco uninstall`. Use `scoop` for per-user apps.

`"dnf:@development-tools"` (a leading `@`) is a dnf package group; use `"latest"` (environment groups `@^name` are unsupported). On Fedora Atomic hosts (Silverblue, Bazzite, …) `dnf:` entries fail with an explanation by default; `system_packages.ostree = "layer"` (2026.10.9) layers them in one `rpm-ostree install` transaction instead (reboot needed, pins skipped, `upgrade` refused).

Since 2026.10.10 `[bootstrap.dnf.repos]` enables COPR projects before `dnf:` packages install or upgrade, writing the same `/etc/yum.repos.d/_copr:…repo` file `dnf copr enable` does (no copr plugin needed; works on layering Atomic hosts). It asks before enabling without `--yes`, and never disables or removes a COPR — use `dnf copr remove`.

```toml
[bootstrap.dnf.repos]
ghostty = { copr = "scottames/ghostty" }
caddy = { copr = "@caddy/caddy" }    # group project
```

Package managers that need root run through `sudo`; since 2026.10.9 mise falls back to `run0` (systemd 256+) and then `doas` when `sudo` is missing, and `system_packages.elevate_with = "run0"` (or `"doas"`) pins one — in global config or `MISE_SYSTEM_PACKAGES_ELEVATE_WITH` only since 2026.10.20 (a project value is ignored). `system_packages.sudo = false` forbids elevation.

Since 2026.10.9 `[bootstrap.apt.sources]` adds apt repositories before `apt:` packages install, writing `/etc/apt/sources.list.d/mise-<name>.sources` with the key embedded in `Signed-By` (apt 2.4+) and running `apt-get update` once when a source changes. PPAs are added only on Ubuntu and derivatives; other sources need `uris`, `key`, and `fingerprint` (`suites`, `components`, `architectures` optional). A declared source also replaces an already-installed package from elsewhere (unless pinned or arch-qualified). mise never removes sources; delete the file yourself.

```toml
[bootstrap.apt.sources]
git-core = { ppa = "git-core/ppa" }

[bootstrap.apt.sources.docker]
uris = "https://download.docker.com/linux/ubuntu"
components = "stable"
key = "https://download.docker.com/linux/ubuntu/gpg"
fingerprint = "9DC8 5822 9FC7 DD38 854A E2D8 8D81 803C 0EBF CD88"
```

`brew`/`brew-cask` do **not** require Homebrew to be installed: mise pours bottles into the canonical prefix itself. Third-party taps use the fully qualified name; add non-inferable tap URLs under `[bootstrap.brew.taps]`. Since 2026.11.11 bottles a third-party tap declares are poured, and a tap formula whose custom download strategy fetches a private GitHub release asset installs with mise's GitHub credentials (other custom strategies are still rejected). A cask entry can set its own install directory: `"brew-cask:1password" = { appdir = "/Applications" }`. Casks mise installs are invisible to Homebrew unless `[bootstrap.brew] homebrew_metadata = true` (2026.10.20), after which Homebrew owns their upgrades. `mise bootstrap packages prune --manager brew-cask` removes only casks it can prove unchanged; it names the rest, and `--force` (2026.10.21) removes them anyway.

`macos-app` installs a `.app` into `/Applications` without touching the Homebrew prefix (no `brew` needed). Since 2026.11.15 it can take an official Homebrew cask's current version, URL, and checksum: `"macos-app:figma" = { cask = "figma", os = "macos" }` — useful when another user owns the Homebrew prefix. The cask must be official (no `owner/tap/name`), install only app bundles (no pkg, binaries, fonts, scripts), publish a checksum, and have no dependencies; `version`, `url`, `sha256`, and `artifact` cannot be combined with `cask`. `apply` installs when missing; `packages upgrade` moves to the cask's current version. Without `cask`, give a pinned download (all four fields required; no `latest`, no pruning):

```toml
[bootstrap.packages."macos-app:example"]
version = "1.2.3"
url = "https://example.com/Example-{{version}}-arm64.dmg"
sha256 = "<64 hex chars>"
artifact = "Example.app"
os = "macos/arm64"
```

```bash
mise bootstrap packages status --missing
mise bootstrap packages apply --manager brew --dry-run
mise bootstrap packages upgrade
mise bootstrap packages prune --manager <plugin>
```

## Shell Activation

```toml
[bootstrap.mise_shell_activate]
zprofile = "shims"     # ~/.zprofile: mise activate zsh --shims
zshrc = "activate"     # ~/.zshrc:    mise activate zsh
bashrc = "activate"
fish = "activate"
```

`zsh = true` expands to `zprofile = "shims"` + `zshrc = "activate"`. `fish = "auto"` writes an `if status is-interactive` block to `config.fish`: full activation at the prompt, shims for scripts (fish-only; `auto` elsewhere is ignored with a warning). Blocks are written with the same markers dotfile edit entries use. `mise` must already be on the startup file's PATH; open a new shell afterwards.

## Phases

Order (abbreviated): accounts → plugins → packages → files/directories → services → firewall → compose → repos → dotfiles → shell activation → macOS defaults → LaunchAgents → LaunchDaemons → systemd units → user → `mise install` for `[tools]` → plugin packages → settings (plugins and `[bootstrap.settings.git]`) → `requires_tools` user services → `mise run bootstrap` → `[bootstrap.hooks.final]`.

Select or exclude phases with `--only` / `--skip` (repeatable or comma-separated, mutually exclusive). Part names: `accounts`, `plugins`, `packages`, `files`, `services`, `firewall`, `compose`, `repos`, `dotfiles`, `mise-shell-activate`, `macos-defaults`, `settings` (2026.11.8), `macos-launchd-agents`, `macos-launchd-daemons` (2026.11.15), `linux-systemd-units`, `user`, `tools`, `task`, `final-hook`.

```bash
mise bootstrap --only dotfiles,tools --dry-run
mise bootstrap --skip tools,task
mise bootstrap --update          # fast-forward the global config checkout (2026.11.0), refresh package metadata and declared repos first
mise bootstrap --upgrade         # also upgrade installed packages and tools (2026.10.11)
mise bootstrap --self-update --upgrade   # update mise first, then rerun with the new version (2026.11.11)
```

`--upgrade` runs the equivalent of `mise bootstrap packages upgrade` in the packages phase and `mise upgrade` (no `--bump`) in the tools phase, respecting pins and version ranges. It does not update mise, repositories, or container images; `--dry-run` previews upgrades only for things already installed. `--self-update` runs `mise self-update` and then the bootstrap again in a new process; if the update fails nothing is applied. It is skipped by `--dry-run` and for subcommands.

`--only` does not pull in prerequisites: `--only services` will not install the packages that provide them.

For apt, prefer `[bootstrap.apt.sources]`. Other files and directories a package manager needs (keyrings, repo definitions) can run early with `phase = "pre-packages"` on their `[bootstrap.files."<path>"]` / `[bootstrap.directories."<path>"]` entry: they apply after accounts and plugins, before the `pre-packages` hook (default phase is `"post-packages"`). Follow with `mise bootstrap --update` to refresh package metadata.

Files and directories also accept the packages' `os` selector, so one config can write different paths per platform; a non-matching entry is skipped as if undeclared:

```toml
[bootstrap.files."/etc/docker/daemon.json"]
os = "linux"
source = "./files/docker-daemon.json"
```

To own one part of a file something else owns (`/etc/hosts`, `sshd_config`), set `block` and `id` instead of `source`/`content` (2026.11.8). mise keeps the block between `# >>> mise:<id> >>>` / `# <<< mise:<id> <<<` markers (comment style follows the extension, e.g. `//` for `.js`), replaces only that region, appends it when the markers are missing, and creates the file when absent; the rest of the file and its owner/mode are untouched, and `sudo` is used only when needed. One block per entry; it takes `template`, `os`, `notify`, `owner`, `group`, `mode`, but not `source`, `content`, `replace`, `remove_empty`, or `state = "absent"` — remove a block by deleting it and its markers by hand.

```toml
[bootstrap.files."/etc/hosts"]
id = "dev"
block = """
127.0.0.1 dev.local
127.0.0.1 api.local
"""
```

Since 2026.11.10 file and directory entries accept `permissions` as another name for `mode` (set only one), matching `[dotfiles]`. Other spellings still differ: `[bootstrap.files]` uses `template = true` and `state = "absent"` where `[dotfiles]` uses `mode = "template"` / `mode = "absent"`; only `[bootstrap.files]` sets `owner`/`group`, and only `[dotfiles]` symlinks.

## Platform Units And Defaults

- Compose project values render Tera, e.g. `project_dir = "{{ config_root }}/mempalace"`, so shared config needs no machine-specific paths (no `exec()`).
- systemd units support `state = "absent"` and `mise bootstrap unapply`.
- systemd units (`[bootstrap.linux.systemd.units.<name>]`) accept `before`, `binds_to`, `part_of`, and `conflicts` (lists of unit names) next to `after`/`wants`/`requires`, and service-only `exec_start_pre` / `exec_start_post` lists (one `ExecStartPre=`/`ExecStartPost=` line each).
- LaunchAgents accept `process_type` = `Background`, `Standard`, `Adaptive`, or `Interactive` (exact launchd spelling; anything else is an error), and since 2026.10.20 `launch_events` (launchd `LaunchEvents`, tables keyed by quoted stream then event name, properties in launchd's case), e.g. `[bootstrap.macos.launchd.agents.usb-handler.launch_events."com.apple.iokit.matching".apple-usb]` with `IOProviderClass = "IOUSBHostDevice"`. The program must consume the stream (`xpc_set_event_stream_handler`).
- To start and enable a systemd **user** unit a package already ships (e.g. `gnome-keyring-daemon`), declare `[bootstrap.services.<unit>]` with `scope = "user"`, `state = "running"`, `enabled = true` and no `command`/`builtin` (2026.10.20, Linux-only; no root needed; a bare name gets `.service`).
- `state = "unchanged"` (2026.11.10) on a systemd service (system or existing user unit) only enables it for boot and never starts, stops, or restarts it (a `notify`ing file does not either) — e.g. a login manager that would replace the console you provision from: `[bootstrap.services.greetd]` with `state = "unchanged"`, `enabled = true`. Not with `masked = true`, nor for services mise defines with `command`/`builtin`.
- LaunchAgents accept `soft_resource_limits` / `hard_resource_limits` (2026.11.6) — tables of `core`, `cpu`, `data`, `file_size`, `memory_lock`, `number_of_files`, `number_of_processes`, `resident_set_size`, `stack` (bytes; `cpu` in seconds; soft ≤ hard) — e.g. `soft_resource_limits = { number_of_files = 10240 }` for a server, since launchd starts agents with 256 open files.
- LaunchAgents for a user with no desktop login (service account, SSH-only) load into `user/<uid>` with `LimitLoadToSessionType = Background` since 2026.11.15 (apply warns that launchd may not restart them after a reboot until a login); the next apply after a desktop login moves them to `gui/<uid>`.
- **LaunchDaemons (2026.11.15):** `[bootstrap.macos.launchd.daemons."<label>"]` takes the agent keys plus `user`/`group` (root and the user's primary group by default; the account must already exist — `[bootstrap.users]` is Linux-only) and `requires_paths` (absolute paths that must exist before mise loads it; status shows `waiting for <path>`). Paths must be absolute (no `~`). mise writes `/Library/LaunchDaemons/dev.mise.<label>.plist` (`root:wheel`, `0644`) and runs `launchctl bootstrap system` via `sudo`, only when something changed. Removing a declaration or `bootstrap unapply` leaves the daemon loaded; `sudo launchctl bootout system/dev.mise.<label>` and delete the plist.

```toml
[bootstrap.macos.launchd.daemons."ci.actions-runner"]
user = "mise-ci"
program = "/opt/mise-ci/actions-runner/run.sh"
run_at_load = true
keep_alive = true
requires_paths = ["/opt/mise-ci/actions-runner/.runner"]
```

```bash
mise bootstrap macos launchd-daemons status [--json] [--missing]
mise bootstrap macos launchd-daemons apply [--dry-run]
```

- **macOS preferences moved (2026.11.8):** `dock`, `finder`, `keyboard`, `trackpad`, `defaults`, `defaults_entries`, and `login_items` now live under `[bootstrap.settings.macos]` with the same keys. The old `[bootstrap.macos.*]` spelling still works (the new one wins when both set a key), warns from 2027.5.0, and stops being read in 2028.5.0. Older mise ignores `[bootstrap.settings.macos]`, so keep the old spelling until every machine reading the config runs 2026.11.8+. `[bootstrap.macos.launchd.agents]` does not move.
- `[bootstrap.settings.macos.login_items] apps = ["/Applications/Ghostty.app", "~/Applications/Example.app"]` (2026.10.9) declares Open-at-Login apps. It is additive by default; `exclusive = true` makes `apply` remove undeclared entries too. Applied with the macOS defaults.
- For `defaults -currentHost` preferences, use an explicit entry with `host = "current"` (default `"any"`):

```toml
[[bootstrap.settings.macos.defaults_entries]]
domain = "NSGlobalDomain"
key = "com.apple.mouse.tapBehavior"
host = "current"
value = 1
```

## Settings Plugins

Experimental (`experimental = true`), 2026.11.8. A bootstrap settings plugin applies one program's or desktop's settings from `[bootstrap.settings.<plugin>]`; mise compares the declared values with what the plugin reports and writes only the differences. Which keys exist is up to the plugin (`macos` is built in and cannot be a plugin name).

```toml
[bootstrap.settings.desk.appearance]
blur = true
blur_strength = 4
```

```bash
mise bootstrap --only plugins,settings --dry-run   # prints "appearance.blur false -> true"
mise bootstrap settings status [--missing] [--json] [PLUGIN]…   # --missing exits 1 on drift
mise bootstrap settings apply [--dry-run] [PLUGIN]…
```

The settings commands do not install plugins — run `mise bootstrap plugins apply` first. `bootstrap status`/`plan` do not check settings yet; use `settings status`. A section for a plugin that is not installed or not for this OS is skipped, so one config can hold every platform's settings. Sections merge across config files key by key; independent config roots that set one key differently make apply refuse. Authoring: [plugin-development.md](plugin-development.md).

### Git Configuration

`[bootstrap.settings.git]` (2026.11.15, not experimental, no plugin) sets keys in the file `git config --global` writes (`$GIT_CONFIG_GLOBAL`, `~/.gitconfig`, or the XDG file when only it exists), writing only keys that differ and leaving undeclared keys alone. Each TOML level is section → subsection → name; quote only a subsection (`url."git@github.com:"`), never `"user.email"` as one key. Values are strings, booleans, or integers (compared as Git reads them); an array sets a multi-valued key exactly (`[]` removes it). It runs in the `settings` step after tools and dotfiles; `git` comes from `PATH` or global `[tools]`. Values of credential-like keys print as `(hidden)`. If `[dotfiles]` also manages `~/.gitconfig`, give each key one owner (e.g. per-machine `user.email` here, the rest in the dotfile).

```toml
[bootstrap.settings.git]
init.defaultBranch = "main"
pull.rebase = true
safe.directory = ["/srv/app"]

[bootstrap.settings.git.url."git@github.com:"]
insteadOf = "https://github.com/"
```

```bash
mise bootstrap settings status git [--missing]
mise bootstrap settings apply git --dry-run
```

Distros or admins can ship settings and package-manager plugins for every user in system plugin directories (`/usr/share/mise/plugins`, then `$MISE_SYSTEM_DATA_DIR/plugins`, default `/usr/local/share/mise/plugins`; `MISE_SYSTEM_PLUGINS_DIRS` replaces the list). They need no `[bootstrap.plugins]` entry, are used only when owned by root or the current user and not group/world-writable (ignored on Windows), and a same-named plugin of your own overrides them. `mise plugins ls` marks them `(system)`; `plugins update`/`uninstall` skip them.

## Hooks

Phases: `pre/post-packages`, `pre/post-repos`, `pre/post-dotfiles`, `pre/post-defaults`, `pre/post-user`, `pre/post-tools`, and `final`. Values are a command string, an array of strings, or a table with `run`. Hooks run in the current process environment, so wrap tool usage in `mise exec --`.

```toml
[bootstrap.hooks.post-tools]
run = ["mise exec -- node --version"]

[bootstrap.hooks]
post-defaults = "killall Dock || true"
```

Since 2026.10.18 a hook table may set `run_windows`, which replaces `run` on Windows; a table with only `run_windows` does nothing elsewhere. Since 2026.10.22 a table's `description` is printed in place of the command; otherwise mise prints only the command's first line (`--verbose` and `--dry-run` print it in full).

## Login Shell

`[bootstrap.user] login_shell` takes an absolute path or, since 2026.10.17, a bare name (`login_shell = "fish"`) resolved after packages install, from `PATH` (never shims) then the usual package-manager dirs; the resolved path goes into `/etc/shells` and `chsh`. It is also a template (`"{{ system_brew_prefix }}/bin/zsh"`, no `exec()`). Shells from package-manager *plugins* install after the user phase, so on a first run use `mise bootstrap --skip user` then `mise bootstrap user apply`.

## Status And Plan

```bash
mise bootstrap status --json
mise bootstrap status --missing     # whole declarative surface
mise bootstrap plan --json
mise bootstrap plan --detailed-exitcode   # 0 no change, 2 changes, 1 failure/unknown
mise bootstrap <part> status
```

`plan` covers packages, accounts, files/directories, services, the firewall, Compose projects, and since 2026.11.8 Git repositories; hooks appear with the action `run` but do not count as changes for `--detailed-exitcode`. Dotfiles, activation, macOS defaults, LaunchAgents and LaunchDaemons, systemd units, the login shell, tools, settings plugins, and the `bootstrap` task are not planned — use `--dry-run` for the whole run.

Every mutating run records a pair of history checkpoints (tracked files before and after, plus a journal). Dry runs record nothing.

## Starting From A Repository

| Repository contents | Command |
| --- | --- |
| A bootstrap project with its own `mise.toml` | `mise bootstrap --from <git-url>` |
| Global mise config (`config.toml`, `conf.d/`, `tasks/`) | `mise bootstrap --adopt <repo>` |
| Tracked dotfile history (setup repository) | `mise bootstrap --adopt <repo>` |

`--from` clones into `$MISE_DATA_DIR/bootstrap-repo` (`--from-dir` overrides; append `?ref=<branch|tag|commit>` to the URL to check out a ref, e.g. `git::https://github.com/example/dotfiles.git?ref=v1`) and trusts the supplied repository for that invocation — review it first. `--adopt` clones into `$MISE_CONFIG_DIR`; since 2026.10.10 `--adopt '<repo>?ref=<branch>'` adopts another branch (a branch only — tags and commits are refused; an existing checkout is never switched, and `--update` fast-forwards the branch it is on). Both accept `-E <env>` to select `mise.<env>.toml` / `config.<env>.toml`, and `--update` to fast-forward an existing checkout. The old `--from-git` alias was removed in 2026.10.0; use `--from`. Use `--from` for a setup project you apply but don't make your own (your global config still loads alongside it); use `--adopt` when the repository becomes this machine's own config. On a fresh machine without `git` (or `ssh` for an SSH URL), mise offers to install them with the host package manager before cloning (`--yes` accepts; `--dry-run` only reports).

To share your own setup, the docs now start with `mise dot track ~/.config/mise` plus an origin, adopted elsewhere with `--adopt`. To keep mise's config inside your own dotfiles checkout instead, `--config-dir` (2026.10.21, requires `--from`) links `~/.config/mise` to a directory in the checkout and bootstraps from it; the target must be missing, empty, or already that link:

```bash
mise bootstrap --from https://github.com/you/dotfiles.git --from-dir ~/.dotfiles --config-dir .config/mise
mise bootstrap --update   # later: fast-forwards the checkout the link (or an --adopt checkout) points into, then re-runs
```

`mise use -g` and `mise dot add` then write into the checkout through the link. With `--update` and neither `--from` nor `--adopt`, only a fast-forward is accepted. `--save-env` (2026.11.1) saves the `-E`/`MISE_ENV` selection to `miserc.local.toml` so later runs need no `-E` (see `[env_sets]` in [config.md](config.md)).

`--prompt-vars` asks for `[vars]` entries with a `prompt` and no saved answer (see [environments.md](environments.md)), which is how `--adopt` answers per-machine values on a fresh machine. `[bootstrap.repos]` keys may render vars, e.g. `"{{ vars.repos_dir }}/project-a" = { url = "..." }` (2026.10.9), so each machine picks its own checkout base. Since 2026.10.13 `url` and `ref` also render vars and `env.NAME` (not `[env]` values), and optional clone options shape the first clone of a missing repo only: `filter` (e.g. `"blob:none"`), `depth` (not with a full SHA or `refs/` ref), `submodules = true`:

```toml
[bootstrap.repos]
"~/src/large" = { url = "git@github.com:example/large.git", ref = "{{ vars.branch }}", filter = "blob:none", depth = 1 }
```

To drop an optional module, `mise bootstrap unapply <env>… [--dry-run]` removes the managed files, directories, user services, and dotfile entries that config environment contributes (based on the current config, not run history).

## Remote

`mise bootstrap remote --host <host> --source .` applies a configuration to an SSH target; `--install-mise` installs mise there first. Since 2026.11.8 it refuses a `--source` that is your home directory or `/`, and stops when the source (after excludes) exceeds 512 MiB or 100,000 files, naming the largest entries; exclude them or narrow `--source` rather than passing `--yes`.

Since 2026.11.15 every bootstrap template gets `{{ bootstrap.host }}` — on a remote run the inventory entry (`name`, `host`, `hostname`, `user`, `port`, `tags`, `vars`, `remote = true`), locally this machine's hostname and user with empty `tags` and no `vars` — and hooks/the `bootstrap` task get it as JSON in `MISE_BOOTSTRAP_HOST`. `vars` (top-level `[bootstrap.remote]` defaults, overridden per host key by key) are not secret; guard optional ones with `is defined` or `default(value=…)`. Hooks and tasks on the host start in the private (`0700`) staging directory (or the host's global config dir with `--adopt`), so `cd /` (or task `dir = "/"`) before `sudo -u <other>`. After installing mise, the run warns with a `[dotfiles]` line entry when the login shell's `PATH` lacks the install directory.

```toml
[bootstrap.remote.hosts.mini-2]
host = "mini-2.lan"
user = "jdx"
vars = { ssh_port = 2222 }
```

## Working Rules

- Treat `mise bootstrap` as destructive: trust, `--dry-run`, `plan`, then apply.
- Never suggest it as part of a project workflow; project tooling belongs in `[tools]`/`[tasks]`.
- Keep machine setup in `[bootstrap.*]` and project tools in `[tools]` even in the same file.
- Prefer declarative sections over `[tasks.bootstrap]`; the task re-runs every time.
