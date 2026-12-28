# Check that agents load the rules and skills

`doctor` tells you the right files are installed. These two checks tell you whether an agent uses
them. Run them after changing the rules, or when an agent keeps ignoring a skill.

**They start real agent sessions, which can cost money.** Your provider may also keep the session
data. Nothing else runs them for you.

## Check the rules

```sh
mise run laiaskills verify-instructions claude
```

This asks a new session which names the rules give to the person and the assistant. `verified`
means it knew. That covers one rule; it does not prove the agent follows them all.

You can list `codex`, `claude`, `opencode` and `vibe`. With no name, all four are checked.

## Check the skills

Each test case is a request that should, or should not, make the agent load a skill. Count the
sessions first, for free:

```sh
mise run laiaskills verify-skills swift-docc --dry-run
```

```text
2 cases × 1 trials = 2 planned codex sessions
```

Remove `--dry-run` to run them. Without a skill name, every case runs. Add `--agent claude` to use
Claude Code instead of Codex, or `--trials 3` to repeat each case, since agents vary. `--case <id>`
runs a single case.

## Read the result

| Result | What to do |
|---|---|
| `verified` | Nothing. It worked as expected. |
| `mismatch` | Rules: run it again, as a badly formatted answer also fails. Skills: compare `Observed`, the skills that loaded, with what you expected. |
| `drift` | The installed files are not as expected. Run `sync --dry-run`, then `sync`. |
| `unavailable` | No usable answer. Read `Detail`, then check that the agent runs, is signed in and has credit. |
| `inconclusive` | Skills only. The skill stayed out when it should, but was never seen loading when it should either. Fix that case first. |

If every agent says `unavailable` when you check the rules, look at the naming rule in
`global-agents.md`. The check looks for its exact wording, so rewording it breaks the check.

A skill that should load must be the only tested skill that does. `Extras` lists the others. An
extra is not always bad: some requests need two skills.

The check can only see loads that the agent reports, so a missing one is a clue, not proof. To see
what the agent really did, add `--keep-output tmp/verify`: it saves each session's raw output there.

## Add your own test case

Add two cases to [`skill-probes.json`](../../tools/config/skill-probes.json): a request the skill
should handle, and a similar one it should not. For example:

```json
{
  "id": "symbol-comment",
  "skill": "swift-docc",
  "shouldTrigger": true,
  "fixture": "finch",
  "prompt": "Read Store.swift and draft a Swift /// documentation comment for Store.load(id:)."
}
```

- `id` must be unique.
- `skill` is its name in `skills.json`. It must not be disabled.
- `prompt` should sound like a real request. Don't name the skill, or you give away the answer.
- `fixture` is optional: a folder in `tools/config/skill-fixtures/` with files for the agent to read.
  Without it, the project is empty.

A fixture holds only `.swift`, `.txt` and `.md` files: at most 32 files and folders, and 64 KiB in
total. Hidden files and links are refused. Use invented data, because it goes to the provider.

Run the `--dry-run` again. It reports mistakes in the cases before you spend anything.
