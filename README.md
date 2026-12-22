# laia-skills

A [Claude Code plugin marketplace](https://code.claude.com/docs/en/plugin-marketplaces) of reusable skills for iOS development workflows.

## About the name

**Laia** is a Spanish wordplay: it sounds like *"La IA"* ("the AI" in Spanish) and is also a common Spanish woman's name. So `laia-skills` reads as both "AI skills" and a personal namesake.

## Install

```text
/plugin marketplace add kikeenrique/laia-skills
/plugin install mise@laia-skills
/plugin install replay@laia-skills
/plugin install ios-simulator-ui-flow@laia-skills
/plugin install visionos-agents@laia-skills
/plugin install cupertino@laia-skills
```

Check for updates anytime with `/plugin marketplace update`.

## Plugins

| Plugin | Description |
|--------|-------------|
| [mise](first-party/mise/skills/mise/SKILL.md) | mise-en-place workflows for dev tools, project config, environments, tasks and task caching, machine bootstrap and dotfiles, plugins/backends, dependency providers, tool stubs, MCP, lockfiles, CI, and troubleshooting. |
| [ios-simulator-ui-flow](first-party/ios-simulator-ui-flow/skills/ios-simulator-ui-flow/SKILL.md) | Autonomous iOS Simulator UI verification flow verified against manzanero v0.5.0: builds, installs, launches, captures logs and crash reports, inspects and interacts with UI via the manzanero CLI (compact accessibility tree, selector press/fill/slider/scroll/wait, gestures by element, hit tests, back, edge swipes), uses batch/screenshot/video, and verifies results without user intervention. Needs Xcode 27 on Apple silicon. |
| [replay](first-party/replay/skills/replay/SKILL.md) | HTTP recording, playback, and stubbing for Swift tests using the [Replay](https://github.com/mattt/Replay) framework — HAR fixtures, Swift Testing traits, matcher tuning, secret redaction, and `AsyncHTTPClient` support. |
| [visionos-agents](first-party/visionos-agents/skills/visionos-agents/SKILL.md) | Router for visionOS / Apple Vision Pro spatial computing work: points to the right skill among the 22 in [Tom Krikorian](https://github.com/tomkrikorian)'s [tomkrikorian/visionOSAgents](https://github.com/tomkrikorian/visionOSAgents) (MIT): spatial SwiftUI, RealityKit (rendering, animation/physics, audio, ECS), ARKit providers, ShaderGraph and USD authoring, SharePlay, WidgetKit, immersive media, and Swift Charts 3D. Install those skills from that repo; this plugin ships only the router. |
| [cupertino](first-party/cupertino/skills/cupertino/SKILL.md) | Offline, citable Apple developer documentation search with the [cupertino](https://codeberg.org/CupertinoHQ/cupertino) CLI, verified against v1.7.2: 424 frameworks, Apple's tutorials, App Review Guidelines, HIG, sample code, Swift Evolution, WWDC transcripts, Swift packages, AST symbol / conformance / inheritance queries, per-platform version filters, and a freshness check for newly released SDKs. Skill forked from upstream `skills/cupertino` (MIT). |

## Repository layout

| Folder | Contents |
|--------|----------|
| `first-party/` | Skills authored here and published through this marketplace, one plugin per folder |
| `third-party/` | External skill repos used here, as git submodules pinned to releases, not published |
| `patches/` | Local fixes to third-party skills (e.g. from security audits), applied to the installed copies |
| `tools/` | Tooling: the skill validator and the `laiaskills` CLI (Swift, macOS and Linux) |
| `docs/` | Plans and design docs, e.g. [the repo and `laiaskills` design](docs/plans/skills-repo-design.md) |

## laiaskills

A small Swift CLI that tracks every skill this repo uses, first-party and third-party, and installs
them into `~/.agents/skills` (other agents' folders, such as `~/.claude/skills`, link to those copies).
Third-party sources are git submodules pinned to releases; every install records the pin it came from,
so outdated sources and drifted copies are both detected. Local fixes to third-party skills (for
example from a security audit) live in `patches/` and are re-applied on every install and re-tested on
every upgrade. `skills.json` lists the skills; `tools/config/agents.json` lists the agent folders. Runs
on macOS and Linux with Swift 6.4 or newer and [mise](https://mise.jdx.dev).

For an initialized checkout, follow the [first-sync tutorial](docs/cli/first-sync.md) to inspect
the installation, preview changes and sync the selected scope. The
[CLI command reference](docs/cli/commands.md) lists the available commands, their options and effects.

Common commands from the repository root:

```text
mise run laiaskills list               # skills, versions, patches, and install state
mise run laiaskills check              # newer releases, drifted copies, stale patches, renamed repos, plugin updates
mise run laiaskills sync --dry-run     # preview changes to skills and global agent instructions
mise run laiaskills sync               # apply the sync after reviewing the plan
mise run laiaskills find [query]       # search skills.sh; in a terminal, browse results and search again
mise run laiaskills browse owner/repo  # look inside a repo (added or not): skills, status, summaries; add from a picker
mise run laiaskills add owner/repo     # add skills from a third-party repo
mise run laiaskills upgrade            # move pins to newer releases; re-checks first-party skills with an AI agent
mise run laiaskills patch <skill> -m … # save edits to an installed third-party skill as a patch
mise run laiaskills commit             # commit pending laiaskills operations with generated messages (never pushes)
mise run laiaskills doctor             # problems in the config, the agent folders, and the patches
```

Also `install`, `remove`, `show`, `sources`, and `import` (with `--prune` for the `npx skills` lock
file); see the [command reference](docs/cli/commands.md) or `mise run laiaskills --help`. A skill can
skip an agent's folder with `"skipMirrors"` in `skills.json`, for one that agent already gets another
way, and `"claudePlugins"` lists the Claude Code plugins that should be installed, so `doctor` can
spot missing or unexpected ones.

The commit command groups pending additions/removals, upgrades and patches and commits only
the paths involved, including current working-tree changes on those paths. Review them before
committing. Commit unrelated manual edits explicitly with `git commit -m "…" -- <paths>`.
Use `--bump patch|minor|major` to select the version bump for re-pinned first-party plugins.

### Local skill names

Set `installAs` on a skill entry in `skills.json` to choose the name exposed to agents.
For example, the `swiftui-pro` entry installs as `swiftui-code-review`. The original key
continues to identify the upstream skill, its patches, verification cases and commands such as
`show swiftui-pro`, `patch swiftui-pro` and `upgrade swiftui-pro`. `list` shows both names.

Local names must be distinct lowercase hyphen-case identifiers of at most 64 characters.
All canonical keys and other local names reserve their spelling, even for disabled skills.
Run a full `sync` after adding, changing or removing an `installAs` value. It migrates the
managed folder and mirror links, keeps backups, and refreshes standalone skill-name references
in installed Markdown and Codex sidecars. It preserves repository names, URLs and file paths.
Changing the name mapping schedules a refresh of enabled skills. Edited copies are handled
by the existing `sync` conflict workflow. Existing patches remain relative to the original
source, and patch capture translates rendered names back to their canonical spelling.

### Global agent instructions

A full `sync` installs [the human owner's shared rules](tools/config/global-agents.md) in
`~/.codex/AGENTS.md`, `~/.claude/CLAUDE.md`, `~/.config/opencode/AGENTS.md` and `~/.vibe/AGENTS.md`.
Review the rules before the first sync. They apply across projects. A named sync such as
`mise run laiaskills sync replay` only touches skills.

Edit shared rules in the source above and agent-specific rules in
`tools/config/instructions/<agent>.md` (`codex`, `claude`, `opencode` or `vibe`). Each installed file
contains the shared text followed by that agent's additions. Start a fresh session to load changes.

```text
mise run laiaskills sync --instructions-only --dry-run
mise run laiaskills sync --instructions-only
mise run laiaskills doctor
```

Existing files with different content and subsequent local edits cause a conflict. Review **all**
conflicts and move any rules worth keeping into the sources first. Then run
`mise run laiaskills sync --instructions-only --adopt-instructions` to back up each conflicting
file under `~/.agents/.laiaskills/backups/` and replace it. Neither `--force` nor `--yes` authorizes
that replacement. Other targets can still sync when a conflict occurs. A symlink, folder or unreadable
file in place of an instruction file or its install record is a conflict that adoption cannot fix:
follow the conflict message to replace or remove it.

### Verify instruction loading

`doctor` compares files locally. To check what a fresh session can recall, run
`verify-instructions` explicitly. Each selected CLI uses its configured provider and credentials.
These requests can cost money and the provider may retain session data.

```text
mise run laiaskills verify-instructions codex vibe
mise run laiaskills verify-instructions --json
```

With no names, the command checks Codex, Claude Code, OpenCode and Vibe. Each probe starts in
an empty Git repository and asks for the two names prescribed by the standing rules. The prompt
contains neither answer. A match shows that the session knows this rule. It cannot establish
which file supplied the answer or whether the agent follows every rule.

| Result | Meaning |
|---|---|
| `verified` | The session returned the expected names in the requested format. |
| `drift` | The installed instructions need attention. The probe skipped this agent. |
| `mismatch` | The reply failed the check. Formatting alone can cause this result. |
| `unavailable` | The probe could not obtain a usable reply. Check the CLI and its provider. |

Any result other than `verified` gives a nonzero exit status. Neither `sync` nor `doctor` runs probes.

### Verify automatic skill selection

`verify-skills` runs the [configured prompts](tools/config/skill-probes.json) in fresh Git
repositories. The fixtures cover a fictional import service, SwiftUI layout and data flow,
and Swift concurrency diagnostics and actor safety.
Codex is the default agent. Select Claude Code with `--agent claude`.
Each trial repeats all selected cases once, with a new session per case. The default is one trial
and the maximum is 20. Preview the session count first because providers may charge for each call.

```text
mise run laiaskills verify-skills --trials 2 --dry-run
mise run laiaskills verify-skills
mise run laiaskills verify-skills --agent claude --trials 3 --json --summary documentation-writer swift-docc
mise run laiaskills verify-skills swiftui-expert-skill swiftui-pro swiftui-specialist swift-concurrency swift-concurrency-pro
```

For each skill, include a realistic request and a similar request outside its scope. Give each
case a unique `id`, an enabled `skill`, a `prompt` and a Boolean `shouldTrigger`. The optional
`fixture` names a directory under `tools/config/skill-fixtures/`. Without it the repository starts
empty. Use only synthetic UTF-8 `.swift`, `.txt` and `.md` files. Each fixture can contain up to
32 entries including directories and 64 KiB of text. Hidden paths and links are rejected.
Keep sensitive data and explicit skill invocations out of both prompts and fixtures. The agent
can inspect the files and receives instructions to reply in chat without editing or executing project code.

A positive case expects the target skill and no other skill from the configured suite. A negative
case checks for an unexpected load of that target. Without an observed load in a positive
case for the same skill across the run, an apparent negative pass is `inconclusive`.
Filtering by skill leaves the competing skills in the comparison. The check looks for
successful reads of installed `SKILL.md` files
or a successful Claude Code Skill call. A mention in the reply is insufficient. Mixed output
from compound commands can be ambiguous. Internal loads that produce no event are invisible.

The report lists observed skills per case. `mismatch` means the observed set differed from the
expectation. `drift` means the installation needs attention. `unavailable` means the session or
trace could not be evaluated. Only a run with every selected case `verified` exits successfully.
The text summary counts target loads on positive cases (selection) and on negative cases
(false positives). A target loaded alongside another configured skill counts toward selection
and overlap. It still fails the strict positive check. Inspect `extras` to see which other
configured skills loaded. Extra reads can be useful on mixed tasks.

Only `verified` and `mismatch` rows enter the rates. The report counts other rows as excluded.
`--json` returns the trial rows. Add `--summary` to receive an object with `results` and
`summary`. JSON rates are fractions from 0 to 1 and are omitted when no cases qualified.

### Interactive commands

In a terminal, `find` and `browse` are interactive: arrow keys and `/` to
filter, Enter to pick, Ctrl-C to quit, and a skill's full `SKILL.md` opens in your pager. `find` is the
only command that uses an online catalog (skills.sh); everything else works from git alone. Design,
decisions, and the roadmap of done and pending work:
[docs/plans/skills-repo-design.md](docs/plans/skills-repo-design.md#7-roadmap). The latest audit of
the skills' and agent configuration's prompt text: [docs/plans/prompt-audit.md](docs/plans/prompt-audit.md).

## Versioning

Each plugin declares a semver `version` in its `.claude-plugin/plugin.json`. Claude Code uses this to surface updates when users run `/plugin marketplace update`. Bump the version whenever you change files under a plugin.

## License

The skills, tools, and docs in this repo are [MIT](LICENSE)-licensed. Git submodules (`third-party/`
and each plugin's `upstream/`) are separate projects under their own licenses.
