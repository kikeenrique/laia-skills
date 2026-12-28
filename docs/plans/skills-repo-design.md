# Skills repo and `laiaskills` — design

This is the detailed record. For the readable version, see [How it works, and why](../how-it-works.md).

Status: **phases 0–4 done**: the tool is implemented and tested (macOS and Linux CI), manages the
skills declared in `skills.json` and supports local third-party patches (5.8).
`browse` and `find` replace Commander for looking at and discovering skills (5.9), reworked on
2026-10-07 after the owner's first interactive run. The skills' prompt text was audited and fixed on
2026-10-08 ([prompt-audit.md](prompt-audit.md)). See the [roadmap](roadmap.md).

This repo becomes the single place where every agent skill — the ones authored here and the third-party
ones consumed — is pinned, reviewed, and installed. A small Swift CLI, `laiaskills`, does the mechanics.

## 1. Why

Skills come from many repos and are installed into several agent directories. Typical skill managers
install **untracked copies** of a skill, which causes three recurring problems:

- **Silent staleness.** A copy does not change when its source does. Update checks, where they exist,
  often cover only some install sources, so outdated skills go unnoticed.
- **Drift and debris.** Removing or replacing a skill can leave dangling symlinks and stale metadata
  behind, and the same skill can diverge across agent directories.
- **No review trail.** Updates overwrite files in place; there is no diff to review and no history to
  roll back to.

The design keeps copies but **tracks** them: sources are git submodules pinned at exact commits, each
installed copy records the pin it came from, so both "upstream is newer than the pin" and "the copy is
behind the pin" are detectable, and git history is the audit trail.

## 2. Goals and non-goals

Goals:

- One repo pins every skill source at an exact commit; upgrades are reviewed diffs and commits.
- `check` answers "what is outdated?" for third-party sources **and** for first-party plugins' `upstream/`
  pins (the manual re-verify-and-bump chore in `AGENTS.md`).
- Installs are independent of the repo: copies in `~/.agents/skills`, so the repo can be moved,
  re-cloned, or switched to another branch without affecting any agent.
- Installed copies never drift silently: every copy is traceable to its pin, and `check`/`sync` close
  the gap.
- Low maintenance: depend on `git` and a stable `SKILL.md` convention, not on catalogs or APIs.

Non-goals (v1):

- Online catalogs (skills.sh, ClawHub) in the core. Their APIs are undocumented and scrape-prone. Since
  decision 20, `find` is the one optional command that searches skills.sh; nothing else depends on it.
- Managing Claude Code plugins/marketplaces — leave that to `/plugin`.
- MCP servers, GUI, menu bar, daemon.
- Distribution to other users. The tool runs from this repo only.

## 3. Folder tree

```
laia-skills/
├── .claude-plugin/marketplace.json   Claude Code marketplace — must stay at the root
├── first-party/                      skills authored here and published
│   ├── mise/
│   │   ├── .claude-plugin/plugin.json
│   │   ├── skills/mise/SKILL.md       (+ references/, assets/, agents/openai.yaml)
│   │   └── upstream/                  submodule: the project the skill documents (jdx/mise)
│   ├── replay/
│   ├── ios-simulator-ui-flow/
│   ├── cupertino/
│   └── visionos-agents/               router only; its skills are third-party (tomkrikorian/visionOSAgents)
├── third-party/                      external skill repos consumed, never published
│   └── <owner>__<repo>/               one submodule per source repo
├── patches/                          local fixes to third-party skills (5.8)
│   └── <skill>/NNNN-<slug>.patch      applied to the installed copy, in file-name order
├── tools/
│   ├── laiaskills/                    Swift package (Noora UI)
│   ├── scripts/
│   │   ├── validate_skills.rb         moved from scripts/
│   │   └── snapshot_xcode_skills.sh   commits an Xcode build's skills to the private mirror
│   └── config/
│       ├── agents.json                hub + mirror agent dirs (tool behaviour)
│       ├── global-agents.md           global instructions for every agent, installed by `sync`
│       ├── instructions/<agent>.md    optional additions for one agent
│       ├── recheck.json               AI agent command used to re-check first-party skills
│       ├── prompts/recheck.md         prompt template for that re-check
│       ├── skill-probes.json          test cases for `verify-skills`
│       ├── skill-fixtures/            sample files those cases give the agent
│       └── schemas/                   JSON Schemas for the config files
├── docs/
│   ├── how-it-works.md                the short version of this design, for people
│   ├── cli/                           command reference and guides
│   └── plans/                         committed plans and design docs (this file), roadmap.md
├── skills.json                       manifest: which skills come from which source
├── .gitmodules
├── AGENTS.md
├── README.md
└── tmp/                              untracked scratch (never in .gitignore)
```

Naming rules:

- Domains are named by **ownership**, not packaging. A skill ships as a Claude plugin, a Codex skill
  (`agents/openai.yaml`), or a plain folder; `first-party/` and `third-party/` stay true for all three.
- `first-party/<name>/skills/<name>/` repeats the name by design: the plugin wrapper and its main skill
  must match (validator rule).
- `third-party/<owner>__<repo>` uses the canonical GitHub casing; sources are de-duplicated
  case-insensitively (`Dimillian/Skills` = `dimillian/skills`).
- First-party `upstream/` pins stay with their plugin. They are documented projects, not consumed skills.

## 4. Repo restructure (phase 0)

| File | Change |
|---|---|
| plugin dirs | `git mv <plugin> first-party/<plugin>` ×5 (moves submodules too) |
| `.gitmodules` | Rewritten by `git mv`: `first-party/<plugin>/upstream` |
| `.claude-plugin/marketplace.json` | `skills` paths → `./first-party/<plugin>/skills/<skill>`; install ids unchanged |
| `scripts/validate_skills.rb` | Move to `tools/scripts/`; fix `ROOT`; globs `ROOT/*/…` → `ROOT/first-party/*/…` |
| `.github/workflows/ci.yml` | `ruby tools/scripts/validate_skills.rb` |
| `README.md`, `AGENTS.md` | Links, submodule table, "each top-level dir is a plugin" rule, re-pin and add-plugin steps |
| `plugin.json` ×5 | No change (paths are plugin-relative) |

Commit as `refactor!:` with a `BREAKING CHANGE:` footer — `/plugin install <name>@laia-skills` keeps
working, but deep links and path-based installs (`npx skills add …/mise/skills/mise`) move. No plugin
`version` bumps (content unchanged). Move untracked `downloads/` and `replay-workspace/` into `tmp/`.

## 5. Specs

### 5.1 `skills.json` (root, data)

```json
{
  "$schema": "./tools/config/schemas/skills.schema.json",
  "skills": {
    "swiftui-pro": { "source": "third-party/twostraws__SwiftUI-Agent-Skill", "path": "swiftui-pro", "installAs": "swiftui-code-review" },
    "xcode-build-fixer": { "source": "third-party/AvdLee__Xcode-Build-Optimization-Agent-Skill" },
    "manzanero": { "source": "first-party/ios-simulator-ui-flow/upstream", "path": "skills/manzanero" },
    "mise": { "source": "first-party" },
    "watchos": { "source": "third-party/rshankras__claude-code-apple-skills" }
  }
}
```

- **Sources live in `.gitmodules`, not here.** `url`, `branch` (what `check` compares against; default:
  the remote's default branch), and `shallow` are native submodule settings, so `skills.json` only maps
  each skill to a submodule path. One source of truth per fact.
- **The commit is the pin, versions when available.** The submodule commit recorded in this repo is the
  installed version; there is no version field. When the upstream publishes release tags (semver), the
  pin is the commit of a tag and `list`/`show` display that tag; `check` reports newer tags and
  `upgrade` moves to the newest one. When the pin is not on a release tag, both use the tracked branch head.
  First-party `upstream/` pins follow the same rule (already the `AGENTS.md` policy).
- `first-party` resolves to `first-party/*/skills/<name>`. A source may also be an existing first-party
  `upstream/` pin, so no duplicate submodule (manzanero ships its skill inside `kikeenrique/manzanero`,
  as AXe did inside `cameroncooke/AXe` while it was the pin).
- **Skill identity = source + frontmatter `name`**, never the path. `path` is optional and exists only
  to settle ambiguity (e.g. twostraws repos contain both `swiftui-pro/` and a nested
  `swiftui-pro/skills/swiftui-pro/`).
- **`installAs`** (optional) sets the local name exposed to agents. The canonical manifest key still
  identifies the skill for source resolution, CLI arguments, patches and verification cases. Local
  names use lowercase hyphen-case (at most 64 characters). Every canonical key and other alias reserves
  its spelling, including disabled entries. See [local skill names](../cli/local-names.md).
- **`skipMirrors`** (optional) lists mirrors from `agents.json` that get no link, e.g.
  `"skipMirrors": ["claude"]` for a skill Claude already gets another way (decision 18). The skill is
  still pinned, checked, upgraded, and copied into the hub; `sync` removes an existing link to it from
  those mirrors and leaves anything else there alone.
- **`disabled`** (optional, only `true`) keeps the skill in skills.json but installs it nowhere, not
  even the hub (decision 21). `sync` uninstalls laiaskills' copy; `install` refuses it.
- **`claudePlugins`** (optional, top level) lists the Claude Code plugins expected to be installed, as
  `<plugin>@<marketplace>` (today `swift-lsp@claude-plugins-official`). `doctor` reports declared ones
  that are missing and installed ones that aren't declared; leaving the key out turns those reports off.
  `check` reports newer marketplace versions of every installed plugin, declared or not. Installing
  stays with `/plugin`.

### 5.2 `tools/config/agents.json` (tool behaviour)

```json
{
  "$schema": "./schemas/agents.schema.json",
  "hub": {
    "path": "~/.agents/skills",
    "description": "Only real install target; read natively by Codex, Gemini CLI, Copilot, OpenCode, Amp"
  },
  "mirrors": {
    "claude": { "path": "~/.claude/skills", "description": "Entries are symlinks to the hub copies" }
  }
}
```

Mistral Vibe gets the global instructions (5.4) but has no skills mirror; `~/.vibe/skills` would be one
more `mirrors` entry when needed.

- **Only `~/.agents/skills` is supported as a target.** Agents that read it natively need nothing else.
- An agent with its own directory is a **mirror**: each entry is a relative symlink to the hub entry
  (`~/.claude/skills/<name>` → `../../.agents/skills/<name>`), the layout `~/.claude/skills` already uses.
- Every managed skill goes to the hub and to every mirror, unless it opts out of a mirror (decision 18).
- Adding an agent or following a changed agent directory is a config edit, not a code change.

### 5.3 Discovery

- Scan the source tree for `SKILL.md`, parse frontmatter `name`.
- Skip `.git/`, `node_modules/`, `.build/`, and `evals/`/`tests/` fixtures. First-party skills are looked
  up only at `first-party/*/skills/<name>/`, so their `upstream/` pins are never searched.
- 0 matches → error "no skill named … (moved or removed upstream?)". >1 match → error listing candidate
  paths; the user sets `path`.
- Re-run on every `check`/`upgrade`, so a skill that moves inside its repo is found again
  (precedent: `update-swiftui-apis` moved to `.agents/skills/`).

### 5.4 Install model

- **Copy into the hub, link the mirrors:**

  ```
  <repo> pinned commit ──copy──▶ ~/.agents/skills/<local-name>/  ◀── ~/.claude/skills/<local-name>  (symlink)
                                        (hub, real folder)                  (mirror)
  ```

  The repo is only needed to install, sync, or upgrade. Agents never read from it, so it can be moved,
  re-cloned, or left on any branch. The local name defaults to the canonical key and can be set with
  `installAs`. Full `sync` migrates renamed copies and refreshes enabled skills when the name mapping
  changes. It renders standalone skill-name references in installed Markdown and Codex sidecars while
  preserving paths and URLs. Patch capture reverses that rendering (5.8).
- **Copies come from the commit, not the checkout.** Files are read from git's object store at the
  pinned commit (`git ls-tree` + `git cat-file`, keeping executable bits and symlinks), so a dirty
  submodule or half-edited first-party skill is never installed by accident. First-party skills install
  from `HEAD`; submodule skills from the pin recorded in the index, so a staged `upgrade` counts. `install --working-tree <skill>` copies uncommitted first-party edits on
  purpose, for testing.
- **One skill per copy.** A Claude plugin manifest (`.claude-plugin/`) and any subfolder holding another
  `SKILL.md` are left out. Some upstreams make a skill folder double as a plugin with a nested copy of
  the skill (`twostraws/SwiftUI-Agent-Skill` since v1.1.0); copied whole, Claude Code loads that copy
  as a second skill (`swiftui-pro:swiftui-pro`). A copy that still holds those files counts as not synced.
- **Atomic replace.** Export into a staging folder under the hub, then swap with a rename; the previous
  copy goes to `~/.agents/.laiaskills/backups/`. A failed install never leaves a half-written skill.
- **Install state** lives in `~/.agents/.laiaskills.json` (machine-local, never in the repo, next to
  the `npx skills` lock). Per canonical skill key: source submodule, skill path, commit, tag (if any),
  the git tree id of the skill folder at that commit, a per-file blob-hash manifest, the install time,
  and, when applicable, the blob ids of the applied patches, a working-tree flag, the physical installed
  name and the rendered alias mapping.
- **Status per skill**, computed by `check`/`list`:

  | State | Meaning | Fix |
  |---|---|---|
  | up to date | copy = pin = newest upstream | — |
  | **pin outdated** | upstream has a newer tag/commit than the pin | `upgrade` |
  | **not synced** | copy ≠ pin (e.g. pin moved after a `git pull` or `upgrade` on another machine) | `sync` |
  | **modified** | copy's files differ from its recorded manifest (edited in place) | `sync --force` |
  | installed by another tool | a folder in the hub that laiaskills didn't install | `sync` replaces it (backed up) |
  | working tree | installed with `install --working-tree` from uncommitted edits | `sync` |
  | not installed | in `skills.json`, but no copy in the hub | `sync` |
  | disabled | `"disabled": true`, and no copy recorded by laiaskills | — |
  | error | the skill or its pin can't be resolved, or its folder is recorded for another skill | as the message says |

  Comparisons use git **tree ids** of the skill folder, not commits, so unrelated commits never mark a
  skill "not synced". File hashes are git blob ids (`git hash-object`), so edits are detected offline.
- Global scope only. No workspace/project-level installs.
- **Ownership**: uninstall removes recorded hub copies (with backups) and mirror links to those copies.
  Foreign entries at managed destinations may be replaced: `sync` and `install` ask before replacing
  foreign hub copies or colliding alias migration targets; `install`, `add` and `browse` also ask before
  replacing edited copies. Existing folders are backed up. Repairing mirror links can also replace a colliding folder or
  symlink without asking; both are backed up. A folder recorded for another managed skill must be removed or
  migrated first. Unrelated foreign entries are left alone.
- **Global instructions**: a full `sync`, or `sync --instructions-only`, also installs each agent's global
  instruction file, built from `tools/config/global-agents.md` plus `tools/config/instructions/<agent>.md`.
  Local edits are a conflict, replaced only with `--adopt-instructions`. See
  [agent instructions](../cli/agent-instructions.md).

### 5.5 Commands

The [CLI command reference](../cli/commands.md) documents the current command interface.
Commands support non-interactive use through flags and JSON output. Noora renders and
prompts in a terminal, while scripts can supply arguments and confirmation flags explicitly.

Pending operations are recorded in `.git/laiaskills/pending.json`. The commit command uses a pathspec
for each group and includes the current working-tree changes on involved paths, including patch
folders for third-party upgrades (5.8). Review those paths before committing. Commit unrelated manual
edits with `git commit -m "…" -- <paths>` so pending laiaskills operations stay separate.

### 5.6 Automated re-check of first-party skills

`AGENTS.md` requires that a first-party plugin's `upstream/` pin only moves together with a re-check of
the skill against the new release. `upgrade` automates that re-check by running an AI agent CLI
non-interactively; the tool keeps control of git, validation, and committing.

0. **Refuse to start** while anything outside `tmp/` is uncommitted, so unsaved work never mixes with the
   upgrade.
1. **Move the pin** to the new release tag and stage it.
2. **Run the agent** from `tools/config/recheck.json` with the prompt template
   `tools/config/prompts/recheck.md`, filled with the plugin, old and new tag, and paths. The template
   asks the agent to re-check the skill against the new upstream release, update it where needed,
   follow `AGENTS.md`, and not touch git.
3. **Guard the result:**
   - Only files under `first-party/<plugin>/skills/` are staged. Anything else that changed meanwhile is
     listed and left as it is, because it may be a person's or another session's edit; `--commit` then
     leaves the commit to `laiaskills commit`.
   - `tools/scripts/validate_skills.rb` must pass. If it fails, the pin and the agent's edits stay staged
     and recorded: correct the skill, and `laiaskills commit` runs the validator again before committing.
   - If the agent itself fails, or anything else stops the upgrade, the pin goes back and nothing is
     recorded, as after Ctrl-C. Edits to the skill stay in the files.
   - If the agent changed nothing, the commit body records that the skill was re-checked against the tag
     and needed no changes.
4. **Summarize and stage**: the skill's changes are staged and the number of changed files is printed.
5. **`commit`** (separately, or `--commit`) bumps the plugin `version` and writes the commit.

```json
{
  "$schema": "./schemas/recheck.schema.json",
  "agent": "claude",
  "commands": {
    "claude": [
      "claude", "-p", "{prompt}",
      "--permission-mode", "acceptEdits",
      "--allowedTools", "Read", "Grep", "Glob", "Edit", "Write",
      "Bash(git log:*)", "Bash(git diff:*)", "Bash(git show:*)", "Bash(git tag:*)"
    ]
  },
  "timeoutMinutes": 30
}
```

- The agent command lives in config, so a changed CLI flag is a config edit, not a code change. The
  Claude Code flags were checked against `claude --help`. Codex is not configured, by choice
  (re-checks use Claude Code); adding it would be one more `commands` entry, with its flags verified first.
- The agent runs attached to the terminal (its output streams live) and is stopped after
  `timeoutMinutes`.
- `--no-agent` skips step 2 when updating the skill by hand.
- Runs locally only: it needs the agent CLI installed and signed in, so not in CI.
- No scanning for old version strings and no hand-off brief: the agent re-checks the whole skill.

### 5.7 Technology

- Swift 6.4+, SwiftPM package at `tools/laiaskills/`. **Runs on Linux and macOS 13+.** The minimum
  matches CI: Ubuntu 26.04 only has Swift builds from 6.4 on, so CI and the minimum moved together.
- Cross-platform rules (Linux has no AppKit, CryptoKit, or Trash API):
  - Old copies go to `~/.agents/.laiaskills/backups/<name>-<timestamp>/` on both systems, never to the
    system Trash.
  - File hashes come from `git hash-object`; no CryptoKit (git is already required).
  - `show --open` uses `open -R` on macOS and `xdg-open` on Linux.
  - Only Foundation APIs available in swift-corelibs-foundation; `HOME` read from the environment.
- Noora supports Linux (its own CI builds and tests on Ubuntu).
- Dependencies: `apple/swift-argument-parser`, `tuist/Noora` pinned `.upToNextMinor` (still 0.x:
  0.57.3 on 2026-09-23). Configs are JSON read with Foundation's `JSONDecoder`: no parser dependency.
- JSON Schemas in `tools/config/schemas/` give editor completion and validation (JSON has no comments,
  so notes go in `description` fields). The validator runs matching structural checks in plain Ruby
  (no JSON Schema gem), and `laiaskills` rejects configs it cannot decode.
- Shell out to `git`; no libgit2, no GitHub API → no tokens, no rate limits, Codeberg works.
- All Noora calls behind one `UI` protocol so a breaking Noora minor touches one file.
- Run via a mise task in this repo (`mise run laiaskills check`), no install or notarization needed.
- Commands are synchronous except `find`, `browse`, and the root command, which are
  `AsyncParsableCommand` because Noora's spinner (`progressStep`) is async.
- Tests (all offline): `LaiaSkillsKitTests` covers the library with real git repos and submodules;
  `LaiaSkillsCLITests` runs the built binary end to end with a fake `HOME`, a shell script standing in
  for the AI agent. Shared fixtures live in `LaiaSkillsTestSupport`, under the repo's
  `tmp/laiaskills-tests/`, and give every git process an identity so commits work on CI.
- CI: a job on `ubuntu-26.04` in `.github/workflows/ci.yml` installs Swift 6.4 (`SwiftyLab/setup-swift`)
  and runs `swift build` + `swift test` in `tools/laiaskills/`, with the SwiftPM build folder cached
  under a key that includes the image and Swift version. Locally, `mise run laiaskills:test-linux` runs
  the same tests in the `swift:6.4.0-resolute` (Ubuntu 26.04) Docker image.

### 5.8 Local patches (security fixes and similar)

Security audits of third-party skills can require changing them before upstream does (decision 19).
Submodules stay untouched; the fix is a patch applied to the installed copy.

- **Where:** `patches/<skill>/NNNN-<slug>.patch`, a unified diff relative to the skill folder (`a/` and
  `b/` prefixes) with a short header (`Reason:`, `Date:`) that `git apply` ignores. Found by folder; no
  `skills.json` key. Committed and reviewed like any other change.
- **Create:** edit the installed copy in the hub, then `laiaskills patch <skill> -m "<reason>"`. The diff
  against the pin plus the earlier patches becomes the next patch file, staged; the skill is reinstalled
  with it, and `commit` writes `fix(<skill>): <reason>`. `--from <file>` takes an existing patch instead.
  First-party skills are edited directly, never patched.
- **Install:** export the pin, apply the patches in file-name order in the staging folder, then swap. A
  patch that doesn't apply fails the install with the patch named. The install record keeps each
  patch's blob id, so adding, editing, or deleting one makes the copy "not synced".
- **Upgrade:** after the pin moves, each patch is tried on the new version. One the new version already
  contains (it reverse-applies) is deleted, staged, and listed in the upgrade commit. One that no longer
  applies stops the upgrade: the pin stays staged, the skill keeps its old copy, and the patch has to be
  updated or deleted before `sync` and `commit`.
- **Visibility:** `list` shows `<version> + N patches`; `show` lists each patch with its reason;
  `check` tests patches against the newest version when it has been fetched (not for shallow
  sources); `doctor` flags patches that don't apply to the pin, patches the pin already contains,
  patches for first-party skills, and patches for skills not in `skills.json`.
- Sending a fix upstream stays manual; the patch file can be attached to an upstream issue or PR as is.
- The first patches came from security reviews (`apple-hig-designer`, `formatting-build-output`) and
  from the prompt audit ([prompt-audit.md](prompt-audit.md)):
  stale paths, hand-offs to skills that aren't installed, deprecated SwiftUI examples, and commands
  that broke the global agent rules. Patches are a stopgap: an upstream fix makes them unnecessary.
  The first one gone: `swiftui-pro` 2.0.0 refreshed the line its patch removed, so the patch was
  deleted on upgrade.
- When `upgrade` stops on a patch that no longer applies, edit or delete the patch, then `sync` and
  `commit`: the bump commit includes the upgraded skills' `patches/<skill>/` folders, so the fix lands
  with the new pin. A skill with its own pending `patch` keeps it for that commit.

### 5.9 Browse and discovery (phase 4, done 2026-10-05; interaction reworked 2026-10-07)

Commander was the browsing and discovery tool next to `laiaskills` (decisions 8–11). It was deleted on
2026-10-05, so `laiaskills` takes over both jobs (decision 20): `browse` looks inside a source,
`find` searches skills.sh. Both are read-only until you choose to add something, and adding always goes
through the existing `add` flow (staged, recorded in `pending.json`, committed with `commit`).

**`laiaskills browse [source]`**

- No argument: a picker of the sources. Without a terminal it prints the sources table (as in `sources`)
  and a hint instead.
- `source` is a submodule path, `owner/repo`, or a git URL. `owner/repo` matches an existing submodule
  ignoring case. Anything else is opened as a **preview** (below), without adding a submodule.
- One row per skill in the source, sorted by name: name, status, and description (from the `SKILL.md`
  frontmatter, including `>` and `|` block scalars; shortened in the table, full in `--json`). When a
  name has several copies, the row shows the copy `add` would pick (shortest path, as in
  `Adder.find`) and how many copies there are.
- Status values:

  | Status | Meaning |
  |---|---|
  | `installed` | In `skills.json` from this source and installed (with `not synced` / `modified` as in `list`) |
  | `in skills.json` | Listed but not installed (run `sync`) |
  | `name taken` | A managed skill with the same name comes from another source, or another skill's `installAs` uses it; adding would conflict |
  | `other tool` | The hub or a mirror has an unmanaged entry with this name (as in `list --all`) |
  | `—` | Available (`--json` and the plain table; the picker leaves it blank) |

- **Interactive loop** (Noora single choice, `/` filters; see *Interaction* below):
  1. *Skills in <source> <version>*: one aligned row per skill (name, status, description), plus *Done*.
  2. Picking a skill clears the screen and prints a short summary: the name, then source, version, and
     status, the description, the file count (`at the repo root` for a skill whose `SKILL.md` sits
     there), and a warning listing any executables or `scripts/` (anything an audit should read first,
     see 5.8). The full `SKILL.md` is not printed.
  3. *What next with <skill>?*: *Read SKILL.md* (opens it in `$PAGER`, else `less`, then back to this
     menu), *Mark to add* or *Unmark* (stays on this menu), *Other skills in <source>* (back to step 1),
     or *Done*.
  4. On *Done* with skills marked, confirm "Add X, Y from owner/repo?" (naming any foreign or
     edited copies it replaces) and run the add flow (`addChosen`, shared with `add`; `--shallow` passes through). Quitting from the skill list also
     counts as *Done*. Skills that are `installed`, `in skills.json`, or `name taken` cannot be marked,
     and nothing can be added from a first-party `upstream/` pin. Marked skills show a ✓ in the list.
- The pager is started with `posix_spawn`, not Foundation's `Process`: `Process` puts the child in its
  own process group, and a pager outside the terminal's foreground group is stopped by the system on
  its first keyboard read. Ctrl-C is ignored by `laiaskills` while the pager runs.
- **Non-interactive:** the table and a hint, or `--json`. `--skill <name>` (or `owner/repo@skill`)
  prints that skill's `SKILL.md`, file count and scripts instead (`--json` lists every file). Adding stays explicit: `laiaskills add`.

**Preview clones** (sources not added yet)

A repo that isn't a submodule yet still has to be read to list its skills. Adding and then removing it
would touch `.gitmodules` and the index just to look, and reading files over HTTP would break the
no-GitHub-API rule (5.7) and Codeberg. So `browse` makes a throwaway clone that lasts only for the run.

- **Location:** `<repo>/tmp/laiaskills-browse/<owner>__<repo>-<random>/`, in the repo's untracked
  `tmp/` (the same convention as the test fixtures; never the system temp folder). With `--repo`, it
  goes in that repo's `tmp/`. The random suffix keeps two browses of the same repo apart. The validator
  only scans `first-party/`, so the nested clone is never picked up.
- **Small download:** `git clone --depth 1 --filter=blob:none --no-checkout` at the newest release tag
  (found with `git ls-remote`, as `add` does), or the default branch head when there are no tags. Then
  `git sparse-checkout set --no-cone SKILL.md` and `git checkout`, so a single batched fetch brings
  just the `SKILL.md` files (6 KB for `twostraws/SwiftUI-Agent-Skill`). Existing discovery
  (`Adder.skills(under:)`) works on that folder unchanged. A skill's file list and executable bits come
  from `git ls-tree` (mode `100755`) without downloading the files. Rows show the version as
  `v1.2.0 (preview)`.
- **Lifetime:** deleted when `browse` exits, including on errors, along with `tmp/laiaskills-browse/`
  once it is empty. Whatever a crash leaves behind is deleted by a later `browse` once it is
  more than an hour old (so a browse running in another terminal keeps its clone). Ctrl-C stops git and
  deletes the clone (`Interruption`, `ExitCleanup`). Nothing is reused or cached, so there is no `--refresh` or `--clean`. Browsing an unadded repo
  again re-clones it, which takes a few seconds. `add` clones the submodule normally and never reuses
  the preview.
- **Letter case:** `owner/repo` is stored as the host spells it today (AGENTS.md rule). For GitHub,
  `browse` reads the canonical name from the repository page's `og:url` meta tag (one `curl`, the
  same way `check` detects renames). If that fails it falls back to the name as typed. The preview
  folder and anything added from the preview use the canonical name; the `add` command uses the name as
  typed.

**`laiaskills find <query>`**

- Searches skills.sh: `GET https://skills.sh/api/search?q=<query>&limit=<n>` through `curl`, the
  same way the rename check calls out. The response is decoded with `JSONDecoder`, so there is no new
  dependency. The endpoint is undocumented. As observed on 2026-10-05 it returns
  `{query, searchType, skills: [{id, source, skillId, name, installs}], count}`. A query under 2
  characters gets a 400, and the search is fuzzy, so a query with no real match still returns loosely
  related skills. Only `source` and `skillId` are required when decoding; everything else is optional.
- Table, in API (relevance) order: skill (`skillId`), source (`owner/repo`), installs, and status:
  `managed` when the skill is in `skills.json` from that repo, `name taken` when the name comes from
  another source or is another skill's `installAs`, `source added` when only its repo is a submodule, `unsupported` for results whose
  source is a website, not a git repo (skills.sh also lists `.well-known` endpoints, e.g. `uizze.sh`), `—`
  otherwise. `--limit` (default 20), `--json`.
- Interactive:
  1. Without a query, a search screen: *Find skills on skills.sh*, the line "You can search for a
     skill by name or topic, e.g. swiftui. Leave empty to quit.", and a `Search for:` input. An empty
     search quits; a one-letter search or one with no results comes back here with a message.
  2. The search runs behind a spinner, then *skills.sh results for "<query>"*: `← New search` first (so
     it's on screen however long the list is), then one aligned row per result: skill, source,
     installs with thousands separators, right-aligned, and the status in brackets (blank for `—`).
  3. Picking a result opens `browse <source>` focused on that skill (its summary, step 2 of the browse
     loop). A repo that isn't added is cloned behind a spinner ("Downloading owner/repo to preview it").
  4. When that browse ends, `find` returns to the same results, with statuses recomputed if something
     was added and a line above the list saying what. `← New search` goes back to step 1. Picking an
     `unsupported` result explains why it can't be added and stays on the results.
- Non-interactive: the table plus a hint (`laiaskills browse owner/repo` or
  `laiaskills add owner/repo@skill`). A query is required.
- **Isolation:** `find` is the only code that touches skills.sh. If the API changes or goes away, only
  `find` breaks, with an error that points to `browse owner/repo`. `check`, `doctor`, and everything
  else stay offline-capable and catalog-free (goal: no catalog dependency for the core).
- skills.sh lowercases `source`. Status matching ignores case, and adding goes through `browse`, which
  resolves the canonical name.
- Install counts are popularity, not trust. A result is unvetted until previewed; the preview's
  executables line is the prompt to audit.
- The endpoint can be overridden with `LAIASKILLS_CATALOG_URL`, for tests only (`file://` fixtures;
  curl ignores the query string there), so the suite stays offline.

**Interaction** (both commands, from the owner's first run on 2026-10-07)

- Every list, preview, and the search screen start on a cleared screen (`ESC[H ESC[2J`, what `clear`
  sends; Noora has no call for it). Scrollback is kept. Messages that must survive a step, such as
  "Added …", are printed after the clear.
- Picker headers say what the list is (*Skills in …*, *skills.sh results for …*, *What next with …?*).
- Key hints are set per prompt through Noora's `Content` and name the action:
  `↑↓ move • / filter • enter preview • ctrl+c quit` (`enter open`, `enter choose` where that fits).
- Rows are padded into columns by `alignedColumns` (the same code as the plain tables), since Noora's
  picker takes plain strings.
- Slow steps (the skills.sh search, the preview clone) run behind Noora's `progressStep` spinner via
  `ui.progress`. Never with `--json` or without a terminal, so that output stays clean.
- Noora limits, checked against its latest `main`: the list picker has no key to cancel or go back
  (Esc only clears a `/` filter), so going back is a menu row (`← New search`, *Other skills in …*,
  *Done*) and Ctrl-C quits. A text prompt draws its description below the input, so the search screen
  prints its heading and explanation itself. `selectableTable` has Esc and real headers but no filter
  and fixed hints; it was considered and not used.

**Code layout**

| File | Contents |
|---|---|
| `LaiaSkillsKit/Browser.swift` | `BrowseRow` and `BrowseStatus` (with `canAdd`), `Browser.rows`, `Browser.files` (`ls-tree`), `Browser.canonical` (`og:url`), and `PreviewClone` (make, remove, `cleanLeftovers`) |
| `LaiaSkillsKit/Catalog.swift` | skills.sh client: URL building, `curl`, lenient decoding, status matching |
| `laiaskills/BrowseCommands.swift` | `browse`, `find`, and `BrowseSession` (resolve the source, list, preview, interactive loop, add) |
| `laiaskills/UI.swift` | `pick` (Noora `singleChoicePrompt`, `/` filter, per-prompt key hints), `ask` (`textPrompt`), `progress` (`progressStep`), `summary`, `page` (`posix_spawn` of the pager), `clearScreen`, `alignedColumns`, `grouped` |
| `laiaskills/SourceCommands.swift` | `addChosen`, the tail of `add` shared with `browse`; `SourcesCommand.rows`/`render`, reused by `browse` without an argument |

`Adder.skills(under:)` takes a folder, so previews and submodules share discovery.

**Tests:** all offline. Status rows (name taken,
available, other tool, listed, installed, duplicate copies, a folded description). Preview clones from
a local origin: newest tag vs branch head, only `SKILL.md` checked out, `ls-tree` file list with the
executable bit, deletion after the run, and leftover cleanup by age. `og:url` parsing and frontmatter
block scalars. Catalog decoding (full, partial, garbage), query encoding, too-short queries, and
case-insensitive status. End to end: `browse` of an added source and of an unadded repo (JSON, table,
`--skill`, an unknown skill, the repo left untouched), and `find` against a `file://` fixture, including
the failure message, and `find` without a query and without a terminal. A skill at a repo's root gets
an empty path. The interactive screens have no automated test (Noora needs a terminal). They were
driven in a pseudo-terminal with scripted keystrokes (preview, *Mark to add*, *Done*, confirm, staged
and installed in a throwaway repo; later search → results → cloned preview → pager → back to results →
new search), and used by the owner on 2026-10-07.

## 6. Maintenance profile

| Driver | Frequency | Mitigation |
|---|---|---|
| Skills move/renamed inside source repos | High | Identity by name, re-discovered on every run |
| Source repo layouts vary | Medium | Generic `SKILL.md` scan, optional `path` |
| Agent directory conventions change | Medium | `tools/config/agents.json` |
| Noora 0.x breaking minors | Medium | `.upToNextMinor` pin, single `UI` layer; `pick` rebuilds Noora's `Content` (all its fields) for per-prompt key hints, so a new `Content` field is a one-line fix there |
| Upstream repo renamed (e.g. `everything-claude-code` → `affaan-m/ECC`) | Medium | GitHub redirects old URLs and git follows them silently; `check` requests each repo's web page and reports a redirect to another path, with the `git submodule set-url` command to apply it |
| Repos ship several copies of a skill (translations, per-agent folders) | Medium | `add` prefers the shortest path (`skills/<name>`); `path` in `skills.json` overrides |
| A skill folder turns into a Claude plugin (nested copy, `.claude-plugin/`) | Low | Copies leave both out (5.4) |
| Local patches go stale when upstream changes | Medium | `check` warns ahead; `upgrade` drops patches upstream absorbed and stops on conflicts (5.8) |
| Upstream repo deleted | Low | Pinned commit survives locally; fork critical sources |
| Swift toolchain / strict concurrency | Low | Mostly synchronous code, subprocess git; only `find`/`browse` are async, for the spinner |
| AI agent CLI flags or behaviour change (re-check) | Medium | Command in `recheck.json`; result guarded by allowed paths + validator |
| skills.sh search API changes or disappears (`find`) | Medium | Undocumented endpoint, isolated in `find`; lenient decoding; `browse owner/repo` keeps working (5.9) |

Size: well over the original "under 1k" lines estimate, mostly from the write commands, guards,
and cross-platform handling. Expected upkeep is still a few hours per month, plus the routine upgrade
of third-party sources.

## 7. Roadmap

Moved to [roadmap.md](roadmap.md): what is pending, what was done and when, and the implementation notes.

## 8. Decisions

Numbers are kept stable so they can be referred to in discussion.

### Decided

- **(1) Name.** The tool is called `laiaskills`.
- **(2) How skills are installed.** Each skill is *copied* into `~/.agents/skills`. Agents never read
  from this repo, so the repo can be moved or switched to another branch without breaking anything.
- **(3) Agents with their own folder.** Folders such as `~/.claude/skills` contain links pointing to the
  copies in `~/.agents/skills`, the same way `~/.claude/skills` works today.
- **(4) What counts as a version.** A skill's version is the exact commit this repo has pinned. If the
  upstream project publishes releases (tags like `v1.4.2`), we pin to a release and upgrade from release
  to release. If it doesn't, we compare against the latest commit on its main branch.
- **(5) Very large source repos.** Repos that are big compared to the skills we use from them
  (`github/awesome-copilot` 111 MB, `affaan-m/ECC` 53 MB) are downloaded as the latest snapshot only
  (git's "shallow" mode, `shallow = true` in `.gitmodules`). When upgrading one of them, the tool first
  downloads the history it needs to show what changed. All other sources are cloned normally.
- **(6) Committing upgrades.** `upgrade` prepares the change (staged) but does not commit. Committing is
  also done from the tool, not by hand: `laiaskills commit` turns the prepared upgrades into one commit
  with a generated message, and `upgrade --commit` does both in one go. When run interactively, `upgrade`
  ends by asking whether to commit now (default: no). The tool never pushes.
- **(7) Repos that also offer a Claude Code plugin marketplace.** Everything goes through this repo
  (submodule + copy), including the 9 sources that could also be installed with `/plugin install`. One
  place to check and upgrade, for every agent. Those repos must not also be installed with `/plugin`,
  or Claude loads their skills twice; `doctor` flags it when it happens.
- **(12) Config file format.** JSON, with a schema file next to it so editors can autocomplete and the
  validator can catch mistakes.
- **(13) CI and Linux.** The tool must work on **Linux and macOS**. GitHub CI builds and tests it on
  Linux (`ubuntu-26.04`), the cheaper runner, next to the existing skill validator. See 5.7 for what
  that rules out.
- **(14) Licences.** Using third-party skills this way is fine: submodules are only references (a URL
  and a commit), so nothing is redistributed, and copies go to `~/.agents/skills`, not into the repo.
  Rule: never copy third-party files into `first-party/`.
- **(15) Per-project skills.** Not needed. Skills are installed once for the whole machine.
- **(16) Supported agents.** Only `~/.agents/skills` receives real copies. Any other agent gets links
  into it; adding one is a single line in `tools/config/agents.json`.

- **(17) Re-checking first-party skills after an upstream re-pin.** Automated: `upgrade` runs an AI agent
  to re-check and update the skill, then guards the result (allowed paths, validator). No confirmation
  prompt; you review before committing. See 5.6.
- **(18) Skills that Claude already gets another way.** Decided 2026-10-04, case by case:
  - **`skill-creator`: not managed.** It is Claude-specific, and Claude already gets a newer copy through
    the claude.ai account sync (`anthropic-skills:skill-creator`). The copy in `~/.agents/skills` from
    the old install is removed.
  - **`formatting-build-output`: managed as a skill; the `xcsift` Claude plugin is uninstalled.** This is
    xcsift's own skill (upstream's frontmatter says `name: formatting-build-output`; the folder is
    `xcsift`, so the plugin shows it as `xcsift:xcsift`). The plugin adds a `PreToolUse` hook that
    rewrites every `xcodebuild` / `swift build` / `swift test` call to pipe through `xcsift`. That is too
    risky to keep: a bug in xcsift would then break every build, and in 1.0.3 the hook also returns
    `permissionDecision: "allow"` for every other Bash command, which skips the permission prompt.
    The skill tells the agent to pipe through `xcsift` itself, and every agent gets it.
  - **The per-skill mirror opt-out is still built**, as a general feature for a skill that other agents
    need but Claude already gets another way:
    `"<skill>": { "source": "…", "skipMirrors": ["claude"] }`. The skill stays fully managed (pinned,
    checked, upgraded, copied into `~/.agents/skills`) but gets no `~/.claude/skills` link.

- **(19) Local patches for third-party skills.** Decided 2026-10-04. Security audits can require fixing
  a third-party skill before upstream does (the first: `apple-hig-designer`'s component script passed
  user input through `eval`). Fixes are patch files in `patches/<skill>/`, applied to the installed copy
  on every install; submodules stay pristine and nothing third-party is copied into the repo. A patch
  the new upstream version already contains is dropped on upgrade; one that no longer applies stops the
  upgrade instead of silently losing the fix. See 5.8.
- **(20) Browsing and discovery move into `laiaskills`.** Decided 2026-10-05, after Commander was
  deleted. `browse` covers a source's skills, including repos not added yet (as a preview clone), and
  `find` searches skills.sh. That reverses the old non-goal for that one command only: the catalog call
  is isolated, so if it breaks only `find` breaks. Adding still goes through `add`. See 5.9.
- **(21) Disabling a skill without removing it.** Decided 2026-11-29, when the owner wanted `axe` out
  of every agent while keeping it in the repo. `skipMirrors` can't do that: Codex, OpenCode and the other
  hub readers see `~/.agents/skills` directly. `"disabled": true` on a skills.json entry keeps the
  entry and its pin (still listed, checked, upgraded, patches still re-tested) but installs it nowhere:
  `sync` removes laiaskills' copy and its mirror links, `install` refuses it, `upgrade` and `patch` skip
  the reinstall, and `doctor` leaves it out of the install checks. Another tool's copy in the hub is left
  alone. Re-enable by deleting the key and running `sync`.
- **(22) `check` reports Xcodes the skills mirror lacks.** Decided 2026-12-10, when Xcode 27.2's final
  build and 27.3 RC had both been installed without a snapshot. Rather than a launchd job or a shell
  hook watching `/Applications`, `check` (already the routine "what's new" command) looks for Xcode
  bundles in `/Applications` and `~/Applications`, one folder down as well (Xcodes.app keeps them in
  `/Applications/Xcode/`), plus the one `xcode-select` points at. It lists each build that no commit's
  `snapshot.json` in a mirror records (any source with a top-level `snapshot.json` naming `xcode.build`,
  read across all its refs, so a local snapshot not yet pinned counts), skipping builds older than the
  newest snapshot so an old Xcode kept for another project doesn't nag. `--exit-code` counts them. It only
  reports: snapshotting stays a deliberate `mise run xcode-skills:snapshot`, since a final release needs
  `--release` and the mirror must be pushed by the owner. RC and final share `licenseType: GM`, so a
  final release whose build equals its RC's (as 27.3's did) can't be told apart for certain. Since
  2026-12-16 `check` prints a hint when a build has only a pre-release snapshot and the app's name doesn't
  say beta or RC (Xcodes.app's names do); `--exit-code` doesn't count it. `LAIASKILLS_XCODE_DIRS` replaces the folders
  (and `xcode-select`) for tests.
- **(8–11) Migration items.** Other skill managers (Commander, `npx skills`) stay for discovery only and never install or update managed skills (Commander has since been deleted, see decision 20); `~/.agents/.skill-lock.json` was pruned; the skills missing from it were added by hand; `skill-creator` and `formatting-build-output` follow decision 18.

## 9. Migration (done 2026-10-04)

Every skill installed by other tools is now managed by laiaskills: 20 third-party sources and 36 skills,
plus the 28 first-party ones, 64 in total. Four sources are added under their current GitHub names
rather than the ones in the old lock file (`affaan-m/ECC`, `krutikJain/android-agent-skills`,
`AvdLee/Swift-Concurrency-Agent-Skill`, `twostraws/SwiftData-Agent-Skill`). The pre-migration snapshot
was kept in `tmp/migration-snapshot-2026-10-04/` until 2026-10-11; per-skill backups and the old lock file are in
`~/.agents/.laiaskills/backups/`.

## 10. Feature coverage

What a typical GUI skill manager offers, and where each feature lands here.

| Feature | Here | Status |
|---|---|---|
| Check for updates | `check` | Covered, across all sources plus first-party `upstream/` pins |
| Update one / update all | `upgrade` | Covered, with diff review and a commit as the record |
| "Update available" badge | `list` outdated marker | Covered |
| Installed list + search | `list [filter]` | Covered |
| Detail: slug, agents, locations | `show` | Covered |
| Instructions (`SKILL.md`) view | `show` | Covered |
| Reveal in Finder | `show --open` | Covered |
| Delete | `remove` | Covered |
| Sources / marketplaces list | `sources` | Covered |
| Per-source grid with Installed / Install | `browse`, `add` picker | Covered (5.9), including repos not added yet |
| Install from `owner/repo@skill`, URL, path | `add` | Covered; local paths only for first-party |
| Agent selection | Hub + mirrors in `agents.json` | Covered globally, with a per-skill mirror opt-out (decision 18) |
| Workspace / global scope | Global only | Not needed (decision 15) |
| Shows installs made by other tools | `list --all`, `doctor` | Covered |
| Local modifications that survive updates | `patch`, `patches/` | Covered beyond typical managers: re-tested on every upgrade (5.8) |
| Online discovery (skills.sh and similar) | `find` | Covered (5.9): skills.sh only, isolated |
| Reads Claude `marketplace.json` | — | Out of scope; `SKILL.md` scan instead, plugins via `/plugin` |
| GUI | Noora CLI | Out of scope |
