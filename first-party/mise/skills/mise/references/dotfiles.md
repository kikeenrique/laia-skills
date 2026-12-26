# Dotfiles

Use this reference when mise should track, copy, link, template, or edit configuration files such as `~/.zshrc` or `~/.gitconfig`. This is stable, and it is configured in a **top-level `[dotfiles]` table**, not under `[bootstrap]`.

Commands live under `mise dotfiles` (alias `mise dot`, the spelling upstream docs use). `mise bootstrap dotfiles` is the same command mounted a second time; since 2026.10.5 it is hidden from help and the CLI reference but keeps working. Prefer `mise dot` in new instructions.

## Two Uses

- **Track in place**: keep the file where it is and save a version history of it.
- **Manage from a source**: mise creates the target from a source file you maintain.

Track an existing file:

```bash
mise dot track ~/.zshrc
```

which records in the global config:

```toml
[dotfiles]
"~/.zshrc" = { mode = "track" }
```

## Modes

| Mode | Apply behavior |
| --- | --- |
| `symlink` | Link one file or a whole directory. Default. |
| `symlink-each` | Create directories and link each file inside them. |
| `copy` | Copy, overwriting matching files at the target. |
| `template` | Render the source with the Tera template engine. |
| `track` | Leave the file in place, save its history only. |
| `track-local` | Like `track`, but the history stays on this machine and is never synced. |
| `absent` | Remove a file or symlink at the target; takes no source. |
| `fnox` | Write the file [fnox](https://fnox.jdx.dev) stores for the target; takes no source (2026.10.23). |

```toml
[dotfiles]
"~/.config/nvim" = { source = "dotfiles/nvim", mode = "symlink" }
"~/.config/app.conf" = { source = "dotfiles/app.conf", mode = "copy" }
```

`dotfiles.root` (default `~/.dotfiles`) is where `add` saves captured sources; since 2026.10.20 it renders templates, e.g. `root = "{{ mise_config_dir }}/home"` (a relative result resolves against the config root). `dotfiles.default_mode` (default `symlink`) is what `add` applies. In `copy` mode, `apply` overwrites edits made directly to the target — run `add` first to capture them. A `template` target edited by hand is still overwritten, but since 2026.10.21 `apply` warns first; since 2026.11.8 it also warns for a `copy` target edited since mise wrote it (marked in `--dry-run` and the confirmation list; files mise has no record of, and directory copies outside a group, are not checked). Without a terminal (scripts, agent shells, `ssh` without `-t`), `apply` refuses to replace an untracked `copy` target whose content differs and names `--yes` (2026.11.7) — `mise dot undo` could not bring that edit back.

`mode = "fnox"` keeps a secret file such as `~/.npmrc` out of the dotfiles repository: store it with `fnox set --file ~/.npmrc` (fnox 1.44.0+), declare `"~/.npmrc" = { mode = "fnox" }`; `apply` runs `fnox get --file` (may prompt), `mise dot edit` runs `fnox edit --file`, and `mise dot add` never captures it.

More entry keys:

```toml
[settings]
dotfiles.relative_symlinks = true   # Stow-style relative links; per-entry `relative = false` overrides

[dotfiles]
# dot-bashrc -> ~/.bashrc (Stow --dotfiles); needs a directory source with symlink-each or copy
"~" = { source = "home", mode = "symlink-each", dot_prefix = true, exclude = ["README.md"] }
# applied from a linked git worktree, link into the main checkout instead so the link survives
# removing the worktree (2026.11.14; symlink/symlink-each; the source must exist in the main checkout)
"~/.config/mise/config.toml" = { source = "mise.global.toml", main_checkout = true }
"~/.netrc" = { source = "netrc.tera", mode = "template", permissions = "0600" }
"~/.ssh" = { permissions = "0700" }   # manage only the mode, not the contents
# seed once, then leave it to the user (2026.10.22); an existing file is never touched
"~/.config/mise/conf.d/private.local.toml" = { source = "templates/private.toml", mode = "copy", permissions = "0600", create_if_missing = true }
# write after other entries/groups of the same apply (2026.11.0): group names or target paths
"~/.workrc" = { mode = "fnox", depends = ["secrets", "~/.ssh/encryption_ed25519"] }

# one source, a different destination per platform (most specific variant wins)
[dotfiles."vscode/settings.json"]
source = "dotfiles/vscode/settings.json"
mode = "copy"
variants = [
  { os = "macos", target = "~/Library/Application Support/Code/User/settings.json" },
  { os = "linux", target = "~/.config/Code/User/settings.json" },
]
```

Variant selectors are `os` (optionally with arch), `profile` (a mise env), and `default = true`; no match skips the entry. Since 2026.10.18 a variant's `target` is a template (`env`, `xdg_config_home`, `config_root`, `mise_config_dir`, …, and `vars` since 2026.12.16; no `exec()`) that must render to an absolute or `~/` path, e.g. `variants = [{ default = true, target = "{{ xdg_config_home }}/examplectl" }]`; the entry key is not rendered. Templates can read declared `[bootstrap.secrets]` inputs with `{{ secret(name="logical_name") }}`; pass `--prompt-secrets` to prompt for missing values.

A `source` can be a template too (2026.12.16; same context, no `exec()`), so one entry deploys a different file per `[vars]` value: `"~/.config/kitty/kitty.conf" = "themes/{{ vars.theme }}/kitty.conf"`. After changing a var, run `mise dot apply`; before changing one a `target` reads, run `mise dot unapply <old path>`, since the old file is not removed.

Templates can share parts (2026.12.19): `{% include "shared.tera" %}` renders another file with the same variables and functions, relative to the directory of the declaring config file (literal name only; also in blocks and merge sources with `template = "tera"`). An included file can run `exec()`, so review it like the template. `exec()` in a template and `mode = "fnox"` find installed `[tools]` without shell activation.

`mise bootstrap` applies dotfiles before it installs `[tools]`. An entry or group that needs one of those tools takes `requires_tools = true` (2026.12.19) and is applied after them: `"~/.npmrc" = { mode = "fnox", requires_tools = true }`. Plain `mise dot apply` ignores the key.

## Edit Entries

Edit entries manage one block or line inside a file, keyed by target path plus an id. mise delimits them with `# >>> mise:<id> >>>` markers.

```toml
[dotfiles]
"~/.zshrc/activate" = { block = 'eval "$(mise activate zsh)"' }
"/etc/hosts/dev" = { line = "127.0.0.1 dev.local" }
"/etc/zshrc/zdotdir" = { line = 'ZDOTDIR=$HOME/.config/zsh/', position = "prepend" }
"~/.gitconfig/identity" = { source = "snippets/git-identity.tmpl", template = "tera" }
```

For an edit entry, `source` must be paired with `template = "tera"` or `merge`; a table with only `source` is a whole-file entry using `dotfiles.default_mode`.

**Merge entries** own only some keys of a JSON, JSONC (2026.10.22), TOML, YAML, or INI (2026.10.23) file that an application also writes (Codex, Claude Code settings, VS Code `settings.json`, `pip.conf`). The format comes from the target's extension (`.json`, `.jsonc`, `.toml`, `.yaml`/`.yml`, `.ini`), or set `format = "jsonc"|"ini"|…` when it doesn't name the format:

```toml
[dotfiles]
"~/.codex/config.toml/shared" = { source = "codex/shared.toml", merge = true }    # enforce these keys
"~/.codex/config.toml/defaults" = { source = "codex/defaults.toml", merge = "missing" }  # only fill absent keys
"~/.claude/settings.json/shared" = { merge = true }   # source inferred: <dotfiles.root>/.claude/settings.json
"~/.config/Code/User/settings.json/shared" = { source = "vscode/shared.json", merge = true, format = "jsonc" }
"~/.config/pip/pip.conf/shared" = { source = "pip/shared.conf", merge = true, format = "ini" }
```

Tables merge recursively; scalars and arrays are replaced; keys only the target has are left alone, and so are keys later removed from the source unless the entry sets `prune = true` (below). `merge = "missing"` never overrides a value the app chose. `status`/`diff` report drift only in owned keys; TOML/YAML/JSONC keep comments and formatting (JSONC: comments and trailing commas, no other JSON5); INI follows Python's `configparser` (only lines starting `#`/`;` are comments, values are strings, sections merge key by key); an unparseable target (including comments in a plain `.json` file) is never overwritten; `unapply` leaves merged keys in place. If the target is a symlink to the entry's own source, `apply` replaces it with a copy first, so switching from `symlink` to `merge` keeps the app's state.

`prune = true` on a `merge = true` entry (2026.12.19; ignored with `"missing"`) removes a key from the target after it leaves the source, if it still holds the value mise last wrote. mise records keys from the first apply that has `prune`, so apply once **before** deleting a key. Every key in the source counts as mise's, even one the file already had: trim the source to the owned keys first. Deleting the whole entry removes nothing; empty the source and apply, then delete the entry.

A merge entry takes `permissions` (2026.10.22), applied only when `apply` creates the file. A `merge = "missing"` entry with `template = "tera"` may call `{{ secret(name="…") }}` for declared `[bootstrap.secrets]`; mise reads or prompts for a secret only when the key it fills is missing (2026.10.24), so later applies with `--prompt-secrets` ask only for newly added keys. `status`/`diff` never read secrets; enforced `merge = true` entries cannot use `secret()`.

## Groups

`[dotfile_groups.<name>]` deploys a Stow-style tree without listing files; a machine picks the groups it applies:

```toml
[dotfile_groups.home]
root = "home"            # relative to dotfiles.root (defaults to the group name since 2026.11.12); target defaults to ~
dot_prefix = true        # dot-config/ deploys as .config/
exclude = ["README.md"]  # also: target, mode (symlink-each default, copy, symlink), manifest, relative

[dotfile_groups.home.entries]   # [dotfiles] syntax, cut out of the walk
"~/.config/kitty" = { mode = "symlink" }
"~/.gitconfig" = { source = "git/config.tmpl", mode = "template" }

[bootstrap]
dotfile_groups = ["home"]   # unset: every group applies
```

Since 2026.10.21 a selected name with no `[dotfile_groups]` table that matches a directory under `dotfiles.root` is a group with the defaults (deployed into `~` file by file), so a Stow package tree needs only `dotfile_groups = ["kitty", "nvim", "zsh"]`; to adjust one, a table with just the differences (`[dotfile_groups.kitty] exclude = ["README.md"]`) keeps the default root, and a declared group also applies when no list is set. Switching from Stow needs no unstow: `apply` replaces a folded directory link with a real directory of links. Since 2026.10.23 group `entries` may also be block, line, or merge edits (keyed `"<file>/<id>"`, source relative to the group root); they apply only while the group is selected, and deselecting leaves what they wrote — run `mise dot unapply <path>` first to remove it. Groups also take `depends`.

Since 2026.11.12 an entry may deploy outside the group's target (it just cannot be the target or a directory containing it), so a package whose files land in several places stays one group; such an entry needs a `source` (unless its mode takes none, like `absent`; a `merge` there needs one too) and is applied, unapplied, and pruned with the group. `exclude = ["/*"]` deploys only the entries:

```toml
[dotfile_groups.vscode]
root = "vscode/.config"
target = "~/AppData/Roaming"

[dotfile_groups.vscode.entries]
"~/.crossnote" = { source = "crossnote", mode = "symlink" }   # walk skips vscode/.config/crossnote
```

Since 2026.12.6 a group's `target` is a template (config context such as `env`, `xdg_config_home`, `config_root`, and `vars` since 2026.12.16; no `exec()`), e.g. `target = "{{ env.HOME }}"`; it must render to an absolute or `~/` path or the whole group is ignored with a warning. Entry keys are not rendered.

Two selected groups writing the same path fail before anything is written. `mise dot status` lists files from deselected or shrunk groups as `orphaned`; `mise dot apply --prune` (or `mise bootstrap --prune-dotfiles`) removes them and `mise dot unapply --group <name>` removes one group's files. `mise dot add`/`edit` route a file under a group's target into its root (`--group` when ambiguous). Since 2026.10.12 a group entry with `mode = "template"` and no `source` falls back to the same path plus `.tera` (`"~/.config/git/config" = { mode = "template" }` renders `home/dot-config/git/config.tera`, not also deployed with the suffix). `mise dot add --changed` also captures files a copy-mode group discovers in its tree.

## Commands

```bash
mise dot status            # per entry, grouped into sections (2026.10.9); also lists unsaved changes since the last checkpoint
mise dot status --missing  # exit 1 if anything is out of sync
mise dot diff [target]
mise dot apply --dry-run --verbose
mise dot apply [--yes|--force|--prune]
mise dot unapply [--dry-run|--force|--group <name>]
mise dot track|untrack ~/.zshrc
mise dot add ~/.zshrc [--mode copy|--no-apply|--group <name>]
mise dot add --changed     # capture all changed copy-mode files
mise dot edit [--apply] ~/.zshrc
mise dot save              # checkpoint tracked files now
mise dot save --re-encrypt # after changing recipients: re-encrypt every saved file (needs keys for all)
mise dot history [show latest|diff 11 12]
mise dot history purge <path> [--dry-run|--yes|--backup|--keep-objects]   # erase a file from saved history (2026.10.18)
mise dot paths
mise dot files [-r] [--untracked] ~/.config   # each file's state: tracked/partial/excluded/untracked, and which entry (2026.11.5)
mise dot notify            # send a test notification (sync-conflict alerts only)
```

Since 2026.12.19 `apply`, `diff`, and `status` accept a file or directory inside a group or a directory entry (`mise dot apply ~/.config/app`) and leave the rest as it is; `unapply` still takes only entry targets or `--group`.

Since 2026.12.16 `apply --force` moves a real file or directory it replaces with a link (or with the other type) to `~/.local/state/mise/dotfiles-backups/<time>/<full path>` and prints where; mise never deletes these backups. Files that a `copy`, `template`, or `content` entry overwrites are **not** backed up, nor is anything `unapply --force` or `--prune --force` removes.

Tracking options:

```bash
mise dot track --dry-run ~/.codex             # file count/size and what is left out; writes nothing
mise dot track ~/.config/app/credentials --encrypt   # needs [history.encryption].recipients
mise dot track --allow-plaintext ~/notes-token.md    # saves allow_plaintext = true; neither --yes nor a piped answer implies it
mise dot exclude '~/.codex/sessions/**'       # global [history] exclude; `include` removes it again
mise dot track --local ~/.config/app/state.json   # mode = "track-local"
mise dot track --machine ~/.config/hypr/monitors.lua   # variants = [{ machine = true }]
```

- **`track-local`** keeps a separate history under `$MISE_STATE_DIR/history-local` that is never synced, even inside a shared tracked directory. `save`, `watch`, and `capture` cover both histories; commands naming a path route to the right one, and `mise dot --local history|undo` selects the local one (`sync`, `pull`, `origin`, `conflicts` are refused there). No `encrypt` or `variants`. Since 2026.12.10 `mise dot capture --label <l> -- <cmd>` records its operation in both histories, so `mise dot --local history diff --operation` shows what the command changed in local-only files; to reverse it, pass that operation's checkpoint to `mise dot --local undo <n>` (without a reference, undo reverses the newest operation that changed a file, which may be an earlier one).
- **Machine variant** gives each machine its own version of a tracked file (monitor layouts, hardware quirks): synced to the origin but never applied on another machine. Names come from `[history] machine = "desk"` in that machine's global config, or a generated hostname-plus-suffix. It must be the only variant, cannot be encrypted, and every machine sharing the setup must run a mise that understands it.

- **`merge = "union"`** (2026.12.8, track only) is for append-only files (an index, a list, a log) that two machines both add lines to: `"~/.config/app/notes" = { mode = "track", merge = "union" }`. When both sides changed the same lines, sync keeps this side's lines followed by the other's instead of pausing on a conflict; on a directory it covers every file. An edited line comes out as both versions, so do not use it for JSON/TOML. Binary files, symlinks, delete-versus-change, and files both machines created independently still pause sync. Not with `encrypt`. Upgrade mise on every machine first: an older mise cannot read the shared entry.

Scope a tracked directory per entry with `exclude` or `include` lists (patterns relative to it; `/x` anchors to the root, use `**` to cross directories): `"~/.codex" = { mode = "track", include = ["config.toml", "rules/**"] }`.

`apply` also runs as the `dotfiles` part of `mise bootstrap`, wrapped by the `pre-dotfiles` / `post-dotfiles` hooks (`requires_tools` entries run later, after `[tools]`). `mise install` and `mise bootstrap packages` leave dotfiles alone.

## History And Sync

Every mutating run records a checkpoint pair (tracked files before and after) plus a journal of changes; dry runs record nothing. To save edits automatically instead of running `save` by hand, add the watcher service:

```toml
[bootstrap.services.mise-history]
builtin = "history-watch"
```

then `mise bootstrap services apply`.

Since 2026.11.15 files changed together are saved in one checkpoint (at most 30 s after the first change), and an unsynced automatic save under five minutes old that changes only the files the newest automatic checkpoint changed replaces it, so a run of edits to one file leaves one checkpoint; explicit `save`, a sync, or a tracking change starts a new one. A directory inside a tracked tree that holds a valid `CACHEDIR.TAG` (e.g. Cargo's `target/`) is never read or saved (track it as its own entry to keep it), and a save that reads 1,000+ files from `node_modules` suggests `mise dot exclude node_modules`. `mise dot track` now writes new entries to `write_targets.dotfiles` (see [config.md](config.md)).

To make each machine visible in commit lists such as GitHub's, set the history commit author name in the machine's global config (2026.11.15); `{hostname}` expands, and fixed text works too. It affects new commits only:

```toml
[history]
git_name = "{hostname}"
```

`~` is the home `MISE_TILDE_HOME` names (2026.12.6; see [config.md](config.md)) — on Windows the user profile, even from MSYS2/Cygwin, so set it in every shell that runs `mise dot` there. After `~` moves, history refuses to save files saved under the old home (`mise dot status` explains); copy them into the new home, then `mise dot save --rehome` once per selected profile (e.g. `mise -E work dot save --rehome`). The history watcher service needs the same variable in its `environment`, then `mise bootstrap services apply`.

History operations take a lock; a command that finds it held waits `history.lock_wait` (2026.11.6, default `30s`, max `1h`, `0` fails at once) and then fails with `another history operation is running`. Set it per run where needed, e.g. `MISE_HISTORY_LOCK_WAIT=5m mise dot save`; `mise dot watch` and `mise dot recover` never wait.

Synchronization pushes checkpoints to a Git remote so another machine can restore them with `mise bootstrap --adopt <repo>`. Use a **private** repository: sync sends earlier checkpoints too, so temporary edits become part of the shared history. Configure encryption before first saving files that need it.

`mise dot origin set OWNER/REPO` is short for the GitHub HTTPS URL (2026.12.17). A sync mode chosen with `mise dot origin set --sync <sync|fetch-only|manual>` or at its prompt is written to `history.sync` in the file that holds the connection, even when another config file already sets it (2026.12.10); with `--yes` and no `--sync`, mise uses the existing setting and writes nothing.

The origin holds tracked-file history, not a checkout: `mise dot origin set` never pulls or pushes a `~/.config/mise` adopted with `mise bootstrap --adopt` (sync that with Git yourself). Give the origin its own repository, or a separate branch of the global-config repo adopted elsewhere with `--adopt '<url>?ref=<branch>'`; pointing it at the global-config repo's default branch makes later `--adopt` treat it as a setup repository instead of cloning it into `~/.config/mise`. To share the global config through the origin, track the whole directory, `mise dot track ~/.config/mise`, so `config.<env>.toml`, `conf.d/`, and `miserc.toml` come along (files ending `.local.toml` stay per machine).

Before a push, mise refuses to publish earlier plaintext versions of now-encrypted paths, and (since 2026.10.5) unpublished versions with a line that looks like a secret — provider tokens (`ghp_`, `sk-`, `AKIA…`), private key blocks, or `*_KEY`/`*_TOKEN`/`*_SECRET`/`*_PASSWORD` assignments. Removing the line from the file does not remove it from saved versions; encrypt the file instead, or erase it. When the scan flags a harmless placeholder, list it in global `[settings.history] allow_secret_values = ["ctx7_api_key"]` (2026.11.11; ignored in project config) rather than skipping the check: each entry must match a whole value after `=`/`:` literally, and the rest of the file is still scanned.

To erase an accidentally tracked secret: rotate it, stop the history watcher, `mise dot untrack <path>`, then `mise dot history purge <path>` (`untrack`/`rollback`/`undo` never delete old checkpoints). Purge rewrites only local history, keeps other checkpoints' numbers, and refuses if any version of the path was already synced — remove it from the origin with Git instead. `--backup` keeps the old history (secret included) under `refs/mise/purge-backup/`; a `track-local` file uses `mise dot --local history purge`. Override both checks once with `mise dot sync --allow-plaintext-history`, or always with `[settings.history] allow_plaintext_history = true` (global config only) — both publish the old content.

On a machine whose files differ from the setup repository, `mise bootstrap --adopt <url> --take-remote-all` (or `mise dot pull --take-remote-all` after adopting) takes the repository's versions and saves the replaced local files first, so `mise dot undo` restores them. `--adopt <url> --replace-history --take-remote-all` discards this machine's own checkpoints and adopts the origin's history (mise setup repositories only; back up first); without `--take-remote-all` it refuses when files differ. Since 2026.12.9 add `--keep-local <path>` (repeatable; needs `--take-remote-all`) to keep this machine's version of a file while adopting: the file is not written, it is saved on top of the adopted history, and the next `mise dot sync` shares it; a path that does not differ is an error. To find the differing files from a script, `mise bootstrap --adopt <url> --dry-run --json` (or `mise dot pull --dry-run --json` on a connected machine) prints `{"paths": [...]}` with each path's `action` (`write`, `create`, `delete`, `keep`, `permissions`, `skipped`, `held`), `reason`, `conflict` kind (`needs-adoption`, `same-hunk`), and `group`: `… --dry-run --json | jq -r '.paths[] | select(.conflict) | .path'`.

`sync`, `pull`, and `apply` do different jobs: `mise dot sync` only fetches/pushes history and never touches files; `mise dot pull` writes fetched versions to tracked paths (including a `copy`/`template` *source*); `mise dot apply` copies or renders `[dotfiles]` targets. After a tracked template source changes on another machine, run `sync` → `pull` → `apply`; the `sync`-mode watcher pulls but does not render.

When a variant becomes newly selected on a machine (e.g. a `-E work` profile another machine saved), `mise dot status` shows it as `not applied here` and saves skip it until `mise dot pull`; a differing local copy is a conflict — `--take-remote <path>` (unrecoverable here) or `--keep-local <path>` then `mise dot save <path>` (the kept version must be saved, except since 2026.12.9 on a machine adopted with no history of its own). The path only says which conflict to decide: while others remain, mise just records the decision, and the command that decides the last one applies every incoming change at once; preview with `mise dot pull --dry-run --take-remote <path>`.

Since 2026.12.4 connecting an origin with the other Git object format (SHA-1 vs SHA-256) converts the local history to it, keeping checkpoint numbers and leaving the original as `$MISE_STATE_DIR/history/repo-<format>-<time>.git` (deletable); undecided conflicts are asked again. Detecting an empty origin's format needs Git 2.41+.

For encrypted dotfiles, age 1.4's `age-keygen` makes post-quantum recipients (`age1pq1…`; `-pq=false` for x25519); a file's recipients must all be post-quantum or all classic. Recipients only encrypt: the watcher and `mise dot save` work without the identity, but `mise dot sync` (also `--fetch-only`) and `pull` must decrypt saved versions and fail with `cannot unlock <path>` without one. mise never starts a hardware identity plugin (YubiKey, tagged `age1tag…` recipients backed by hardware) without a terminal, so with hardware-only recipients run sync and pull from a terminal; for unattended sync add a software recipient before saving and give the service its identity (for an existing setup, `mise dot save --re-encrypt` and sync once from a terminal). When replacing a key, keep the old identity as long as the old versions should stay readable (rollback, `mise dot history diff`).

`history.notify` desktop notifications cover only sync conflicts that pause sharing; `mise doctor` and `mise dot status` show whether they can be delivered (Homebrew builds on macOS never notify), and `mise dot notify` triggers the macOS permission prompt.

## Working Rules

- Put the entries in the global config (`~/.config/mise/config.toml`) for personal dotfiles; project configs should only manage project-scoped files.
- Preview with `apply --dry-run --verbose` before the first apply on a machine that already has the files.
- Never sync dotfiles containing secrets to a public repository.
