# Activation

Use this reference when deciding how mise should load tools, PATH, and environment variables in shells, scripts, IDEs, or CI.

## Choose The Activation Mode

| Mode | Best For | Notes |
| --- | --- | --- |
| `mise activate <shell>` | Interactive terminals | Runs shell hooks so PATH and env update as directories/config change. |
| `mise activate <shell> --shims` | IDEs, login shells, simple non-interactive PATH setup | Adds shims to PATH; env vars and most hooks have limitations. |
| `mise exec -- <cmd>` / `mise x -- <cmd>` | Scripts, CI, one-off commands | Runs one command inside the mise context without relying on prompt hooks. |
| `mise env -s <shell>` | Integrating with another tool | Prints shell code to evaluate for a one-time activation. |
| `mise run <task>` | Project workflows | Runs tasks with mise tools and env loaded. |

## Interactive Shells

Put normal activation near the end of the interactive shell rc file:

```bash
eval "$(mise activate zsh)"
```

For bash and zsh, the docs recommend combining shims in profile/login files with PATH activation in interactive rc files when non-interactive contexts also need tool shims:

```bash
eval "$(mise activate zsh --shims)" # e.g. ~/.zprofile
eval "$(mise activate zsh)"         # e.g. ~/.zshrc
```

In PowerShell, put `(&mise activate pwsh) | Out-String | Invoke-Expression` in `$PROFILE.CurrentUserAllHosts`, which the console and VS Code both load (remove it from `$PROFILE` if an earlier setup added it there). Define any custom `prompt` function before that line, or it replaces mise's wrapper. PowerShell 5.1 and 7 have separate profile directories.

PATH activation removes the shim farms only when the effective toolset has no `lazy = true` declaration and `not_found_auto_install` is off. With either enabled, activation keeps the shim dirs *behind* real tool paths so lazy bootstrap commands stay reachable without dispatch overhead.

To keep shims out of full activation regardless, `mise settings set activate_shims false` and restart the shell. Command wrappers use their own `command-wrappers/bin` directory and stay active; explicit `mise activate --shims` still works.

To manage these snippets declaratively as part of machine setup, use `[bootstrap.mise_shell_activate]` — see [bootstrap.md](bootstrap.md).

`mise completion` supports nushell since 2026.10.20 (fish 4.9.3+ loads mise's completions itself). In an activated shell, `mise shell --unset --all` (2026.10.22) clears every `mise shell` override at once.

To register `packslip:` tools' completions, `mise activate zsh` runs `compinit -i` itself when `compdef` is not defined yet. With a plugin manager that defers `compinit` (zinit, …), set `packslip.compinit = false` (`MISE_PACKSLIP_COMPINIT`, 2026.11.14) so mise waits for a later prompt where `compdef` exists instead.

Tools from other backends complete too with `[completions]` (2026.12.9, needs `experimental = true`): each key is a command (not a tool), the value usually the command line that prints its completion script, with `{shell}` standing for `bash`, `zsh`, `fish`, or `powershell`:

```toml
[completions]
kubectl = "kubectl completion {shell}"
scw = { run = "scw autocomplete script shell={shell}", shells = ["bash", "zsh", "fish"] }
apm = { run = "apm", env = { _APM_COMPLETE = "{shell}_source" }, shells = ["bash", "zsh", "fish"] }   # env: 2026.12.10, for Click-style CLIs
old-tool = false   # turn a command's completions off, declared or shipped by a packslip release
```

With mise activated, the command completes while an active tool provides it, with the version active in the current directory; without activation, `mise completion zsh --tool kubectl --install` writes a completion file. An entry does nothing until a tool provides the command, so declare commands once in global config; files combine per command and the nearest wins. Tools installed by registry shorthand (`kubectl`, `uv`) whose registry entry has `completions` need no entry; a tool named by backend (`aqua:kubernetes/kubernetes/kubectl`) does. Order per command and shell: `[completions]`, then what a packslip release ships, then the registry. `run` must start with an executable of the tool itself; mise runs it without a shell, only when the shell completes the command, and caches the script per tool version. Safe mode ignores project `[completions]`.

A tool that ships its completion scripts in its archive takes `file`, or `files` when the names differ by shell (2026.12.20), instead of `run`; mise then reads the script without running the tool:

```toml
[completions]
hyperfine = { file = "autocomplete/hyperfine.{shell}", shells = ["bash", "fish"] }

[completions.mytool.files]   # only the listed shells
fish = "complete/mytool.fish"
zsh = "complete/_mytool"
```

Paths are relative to the directory of the real executable (symlinks followed) and must stay inside the tool's installation. When the active version lacks the file, the shell keeps its previous completion. Older mise rejects the **whole config** that holds a `file`/`files` entry, even with `experimental` off, so upgrade everyone before committing one to a shared `mise.toml`, or keep it in your global config.

## Shims

Shims are small executables under the mise shims directory, commonly `~/.local/share/mise/shims`. They route commands through mise so the correct tool version is selected.

Use shims when:

- An IDE or GUI app needs a stable PATH.
- A non-interactive shell will not display prompts.
- You only need tool binaries, not full shell-hook behavior.

Limitations:

- Env vars from `[env]` are loaded when a shim is called, not into the shell by itself.
- `cd`, `enter`, `leave`, and `watch_files` hooks require `mise activate`; `preinstall` and `postinstall` do not.
- `which node` may show the shim; use `mise which node` to find the real executable.
- A shim whose tool no config selects fails with a one-line `No version is set for shim` error naming the `mise use -g <tool>@<version>` and `mise x <tool>@<version> -- …` fixes (`--verbose` lists installed versions). `shims.fallback_to_installed = true` (2026.11.7, off by default, Unix shims only) runs the latest installed version instead; it never overrides a version a config does select, so a missing pinned version still fails.
- An unresolvable shim silently falls back to the next same-named executable on PATH. Set `not_found_system_fallback = false` (alongside `not_found_auto_install = false`) when it should fail loudly instead.
- To keep an OS-provided command (e.g. distro `python`) off the shim dir, set `[settings.shims] exclude = ["python", "python3"]` and run `mise reshim`. Version-qualified shims (`python3.12`) still work, and non-shim `mise activate` still exposes the whole `bin` dir.

Run `mise reshim` only when the shim directory is missing expected executables. mise normally updates shims during installs, updates, and removals.

## Non-Interactive Shells

`mise activate` works by running `mise hook-env` around shell prompts. In scripts, prompts are not displayed, so prefer:

```bash
mise exec -- npm test
mise x -- ./script.sh
mise run test
```

If a script genuinely needs to mutate its current shell environment, explicitly evaluate `mise env` or `mise hook-env`, but prefer `mise exec`/`mise run` for simpler behavior.

## Debugging Activation

```bash
mise doctor
mise config
mise env --json-extended
mise which node
mise hook-env
```

If activation appears stale after editing config, trigger a new prompt, change directories, or run a fresh `mise exec -- <command>`.
