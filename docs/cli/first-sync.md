# Set up a new machine

At the end, every coding agent on this machine has the skills from this repo and follows the same
personal rules. A skill is a folder of instructions that teaches an agent one kind of task.

You need macOS or Linux, Swift 6.4 or newer, [mise](https://mise.jdx.dev) and about 3 GB of disk space.

## 1. Get the repo

```sh
git clone https://github.com/kikeenrique/laia-skills.git
cd laia-skills
```

## 2. Download the skills

Most skills live in other people's repos. This downloads them all:

```sh
git submodule update --init
```

One of them, `third-party/kikeenrique__xcode-skills`, is private. Git needs a GitHub login that can
read it. If you have no access, skip it:

```sh
git config submodule.third-party/kikeenrique__xcode-skills.update none
git submodule update --init --force
```

If any download fails, git leaves the others empty too. Fix the cause, then run that last command.

Now check that nothing is missing:

```sh
mise run laiaskills doctor
```

Warnings are normal at this point. If you see `not checked out`, that download is missing. Without
access to the private repo, expect that error for each of its skills.

## 3. Read the rules

The next steps also install the repo owner's personal rules for agents. They apply in **all your
projects**, so read [the shared rules](../../tools/config/global-agents.md) and
[the extra ones for each agent](../../tools/config/instructions/) first.

## 4. Preview

```sh
mise run laiaskills sync --dry-run
```

This changes nothing. On a new machine, almost every line says `install`:

```text
xctrace                                       install
instructions/codex                            install
instructions/claude                           install
```

`conflict` means you already have a rules file for that agent. Sync will leave it alone.
[Decide what to keep](agent-instructions.md#if-sync-reports-a-conflict) now or later.

## 5. Apply

```sh
mise run laiaskills sync
```

```text
Synced 85 skills.
Synced instructions for 4 agents.
```

Sync asks before it removes a skill or replaces one that another tool put in `~/.agents/skills`.
Answer No and it stops without changing anything. Replaced skills are saved in
`~/.agents/.laiaskills/backups/`.

It does not ask about a folder or link of the same name in `~/.claude/skills`, but saves that too.

## 6. Check that it worked

Preview again:

```sh
mise run laiaskills sync --dry-run
```

```text
All 85 skills are in sync.
```

Then start a new agent session. Open ones keep the old rules.

## If something goes wrong

- **Some skills are `not checked out`.** Go back to step 2. The preview says `install` even for these,
  but sync cannot install them. It still installs the rest.
- **Sync ends with an error.** Read the list under `Warning`: it names each problem. A rules conflict
  also counts as an error, even when everything else worked.
- **Anything else.** Run `mise run laiaskills doctor` again. It explains what it finds.

## Where to go next

- [Change the rules](agent-instructions.md)
- [Check that agents use the rules and skills](verify.md)
- [See all commands](commands.md)
