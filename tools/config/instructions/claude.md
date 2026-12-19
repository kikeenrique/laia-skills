## Avoiding permission prompts

A Bash command prompts unless it matches an `allow` rule in `~/.claude/settings.json`. Matching is **prefix-based** (`Bash(cmd:*)` = `cmd` with any args), `deny` beats `allow`, and a `PreToolUse` hook rewrites some commands to `rtk <cmd>` (both forms are allowlisted where needed). To stay prompt-free:

- **Prefer the dedicated tools when the session has them — they NEVER prompt and replace most Bash:** `Read` (not `cat`/`head`/`tail`), `Grep` (not `grep -r`/`grep -l`), `Glob` (not `find`), `Edit`/`Write` (not `sed -i`, not `echo >`/`>>`). Reach for these first.
- **Allowlisted read-only Bash — safe to pipe freely, no prompt:** `cat grep wc cut tr column comm sort head tail ls` and read-only `sed`. Plus project tooling: `mise tuist git gh swift xcodebuild xcsift swiftlint axe cupertino`.
- **Blocked-by-omission → will prompt; use the replacement instead of triggering one:**
  - `find` → **Glob tool** (filename patterns) or **Grep tool** (content) when the session has them;
    otherwise `ls` and `grep -rl` (both allowlisted).
  - `xargs` → inline the command, or a `for f in …; do … "$f"; done` over an allowlisted tool.
  - `awk` → `grep -nE '.{N,}'` (e.g. lines >130 cols: `grep -nE '.{131,}'`), or `cut`/`sort`/`wc`.
- **Denied (never runs — don't try):** `cd` (use absolute paths), `sort -o`/`--output`, `sed -i`/`--in-place` (change files with the Edit/Write tools). `rm -rf`, `git push --force`, `git reset --hard`, `dd` are prompt-gated.
- **Do NOT add `find`, `xargs`, `awk`, or `sed -i` back to `allow`** — they can exec arbitrary commands or write files, and prefix rules can't safely constrain the dangerous forms (the flags sit mid-command). Add only genuinely read-only commands (stdout-only, no `-o`/`-i`/`-exec`/`system()`).
- **Compound commands** (`a | b`, `a && b`) are checked per sub-command — every piece must be allowlisted, so a single un-allowed stage (e.g. an `awk` at the end of a pipe) prompts the whole line.
- A **denied** call is a decision, not a glitch: adjust the approach, don't retry the same command.

## RTK — token-optimized CLI proxy

A `PreToolUse` hook transparently rewrites most shell commands to `rtk <cmd>` (e.g. `git status` →
`rtk git status`), which filters the output for 60–90% fewer tokens. Nothing to do on your side — write
the plain command.

Call `rtk` directly only for these:

```bash
rtk proxy <cmd>   # run a command RAW, unfiltered — use when the filtering would corrupt what you need
                  # (e.g. a `git diff` you intend to pipe into `git apply`)
rtk gain          # token-savings analytics (--history for per-command usage)
rtk discover      # find missed optimization opportunities in past sessions
```

If `rtk gain` reports "command not found", a different tool named `rtk` (Rust Type Kit) is shadowing it —
say so rather than working around it.
