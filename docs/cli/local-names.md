# Give a skill a different name

Agents choose a skill partly by its name. Rename one when its own name is vague, or too close to
another skill's.

## Rename it

Open `skills.json`, find the skill and add `installAs` with the name agents should see. This entry
makes `swiftui-pro` appear as `swiftui-code-review`:

```json
"swiftui-pro": { "source": "third-party/twostraws__SwiftUI-Agent-Skill", "path": "swiftui-pro", "installAs": "swiftui-code-review" },
```

Use up to 64 lowercase letters, digits and single hyphens. The name must not belong to any other
skill in `skills.json`, even a disabled one.

Then preview and run a full sync, with no skill names after `sync`:

```sh
mise run laiaskills sync --dry-run
mise run laiaskills sync
```

Expect the plan to list every skill, not only the renamed one. Skills mention each other, so all of
them are refreshed with the new name.

Check the result with `mise run laiaskills list swiftui-pro`. The first column shows both names:

```text
swiftui-pro → swiftui-code-review
```

Keep using the original name in commands, such as `mise run laiaskills show swiftui-pro`. Only
agents, and the folder in `~/.agents/skills`, use the new one.

To undo the rename, delete `installAs` and run a full sync again.

## If something goes wrong

- **The name is rejected.** The error says whether it is badly written or already taken. Pick another.
- **A skill shows `skip (edited in place)`.** Someone edited the installed copy. For another
  author's skill, keep the edits with
  [`patch`](commands.md#update-and-commit). To drop them, add `--force` to the sync.
- **Sync asks to replace a skill.** Something it did not install already uses that name. If you
  agree, the old copy goes to `~/.agents/.laiaskills/backups/`.
