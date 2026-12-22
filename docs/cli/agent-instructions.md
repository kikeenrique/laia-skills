# Share your rules with every agent

Each coding agent reads its personal rules from a different file. Here you write them once, and
`sync` copies them to every agent. The rules apply in all your projects, so read them before your
first sync.

## Change a rule

1. Edit the right file:
   - [`tools/config/global-agents.md`](../../tools/config/global-agents.md) for rules every agent gets.
   - `tools/config/instructions/<agent>.md` for one agent: `codex`, `claude`, `opencode` or `vibe`.
     These rules are added after the shared ones.

2. Preview the change, then apply it:

   ```sh
   mise run laiaskills sync --instructions-only --dry-run
   mise run laiaskills sync --instructions-only
   ```

   After a change to the shared rules, expect `Synced instructions for 4 agents.`

3. Start a new agent session. Open sessions keep the old rules.

A full `sync` does this too. Syncing one skill by name does not.

| Agent | Installed file |
|---|---|
| Codex | `~/.codex/AGENTS.md` |
| Claude Code | `~/.claude/CLAUDE.md` |
| OpenCode | `~/.config/opencode/AGENTS.md` |
| Vibe | `~/.vibe/AGENTS.md` |

## If sync reports a conflict

The installed file has text that did not come from this repo. Sync leaves it alone and still
updates the other agents.

Read every file listed as a conflict and copy the rules you want to keep into the files from
step 1. Then replace them all:

```sh
mise run laiaskills sync --instructions-only --adopt-instructions
```

The old files are saved in `~/.agents/.laiaskills/backups/`. Adding `--force` or `--yes` to a normal
sync does not replace them.

Sync never replaces a link, a folder or a file it cannot read. The message names it and says
what to do. Fix it by hand, then sync again.

To see whether agents really load the rules, [run a check](verify.md).
