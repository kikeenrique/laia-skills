# First sync with laiaskills

This tutorial takes an existing checkout through its first local installation of pinned skills
and global agent instructions. At the end, `list` shows their installation state and `doctor`
reports any remaining problems.

## Starting point

Use a local checkout of laia-skills whose Git submodules have already been initialized, with
Swift 6.4 or newer and mise available on macOS or Linux. Run the commands from the repository
root. The CLI installs managed skill copies into `~/.agents/skills` and creates links in the
configured agent folders. Existing installations may be present.

## Inspect the current state

```sh
mise run laiaskills list
mise run laiaskills sources
mise run laiaskills doctor
```

The list displays skill names, pinned versions, installation status and mirror status. Check
that `sources` identifies the source pins and that any reported source resolution errors are
addressed before syncing. The doctor findings establish the starting state, including existing
skill and instruction conflicts. None of these commands installs skills or fetches newer releases.

Some skills have two names. For example, the canonical key `swiftui-pro` installs under
`swiftui-code-review`. The table shows both and the canonical key is used for commands such
as `show swiftui-pro`. See [Local skill names](../../README.md#local-skill-names).

## Preview the full sync

Review the [shared rules](../../tools/config/global-agents.md) and
[agent-specific instructions](../../tools/config/instructions/) first. These files are installed
as global instructions that apply across projects.

```sh
mise run laiaskills sync --dry-run
```

The plan identifies skills to install, update, replace, remove or relink, and skills skipped
because of local edits. It also shows planned changes and conflicts for global instructions.
A checkout that already matches the installation may report that everything is in sync.

For managed third-party copies that contain edits worth keeping, the `patch` command
described in the [command reference](commands.md) captures those edits before replacement. Review any removals, errors and instructions conflicts
before continuing.

## Apply the reviewed plan

Once the human owner has chosen the full skill and global instruction sync, run:

```sh
mise run laiaskills sync
```

Confirm replacement of other tools' copies or removal of recorded skills only when the
displayed changes are intended. Previous copies go to backups. Modified managed skill copies
are skipped by default.

A full sync also migrates global instructions. If existing instruction files differ from
the repository versions, the CLI reports conflicts and leaves those files in place. Other
targets can still sync. Move any existing rules worth preserving into the repository's shared
or agent-specific instruction sources, review all conflicts, and preview the adoption:

```sh
mise run laiaskills sync --instructions-only --adopt-instructions --dry-run
```

When the human owner chooses to adopt the repository instructions, run:

```sh
mise run laiaskills sync --instructions-only --adopt-instructions
```

Adoption backs up the conflicting files before replacing them. Details and target paths are in
[Global agent instructions](../../README.md#global-agent-instructions). A named skill sync
such as `mise run laiaskills sync replay` is available for skill-only work.

## Check the result

```sh
mise run laiaskills list
mise run laiaskills doctor
mise run laiaskills sync --dry-run
```

Enabled managed skills should show `up to date`, disabled skills show `disabled`, and
applicable mirror links should be linked. Inspect any remaining doctor findings and repeat
the dry run after resolving them. A completed full sync has no outstanding planned changes.
Start a fresh agent session to load changed global instructions.

The local file comparison is sufficient for this tutorial. The
[command reference](commands.md#verification) also describes the optional verification commands
that contact configured agent providers.
