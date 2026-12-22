# How it works, and why

A skill is a folder of instructions for an AI agent, and many good ones live in other people's repos.
The easy way to use one is to copy it into an agent's folder. Then the original improves and nobody
notices, each agent ends up with a different copy, and nobody can say what changed or when.

This repo treats skills like any other code you depend on. It records where each one comes from and which
version is in use. A small tool, `laiaskills`, installs exactly that.

## From a source to an agent

```text
the author's repo
      │  upgrade: move to a newer version, after you agree
      ▼
this repo: a recorded version, plus local fixes
      │  sync: copy to this machine
      ▼
~/.agents/skills  ─────────────▶  Codex, OpenCode and others
      ▲
      │  links
~/.claude/skills  ─────────────▶  Claude Code
```

Skills written here skip the first step.

`upgrade` changes what the repo records, and also installs it. `sync` only makes a machine match the
repo, so a second machine gets the same versions as the first.

## Why it is built this way

**Fixed versions, not always the latest.** A skill tells an agent what to do on your computer, so a new
version deserves a look first. `upgrade` lists what changed and asks. The move is then saved as a git
commit, so there is a record and an older version to go back to.

**Copies, not links to this repo.** Agents don't load skills from here. You can switch branches, move the
folder or leave a skill half edited, and they won't notice. Even `sync` takes the version saved in git,
not the files you are editing.

**One shared folder.** Several agents already read `~/.agents/skills`, so one copy serves them all.
Claude Code looks in its own folder, which holds links to those same copies.

**Small patches, not a modified copy of a whole repo.** Sometimes a skill needs a fix before its author
makes one, such as an unsafe script. In a modified copy, you would have to merge every later change by
hand. Here, only the difference is saved, with its reason, and applied again at each install. When the
author makes the same fix, the upgrade deletes the patch.

**A second look when a project changes.** Some skills written here explain another project, such as mise.
The repo records which version each skill was checked against. When you upgrade to a newer one, Claude
Code goes through the skill again. Changes it makes anywhere else are undone, and you can review the rest
before committing.

**One set of rules.** Agents keep personal rules in different files. Here they are written once, and
`sync` gives each agent [its own complete copy](cli/agent-instructions.md).

## What is kept where

In this repo:

| Place | What it holds |
|---|---|
| `skills.json` | The list of skills, and where each comes from |
| `first-party/` | Skills written here, also published as Claude Code plugins |
| `third-party/` | Downloads of other people's repos. Git saves only their address and version |
| `patches/` | Fixes to other people's skills |
| `tools/config/` | The owner's rules for agents, and settings for the tool |

On your machine:

| Place | What it holds |
|---|---|
| `~/.agents/skills` | The installed skills |
| `~/.agents/.laiaskills.json` | What was installed, and from which version |
| `~/.agents/.laiaskills/backups/` | Recent copies that were replaced or removed |

The record of what was installed is how the tool notices that you edited a copy. `sync` then leaves it
alone, unless you add `--force`.

## What it does not do

- **It never pushes.** It makes commits when you ask; sharing them is up to you.
- **It does not run in the background.** Nothing is checked or upgraded until you ask.
- **It does not install skills per project.** They are there for the whole machine.
- **It does not install Claude Code plugins.** It only reports on them. Use `/plugin` in Claude Code.
- **It does not depend on a skill catalogue.** Only `find` searches one. If that website disappears,
  everything else still works.

## Limits worth knowing

- **It does not judge whether a skill is safe.** `browse` points out scripts, but reading them is your job.
- **A patch can stop fitting.** If the author rewrites the same lines, that skill keeps its old copy until
  you fix or delete the patch.
- **An upgrade replaces installed copies you edited.** Save your edits with `patch` first.
- **A source can disappear.** Your download keeps working, but a new machine can't fetch it.
- **An agent that reads neither folder gets no skills.** Add its folder to `tools/config/agents.json`,
  and `sync` will put links there.

## Read more

- [Set up a new machine](cli/first-sync.md)
- [All commands](cli/commands.md)
- [The detailed design](plans/skills-repo-design.md) and [the roadmap](plans/roadmap.md): long, and
  written mostly for agents
