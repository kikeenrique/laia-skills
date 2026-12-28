# All commands

Run commands from the repo folder as `mise run laiaskills <command>`. To see all options, put `help`
first: `mise run laiaskills help sync`.

- Name skills as `skills.json` does, even if [agents see another name](local-names.md).
- `--yes` skips the confirmation. Without a terminal, commands that ask need it.
- Most commands accept `--json`, for scripts.
- Nothing is ever pushed.
- Replaced or removed skills go to `~/.agents/.laiaskills/backups/`: the last three copies of each.

## See what is installed

These change nothing.

| Command | What it shows |
|---|---|
| `list` | Every skill and its version. `list swift` filters |
| `show xctrace` | One skill in detail, with its full text |
| `sources` | The repos the skills come from |
| `doctor` | Problems, such as missing downloads or broken links |

In scripts, `doctor` exits with status 1 for errors, not warnings.

## Keep skills up to date

### `check`

Looks online for newer versions, without changing any skill. It also reports installed copies that are
edited or out of date, sources that moved, Claude Code plugin updates, and Xcode versions whose skills
are not saved here yet.

In scripts, `--exit-code` gives status 1 for any of these except plugin updates.

### `upgrade`

Moves to the newest release, or to the latest commit for sources not on a release.

```sh
mise run laiaskills upgrade            # everything out of date
mise run laiaskills upgrade xctrace    # all skills from xctrace's source
```

**Changes:** this machine, and files in the repo, staged for `commit`. It shows what is new and asks
first.

- **It starts only when everything in the repo is committed**, except `tmp/`. Otherwise it lists what to
  commit first.
- **It replaces installed copies you edited.** Save your edits with [`patch`](#patch) first.
- **It can start a paid agent session.** When a skill written here follows a project with a new version,
  Claude Code updates the skill. `--no-agent` skips this. If other files change while it works, the
  upgrade keeps and lists them. To upgrade only one, give its path: `first-party/mise/upstream`.
- **Ctrl-C or an error undoes the source it is working on**, and stops the agent. Sources
  already upgraded stay staged, the agent's edits stay in the files, and `sync` puts installed copies back.
- **The updated skill may not pass the validator.** Correct it, then run `commit`, which checks it again.
- **A patch may no longer fit.** The upgrade ends with an error and that skill keeps its old copy. Fix
  or delete the patch in `patches/<skill>/`, then run `sync` and `commit`.

## Apply to this machine

### `sync`

Makes this machine match the repo: installs, updates and removes skills, and installs
[your agent rules](agent-instructions.md). Run it after `git pull`, or to
[set up a new machine](first-sync.md).

```sh
mise run laiaskills sync --dry-run   # only show what would change
```

**Changes:** this machine only. It asks before removing a skill or replacing one from another tool. It
skips copies you edited, unless you add `--force`.

`sync xctrace` handles only that skill, not the rules.

### `install <skill>`

Installs a skill again, even if nothing changed.

**Changes:** this machine only. It asks before replacing your edits or another tool's copy.

For skills written here, `sync` and `install` use the last commit. To try uncommitted edits, use
`install mise --working-tree`.

## Save to git

### `commit`

Commits what `add`, `remove`, `upgrade` and `patch` staged.

**Changes:** makes local commits, after showing the messages and asking. If a skill written here was
upgraded, it also raises the plugin's version and reinstalls the skill.

**It includes your other edits to the same files**, such as `skills.json`. Look at `git diff HEAD` first.

For other work, use `git commit -m "…" -- <files>`. A plain `git commit` also takes the staged changes.

## Find, add and remove skills

### `find` and `browse`

`find swiftui` searches the skills.sh website. `browse <owner>/<repo>` looks inside a repo without
adding it. Both let you read a skill and add it from a menu, after asking.

Arrow keys move, `/` filters, Enter picks and Ctrl-C quits. Read a skill's scripts before you add it.

### `add`

```sh
mise run laiaskills add <owner>/<repo> --skill <name>
```

Adds the repo at its newest release and installs the skill. Without `--skill`, you choose from a list.

**Changes:** this machine, and staged files in the repo. It asks before it replaces a copy
you edited or another tool installed.

### `remove <skill>`

Uninstalls a skill and takes it out of `skills.json`.

**Changes:** this machine, and staged files in the repo. It asks first. **It also deletes the skill's
patches**, and its source if no other skill uses it. It stops first if that source has work you have
not pushed.

To keep the skill in the repo, [disable it](#settings-in-skillsjson) instead.

## Change someone else's skill

### `patch`

Edit the installed copy in `~/.agents/skills/`, then save the edits with a reason:

```sh
mise run laiaskills patch xctrace -m "remove unsafe script"
```

**Changes:** adds a staged file in `patches/` and reinstalls the skill. It does not ask.

Later installs apply the patch again. An upgrade deletes it if the new version already has the fix.
Never edit `third-party/`.

## Work on this repo

### `validate`

Checks the skills written here, the marketplace and the config files. It changes nothing, and exits with
status 1 for errors, not warnings. Run it before you commit; CI runs it too.

### `snapshot-xcode`

Saves the skills that come with the selected Xcode in our private copy, `third-party/kikeenrique__xcode-skills`.
Add `--release` for a final Xcode release, and set `DEVELOPER_DIR` to use another Xcode.

**Changes:** makes a local commit in that copy, and a tag with `--release`. It does not ask. Push the copy
before you commit its new version here.

## Check that agents use them

`verify-instructions` tests the rules and `verify-skills` tests the skills. **Both start real agent
sessions, which can cost money.** [Read how](verify.md) first.

## Move from another tool

`import` lists skills installed with `npx skills`, and changes nothing. To move them here:

1. `import --apply` adds them to the repo, staged, without asking.
2. Run `sync`, then `commit`.
3. `import --prune` removes them from the other tool's list, after asking and backing it up.

## Settings in `skills.json`

| Setting | What it does |
|---|---|
| `"disabled": true` | Keeps a skill in the repo but not installed |
| `"installAs": "<name>"` | [Gives a skill another name](local-names.md) |
| `"skipMirrors": ["claude"]` | For skills Claude Code already gets elsewhere |
| `"claudePlugins": […]` | Expected Claude Code plugins; `doctor` reports differences |

`claudePlugins` goes at the top level, the others on a skill. Run `sync` after changing those.
