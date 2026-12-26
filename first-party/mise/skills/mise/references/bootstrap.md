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

- A dry run inspects state and prints proposed actions; hooks and the `bootstrap` task do not execute. Since 2026.12.8 it no longer stops at a `[bootstrap.files]` template whose secret is unavailable: it reports the file as not inspected and previews the rest (`mise bootstrap files apply --dry-run` too).
- `--yes` skips confirmation prompts for unattended runs. As an agent, never add `--yes`, `--force-dotfiles`, `--prune-dotfiles`, `--force-restart`, or `mise bootstrap ssh apply --force` on your own: show the user the plan and let them approve those flags explicitly. Setting up pull mode (`mise bootstrap pull install`) hands a repository root on the host; do it only at the user's request.
- Bootstrap is a sequence, not a transaction. If a later phase fails, earlier changes stay applied; fix and re-run.
- Declarative parts converge, but hooks and `[tasks.bootstrap]` run on every apply, so make them idempotent.
- Dotfile conflicts are refused by default; `--force-dotfiles` replaces conflicting whole-file targets, since 2026.12.16 keeping what a link or a change of type replaces in mise's state directory (see [dotfiles.md](dotfiles.md)). `--prune-dotfiles` (2026.10.15) removes orphaned group files at the end of the dotfiles phase, like `mise dot apply --prune`.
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
| `[bootstrap.settings.macos]` (`defaults`, `defaults_entries`, `dock`, `finder`, `keyboard`, `trackpad`, `login_items`, and since 2026.11.16 `power`, `spotlight`, `expect`), `[bootstrap.macos.launchd.agents]`, `[bootstrap.macos.launchd.daemons]` (2026.11.15) | macOS preferences, Open-at-Login apps, power settings and host checks; LaunchAgents; LaunchDaemons |
| `[bootstrap.macos] command_line_tools = true` (2026.11.16) | Install the Xcode Command Line Tools headlessly (works over SSH) |
| `[bootstrap.settings.host]` (2026.12.15) | The machine's hostname and timezone |
| `[bootstrap.settings.git]` (2026.11.15) | Keys in the global Git config (`git config --global`), e.g. `user.email`, `safe.directory` |
| `[bootstrap.settings.<plugin>]` | Desktop/app settings applied by a bootstrap settings plugin (experimental, 2026.11.8) |
| `[bootstrap.linux.systemd.units]`, `[bootstrap.linux.firewall]` | Linux user units and host firewall |
| `[bootstrap.macos.firewall]` (2026.11.16) | macOS Application Firewall state, options, and per-app rules |
| `[bootstrap.files]`, `[bootstrap.directories]` | Managed paths, content, ownership, permissions |
| `[bootstrap.ssh]` (2026.11.16) | Per-user `authorized_keys` and `Host` entries in `~/.ssh/config` |
| `[bootstrap.users]`, `[bootstrap.groups]` | Service accounts and groups (Linux; macOS since 2026.11.16) |
| `[bootstrap.tools.<account>]` (2026.11.16) | Tools installed as another account (e.g. a CI runner's service user) |
| `[bootstrap.repeat.<name>]` (2026.11.16) | Entries declared once and expanded per item (e.g. one runner per slot) |
| `[bootstrap.remote]` | SSH inventory, rollout, local hooks, and forwarded secrets for `mise bootstrap remote` |
| `[bootstrap.services]`, `[bootstrap.compose]` | User services (including `builtin = "history-watch"` / `"tool-update"`); Docker Compose projects |
| `[bootstrap] dotfile_groups` | Which `[dotfile_groups.*]` this machine applies; see [dotfiles.md](dotfiles.md) |
| `[bootstrap.secrets]` | Names of secret inputs used by managed file templates; `fnox` fetches a missing one from fnox (2026.12.10) |
| `[bootstrap.user]` | Current-user settings such as `login_shell` |
| `[bootstrap.hooks]` | Commands at named bootstrap phases |
| `[tasks.bootstrap]` | Imperative setup that no declarative section covers |

`[system.*]` and `mise system` were 2026.6.4 spellings and no longer exist. Never emit them; mise now warns on legacy command spellings.

A `[bootstrap.secrets.<name>]` input has `env` (required: the variable holding the value), `description`, and `allow_empty`. Since 2026.12.10 `fnox = "CACHE_TOKEN"` (optional `fnox_profile = "prod"`) makes mise run `fnox get` when `env` has no value — only for a secret a template actually uses, from the declaring config's root, and for a `merge = "missing"` dotfile only when the target lacks a key that needs it. The variable still wins, other hooks and installers do not inherit the value, and `mise bootstrap secrets status` lists the input as `fnox` without contacting fnox. fnox must be installed from `[tools]` or on `PATH` before a full `mise bootstrap` (it renders most templates first; `merge = "missing"` templates and dotfiles with `requires_tools = true` are the exceptions, so the latter can use an fnox the same run installs), and two config roots declaring the same fnox input conflict.

Since 2026.10.5 a config `include` (`git::`/`oci::` fragment) may carry `[bootstrap]`: it ranks below the including file key by key (lists get the shared entries first) and runs with the including file's trust. Under `MISE_SAFE=1`, project `[bootstrap]` and `[dotfiles]` are ignored.

To leave out one entry that a shared or lower config declares, set `skip = true` on it (2026.12.16), e.g. in `config.local.toml`. mise then does nothing with it and hides it from status and plans, unlike `state = "absent"`, which removes it; what was set up earlier stays, and naming a skipped package on the command line still installs it. It works on packages, files, directories, repos, services, Compose projects, systemd units, LaunchAgents, and LaunchDaemons:

```toml
[bootstrap.packages]
"apt:docker.io" = { skip = true }

[bootstrap.services.nginx]
skip = true
```

`[bootstrap.plugins]` entries may pin `#<ref>`. Since 2026.12.16 a pinned tag's commit is locked in `mise.lock` (lockfile version 8, which older mise cannot read), and when an entry's URL or ref changes, `mise bootstrap plugins apply` reinstalls the plugin, discarding local changes to its checkout (`plugins status` shows `differs`). A `version` follows tagged releases instead (2026.12.17, experimental): `mise upgrade` moves it, and `--bump` raises the written version:

```toml
[bootstrap.plugins]
krew = { url = "https://github.com/example/mise-krew", version = "1" }   # latest, exact, or prefix; `version_prefix` for tags like tool-v1.2
```

## Packages

Entries are `"manager:package" = "<version>"`; `"latest"` accepts an already-installed version rather than upgrading. Table form adds `os` (same names as `[tools]`) and, for some managers, `state = "absent"`.

```toml
[bootstrap.packages]
"apt:build-essential" = "latest"
"brew:postgresql@17" = "latest"
"brew-cask:font-jetbrains-mono" = { os = ["linux", "macos"] }
"winget:BurntSushi.ripgrep.MSVC" = { os = "windows" }
```

Managers: `apk`, `apt`, `aur`, `choco` (2026.10.20), `dnf`, `zypper`, `pacman`, `brew`, `brew-cask`, `macos-app`, `flatpak`, `flatpak-user`, `nix`, `macports` (2026.11.11), `mas`, `scoop`, `snap` (2026.10.10), `winget`, plus package plugins. Entries for a manager unavailable on the current platform are skipped, so one config works everywhere. `apt` (2026.12.15), `macports`, `pacman`, `scoop`, `snap`, and `zypper` support `state = "absent"`, as does `dnf` when it layers packages on a Fedora Atomic host. For `apt`, mise simulates the removal first and removes nothing if apt would also take a package not declared absent (it names them); configuration files and pulled-in dependencies stay. Deleting an entry never uninstalls anything.

On Arch, `apply --update` and `upgrade` run `pacman -Sy`, a partial upgrade Arch does not support. `system_packages.pacman_full_upgrade = true` (2026.12.16) runs `pacman -Syu --noconfirm` instead, at most once per run and only when there is something to install or upgrade. It upgrades every repository package on the machine, so let the user decide.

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

Since 2026.10.9 `[bootstrap.apt.sources]` adds apt repositories before `apt:` packages install, writing `/etc/apt/sources.list.d/mise-<name>.sources` with the key embedded in `Signed-By` (apt 2.4+) and running `apt-get update` once when a source changes. PPAs are added only on Ubuntu and derivatives; other sources need `uris`, `key`, and `fingerprint` (`suites`, `components`, `architectures` optional). A declared source also replaces an already-installed package from elsewhere (unless pinned or arch-qualified). Deleting an entry leaves its file; since 2026.12.15 `tailscale = { state = "absent" }` makes a full `apply` delete the source file mise wrote (a file mise did not write is left with a warning). Packages installed from it stay: declare them absent too.

```toml
[bootstrap.apt.sources]
git-core = { ppa = "git-core/ppa" }

[bootstrap.apt.sources.docker]
uris = "https://download.docker.com/linux/ubuntu"
components = "stable"
key = "https://download.docker.com/linux/ubuntu/gpg"
fingerprint = "9DC8 5822 9FC7 DD38 854A E2D8 8D81 803C 0EBF CD88"
```

`brew`/`brew-cask` do **not** require Homebrew to be installed: mise pours bottles into the canonical prefix itself. Third-party taps use the fully qualified name; add non-inferable tap URLs under `[bootstrap.brew.taps]`. Since 2026.11.11 bottles a third-party tap declares are poured, and a tap formula whose custom download strategy fetches a private GitHub release asset installs with mise's GitHub credentials (other custom strategies are still rejected). A cask entry can set its own install directory: `"brew-cask:1password" = { appdir = "/Applications" }`. Casks mise installs are invisible to Homebrew unless `[bootstrap.brew] homebrew_metadata = true` (2026.10.20), after which Homebrew owns their upgrades. `mise bootstrap packages prune --manager brew-cask` removes only casks it can prove unchanged; it names the rest, and `--force` (2026.10.21) removes them anyway. `--zap` (2026.12.4, macOS) also moves the files in each pruned cask's `zap` stanza to `~/.Trash` — only `trash`/`delete`/`rmdir` paths inside the home directory, never shared dirs such as `~/Library/Preferences` or `~/.ssh`; preview with `--zap --dry-run`. Since 2026.12.4 mise prints a formula's or cask's caveats after installing or upgrading it. Since 2026.12.9 a tap formula's build options (Homebrew's `--with-*`/`--without-*`) go in `options`, without the leading dashes: `"brew:acme/tools/widget" = { options = ["with-extras"] }`. Such an entry is always built from source, an option the formula does not declare is an error, and when the installed keg was built with another set `status` reports `options mismatch` and `apply` rebuilds it; removing `options` leaves the keg as it is until the next upgrade. Since 2026.12.15 a formula its tap no longer has is installed from the tap `tap_migrations.json` names, with a warning until the config names the new tap; reading a tap's Ruby definitions needs Ruby 3+, which mise finds on `PATH`, among its own installs, or in the Homebrew prefix, and otherwise installs when applying (a dry run only warns about the formulae it could not plan).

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
mise bootstrap packages prune --manager apt --dry-run   # 2026.12.8: also dnf, pacman, aur
```

`prune` (default `--manager brew`) keeps what the current config or any trusted config mise tracks declares; each config is read on its own, so a `state = "absent"` entry or `os` filter in one project does not remove a package another declares. Since 2026.12.8 it fails while a tracked config cannot be read (untrusted, does not parse — trust it, fix it, or add it to `ignored_config_paths`) and in safe mode.

Since 2026.12.8 `prune` also takes `apt`, `dnf`, `pacman`, and `aur`. There it removes **every** package that is neither declared nor needed by one that stays, **including packages the user installed by hand** — hundreds on a desktop install. Always run `--dry-run` first, show the list, and let the user confirm; never add `--yes` on your own (without a terminal it fails unless `--yes` or the `yes` setting is on, as in CI).

- Always kept: the package manager, `sudo`, `mise`, installed kernels, and what the distribution protects (apt essential/`required` packages and `APT::NeverAutoRemove`; dnf's release package and `/etc/dnf/protected.d`; pacman's `base` and the AUR helper). mise does not know what else the machine needs to boot or log in (boot loader, firmware, microcode, network tools): declare those first. Starting lists: `apt-mark showmanual`, `dnf repoquery --userinstalled`, `pacman -Qqen`.
- `apt`: computed like `apt autoremove` with only the declared packages marked manual, simulated on a copy of apt's state (the preview needs no root); removal is one `apt-get remove`, which keeps configuration files.
- `dnf`: members of a declared group (`"dnf:@core"`) stay; ostree hosts (Fedora Atomic) cannot be pruned.
- `pacman` removes repository packages, `aur` foreign ones (`pacman -Qm`, including locally built packages); prune `aur` first. Packages declared under either prefix stay, as do those listed in the files of the global-only `system_packages.pacman_keep_files = ["/usr/share/omarchy/install/omarchy-base.packages"]` (one package or group per line, `#` comments; absolute or `~/` paths) — for a distribution that ships its own package list. Removal is one `pacman -R` (modified config files become `.pacsave`).

A package named on the command line (`mise bootstrap packages upgrade apt:git`) does not take its version pin from `[bootstrap.packages]` (`macos-app` excepted); run `upgrade` without package arguments to apply pins. A tap formula that asks a question during a source build gets the terminal when there is one (2026.12.8); without one it usually cancels, and `--yes` does not answer it.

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

Order (abbreviated): `[bootstrap.settings.host]` (2026.12.15; part of `settings`) → accounts → plugins → packages (Command Line Tools check first) → files/directories → ssh → services → firewall → compose → repos → dotfiles → shell activation → macOS defaults → LaunchAgents → LaunchDaemons → systemd units → user → `mise install` for `[tools]`, then `[bootstrap.tools.<account>]` → `requires_tools` dotfiles (2026.12.19) → plugin packages → settings (plugins and `[bootstrap.settings.git]`) → `requires_tools` user services → `mise run bootstrap` → `[bootstrap.hooks.final]`.

Select or exclude phases with `--only` / `--skip` (repeatable or comma-separated, mutually exclusive). Part names: `accounts`, `plugins`, `packages`, `files`, `ssh` (2026.11.16), `services`, `firewall`, `compose`, `repos`, `dotfiles`, `mise-shell-activate`, `macos-defaults`, `settings` (2026.11.8), `macos-launchd-agents`, `macos-launchd-daemons` (2026.11.15), `linux-systemd-units`, `user`, `tools`, `task`, `final-hook`.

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

`on_change` (2026.12.16; a command or a list) on a file or directory entry runs after mise changes it, once all files of that phase are written and before services restart. It runs as the user running mise, so add `sudo` where needed. A failed command stops the run and all of the entry's commands run again next time, so make them repeatable; `--dry-run` only prints them:

```toml
[bootstrap.files."/etc/sysctl.d/99-inotify.conf"]
content = "fs.inotify.max_user_watches = 524288"
on_change = "sudo sysctl --system"
```

Since 2026.11.10 file and directory entries accept `permissions` as another name for `mode` (set only one), matching `[dotfiles]`. Other spellings still differ: `[bootstrap.files]` uses `template = true` and `state = "absent"` where `[dotfiles]` uses `mode = "template"` / `mode = "absent"`; only `[bootstrap.files]` sets `owner`/`group`, and only `[dotfiles]` symlinks.

Since 2026.12.15 a declared `owner`/`group` that the current user can set (own file, own group) applies without `sudo`; status and `plan` mark changes that need it as `(sudo)`, and JSON as `needs_sudo`. A reload or restart a file `notify`s is recorded before the file is written, so a run that stops early makes it next time.

## Platform Units And Defaults

- Compose project values render Tera, e.g. `project_dir = "{{ config_root }}/mempalace"`, so shared config needs no machine-specific paths (no `exec()`).
- systemd units support `state = "absent"` and `mise bootstrap unapply`.
- systemd units (`[bootstrap.linux.systemd.units.<name>]`) accept `before`, `binds_to`, `part_of`, and `conflicts` (lists of unit names) next to `after`/`wants`/`requires`, and service-only `exec_start_pre` / `exec_start_post` lists (one `ExecStartPre=`/`ExecStartPost=` line each).
- LaunchAgents accept `process_type` = `Background`, `Standard`, `Adaptive`, or `Interactive` (exact launchd spelling; anything else is an error), and since 2026.10.20 `launch_events` (launchd `LaunchEvents`, tables keyed by quoted stream then event name, properties in launchd's case), e.g. `[bootstrap.macos.launchd.agents.usb-handler.launch_events."com.apple.iokit.matching".apple-usb]` with `IOProviderClass = "IOUSBHostDevice"`. The program must consume the stream (`xpc_set_event_stream_handler`).
- `mise bootstrap services apply <name>… [--dry-run]` (2026.12.10) applies only the named `[bootstrap.services]` entries and leaves every other declared service as it is; an undeclared name fails before anything changes. When two entries name one unit (`docker` and `docker.service`), name both. On macOS and Windows, naming user services applies them from a config that also declares Linux units, which a bare `apply` refuses.
- To start and enable a systemd **user** unit a package already ships (e.g. `gnome-keyring-daemon`), declare `[bootstrap.services.<unit>]` with `scope = "user"`, `state = "running"`, `enabled = true` and no `command`/`builtin` (2026.10.20, Linux-only; no root needed; a bare name gets `.service`).
- `state = "unchanged"` (2026.11.10) on a systemd service (system or existing user unit) only enables it for boot and never starts, stops, or restarts it (a `notify`ing file does not either) — e.g. a login manager that would replace the console you provision from: `[bootstrap.services.greetd]` with `state = "unchanged"`, `enabled = true`. Not with `masked = true`, nor for services mise defines with `command`/`builtin`.
- LaunchAgents accept `soft_resource_limits` / `hard_resource_limits` (2026.11.6) — tables of `core`, `cpu`, `data`, `file_size`, `memory_lock`, `number_of_files`, `number_of_processes`, `resident_set_size`, `stack` (bytes; `cpu` in seconds; soft ≤ hard) — e.g. `soft_resource_limits = { number_of_files = 10240 }` for a server, since launchd starts agents with 256 open files.
- LaunchAgents for a user with no desktop login (service account, SSH-only) load into `user/<uid>` with `LimitLoadToSessionType = Background` since 2026.11.15 (apply warns that launchd may not restart them after a reboot until a login); the next apply after a desktop login moves them to `gui/<uid>`.
- **LaunchDaemons (2026.11.15):** `[bootstrap.macos.launchd.daemons."<label>"]` takes the agent keys plus `user`/`group` (root and the user's primary group by default; the account must exist — since 2026.11.16 `[bootstrap.users]` can create it on macOS too) and `requires_paths` (absolute paths that must exist before mise loads it; status shows `waiting for <path>`). Paths must be absolute (no `~`). mise writes `/Library/LaunchDaemons/dev.mise.<label>.plist` (`root:wheel`, `0644`) and runs `launchctl bootstrap system` via `sudo`, only when something changed. Removing a declaration or `bootstrap unapply` leaves the daemon loaded; `sudo launchctl bootout system/dev.mise.<label>` and delete the plist.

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

- LaunchAgents and LaunchDaemons accept `low_priority_io = true` (throttle disk I/O only) and `abandon_process_group = true` (let background processes the job started outlive it) since 2026.12.1.
- LaunchAgents and LaunchDaemons accept `start_on_mount = true` (2026.12.8; launchd `StartOnMount`), which starts the job every time a filesystem mounts (an SD card, but also disk images and network shares). launchd does not say which volume, so the program must check for the one it wants and exit otherwise.
- LaunchAgents and LaunchDaemons accept `keep_alive_path_state = { "~/.local/state/reply-watch/active" = true }` (2026.12.11; launchd `KeepAlive.PathState`, not with `keep_alive`): `true` keeps the job running while the path exists, `false` while it does not. launchd still starts the job once when it loads it, so the program must check for the file itself. Daemon paths must be absolute (no `~`) and in a directory only the intended account can write, since whoever creates the file decides when the daemon runs.
- LaunchAgents and LaunchDaemons accept `keep_alive_crashed = true` (2026.12.19; not with `keep_alive`), which restarts the program only after a crash signal such as `SIGSEGV`. An exit with an error code leaves it stopped; `keep_alive_on_failure = true` restarts after both.
- A `state = "running"` service whose last start systemd skipped because of the unit's own `Condition*=`/`ExecCondition=` (e.g. smartmontools on a VM) shows as `skipped by its own condition` and is not drift (2026.12.15).
- **Linux firewall** (2026.12.15): `mise bootstrap firewall status` also shows the systemd unit that loads the rules at boot (a stopped or disabled one is drift, fixed by `apply`) and lists rules no config declares any more as `not declared, kept on record`. Those stay in force but move after every declared rule on nftables and UFW, so removing the declaration of an allow that preceded an overlapping deny stops that traffic. Remove a rule with `state = "absent"`.
- **`restart_when` (2026.11.16)** on a LaunchAgent/LaunchDaemon, a `[bootstrap.services]` entry, or a systemd service: a check that must exit 0 before mise restarts, reloads, or stops a *running* service (e.g. wait until a CI runner has no job). Keys: `run` (required, `sh -c` as the user running mise), `timeout` (`"15m"`), `interval` (`"10s"`), `on_timeout` (`"fail"` or `"skip"`, which leaves the old definition running and warns). Other entries apply first; `--force-restart` on `mise bootstrap`, `bootstrap remote`, or a part's `apply` skips the checks. A notified reload/restart that did not happen stays pending for the next run.

```toml
[bootstrap.macos.launchd.daemons."ci.actions-runner"]
# ...
restart_when = { run = "! pgrep -f Runner.Worker", timeout = "15m", on_timeout = "skip" }
```

- **macOS accounts (2026.11.16):** `[bootstrap.users]` / `[bootstrap.groups]` work on macOS through `dscl`/`dseditgroup`; `hidden = true` hides a user from the login window. `system`, `exclusive_groups`, `move_home`, and `remove_home` are Linux-only, and macOS never renumbers an existing account. File `owner`/`group` may also be numeric IDs (`owner = "450"`), checked when the files step runs, so accounts created earlier in the run can own files.
- **Sub-UID/sub-GID ranges (2026.12.15, Linux only):** `subuids = { start = 1000000, count = 2097152 }` and `subgids` on a `[bootstrap.users.<name>]` entry set the user's *only* range in `/etc/subuid` / `/etc/subgid`, for rootless containers (Podman's `--userns=auto` needs more than the default 65536). An overlap with another user's range is refused. After changing the range of a user who already runs Podman, run `podman system migrate` as that user; mise does not.
- **macOS power and host checks (2026.11.16):** `[bootstrap.settings.macos.power]` takes `pmset -a` keys (`sleep = 0`, `autorestart = true`, `womp = true`), set via sudo only when they differ. A `defaults_entries` item with `scope = "system"` writes `/Library/Preferences/<domain>.plist` (not with `host = "current"`). `[bootstrap.settings.macos.expect]` declares state mise can only check — `filevault`, `auto_login` (user name, `true`, or `false`), `screen_lock` — and `mise bootstrap` fails at the end with how to fix each (a dry run warns). `[bootstrap.settings.macos.spotlight] indexing = false` runs `sudo mdutil -a -i off` when a volume differs. All apply in the `macos-defaults` step.
- **Xcode Command Line Tools (2026.11.16):** `[bootstrap.macos] command_line_tools = true` installs them with `softwareupdate` via sudo (no GUI dialog) before plugins and packages; ignored off macOS, skipped by `--skip packages`. `mise bootstrap macos command-line-tools status|apply [--dry-run]` works without the setting.
- **macOS Application Firewall (2026.11.16):** `[bootstrap.macos.firewall]` (`state = "enabled"|"disabled"`, `block_all`, `stealth_mode`, `allow_signed`, `allow_signed_downloaded`) with `[bootstrap.macos.firewall.apps]` paths set to `"allow"`, `"block"`, or `"absent"`, applied with `socketfilterfw` through the same `mise bootstrap firewall status|apply` and firewall step. Declaring the section turns the firewall on unless `state = "disabled"`; over SSH, settings that would block Remote Login are refused. `[bootstrap.linux.firewall]` stays Linux-only.

```toml
[bootstrap.settings.macos.power]
sleep = 0
autorestart = true

[bootstrap.settings.macos.expect]
filevault = false
auto_login = true

[bootstrap.macos.firewall]
stealth_mode = true

[bootstrap.macos.firewall.apps]
"/opt/homebrew/bin/node" = "allow"
```

- **macOS preferences moved (2026.11.8):** `dock`, `finder`, `keyboard`, `trackpad`, `defaults`, `defaults_entries`, and `login_items` now live under `[bootstrap.settings.macos]` with the same keys. The old `[bootstrap.macos.*]` spelling still works (the new one wins when both set a key), warns from 2027.5.0, and stops being read in 2028.5.0. Older mise ignores `[bootstrap.settings.macos]`, so keep the old spelling until every machine reading the config runs 2026.11.8+. `[bootstrap.macos.launchd.agents]` does not move.
- `[bootstrap.settings.macos.login_items] apps = ["/Applications/Ghostty.app", "~/Applications/Example.app"]` (2026.10.9) declares Open-at-Login apps. It is additive by default; `exclusive = true` makes `apply` remove undeclared entries too. Applied with the macOS defaults.
- Since 2026.12.8 string values under `[bootstrap.settings.macos.defaults]` and in `defaults_entries` are templates (nested arrays and tables too; no `exec()`), e.g. `location = "{{ env.HOME }}/Pictures/Screenshots"` under `[bootstrap.settings.macos.defaults."com.apple.screencapture"]`, so one config serves several users. Keys are not rendered, a value that fails to render warns and is skipped, and geometry strings such as `{{0, 0}, {800, 600}}` are kept as written (wrap any other literal `{{`, `{%`, `{#` in `{% raw %}…{% endraw %}`). Named settings such as `dock` are not templates. A preference container that cannot be written (a sandboxed app's) no longer stops the run: mise writes the rest, finishes `apply`/`mise bootstrap`, then exits with an error listing what it could not write — grant access, restart the terminal, run again.
- A sandboxed app that was never launched has no container, so since 2026.12.10 mise does not write its domain to `~/Library/Preferences` (the app would never read it): `status` shows the preferences as unset, and `apply` writes the rest, finishes the run, and exits with an error asking to open the app once and run it again. To create the container during bootstrap, open the app from a `pre-defaults` hook (`open -gj -b com.apple.Safari`) and wait for `~/Library/Containers/<bundle id>` to appear. Writing another app's container may also need Full Disk Access for the terminal.
- For `defaults -currentHost` preferences, use an explicit entry with `host = "current"` (default `"any"`):

```toml
[[bootstrap.settings.macos.defaults_entries]]
domain = "NSGlobalDomain"
key = "com.apple.mouse.tapBehavior"
host = "current"
value = 1
```

## Settings Plugins

Experimental (`experimental = true`), 2026.11.8. A bootstrap settings plugin applies one program's or desktop's settings from `[bootstrap.settings.<plugin>]`; mise compares the declared values with what the plugin reports and writes only the differences. Which keys exist is up to the plugin (`macos`, `git`, and `host` are built in and cannot be plugin names).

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

The settings commands do not install plugins — run `mise bootstrap plugins apply` first. `bootstrap status`/`plan` check only the built-in `host` section, not plugin or Git settings; use `settings status` for those. A section for a plugin that is not installed or not for this OS is skipped, so one config can hold every platform's settings. Sections merge across config files key by key; independent config roots that set one key differently make apply refuse. Authoring: [plugin-development.md](plugin-development.md).

### Hostname And Timezone

`[bootstrap.settings.host]` (2026.12.15, not experimental; Linux with systemd and macOS) sets either key with `sudo`, only when it differs, before everything else in the run:

```toml
[bootstrap.settings.host]
hostname = "{{ bootstrap.host.name }}"   # inventory name on a remote run; a local run then leaves the hostname alone
timezone = "Europe/Berlin"               # IANA name; Linux needs its file in /usr/share/zoneinfo
```

On Linux it also keeps the `127.0.1.1` line of `/etc/hosts` naming the machine; on macOS it sets `HostName`, `ComputerName`, and `LocalHostName`. System files, services, and Compose templates render before anything changes, so on the run that renames the machine they still see the old hostname. On cloud images, cloud-init resets the name at boot unless `preserve_hostname: true` is set. `--skip settings` leaves it out; `mise bootstrap settings status|apply host` works on it alone.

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

## SSH Keys And Client Config

`[bootstrap.ssh]` (2026.11.16, Linux and macOS) manages public keys and agent pointers only — mise never creates or reads private keys.

```toml
[bootstrap.ssh.authorized_keys.deploy]
mode = "exact"                       # default "ensure" adds keys and keeps others
key_files = ["keys/alice.pub"]       # relative to the declaring config file
keys = ["ssh-ed25519 AAAA... ci@example"]

[bootstrap.ssh.config."*"]
identity_agent = "1password"         # or "secretive", a socket path, "none", "SSH_AUTH_SOCK"

[bootstrap.ssh.config."build-*.internal"]
user = "ci"
port = 2222
```

Every line is validated before writing. Exact mode backs up the old file as `authorized_keys.mise-backup-<timestamp>` and, over SSH or sudo, refuses to drop the key the session logged in with (lockout guard); `mise bootstrap ssh apply --force` overrides it (the full `mise bootstrap` has no such flag). Client entries (`hostname`, `user`, `port`, `identity_agent`, `identity_file`, `identities_only`, `os`) live in a `# >>> mise:ssh >>>` region of `~/.ssh/config` (a symlinked config is refused; `Host *` goes last). Commands: `mise bootstrap ssh status [--json|--missing]`, `mise bootstrap ssh apply [--dry-run]` (2026.12.15: `--authorized-keys` skips the client entries; `--except-user <user>`, also on `mise bootstrap accounts apply`, leaves one user alone).

## Repeated Entries And Other Accounts' Tools

`[bootstrap.repeat.<name>]` (2026.11.16) declares entries once and expands them per item. `for_each` is a number N (items `1`..N), an array, or a template rendering a whole number or JSON array (`| json_encode()`); copies read `{{ repeat.item }}`, `{{ repeat.index }}` (from 0), `{{ repeat.name }}`, plus `bootstrap.host`, `vars`, `env` (no `exec()`). Blocks can hold `files`, `directories`, `users`, `groups`, `tools`, `services`, `compose`, `repos`, `macos.launchd.agents`/`.daemons`, and `linux.systemd.units`; every copy needs its own key, and lowering the count stops managing copies without removing what they created.

```toml
[bootstrap.repeat.runners]
for_each = "{{ bootstrap.host.vars.runners | default(value=1) }}"

[bootstrap.repeat.runners.directories."/opt/ci/runner-{{ repeat.item }}"]
owner = "mise-ci"
```

`[bootstrap.tools.<account>]` (2026.11.16) installs tools as another existing (or `[bootstrap.users]`-declared) account, into its own mise data dir, via a sudo helper running `mise install --no-config` in a clean environment. `env` cannot set `HOME`/`USER`/`LOGNAME`; the account must be able to write any dirs `env` names. `mise` (2026.12.2) names an absolute, root-owned mise the account can run — a `~/.local/bin/mise` in another user's home usually fails with `account '…' cannot run …`.

```toml
[bootstrap.tools.mise-ci]
tools = { "rust[components=rustfmt,clippy]" = "stable", node = ["22", "24"] }
env = { CARGO_HOME = "/opt/mise-ci/cargo", RUSTUP_HOME = "/opt/mise-ci/rustup" }
mise = "/usr/local/libexec/mise"
```

## Hooks

Phases: `pre/post-packages`, `pre/post-repos`, `pre/post-dotfiles`, `pre/post-defaults`, `pre/post-user`, `pre/post-tools`, and `final`. Values are a command string, an array of strings, or a table with `run`. Hooks run in the current process environment, so wrap tool usage in `mise exec --`.

```toml
[bootstrap.hooks.post-tools]
run = ["mise exec -- node --version"]

[bootstrap.hooks]
post-defaults = "killall Dock || true"
```

These run on the machine being bootstrapped (each host, in a remote run); for commands on the controlling machine around `mise bootstrap remote`, use `[bootstrap.remote.hooks]` (see Remote). Since 2026.10.18 a hook table may set `run_windows`, which replaces `run` on Windows; a table with only `run_windows` does nothing elsewhere. Since 2026.10.22 a table's `description` is printed in place of the command; otherwise mise prints only the command's first line (`--verbose` and `--dry-run` print it in full).

## Login Shell

`[bootstrap.user] login_shell` takes an absolute path or, since 2026.10.17, a bare name (`login_shell = "fish"`) resolved after packages install, from `PATH` (never shims) then the usual package-manager dirs; the resolved path goes into `/etc/shells` and `chsh`. It is also a template (`"{{ system_brew_prefix }}/bin/zsh"`, no `exec()`). Shells from package-manager *plugins* install after the user phase, so on a first run use `mise bootstrap --skip user` then `mise bootstrap user apply`. Since 2026.12.10 mise changes the shell with root's `chsh` first when sudo needs no password (`sudo -n chsh -s <shell> <user>`, or `sudo -A` with a `SUDO_ASKPASS` helper such as `--ask-sudo-password` provides), so a run without a terminal no longer fails on `chsh`'s password prompt; when sudo refuses, is not installed, or `system_packages.sudo = false`, it runs the user's own `chsh`, which asks for the account password. `--dry-run` prints which of the two it expects to use.

## Status And Plan

```bash
mise bootstrap status --json
mise bootstrap status --missing     # whole declarative surface
mise bootstrap plan --json
mise bootstrap plan --detailed-exitcode   # 0 no change, 2 changes, 1 failure/unknown
mise bootstrap plan --unprivileged        # never asks for sudo; root-only state shows unknown
mise bootstrap status --last-applied [--json]   # record of the last successful apply (2026.11.16)
mise bootstrap <part> status
```

Since 2026.11.16 every successful, non-dry-run apply writes a last-applied record (mise version, time, user, envs, config hash, `--only`/`--skip`, per-kind change counts; for remote runs also the source commit, dirty flag, and `user@host`; never secrets) to `/var/db/mise/bootstrap/last-applied.json` (macOS) or `/var/lib/mise/bootstrap/last-applied.json` (Linux) when root or `sudo -n` works, else `$MISE_STATE_DIR/bootstrap/last-applied.json`. A failed `[bootstrap.settings.macos.expect]` check is an unknown resource, so `plan --detailed-exitcode` fails until fixed.

`plan` covers the hostname and timezone (2026.12.15), packages, accounts, files/directories, services, the firewall, Compose projects, and since 2026.11.8 Git repositories; hooks appear with the action `run` but do not count as changes for `--detailed-exitcode`. Dotfiles, activation, macOS defaults, LaunchAgents and LaunchDaemons, systemd units, the login shell, tools, settings plugins, and the `bootstrap` task are not planned — use `--dry-run` for the whole run.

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
"~/src/private" = { url = "git@github.com:example/private.git", optional = true }
```

`optional = true` (2026.12.4) turns a Git clone/update failure into a warning so the run continues (retried next run) — e.g. a private repo reachable only after signing in to an SSH agent. Local changes or a different origin still stop the run, and dotfiles sourced from an uncloned repo still fail. A failed update returns the checkout to its previous commit.

Since 2026.12.10 `config` (a `key=value` string or a list) sets Git config in the new repository, applied before anything is fetched (first clone only; later, run `git config` there or `mise bootstrap repos exec`), and `bare = true` clones with `git clone --bare` for a repository worked on through `git worktree` checkouts:

```toml
[bootstrap.repos]
"~/src/work" = { url = "git@github.com:example/work.git", config = ["user.email=me@work.example", "core.autocrlf=false"] }
"~/src/project.git" = { url = "git@github.com:example/project.git", bare = true, config = "remote.origin.fetch=+refs/heads/*:refs/remotes/origin/*" }
```

A bare clone sets no fetch refspec, hence the `config` above to track the remote's branches as `origin/*`. `apply` only clones a missing bare repository; `update` runs `git fetch --prune --tags origin` and leaves local branches alone. `bare` cannot be combined with `ref` or `submodules`, and a working-tree checkout where `bare = true` is declared (or the reverse) is a conflict.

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

A host that starts with only `root` (2026.12.15): `mise bootstrap remote web1 --initial-user root` hands it over to the inventory `user`. mise first connects as `root` and applies only `[bootstrap.users]`, `[bootstrap.groups]`, and `[bootstrap.ssh.authorized_keys]`, checks over a new connection that the user can log in with a key and `sudo` without a password (granting that for the run in `/etc/sudoers.d/mise-first-run` if needed), then runs the whole bootstrap as that user and removes the grant. Until those checks pass nothing that could lock `root` out has run. Declare a lasting sudo rule in the config; once the user works, the flag does nothing. It cannot be combined with `--adopt`, `--ask-sudo-password`, or `--sudo-askpass`; preview with `--dry-run`.

Several hosts (2026.11.16): hosts run one at a time by default and a failure does not stop the others. `--parallel <N>`, `--max-failures <N>` / `--fail-fast`, and a final table (`ok`/`failed`/`skipped`/`unhealthy`, duration, changes). `--ask-sudo-password` asks each host's sudo password once up front (checked with `sudo -k -S -v`, then answered for every sudo through a forwarded socket — any process of that account on the host can read it during the run); `--sudo-askpass '<cmd>'` gets it from a local command (`MISE_REMOTE_HOST` set) for unattended runs. Without either, a run with no terminal fails sudo at once instead of hanging. With parallel or prefixed output, SSH uses `BatchMode=yes` (use `ssh-agent`, known host keys) and `--prompt-secrets` is refused.

Rolling apply (2026.11.16): `[bootstrap.remote.rollout]` (or `--rolling`, `--batch-size <N>`) applies in batches, running a health check after each host and stopping after the first batch with a failure. Checks run `local` (on this machine, `sh -c`) or `host` (over SSH), retried every `interval` (`10s`) until `timeout` (`5m`); a host's own `health_check` replaces the rollout's. CLI overrides: `--health-check-local/--health-check-host <CMD>`, `--health-check-timeout`, `--health-check-interval`, `--no-rolling`.

```toml
[bootstrap.remote.rollout]
batch_size = 1
health_check = { local = "./scripts/runners-online.sh \"$MISE_REMOTE_HOST\"", timeout = "10m" }

[bootstrap.remote.hooks]          # run on THIS machine, not on the hosts
pre-run = "gh variable set MACOS_SELF_HOSTED --body false"
post-run = "test \"$MISE_BOOTSTRAP_REMOTE_OUTCOME\" = success && gh variable set MACOS_SELF_HOSTED --body true"

[bootstrap.remote.forward]
cache_token = true                # forward this machine's env value
runner_token = { command = "gh api -X POST repos/acme/app/actions/runners/registration-token --jq .token" }
```

`[bootstrap.remote.hooks]` (2026.11.16) phases are `pre-run`, `pre-host`, `post-host` (also after a failure; before the health check), and `post-run` (always, even on Ctrl-C), with `MISE_BOOTSTRAP_REMOTE_*` variables (`PHASE`, `HOSTS`, `HOST`, `DESTINATION`, `TAGS`, `OUTCOME`, `ERROR`, `FAILED_HOSTS`, `SKIPPED_HOSTS`). They follow task trust rules and are skipped by safe mode and `MISE_NO_HOOKS=1`. `[bootstrap.remote.forward]` (2026.11.16) resolves secret inputs locally and sends them over the SSH connection's stdin, never a command line; on the host they are env vars for the whole run (hooks, task, `secret()`). `--dry-run` neither runs the command nor sends a value; the host's mise must be new enough to redact it.

```bash
mise bootstrap remote --tag ci --ask-sudo-password --parallel 4 --max-failures 2
mise bootstrap remote status [--tag mac-ci] [--json] [--jobs N] [--no-fail]   # SSH, mise version, last-applied, drift (2026.11.16)
mise bootstrap remote exec --tag mac-ci --sudo -- launchctl print system/dev.mise.ci.actions-runner
gh auth token | mise bootstrap remote exec mac1 -- sh -c 'umask 077; cat > ~/.runner-token'
```

`remote status` never prompts (BatchMode, plan with `--unprivileged`) and exits 1 on unreachable hosts or pending drift (not for unknowns). `remote exec` (2026.11.16) runs one command on inventory hosts without uploading anything or needing mise there; words after `--` are quoted for the remote shell (use `sh -c '…'` for pipes), `--sudo` prefixes `sudo --`, `-t` allocates a terminal so sudo can prompt (not with `--parallel`), stdin is replayed to every host, and with several hosts it exits 1 if any failed.

## Pull Mode

`mise bootstrap pull` (2026.11.16, macOS or Linux with systemd, Git 2.34+, OpenSSH 8.8+) keeps a host converged without anyone at a terminal: a root LaunchDaemon (`dev.mise.bootstrap-pull`) or systemd timer (`mise-bootstrap-pull`) fetches a pinned ref of a config repository and runs `mise bootstrap --yes` as root for each new commit **signed by an SSH key in the pinned allowed-signers file** (GPG/X.509, GitHub web merges, and unsigned commits are refused; commits must descend from the last applied one). Good for CI-runner fleets.

```bash
sudo /usr/local/libexec/mise bootstrap pull install \
  --repo https://github.com/example/fleet.git --ref main \
  --allowed-signers ./allowed_signers --env mac-ci --user admin --interval 30m
mise bootstrap pull status [--json]        # no root needed; shows last run, last apply, changes (2026.12.2)
sudo mise bootstrap pull run --force       # re-apply the current commit now
sudo mise bootstrap pull uninstall [--purge]
```

- The service runs the mise that ran `install` (or `--mise-bin`); it and every parent dir must be root-owned and root-writable only, so copy `~/.local/bin/mise` to e.g. `/usr/local/libexec/mise` first. Private repos use root's Git credentials. State lives in `/var/db/mise/bootstrap-pull` (macOS) or `/var/lib/mise/bootstrap-pull` (Linux), overridable with `--dir`/`MISE_BOOTSTRAP_PULL_DIR`.
- `--user <account>` makes root act for that account (`SUDO_USER`, `MISE_BOOTSTRAP_USER`): Homebrew, per-user preferences, LaunchAgents, dotfiles, shell activation, repos, and tools run as the account from a private copy of the checkout; root-only secret inputs are not available there. `--no-user`, `--no-env`, `--no-self-update` clear a value.
- `--self-update` (with `--self-update-interval`, default daily, `0` = only on apply) updates the pinned mise; since 2026.12.2 a new release re-applies the current commit without a new commit. Requires a release-binary mise, not Homebrew's.
- Since 2026.12.2 re-running `install` changes only the flags passed and keeps the rest of the pin (it prints each change; `--dry-run` previews). A different `--repo`/`--ref` discards the checkout and state.
- Runs have no terminal: anything that would prompt (e.g. a missing secret input) fails. A failed apply checks out the last good commit again and retries with backoff up to a day; runs over 4 hours are stopped. Output goes to root-only `pull.log`.

## Working Rules

- Treat `mise bootstrap` as destructive: trust, `--dry-run`, `plan`, then apply.
- Never suggest it as part of a project workflow; project tooling belongs in `[tools]`/`[tasks]`.
- Keep machine setup in `[bootstrap.*]` and project tools in `[tools]` even in the same file.
- Prefer declarative sections over `[tasks.bootstrap]`; the task re-runs every time.
