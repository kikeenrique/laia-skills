# laiaskills command reference

Run commands from the repository root using `mise run laiaskills <command>`. For example:

```sh
mise run laiaskills list --json
mise run laiaskills sync --help
```

Every subcommand accepts `--repo <path>` to select a repository (defaults to the nearest
folder containing `skills.json`) and `--json` for machine-readable output. Skill arguments
use the canonical keys from `skills.json`. See [Give a skill a different name](local-names.md)
for the relationship between keys and installed folder names.

Commands with confirmation prompts use a terminal. Where supported, `--yes` confirms
without prompting. See the [first-sync tutorial](first-sync.md) for a guided example.

## Inspect and diagnose

| Command | Behavior and options |
|---|---|
| `list [filter]` | Skills declared in `skills.json` with source, pinned version, patch count, install and mirror state, and upstream status from the last fetch. Filters by key, local name or source. `--all` includes unmanaged skills found in the hub. |
| `show <skill>` | Detailed description, source, agents, install locations and rendered `SKILL.md`. `--open` reveals the installed copy or source folder in the file manager (Finder or `xdg-open`). |
| `sources` | Configured sources with available and used skill counts, pinned version and tracked branch. Uses information from the last fetch. |
| `check` | Fetches tags for third-party sources and first-party `upstream/` pins, using `git ls-remote` for shallow sources. For tagged sources reports newer releases. For untagged sources reports how far the pin is behind the tracked branch. Also reports unsynced or modified copies, patch conflicts or patches already present in the newest version, renamed or transferred repositories, Claude plugin updates and Xcode snapshot gaps. `--offline` uses previously fetched information and skips repository rename checks. `--exit-code` exits with status 1 for outdated sources, install drift, renames or missing Xcode snapshots. |
| `doctor` | Read-only checks of ambiguous or unresolvable manifest names, unknown `skipMirrors` values, missing recorded hub folders, local-name migration, foreign installations, broken or missing mirror links, links bypassing the hub or present in skipped mirrors, stale `~/.agents/.skill-lock.json` entries, unused sources, conflicting or already-applied patches, global instructions, duplicate Claude plugin skills, and missing or undeclared Claude plugins. Exits with status 1 on errors. Warnings alone do not fail. |

## Discover and add

| Command | Behavior and options |
|---|---|
| `browse [source]` | Displays a source's skills, status, descriptions and files, with preview and add actions in a terminal. Accepts a submodule path, `owner/repo`, `owner/repo@skill` or Git URL. An unregistered source is examined in a throwaway clone, deleted when the command exits. Without a source, choose from configured sources. `--skill <name>` prints that skill's contents; `--shallow` downloads only the pinned snapshot when adding. |
| `find [query]` | Searches skills.sh in catalog relevance order, then browses a result in a terminal. With no query, prompts interactively. Scripts and JSON output need a query. `--limit <count>` defaults to 20; `--shallow` applies when adding. This is the only command that calls an online catalog. |
| `add <source>` | Pins a third-party submodule to the newest release when available, adds manifest entries and installs the chosen skills. Accepts `owner/repo`, `owner/repo@skill`, or a Git URL (`https://`, `git@host:`, `file://`); the owner and repository are the final two path segments. Use repeatable `--skill <name>` to select skills, or the interactive picker. The shortest path wins when a skill has multiple copies; `--path <folder>` selects another path and requires exactly one skill. `--shallow` downloads only the pinned snapshot; `--no-install` skips installation. Changes are staged. |

In a terminal, `browse` and `find` show lists: the arrow keys move, `/` filters, Enter picks and
Ctrl-C quits. A skill's full `SKILL.md` opens in your pager (`$PAGER`, or `less`).

## Install and migrate

| Command | Behavior and options |
|---|---|
| `sync [skill…]` | Installs missing skills, updates copies that lag their pin, migrates local names, replaces foreign copies, removes skills dropped from the manifest or disabled, and repairs mirrors including skipped mirrors. Full sync also installs global instructions. Run it after `git pull`. Named sync limits installation to those canonical keys and skips removals and instructions. `--dry-run` previews changes. Modified copies are skipped unless `--force` is supplied. Replacement of foreign copies and removal of recorded skills ask for confirmation (`--yes` confirms; without a terminal, the command stops if confirmation is needed). `--instructions-only` changes only global instructions; `--adopt-instructions` backs up and replaces conflicting instruction files, but never symlinks, folders or unreadable files. These two flags cannot be combined with named skill arguments. Neither `--force` nor `--yes` authorizes instruction adoption. |
| `install <skill…>` | Reinstalls named enabled skills at their pins in the hub and creates mirror links, even if currently up to date. Asks before replacing foreign or modified copies (`--yes` confirms). `--working-tree` copies uncommitted first-party edits for testing. |
| `remove <skill>` | Removes the manifest entry, backs up the installed managed copy, removes mirrors and deletes its patches. Drops the third-party submodule when no skill uses it, unless `--keep-source` is given. Asks for confirmation (`--yes` confirms). Changes are staged. |
| `import` | Plans migration from `~/.agents/.skill-lock.json`. GitHub entries map directly; local-path entries use the source clone's origin URL. `--apply` adds sources and skills (staged, with installation deferred to sync), and repeatable `--shallow <owner/repo>` selects large sources. After sync, run separately with `--prune` to remove lock entries for migrated or no-longer-installed skills, keeping entries for skills other tools still install. Pruning asks first (`--yes` confirms) and backs up the lock file. |

See [Share your rules with every agent](agent-instructions.md) for target paths
and conflict handling.

Two optional settings in `skills.json` affect these commands:

- `"skipMirrors": ["claude"]` on a skill keeps it out of Claude Code's folder, for a skill Claude
  Code already gets another way.
- `"claudePlugins"`, at the top level, lists the Claude Code plugins that should be installed.
  `doctor` then reports missing and unexpected ones.

## Update and commit

| Command | Behavior and options |
|---|---|
| `upgrade [skill-or-source…]` | Takes canonical skill keys or submodule paths (default: all outdated sources). Moves to the newest release tag or tracked branch head; `--to <tag-or-commit>` overrides this for exactly one target. Shows the log and diff summary before confirming (`--yes` confirms), re-resolves skill paths and reinstalls enabled skills. Modified copies can be replaced with backups; capture third-party edits with `patch` first. Disabled skills receive no reinstall. A patch conflict leaves the new pin staged and the affected copy as it was. A first-party upstream upgrade runs the [automated re-check](../plans/skills-repo-design.md#56-automated-re-check-of-first-party-skills) unless `--no-agent` is supplied. Changes are staged; `--commit` also commits them. Interactive runs offer to commit at the end (default no). |
| `patch <skill> -m <reason>` | Saves local edits to a managed installed third-party skill as `patches/<skill>/NNNN-<slug>.patch`, stages the patch and reinstalls with it. `--reason` is the long form of `-m`. `--from <file>` uses an existing patch with paths relative to the skill folder and `a/` and `b/` prefixes. On upgrade, patches already present upstream are dropped and incompatible patches stop the upgrade. See [Local patches](../plans/skills-repo-design.md#58-local-patches-security-fixes-and-similar). |
| `commit` | Commits pending operations locally with generated Conventional Commit messages. Additions and removals share a group, third-party bumps another, each re-pinned first-party plugin its own `docs(<plugin>): refresh guidance for <upstream> <tag>` commit, and each patch its own `fix(<skill>)` commit. First-party bumps update `plugin.json` and `marketplace.json`. `--bump patch\|minor\|major` selects the version increment (prompts interactively, defaults to patch with `--yes`). Review and confirm the generated messages (`--yes` confirms). Never pushes. |

Only the paths involved in pending operations are committed, including their current
working-tree changes, so review those first. Commit other edits yourself with
`git commit -m "…" -- <paths>`. See [Pending operations](../plans/skills-repo-design.md#55-commands)
for the transaction model.

## Verification

These commands start fresh agent sessions with configured providers. Provider requests can
cost money and session data may be retained by the provider. Neither ordinary sync nor
doctor runs them.

| Command | Behavior and options |
|---|---|
| `verify-instructions [agent…]` | Tests recognition of one rule in global instructions. Accepted agents are `codex`, `claude`, `opencode` and `vibe` (defaults to all); specify each at most once. Exits with status 1 if any selected agent does not verify. See [Check the rules](verify.md#check-the-rules) for interpretation. |
| `verify-skills [skill…]` | Evaluates automatic skill selection for configured cases (defaults to all). Specify each canonical key at most once. `--agent codex\|claude` defaults to Codex; `--trials <count>` repeats each case in 1–20 fresh sessions (default 1). `--dry-run` previews prompts and expectations without provider calls. `--json --summary` returns trial results and per-skill counts and rates; text output always includes these. Exits with status 1 unless all selected cases verify. See [Check the skills](verify.md#check-the-skills) for reading results and adding test cases. |
