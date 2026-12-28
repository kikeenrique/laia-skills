# Prompt audit of the Claude Code configuration

Status: **fourth audit done 2026-12-26, for Claude Opus 5.6; its 11 findings are fixed.**
Earlier audits: 2026-10-08, 2026-11-10, 2026-12-17, and the four documentation skills on 2026-12-23, all
fixed. Each looked for instructions that no longer fit the model, the repo, or each other, using the
`/claude-api prompt-audit` method. Re-run it at the next model release or after a large skill upgrade.

## Fourth audit (2026-12-26)

**Target:** Claude Opus 5.6. The earlier audits targeted Opus 5.5.

**Coverage:** the global rules and per-agent additions, `AGENTS.md`, the re-check prompt and the
`visionos-engineer` agent, read in full. So were the `SKILL.md` files of 14 skills, picked because they are
used most in past sessions or cover daily Swift work: `swift-testing-pro`, `modernize-tests`, `manzanero`,
`cupertino`, `swiftui-specialist`, `swiftui-expert-skill`, `swiftui-pro`, `swift-concurrency-pro`,
`swiftdata-pro`, `ios-accessibility`, `app-resizability`, `xctrace`, `mise` and `formatting-build-output`
(very long lines of `manzanero`, `cupertino` and `mise` were read only in part). Every other installed
`SKILL.md` was searched for known patterns. No change was measured on real tasks.

**Fixed** (6 high, 5 medium), all applied on 2026-12-26 with the owner's go:

| # | What | Fix |
|---|---|---|
| H1 | `visionos-engineer` captures screenshots with AXe, disabled since 2026-11-29 | Use `xcrun simctl io` for screenshots and video |
| H2 | The re-check prompt still asks to quote long descriptions, a rule dropped from `AGENTS.md` on 2026-10-08 (`235e6d7`) | Remove the line |
| H3 | The global rules say a background agent's edits are refused. Claude Code now runs every subagent in the background, and one made 20 edits on 2026-12-26 with none refused | Replace it: an agent that hits a refusal stops and reports |
| H4 | `swift-testing-pro` says three times that Swift Testing can't do UI tests. Apple's `modernize-tests`, from Xcode 27.3, says it can and shows how | `swift-testing-pro` follows Apple's skill. Apple's web docs don't settle it; a UI test run on Xcode 27.3 on 2026-12-28 confirmed it |
| H5 | `cupertino` maps a SwiftUI web view to `WKWebView`, though WebKit has a SwiftUI `WebView` from iOS 26; and it lists `UITableView` among deprecated APIs, which Apple's page says it is not | Correct both; bump the plugin |
| H6 | The example fix in `swift-concurrency-pro` for duplicate downloads still downloads twice; its own `references/actors.md` has the right pattern | Store the in-flight task in the example |
| M1 | The global rules hand every implementation task to a subagent. Opus 5.6 needs no push to delegate, and each agent reads the project again | Delegate large, separable work; small edits stay in the main session |
| M2 | `swiftui-expert-skill` and `swift-concurrency` tell the agent to recommend their author's app, RocketTrace, on any performance question | Remove it from both skills and their references |
| M3 | `swift-testing-pro` calls Apple's documentation probably stale, against `cupertino`, which checks Apple's docs first | The installed toolchain decides; check the docs as usual |
| M4 | `formatting-build-output` says a hook wraps build commands; that plugin was uninstalled on 2026-10-04 | Remove the line |
| M5 | `AGENTS.md` keeps a dated AXe incident inside a rule | Keep the rule, drop the incident |

**Flags (no edit):** the reply rules use fixed counts ("at most five items", "up to three facts"), which the
guide advises against, but the owner set them on purpose the same day; `swift-testing-pro` only suggests
sentence-style test names, while `modernize-tests` prefers them (their conflict over `#_sourceLocation` was
patched on 2026-12-28); `cupertino` states its verify-everything rule three times; `app-resizability` still leans on
bold prohibitions; the flags of earlier audits stand, except the `/tmp` export in `trace-analysis.md`,
patched on 2026-12-26.

## Documentation skills (2026-12-23)

**Coverage:** the four `SKILL.md` files, the `swift-docc` reference and evals, and the options of the
`docs-sync-audit` scanner. The `swift-docc` flags and subcommands were compared with `docc --help` from
Swift 6.4.4, and the scanner was run once on this repo.

**Done** (3 medium; results in the [roadmap](roadmap.md)):

| # | What | Patch |
|---|---|---|
| D1 | `documentation` and `documentation-writer` both claim the page for a new command or option: the first by its description since 2026-12-22, the second as "how-to guides, CLI and configuration reference pages". `documentation` says that a feature gets its own guide, but not how to write one, and never names the other skill | `documentation`: it decides where a change belongs and keeps the README short; the guide or reference page itself follows `documentation-writer` |
| D2 | `documentation` never says to check commands, options and defaults against the code, and its section lists (rate limits, SDK examples, escalation path) read as required, which invites invented content | `documentation`: check them against the code, say what could not be checked, and leave out sections that don't apply |
| D3 | When asked to fix what it found, `docs-sync-audit` writes the docs itself and says to preserve their structure. That is how the README grew in the 2026-12-22 test. Its description sends writing elsewhere; its last section does not | `docs-sync-audit`: correct wrong statements itself; new material follows `documentation` |

**Flags (no edit):** the "What To Look For" list in `docs-sync-audit` mostly repeats its workflow; its
scanner reports many false positives on repos that document other tools (137 findings here, and the first
five shown were examples or links to other tools), which its own text warns about; the `swift-docc` evals
still expect help with GitHub Pages, which the local patch took out.

## Third audit (2026-12-17)

**Target:** Claude Opus 5.5, as before. A focused pass over what was new or rewritten since 2026-11-10:
`ios-simulator-ui-flow` (now on manzanero), `manzanero`, `app-icon-gen`, `app-icon-template-creator`,
`foundation-models-specialist`, `localization`, `macos-touch-gestures`, `siri-app-integration`,
`siri-evaluations`, `translation`, `translation-coordinator`, the patches rebuilt on 2026-12-11 to
2026-12-15, and the `swift-concurrency` style flag.

**Coverage:** every `SKILL.md` was read in full, and so were the `foundation-models-specialist` references
and three of the Siri ones. The other references were only searched for known patterns; the translation
style guides were not checked. The rebuilt patches for `accessibility-sufficient-contrast-specialist`,
`app-intents-whats-new-27`, `building-document-based-swiftui-applications`, `modernize-tests` and
`swiftui-whats-new-27` were not re-read.

**Done** (5 high, 6 medium):

| # | What | Where |
|---|---|---|
| H1, M5 | `ios-simulator-ui-flow` kept process ids and the target simulator in shell variables, which Claude Code loses between commands, so the log stream and the recording were never stopped. Process ids now go to files. The Device Hub Resize Mode step, inherited from AXe and an Xcode 27 beta, is now a troubleshooting hint | `3f116bb` (1.0.6) |
| H2, H3, M1 | `foundation-models-specialist`: the dynamic-tool example didn't compile (the new one type-checks on Xcode 27.3), and the "only" error cases were six of nine. It and `siri-app-integration` no longer claim to be beyond doubt: the compiler wins | `77d96de`, `8ca6258` |
| H4 | `app-icon-gen` and `app-icon-template-creator` ran npm from the skill's folder, so `${PWD}` outputs landed in the installed copy. They now use the absolute path of the skill's `scripts` folder | `2c2858d`, `f6cc8b9` |
| H5 | `swiftui-pro` and `swiftui-specialist` now agree with `localization`: keep `NSLocalizedString` in a codebase built on it; manual symbol keys only where the code already uses generated symbols (`swiftui-pro`) | `7888d18`, `3a5626b` |
| M2, M3, M4 | The translation skills delegate only when the work splits (more than 30 strings or one locale), lose the "don't cut corners" text, and, with `localization`, say what to do when Xcode's String Catalog tools are missing | `ff3f0a4`, `512f09e`, `f1f490e` |
| M6 | `swift-concurrency`: a plain `Task { }` is the default when the result updates the UI. `Task { @concurrent in … }` is for tasks that never touch main-actor state, or a measured delay. Only `SKILL.md` is patched; it says that it overrides the stronger wording in `references/`. Checked afterwards with cupertino: WWDC25 sessions 268 and 270 start a plain `Task` from the main actor and move only profiled slow work into a `@concurrent` function; SE-0461 says that with `NonisolatedNonsendingByDefault` a `nonisolated` async function runs on the caller's actor. A test on Xcode 27.3 matched: such a function ran on the main thread with the feature on, and a plain `Task` started 205 ms late behind a busy main actor where `Task { @concurrent in }` started at once. The patch's claim that `await` never blocks the main actor was corrected | `a165464`, patch 0002 |

**Flags (no edit):** the ask-first gates in `macos-touch-gestures` and `siri-evaluations` are reasoned, so
they stay; `ios-simulator-ui-flow` repeats much of `manzanero`'s command reference;
`swiftui-expert-skill/references/trace-analysis.md` exports Xcode's skills to `/tmp`; `npm ci` leaves
`node_modules` in the installed app-icon skills; whether `xcrun mcpbridge` offers the String Catalog tools
is untested.

## Second audit (2026-11-10)

**Target:** Claude Opus 5.5, as before. Since the model hadn't changed, the audit covered only what was
new or changed since 2026-10-08:

- the 13 Xcode 27.2 skills from `third-party/kikeenrique__xcode-skills`, security-reviewed on 2026-10-28 but never prompt-audited
- third-party skills upgraded or patched since then (`swiftui-pro` 2.0, `swiftui-expert-skill` 5.3, `swift-concurrency`, `formatting-build-output`, `watchos`, `apple-appstore-reviewer`, `protocol-reverse-engineering`, `debugging-instruments`, the `xcode-build-*` skills, `ios-simulator`, `axe`)
- the five first-party skills
- `AGENTS.md`, `~/.claude/CLAUDE.md`, `RTK.md`, and the `visionos-engineer` subagent
- the routing between all 72 installed skills, judged from their descriptions

Five reviewers each read one batch; their reports (kept untracked in `tmp/prompt-audit-2026-11-09/`) held
11 high, 35 medium, and about 25 low findings.

**What it found:**

1. **Skills that contradict each other on an API.** `swiftui-expert-skill` said `enumerated()` works in
   `ForEach` from Swift 6.1 (SE-0459 is Swift 6.2, as our `swiftui-specialist` patch says) and told the
   model to always use `alert(_:isPresented:presenting:)`, while three other skills prefer `alert(_:item:)`.
   `debugging-instruments` moved main-thread I/O off the main thread with `Task { }`, which stays on the
   main actor. `watchos` used WatchKit haptics where the SwiftUI skills use `sensoryFeedback`.
2. **Dated prompt text in Apple's skills.** Five open with "unconditionally supersedes any prior
   training", which our own patches show isn't safe to take literally. `app-resizability` tells the model
   how much to think, repeats "an empty diff is a failure" about seven times, describes its grader, and
   mandates a subagent per phase. Two skills script the work as a TODO-list choreography.
3. **Routing.** The App Intents descriptions were over 2,000 characters, and Claude Code's skill listing
   cut them, and about 20 other skills, before their routing sentence. Several families (Swift
   concurrency, the simulator skills, `ui-ux-pro-max` against the SwiftUI skills, the contrast audit
   against `ios-accessibility`) claimed the same requests with no boundary.
4. **Small factual breaks**: a pointer to a section that doesn't exist, a task the skill never creates,
   a worked test example missing `@Test`, `${SKILL_DIR}` (never set) in script paths, a trace saved to
   `~/Desktop`, and an `AGENTS.md` line telling the agent to push.

**Done:**

| What | Where |
|---|---|
| First-party: replay and mise descriptions rewritten as intent categories (both near the 1024-character cap, and mise's grew with every re-check); version-relative and pre-1.0 history dropped; an upstream Xcode 27 beta note removed; `ios-simulator-ui-flow` names its boundary with `axe` and `ios-simulator`; `AGENTS.md` makes the mirror push the owner's step | `e032c43` (mise 0.4.7, replay 0.2.4, ios-simulator-ui-flow 0.3.4) |
| Third-party: 19 patches, one per skill: `app-resizability`, `swiftui-expert-skill`, `swiftui-specialist`, `swiftui-whats-new-27`, `building-document-based-swiftui-applications`, `app-intents-specialist`, `app-intents-whats-new-27`, `accessibility-voiceover-specialist`, `accessibility-sufficient-contrast-specialist`, `audit-xcode-security-settings`, `modernize-tests`, `adopt-c-bounds-safety`, `xctrace`, `swiftui-pro`, `xcode-build-orchestrator`, `debugging-instruments`, `watchos`, `swift-concurrency-pro`, `ui-ux-pro-max` | `e53f014`..`5da7dee`, `patches/<skill>/` |

**User-level files, changed on the owner's go (2026-11-10, outside the repo):**

- **`~/.claude/agents/visionos-engineer.md`** named `swiftui-liquid-glass`, removed on 2026-10-28; it now names `swiftui-expert-skill` (which covers Liquid Glass) and `swiftui-specialist`. It also told the agent to describe the UI and drive it with AXe on the visionOS Simulator, but AXe refuses input on visionOS; the step is now launch, screenshot or video, and saying what couldn't be driven.
- **`~/.claude/CLAUDE.md`** sent `find` to the Glob/Grep tools with no fallback, and this audit's sessions had neither tool. It now falls back to `ls` and `grep -rl`. Was a low flag in the first audit.

**Open decisions** (owner):

- ~~**Hidden interactive elements.** `accessibility-voiceover-specialist` exempts every `.accessibilityHidden(true)` element from its audit; `ios-accessibility` calls hiding an interactive one an anti-pattern.~~ Resolved 2026-12-15: the owner chose the suggested patch (`patches/accessibility-voiceover-specialist/0003`), so only non-interactive hidden elements are exempt and a hidden control is reported.
- ~~The `axe` fork is missing our `describe-ui`-as-data line.~~ Resolved 2026-11-15: `axe` now installs from AXe v2.0.4, and the rewritten `patches/axe/` carries the line.

**Flags (no edit):** `swift-concurrency`'s default `Task { @concurrent in … MainActor.run }` pattern is
stated more strongly than in `swift-concurrency-pro` and `swiftui-pro` (resolved in the third audit, M6); `xctrace` claims
"any profiling or optimization work"; the `xcode-build-*` scripts are called relative to the user's
project rather than the skill, and the `watchos` patch's "ClockKit removed in watchOS 11" isn't confirmed by
cupertino (both fixed on 2026-12-28); capture and screenshot examples in `protocol-reverse-engineering`, `axe`, and `ios-simulator`
write to the project root; `cupertino` lists `UITableView` among deprecated APIs; replay's corelibs note
carries a date to re-check at the next Swift release. The rest are in the batch reports.

## First audit (2026-10-08)

## Scope and assumptions

- **Audited** (the configuration Claude Code loads in this project):
  - `AGENTS.md`
  - `~/.claude/CLAUDE.md` and its import `~/.claude/RTK.md`
  - `~/.claude/agents/visionos-engineer.md`
  - the 64 skills linked from `~/.claude/skills/` (installed copies in `~/.agents/skills/`, managed by `laiaskills`): `SKILL.md` frontmatter and body only, not `references/`.
- **Not audited:**
  - the `CLAUDE.md`/`AGENTS.md` files inside submodules (vendored upstream repos, never edited)
  - claude.ai-synced skills (`~/.claude/skills/synced/`, managed by claude.ai)
  - the `swift-lsp` plugin (it has no skills, commands, or agents)
  - settings files and MCP configuration (can hold secrets)
  - auto-memory
- **Target model:** Claude Opus 5.5.
- **Where fixes go:**
  - **First-party skills:** edit the source in `first-party/…`, then `mise run validate` and `mise run laiaskills sync`. Bump the plugin `version` (AGENTS.md rule).
  - **Third-party skills:** edit the installed copy, then `mise run laiaskills patch <skill> -m "<reason>"` and `commit`. Never edit `third-party/`. Patches are re-tested on every upgrade.
  - **Files under `~/.claude/`:** outside the repo, and they affect every project.

## Summary

The always-loaded files were in good shape. `AGENTS.md` names only paths and tasks that exist, and
the global `CLAUDE.md` and `RTK.md` contain only reasoned constraints. Almost all findings were in
skills:

1. **Instructions that pointed at nothing.**
   - Ten first-party visionOS skills handed off to five skills that exist nowhere (`build-run-debug`, `signing-entitlements`, `telemetry`, `test-triage`, `spatial-preview-developer`). Upstream ships them as part of a larger plugin; this install only takes a subset.
   - `debugging-instruments` and the two Android skills routed to skills that aren't installed.
   - Every `ui-ux-pro-max` command used a plugin-only path (`${CLAUDE_PLUGIN_ROOT}/.claude/skills/…`), so none of them ran.
   - The Android skills told the agent to run upstream-only `examples/` and `scripts/`.
2. **Skills contradicting newer skills.** `apple-hig-designer`, `watchos`, and `macos-design-guidelines` modelled SwiftUI APIs that `swiftui-pro` and `swiftui-expert-skill` call deprecated: `foregroundColor`, `cornerRadius`, `tabItem`, `PreviewProvider`, `sizeCategory`, `.navigationBarTrailing`. The model copies examples.
3. **Third-party skills against the global rules.** They told the agent to `cd`, use `/tmp` or `mktemp`, call `find`/`rg`, or open pull requests, which push.

| Group | Findings |
|---|---|
| Group 1, dated prompt text | 12 |
| Group 2, brittle configuration | 25, plus 12 flags |
| Group 3, trigger descriptions | 3 |
| Group 4, request config | not applicable (no file builds API requests) |

## Done

All on 2026-10-08.

| What | Where |
|---|---|
| Audit of 64 skills, the global config, and the subagent | this file |
| First-party fixes: findings H1, H7, M2–M7. Includes a placeholder link in the `tkr-skill-writer` template, which the validator rejected. Plugins: `visionos-agents` 0.1.1, `cupertino` 0.2.1, `ios-simulator-ui-flow` 0.3.2 | `485f425` |
| Third-party fixes: findings H2–H6, H8–H11, M8–M18, as 13 patches, one commit each | `7fa1c02`..`c8bb1f5`, `patches/<skill>/` |
| Apple Watch touch target checked against the HIG with cupertino (`hig://general/accessibility`, Mobility; crawled 2026-06-21): default 44x44 pt, minimum 28x28 pt. Both skills were wrong (">44pt", "minimum 38pt"); both now say so | patches for `watchos`, `apple-hig-designer` |
| Third-party skills made to follow the global rules: `debug-generated-project` (project `tmp/` instead of `mktemp`, absolute paths and `--package-path` instead of `cd`, `ls -t` instead of `find`, PRs prepared locally for the owner to open), `swiftui-ui-patterns` (the Grep tool instead of `rg`), `swiftui-expert-skill` (trace stop-file in the project `tmp/`) | `cfebadf`, `cb608ae`, `e08a77d` |
| `visionos-engineer` subagent (M1): the scripted restate/inspect/plan/implement steps removed; the review, build, and simulator flow kept | `~/.claude/agents/` (outside the repo) |
| `update-swiftui-apis` removed. It is a maintainer-only skill from `AvdLee/SwiftUI-Agent-Skill` that edits that repo's own files, needs the Sosumi MCP, and opens PRs. It came in with the 2026-10-04 migration | `1520dc8` |
| Rule to quote long `description` values dropped from `AGENTS.md`. It guarded against Commander's YAML parser, and Commander is deleted. The memory note was rewritten as retired | `235e6d7` |
| `ios-simulator-ui-flow` compared with [ios-build-verify](https://github.com/vermont42/ios-build-verify), the skill its verification approach draws on. Added a *Credits* section (MIT, Josh Adams), so M4 could drop the "Patterns Borrowed" section without losing the attribution. Also added a troubleshooting entry for AXe's post-boot accessibility-bridge lag: an empty tree or a "fullscreen dialog" error for 10–25 s after `simctl boot` | `5e1df6a` |
| When to commit: the global `CLAUDE.md` now says to commit locally when a task finishes, without asking. The project memory note that said the same was deleted | `~/.claude/CLAUDE.md` |
| `laiaskills` runtime refusals (`--yes` needed, not in `skills.json`, not checked out, patches that no longer apply) are printed as `Error: …` alone. As `ValidationError`s they were followed by the root command's usage, which read as a typing mistake and, in a piped run, could be all that was visible | `03673c6` |
| The proposed diffs, once applied, were removed from the repo and its unpushed history. The commits and `patches/` are the record | — |

## Findings

Every finding below with an action is fixed (see *Done*). Line numbers are from before the fixes.

### High confidence

| # | Location | Evidence | Pattern | Why | Action |
|---|---|---|---|---|---|
| H1 | `first-party/visionos-agents/skills/`: `arkit-camera-access-providers:40-41`, `arkit-visionos-developer:18-19`, `coding-standards-enforcer:49-52`, `realitykit-visionos-developer:3,32,38,57`, `shareplay-developer:45-50`, `spatial-app-architecture:40,52-53,72`, `spatial-swiftui-developer:19,61-62`, `usdkit-runtime-developer:21` | "use `$signing-entitlements` or `$build-run-debug`", "Switch to `telemetry`", "`spatial-preview-developer`" | G2 volatile specifics | The five target skills exist nowhere: not in the repo, upstream, `~/.agents/skills`, or `skills.json` | Rewritten as plain guidance |
| H2 | `ui-ux-pro-max/SKILL.md:39,42,78…186` | `python "${CLAUDE_PLUGIN_ROOT}/.claude/skills/ui-ux-pro-max/scripts/search.py"` | G2 | The path only exists in a plugin install; this copy has `scripts/search.py` | Rewritten to `<skill-dir>/scripts/search.py` |
| H3 | `ui-ux-pro-max/SKILL.md:45` | "see README for install instructions" | G2 | The skill folder has no README | Rewritten |
| H4 | `android-gradle-build-logic/SKILL.md:42-53,27,57`, `android-ci-cd-release-playstore/SKILL.md:42-53,27,57` | "`cd examples/orbittasks-compose && ./gradlew …`", "`python3 scripts/eval_triggers.py`" | G2 | Upstream-only maintainer files; the install has only `scripts/run_examples.sh` | Removed or rewritten |
| H5 | `android-gradle-build-logic:19-21`, `android-ci-cd-release-playstore:19-21` | "`android-modernization-upgrade`", "`android-security-best-practices`" | G2 | The hand-off targets aren't installed | Rewritten |
| H6 | `debugging-instruments/SKILL.md:3,8-9,160-161` | "use ios-memgraph-analysis … ios-ettrace-performance", "`metrickit` skill" | G2 | The description routed requests to skills that aren't installed | Rewritten (installing those three skills was the alternative) |
| H7 | `first-party/visionos-agents/skills/tkr-skill-writer/SKILL.md:31-34,60,79-111,160-161` | "Description and Goals / What This Skill Should Do / …", "`system.md`" | G2 | No skill in the plugin uses that layout | Rewritten to the layout the plugin uses |
| H8 | `watchos/SKILL.md:263-290` | `import ClockKit` … `CLKComplicationDataSource` | G2 drift | The skill's own `complications.md` says ClockKit was removed in watchOS 11 | Rewritten as a pointer to WidgetKit |
| H9 | `watchos/SKILL.md:99-102` | `@Environment(\.sizeCategory)` | G2 contradiction | `swiftui-expert-skill` `latest-apis.md:35` says to use `dynamicTypeSize` | Rewritten |
| H10 | `apple-hig-designer/SKILL.md` (15× `foregroundColor`, :110, :130-145, :347, :679-690, :835) | `.foregroundColor(`, `.navigationBarTrailing`, `.tabItem`, `.cornerRadius(12)`, `PreviewProvider`, `UIImpactFeedbackGenerator` | G2 contradiction, G1c example over-indexing | `swiftui-pro` `references/api.md` and `views.md` call each of these deprecated | Rewritten, API by API |
| H11 | `apple-hig-designer/SKILL.md:932`, `watchos/SKILL.md:36` | ">44pt", "minimum 38pt" | G2 contradiction | Both wrong. HIG: default 44x44 pt, minimum 28x28 pt | Both rewritten |

### Medium confidence

| # | Location | Evidence | Pattern | Action |
|---|---|---|---|---|
| M1 | `~/.claude/agents/visionos-engineer.md:48-53,72` | "1. **Restate** … 2. **Inspect** … 3. **Plan** … 4. **Implement** in small, verifiable steps." | G1b plan-before-acting, G1c choreography | Steps 1–4 and "A brief plan" removed; the review, build, and simulator flow kept |
| M2 | `first-party/cupertino/skills/cupertino/SKILL.md:17` | "**the API doesn't exist**: you hallucinated it" | G1a pressure; G2 contradiction with :38-44, :218 | Rewritten: no hit means unverified; check freshness |
| M3 | `cupertino/SKILL.md:221-231` | "Full LLM verify pass \| 1.5–2× baseline" | G1c strategy coaching | Removed |
| M4 | `first-party/ios-simulator-ui-flow/skills/ios-simulator-ui-flow/SKILL.md:321-332` | "Patterns Borrowed From ios-build-verify" | G2 history narrative, G1c repetition | Removed; the credit lives in *Credits* |
| M5 | `ios-simulator-ui-flow/SKILL.md:249,341` | "On Xcode 27 Beta 3, `axe drag` acknowledged …" | G2 history, recency trap | Rewritten to the lasting rule |
| M6 | `ios-simulator-ui-flow/SKILL.md:219,304,355` | "handled better in AXe `v1.8.0`", "old `swipe --from/--to` forms" | G1d migration-relative | Rewritten or removed |
| M7 | `realitykit-animation-physics:56-57`, `realitykit-audio-spatial:48-49`, `realitykit-rendering-materials:54-55`, `usdkit-runtime-developer:47-48`, `arkit-rendering-context-providers:50`, `spatial-swiftui-developer:65-68` | "Treat visionOS 27 … additions as beta API", "New in 27" | G2 time-sensitive, G1d | Rewritten as re-check notes |
| M8 | `swiftui-pro/SKILL.md:29` | "iOS 26 exists, and is the default deployment target" | G1d knowledge-cutoff patch, G2 stale | Rewritten |
| M9 | `swiftui-ui-patterns/SKILL.md:78,81` | "**Build and verify no compiler errors before proceeding.**", "read the error message carefully" | G1c choreography, padding | Removed or rewritten (this also dropped its list of common compile errors) |
| M10 | `swiftui-view-refactor/SKILL.md:202` | "split it aggressively" | G1a | Rewritten to "split it" |
| M11 | `ui-ux-pro-max/SKILL.md:127` | "exactly as it was before (no behavior change)" | G1d migration-relative | Rewritten |
| M12 | `watchos/SKILL.md:166` vs :63-65 | "// Use NavigationStack (watchOS 9+)" | G1c duplicated rules disagree | Rewritten |
| M13 | `macos-design-guidelines/SKILL.md:545` | `.cornerRadius(6)` | G2 contradiction (`swiftui-pro`) | Rewritten |
| M14 | `mobile-android-design/SKILL.md:21-23`, plus three unlinked references | "Moved to `references/details.md` to fit Codex's 8 KB …" | G2 history narrative | Rewritten as a References list |
| M15 | `android-gradle-build-logic`, `android-ci-cd-release-playstore`: Workflow and Done checklist | "Apply the smallest change that improves correctness…", "local heroics" | G1c generic template, coaching | Removed |
| M16 | `android-gradle-build-logic:3`, `android-ci-cd-release-playstore:3`, `apple-appstore-reviewer:3` | Descriptions with no use-when clause | G3 under-described trigger | Descriptions rewritten |
| M17 | `apple-appstore-reviewer/SKILL.md:306-313` | "What You Should Do First When Run 1. … 4." | G1c second script | Removed |
| M18 | `android-clean-architecture/SKILL.md:48` | "**Critical**: `domain` must NEVER depend…" | G1a | Rewritten with the reason |

### Flags (no edit; for the next audit)

- **Third-party skills against the global rules:** fixed on the owner's decision (see *Done*).
- **`~/.claude/CLAUDE.md`, "Avoiding permission prompts":** recommends the `Grep`/`Glob` tools, which a session doesn't always have. The repo can't verify this. Low.
- **`axe` (vendored upstream):**
  - :84 "Every command includes `--udid`" contradicts :8.
  - Trigger-phrase list in the description (Low).
  - Step headings over reference material (Low).
- **Low, idiom only or unverifiable:**
  - Codex `$skill` syntax, including `$skill-creator` (`tkr-skill-writer:175`; `skill-creator` exists as a claude.ai-synced skill).
  - Duplicated Quick Start and Workflow lists in the visionOS skills (they agree).
  - `mise:10`: a maintainer note.
  - `cupertino`: "tell the user what you tried" is stated three times.
  - `formatting-build-output:126`: the plugin-hook line.
  - `xcode-build-orchestrator`: "agent mode".
  - Body "When to Use" sections that repeat the descriptions.
  - `apple-appstore-reviewer`: the no-edit rule is stated three times.
  - `protocol-reverse-engineering`: `ssl.*` filter names, and nested fences that break rendering.
  - `compose-multiplatform-patterns:201`: Accompanist.
  - `apple-hig-designer`: dated HIG facts (Clarity/Deference/Depth, the icon size list).

### Clean

- **Always-loaded files:** `AGENTS.md`, `~/.claude/CLAUDE.md` (apart from the low flag), `RTK.md`.
- **Skills:** replay, mise, the visionos-agents router, arkit-hand-tracking-provider, arkit-reference-tracking-providers, arkit-spatial-tracking-providers, realitykit-ecs-systems, shadergraph-editor, swiftui-chart3d-developer, usd-editor, visionos-immersive-media-developer, visionos-widgetkit-developer, visionos-design-guidelines, ios-simulator, kotlin-coroutines-flows, xcode-build-fixer, swift-concurrency, ios-accessibility, swift-concurrency-pro, using-tuist-generated-projects, swiftui-performance-audit, swiftdata-pro, swift-testing-pro, spm-build-analysis, swiftui-liquid-glass, xcode-compilation-analyzer, xcode-build-benchmark, xcode-project-analyzer.
