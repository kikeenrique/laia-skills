# laia-skills

Skills that teach AI coding agents to do iOS development work: run an app in the
simulator and check its screens, test network code, look up Apple's documentation.

*Laia* sounds like "la IA", Spanish for "the AI". It is also a woman's name.

## Install

In Claude Code, add the marketplace, then install what you need:

```text
/plugin marketplace add kikeenrique/laia-skills
/plugin install replay@laia-skills
```

| Plugin | What it helps the agent do |
|---|---|
| [mise](first-party/mise/skills/mise/SKILL.md) | Set up and fix tools, tasks and environments managed with mise |
| [ios-simulator-ui-flow](first-party/ios-simulator-ui-flow/skills/ios-simulator-ui-flow/SKILL.md) | Build your app, use it in the simulator and check the result. Needs Xcode 27 on Apple silicon |
| [replay](first-party/replay/skills/replay/SKILL.md) | Record network responses and reuse them in Swift tests |
| [cupertino](first-party/cupertino/skills/cupertino/SKILL.md) | Search Apple's documentation offline |
| [visionos-agents](first-party/visionos-agents/skills/visionos-agents/SKILL.md) | Pick the right visionOS skill. The skills themselves come from [visionOSAgents](https://github.com/tomkrikorian/visionOSAgents) |

To update, run `/plugin marketplace update`.

## Maintaining the skills

This repo also manages every skill on the owner's machine, including other
people's, with a small command-line tool called `laiaskills`. You don't need it
to use the plugins. A full `sync` also installs the owner's personal agent rules.

```sh
mise run laiaskills check            # is anything out of date?
mise run laiaskills upgrade          # move to newer versions
mise run laiaskills sync --dry-run   # what would change on this machine?
mise run laiaskills sync             # apply it
```

- [Set up a new machine](docs/cli/first-sync.md): start here
- [All commands](docs/cli/commands.md)
- [Why it works this way](docs/plans/skills-repo-design.md)

## License

[MIT](LICENSE). Submodules keep their own licenses. The cupertino skill is adapted from the one in
[cupertino](https://codeberg.org/CupertinoHQ/cupertino), also MIT.
