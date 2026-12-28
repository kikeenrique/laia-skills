# Skills repo and `laiaskills` — roadmap

What is pending, then the history. Section and decision numbers refer to the
[detailed design](skills-repo-design.md).

## Pending

In priority order.

| # | Task | Who | Notes |
|---|---|---|---|
| 1 | Upstream follow-ups | owner | Everything here is public, so each post needs the owner's OK. **corelibs fix:** swiftlang/swift-corelibs-foundation#5658 (open, still no review or CI on 2026-11-15; reviewer requested: `xbhatnag`; no conflicts with `main`): a maintainer must start CI (`@swift-ci please test`); answer the review from a fresh clone of the PR's branch. #5465 was pointed at the PR in a comment on 2026-11-09. Optionally ask `mattt/Replay` to fail download tasks with an error on non-Darwin. |
| 2 | Re-check first-party pins as their upstreams release | tool + owner | All four current on 2026-12-27: mise v2026.12.20, cupertino v1.7.2, manzanero v0.5.0, Replay 1.1.2. When `check` shows one behind: `upgrade`, verify the re-checked skill, fix the README and `marketplace.json` descriptions if they quote the version (the re-check only edits the skill), then `commit` |
| 3 | Re-run the prompt audit | tool + owner | At the next Claude model release, or after a large skill upgrade. Keep-list and flags in [prompt-audit.md](prompt-audit.md). Last pass: 2026-12-26, for Claude Opus 5.6. |

### Known, not planned

Taken off the list by the owner on 2026-12-23.

- **OpenCode instruction loading is unconfirmed.** On 2026-12-22 the configured Mistral model was refused by the subscription, and `ollama-cloud/gpt-oss:120b` asked for credits (402). With a usable model, `mise run laiaskills verify-instructions opencode` checks it.
- **Ctrl-C in a menu hangs on Linux.** The cleanup finishes, but the process does not end: Noora calls `exit(0)` in its signal handler, and glibc waits for the stdin lock that Noora's `getchar` holds (lldb backtrace, 2026-12-23). It also happens in menus without a cleanup. macOS is fine.

## Done

| When | Milestone |
|---|---|
| 2026-10-03 | **Phase 0, restructure**: plugins moved to `first-party/`, validator to `tools/scripts/`, docs to `docs/` (section 4) |
| 2026-10-03 | **Phase 1, read-only CLI**: `list`, `check` (including first-party `upstream/` tags), `doctor`; `skills.json`, `agents.json`, JSON Schemas, mise tasks, Linux CI job |
| 2026-10-03 | **CI on Ubuntu 26.04 with Swift 6.4**, pinned ahead of the `ubuntu-latest` switch; minimum Swift raised to 6.4 to match |
| 2026-10-03 | **Phase 2, write commands**: `sync`, `install`, `remove`, `add`, `upgrade`, `commit`, `show`, `sources`, `import`, and the automated AI re-check of first-party skills (5.6) |
| 2026-10-04 | **End-to-end CLI tests**: the built binary is tested against fixture repos with a fake `HOME` |
| 2026-10-04 | **Decision 18**: `skill-creator` left to the claude.ai sync (old copy removed); `formatting-build-output` managed as a skill, `xcsift` Claude plugin and its `PreToolUse` hook uninstalled |
| 2026-10-04 | **Per-skill mirror opt-out** (`skipMirrors`, 5.1) and **`import --prune`**; `sync` also repairs mirror links |
| 2026-10-04 | **Phase 3, migration** (section 9): 20 third-party sources and 36 skills imported, four under their current GitHub names; `sync` replaced 40 copies (backed up) and installed 24; `visionos-agents` Claude plugin uninstalled; `import --prune` emptied `~/.agents/.skill-lock.json`. All 64 skills up to date and linked. Snapshot in `tmp/migration-snapshot-2026-10-04/` (deleted 2026-10-11) |
| 2026-10-04 | **Fixes found during the migration**: names match ignoring case (`watchos` says `name: watchOS`); copies leave out plugin manifests and nested skills (duplicate `swiftui-pro:swiftui-pro`); `add` prefers the canonical `skills/<name>` copy (ECC skills had come from their Japanese translations) |
| 2026-10-04 | **Local patches** (decision 19, 5.8): `laiaskills patch`, applied on install, re-tested on upgrade, reported by `check` and `doctor`. First patch: `apple-hig-designer`, `printf -v` instead of `eval` on user input |
| 2026-10-04 | **Test suite**: 76 tests (61 library, 15 end-to-end CLI), all offline; green on macOS and Linux CI through `7e09a92` |
| 2026-10-04 | **Second patch**: `formatting-build-output` calls `xcsift` from PATH instead of `/usr/local/bin` |
| 2026-10-04 | **First live AI re-check**: mise v2026.9.4 → v2026.10.2 (16 releases); plugin 0.3.0 → 0.4.0. The agent fixed what had gone stale (`pkgx` removed, trust rules, version pins) and added daemons, remote `include`, and `conf.d` folders, but skipped smaller features to keep the length. A second pass, checked against upstream docs, covered them in the reference files and fixed two more stale lines (`mise dot`, lockfile version 3). The prompt now separates the compact `SKILL.md` from reference files that may grow |
| 2026-10-04 | **First routine third-party upgrade**: `ldomaradzki/xcsift` v1.5.1 → v1.5.2 and `wshobson/agents` (2 commits); no skill content changed. The xcsift patch was re-tested on the new version and kept |
| 2026-10-05 | **Source health**: `check` reports renamed upstream repos (a 301 from the repo's web page; git follows it silently) and Claude plugin updates; `add --path` picks one of several copies; `claudePlugins` in `skills.json` declares the expected Claude plugins (`swift-lsp`), and `doctor` reports missing and undeclared ones. 83 tests (67 library, 16 end to end) |
| 2026-10-05 | **Pushed** through `c9b7891`; CI runs the validator and tests on every push |
| 2026-10-05 | **Phase 4 designed** (5.9, decision 20): Commander was deleted, so `browse` (a source's skills with status and previews; unadded repos read from a throwaway blobless clone in `tmp/laiaskills-browse/`) and `find` (skills.sh search, isolated) move into `laiaskills`. The skills.sh endpoint and GitHub's canonical casing (`og:url`) were checked live |
| 2026-10-05 | **Phase 4 built**: `browse` and `find` (5.9). Tried on real repos (an added source, a recased `owner/repo`, unadded `anthropics/skills`, a live skills.sh search) and interactively in a pseudo-terminal, adding a skill in a throwaway repo. Surfaced and fixed: block-scalar descriptions (`>`, `|-`) read as the marker only; skills.sh lists websites as sources (`not a repo`). 97 tests (76 library, 21 end to end) |
| 2026-10-05 | **Phase 4 pushed, CI green on Linux** (run 37333321744): the `browse` and `find` tests pass on Ubuntu 26.04. Local Docker or Podman runs are dropped from the roadmap; CI is the Linux check (`laiaskills:test-linux` stays for anyone who has a container runtime) |
| 2026-10-07 | **`find` and `browse` tried interactively by the owner** (roadmap item closed). The first real run found them hard to use, and the interaction was reworked within Noora's API (5.9, *Interaction*): descriptive picker headers; per-prompt key hints naming the action and Ctrl-C (`↑↓ move • / filter • enter preview • ctrl+c quit`); rows aligned into columns, install counts with thousands separators; a search screen (`find` without a query) that explains itself; `← New search` at the top of the results; browsing a result returns to the same results; a short skill summary instead of the whole `SKILL.md`, with *Read SKILL.md* in the pager; a cleared screen per step; spinners for the skills.sh search and the preview clone (the root command, `find`, and `browse` became `AsyncParsableCommand`); website sources marked `unsupported`. 11 local commits, `83b46f1`..`1c6c614` |
| 2026-10-07 | **Bugs found on the way**: a skill at a repo's root (`SKILL.md` next to the README) got an absolute path instead of `""`, so `browse` showed no description and the wrong files, and its pin could not be resolved for install. The pager hung because Foundation's `Process` starts it in a background process group; it is now started with `posix_spawn`. A one-letter search ended `find` instead of asking again. 99 tests (77 library, 22 end to end) |
| 2026-10-07 | **Rework pushed, CI green on Linux** (`b55a45f`): the async commands and the pager's `posix_spawn` build and pass on Ubuntu 26.04 |
| 2026-10-08 | **Prompt audit** of the Claude Code configuration against Claude Opus 5.5, all fixes applied ([prompt-audit.md](prompt-audit.md)): first-party skills edited, 16 third-party patches (stale paths, hand-offs to missing skills, deprecated SwiftUI examples, commands that broke the global rules), `update-swiftui-apis` removed, `ios-simulator-ui-flow` credits ios-build-verify. `laiaskills` runtime refusals no longer print usage |
| 2026-10-09 | **`commit` after a stopped upgrade**: the bump commit now includes the upgraded skills' `patches/<skill>/` folders, so a patch edited or deleted by hand lands with the new pin instead of staying staged (found on the `swiftui-pro` upgrade). 100 tests (78 library, 22 end to end) |
| 2026-10-09 | **All 25 sources up to date** after three upgrades: mise, `swiftui-pro`, and `github/awesome-copilot` 143a3d9 → 7cce7cf (`98fea95`). The last one left `apple-appstore-reviewer` byte-identical, and its patch still applies |
| 2026-10-09 | **`swiftui-pro` 1.1.0 → 2.0.0** (`8f549c4`): an iOS 27 refresh and a new resizability reference. Our patch conflicted, `upgrade` stopped as designed, and the patch was deleted, because upstream refreshed the same line and added a deployment-target rule covering its purpose |
| 2026-10-09 | **Second live AI re-check**: mise v2026.10.2 → v2026.10.5 (3 releases), plugin 0.4.0 → 0.4.1 (`d81bacb`). The agent corrected 8 now-wrong statements (the Java default vendor switch to Temurin, `self_update.*`, MCP `install_tool`, safe mode, `settings set`, the hidden `bootstrap dotfiles`, `--allow-net`, the generated `mise-action@v5`) and added the new dotfiles, bootstrap, install-layout, and secrets features to the reference files; `SKILL.md` only widened three routing rows. Every claim checked against upstream's changelog, docs, and source held up, so the revised prompt made a second pass unnecessary |
| 2026-10-07 | **Tuist skills source confirmed**: `tuist/agent-skills` 0.3.0 stays. `tuist/agent-plugin` has the same 12 skills (two renamed) plus Tuist's MCP server in the vendor-neutral Agent Plugins format, and no releases. The MCP server can be added on its own if needed |
| 2026-10-11 | **`visionos-agents` becomes a router; its skills go third-party** (`e576cb4`, `314353e`): the 22 skills copied from `tomkrikorian/visionOSAgents` were barely changed (no `references/` edits; 12 `SKILL.md` files with 2–10 lines from the prompt audit, `tkr-skill-writer` with its structure section rewritten), so they are now a third-party source pinned to `c359c3a` (no releases) with 13 patches. The plugin ships only our router (0.2.0, breaking). The stub `componentname.md` and logo assets added only to satisfy the validator were dropped. `swiftui-view-refactor` removed; `remove` left its patch folder behind, which `doctor` reported |
| 2026-10-11 | **`remove` deletes the skill's patches**: `patches/<skill>/` is deleted and staged with the `skills.json` change, and `commit` puts it in the removal commit, listing the files. 103 tests (80 library, 23 end to end) |
| 2026-11-09 | **Upgrade round, 4 of 25 sources**: xcsift v1.7.4, AvdLee Swift Concurrency 2.3.1 and SwiftUI 5.3.0, mise v2026.11.5 (plugin 0.4.6), cupertino v1.5.0 (plugin 0.2.3). Cupertino upstream is active again and ships fresh doc bundles (`cupertino setup`), so the manual index top-up was dropped from the roadmap. `wshobson/agents`, `rshankras/claude-code-apple-skills`, and `github/awesome-copilot` left behind; the first needs its `protocol-reverse-engineering` patch reworked |
| 2026-11-09 | **Cupertino doc index from upstream bundles**: cupertino 1.5.0 (brew) and `cupertino setup` installed the v1.5.0 bundle (schema 19; 391,056 apple-docs pages, 424 frameworks, new WWDC transcripts and App Review Guidelines). The local crawl artefacts and the 1.4.0 database backups were deleted; manual top-ups are no longer needed |
| 2026-11-09 | **Replay Linux download crash traced and fixed upstream**: reproduced with Replay 1.0.0 on Swift 6.4.2 and 6.5-dev in Apple `container`, then without Replay: it is a swift-corelibs-foundation bug hit by any custom `URLProtocol` (open as #5465 and #3367). Fix opened as swiftlang/swift-corelibs-foundation#5658: the body a custom protocol delivers for a download task is written to a temporary file, as Darwin does, and three crashes go away; 4 new tests, `TestURLSession` unaffected |
| 2026-11-09 | **`axe` is installed from the owner's AXe fork** on purpose: its installed copy shows as `modified` against the v1.8.0 pin, and `sync` skips it. Not a problem to fix |
| 2026-11-09 | **Upgrade round finished, all 25 sources up to date**: `rshankras/claude-code-apple-skills` → f958982 (the `watchos` patch 0002 only needed its `last_verified` context line refreshed), `github/awesome-copilot` → b13e55f, `wshobson/agents` → 9c61ab2 (both skills unchanged; the `protocol-reverse-engineering` patch applies as is) |
| 2026-11-09 | **`check` tested patches against a stale local branch**: for a branch pin it resolved the submodule's local `main` (left at the clone date) before `origin/main`, so the `protocol-reverse-engineering` patch was reported as conflicting with a month-old tree. It now reads only `refs/tags/<tag>` or `refs/remotes/origin/<branch>` (`UpstreamChecker.latestCommit`). 107 tests (84 library, 23 end to end) |
| 2026-11-09 | **Replay skill documents the Linux download crash** (plugin 0.2.3): troubleshooting entry with the cause and workarounds (gate on `canImport(FoundationNetworking)`, or `data(for:)`), a pointer from the stubs section, and an eval |
| 2026-11-09 | **Upgrade cadence dropped** from the roadmap by the owner: sources are checked and upgraded when needed, with no schedule |
| 2026-11-10 | **`laiaskills:test-linux` runs with Apple `container`** as well as Docker or Podman (8 GiB, 4 CPUs). Local runs were broken for every runtime: the CLI tests ran `.build/debug/laiaskills`, the host's macOS binary, so the task now sets `LAIASKILLS_BINARY` to the Linux build; and the image lacked `ruby` and `curl`, which two tests need. All 107 tests pass under `container` 1.7.1 |
| 2026-11-10 | **Second prompt audit** ([prompt-audit.md](prompt-audit.md)): the 13 Xcode skills (never audited), the skills upgraded or patched since 2026-10-08, the first-party skills, the always-loaded files, and routing across all 72 skills. 11 high, 35 medium, about 25 low. Applied: first-party (`e032c43`; mise 0.4.7, replay 0.2.4, ios-simulator-ui-flow 0.3.4, `AGENTS.md`) and 19 third-party patches (`e53f014`..`5da7dee`). Three items wait on the owner |
| 2026-11-11 | **Codex in `recheck.json` dropped** from the roadmap by the owner: re-checks stay on Claude Code. Codex (0.167.0) is installed now; if it is ever wanted, verify its flags against `codex exec --help` and add one `commands` entry |
| 2026-11-15 | **Upgrade round: all 25 sources up to date.** mise v2026.11.5 → v2026.11.8 (re-check: macOS preferences moved to `[bootstrap.settings.macos]`, settings plugins, block edits, and smaller additions; plugin 0.4.8), xcsift v1.7.4 → v1.7.5 (skill unchanged; patch 0001 still needed), awesome-copilot → 8ecd5b1 (skill unchanged) |
| 2026-11-15 | **AXe v2.0.4 replaces the owner's fork.** The `axe` skill moved to `agent-plugin/skills/axe` (`skills.json` path updated) and was rewritten around agent mode; the owner chose upstream over the fork, so `axe` installs unmodified again (v2 has the iPhone Duo commands, but not the fork's tvOS `remote` or watchOS `crown`). `patches/axe/` rewritten for the new text: credentials out of `type`/`--steps-json` arguments (use `batch --agent --file`), and captures treated as data. The `ios-simulator-ui-flow` re-check added agent mode, the new gestures, `--output json`, and a new `references/axe-2.md` (plugin 0.3.5). The `axe` binary is upstream v2.0.4 too (installed through mise), so skill and binary match |
| 2026-11-19 | **Upgrade round: all 25 sources up to date.** cupertino v1.5.0 → v1.6.0 (re-check: `search --only <platform>` and `--ui <toolkit>`, database schema 20 needs `cupertino setup` after an upgrade, `--swift` now filters samples and packages; plugin 0.2.4; the owner refreshed the local index with `cupertino setup`), mise v2026.11.8 → v2026.11.10 (re-check: `mise lock --check`, `http` `filter_bins`, bootstrap `permissions`, and smaller additions; plugin 0.4.9), wshobson/agents → 4220308 and awesome-copilot → 74b9897 (installed skills unchanged; patches still apply) |
| 2026-11-19 | **Second round the same day: all 25 sources up to date.** cupertino v1.6.0 → v1.6.5 (re-check: Apple's tutorials searchable as `apple-docs://tutorials/<series>/<page>`, 16 more WWDC sessions, results with equal scores now in a fixed order, same schema 20, so only `cupertino setup` brings the new bundle; plugin 0.2.5), awesome-copilot → 1683f50 |
| 2026-11-20 | **Upgrade round: all 25 sources up to date.** AXe v2.0.4 → v2.1.1 (re-check: `type` uses the simulator's own keyboard layout, with `--layout`; agent mode on web pages with `--web` and `w` refs; `axe serve`; `unsupportedDevice` on Apple TV; Duo `describe-ui` reads only the active screen; `axe mirror`; `describe-ui --minimal-keys`; plugin 0.3.6). `patches/axe/` 0001 rebased onto the new typing text (upstream still has neither the credentials nor the captures-as-data guidance); the `axe` binary is v2.1.1 too. awesome-copilot → f10fdb8 (installed skill unchanged) |
| 2026-11-22 | **Upgrade round: first-party pins current; wshobson/agents left 2 commits behind at the owner's choice.** mise v2026.11.10 → v2026.11.12 (re-check: `mise audit` and `upgrade --vulnerable`, `prune --system`, per-tool `bump = false`, `unsupported_platforms` in `mise.lock`, `macports`, `bootstrap --self-update`, dotfile group entries outside the target, `if_pool` task locks, and smaller additions; plugin 0.4.10). Replay 1.0.0 → 1.1.0 (re-check: streamed request bodies now read for `.body`/`.custom` matching and recording, 10 MiB `maximumRequestBodySize` limit not settable from the trait, pre-1.1.0 POST fixtures may lack bodies; plugin 0.2.5). cupertino v1.6.5 → v1.7.0 (re-check: results and `read` use `apple-docs://` addresses instead of `https://` URLs, `Searched:`/`Results from:` lines, OR retry for empty multi-word queries, colored output, `packages://` reads; the binary was already 1.7.0 and its bundle is v1.6.6, same content as v1.6.5, so no `setup` needed; plugin 0.2.6) |
| 2026-11-25 | **Upgrade round: the four first-party pins only** (awesome-copilot and wshobson/agents, 7 commits behind, left for later). Replay 1.1.0 → 1.1.1 (re-check: troubleshooting entry for requests that hung in record/live/passthrough before 1.1.1, now `URLError(.badServerResponse)` when no response arrives; plugin 0.2.6). cupertino v1.7.0 → v1.7.2 (re-check: v1.7.2 ships its own 1.7.2 bundle with a better `apple-docs`, `list-sources` `usable`/`unusableReason`, cross-reference and `list-children` fixes, 391,757 `apple-docs` pages; the binary was already 1.7.2, but the installed databases were still the 1.6.6 bundle (391,249 `apple-docs` pages, files from 2026-11-20): `doctor`'s "Bundled version" line, shown only under the packages index, gives the binary's version, not the installed bundle's, so check the page count instead; the owner then ran `cupertino setup`, and `doctor` shows the 1.7.2 bundle's 391,757 `apple-docs` pages; plugin 0.2.7). mise v2026.11.12 → v2026.11.14 (re-check: `cache.sandbox` on Linux, unused tool options now warned for core tools, `MISE_USE_TOML=0` deprecated, `main_checkout` dotfile links, daemon `url` exports, `packslip.compinit`, vfox `checksum` module; plugin 0.4.11). AXe v2.1.1 → v2.2.0 (re-check: `--semantic-press` for rows whose action sits on a small edge button, plain `type` returns before long text lands, agent typing checks focus every 16 keys, `axe mirror` moved under `axe remote`, AXe before 2.2 fails on Xcode 26-only Macs; `patches/axe/` 0001 still applies; plugin 0.3.7). The installed `axe` binary is still v2.1.1 |
| 2026-11-29 | **Per-skill `disabled` flag** (5.1, decision 21); `axe` disabled (entry, pin and `patches/axe/` kept, uninstalled from every agent). Added `xzhih/app-icon-skill` (`app-icon-gen`, `app-icon-template-creator`), pinned to commit 08e5b08 (no releases). Audit before adding: Node scripts with no network access; they spawn only `node` and Apple's `ictool` (Icon Composer or Xcode in `/Applications`), and writes stay in the chosen output folder (refuses `/`, `$HOME` and the current folder). Dependencies are `@resvg/resvg-js`, `paper`, `pngjs`, `jpeg-js` and `ajv`, locked to registry.npmjs.org. The skills tell the agent to run `npm --prefix scripts ci` inside the installed copy, so `node_modules/` there will show as `modified` in `check` until `sync --force` |
| 2026-11-29 | **Upgrade round: mise and Replay only** (awesome-copilot and wshobson/agents still behind). mise v2026.11.14 → v2026.11.15 (re-check: any mise command typed in a terminal now trusts the project, `mise trust --worktrees`, trust needed for `ref:`/`rev:` versions and non-forge npm/pypi URLs, symlinked configs, safe mode skips searched env files and project `[oci]`, narrower project miserc, `ubi:` removed, `[bootstrap.macos.launchd.daemons]`, `[bootstrap.settings.git]`, `macos-app` from a cask, `{{ bootstrap.host }}`, `exec --allow-connect-port`, npm `node` binding, grouped dotfile checkpoints and `history.git_name`; plugin 0.4.12). Replay 1.1.1 → 1.1.2 (re-check: `rewrite` keeps the old HAR until the first new entry and then replaces it atomically, so a run that records nothing no longer deletes the fixture; plugin 0.2.7) |
| 2026-11-29 | **manzanero replaces AXe in `ios-simulator-ui-flow`.** `first-party/ios-simulator-ui-flow/upstream` now pins `kikeenrique/manzanero` v0.2.0 (`git submodule set-url`, same submodule name), and its `manzanero` skill installs from that pin (`path: skills/manzanero`; Markdown and evals only, no scripts). AXe moved to `third-party/cameroncooke__AXe` at v2.2.0 so the disabled `axe` entry and `patches/axe/` keep their source. The flow skill was rewritten from AXe commands to manzanero's (tree, press, fill, set-value, scroll, slider, wait, swipe, gesture, type, key, batch, screenshot, record, launch `--wait-front`), keeping `xcodebuild` + `xcsift` for builds and `simctl` for boot, install and logs; every command line passed `manzanero --dry-run`. `references/axe-2.md` deleted. Plugin 0.3.7 → 1.0.0, since the flow now needs manzanero, Xcode 27 and Apple silicon instead of AXe, which also covered Xcode 26 |
| 2026-12-01 | **manzanero v0.2.0 → v0.3.0** (re-checked by hand with `upgrade --no-agent`). The release adds what was missing for the flow skill, suggested to the manzanero session on 2026-11-30: `--text-file` on `type`/`set-value`/`fill` and `clipboard --set`, gestures by element (`long-press`, `double-tap`, `multi-tap`, `swipe`/`drag --toward --travel`), `--trait` on selectors, the read-only `hit` query, `tree --compact`, and open-ended `record`. The flow skill now looks with `tree --compact`, acts by element instead of converting frames, checks a point with `hit` before tapping it, keeps secrets out of command lines with `--text-file`, and records until SIGINT; a pressed SwiftUI `Toggle` flips, and a `UISwitch` is flipped through its row. All 44 command lines passed `manzanero --dry-run` |
| 2026-12-01 | **Live run of `ios-simulator-ui-flow` against manzanero v0.3.0**, on an iOS 27.2 iPhone simulator with manzanero's probe app (pinned in `upstream/`; its Tuist workspace generated under this repo's `tmp/` with `TUIST_PROBE_APP_FIXTURE` pointing into the submodule, which stays clean). Each step of the skill's flow worked as written: build through `xcsift`, `simctl install`, `launch --relaunch --wait-front` with launch arguments, `wait` on an anchor, `tree --compact` (12 KB against 52 KB for the full tree, with `grep` printing whole elements), `MANZANERO_SIMULATOR`, `press` flipping a SwiftUI `Toggle`, a `UISwitch` refused by its own identifier and flipped through its row, `hit` naming the row at the switch's centre, `--label Save` refused as ambiguous and `--trait button` pressing the button, `slider 70` reaching 72 within tolerance, `fill` with Unicode on a SwiftUI field, `fill --text-file` on a secure field (`readBack: masked`, the trailing newline dropped, the text never printed), `--text-file` inside a `batch`, `long-press`, `double-tap` and `multi-tap` on elements, and open-ended `record` stopped by SIGINT with the movie kept (34 s, `stopCause: interrupted`). Two corrections followed (plugin 1.0.3): `wait --until value` also needs the element visible, so for a readout accessibility reports not visible the skill now waits `--until present` and reads the tree; and a swipe from an element starts at its centre, so it does not drag a slider's thumb. The `disabled` flag's tests also passed on Linux (`laiaskills:test-linux`, 109 tests) |
| 2026-12-10 | **manzanero v0.3.0 → v0.4.0 and mise v2026.11.15 → v2026.12.6** (agent re-checks). manzanero's release takes in both findings of the 2026-12-01 live run (its skill now warns about value waits on readouts reported not visible, and a `not-visible` timeout says whether the value already matches; a swipe from an element grabs no thumb) and adds `back` (the accessibility escape action), `--from-edge` on `swipe`/`drag`/`gesture` (Home, the app switcher), iPad `window` controls and split view on the iPhone Duo; the flow skill gained `back`, edge swipes and `window zoom` (plugin 1.0.4; new command lines passed `--dry-run`). mise: `env.mise.*`, `value`/`values` in `_.file`/`_.path`/`_.source` and `shorthands_file` are removed in 2026.12.0 (the skill had them as deprecations), lockfiles are version 5 (6 with skills), project miserc environments load the global `config.<env>.toml`, `[bootstrap.users]`/`[bootstrap.groups]` work on macOS, and new: mise's own `[skills]` (`mise skills add`, patches, lockfile pins), `{ parallel = [...] }` task steps, `MISE_TILDE_HOME`, aqua `rename_exe` (plugin 0.4.13) |
| 2026-12-10 | **xcode-skills snapshots for Xcode 27.2 (27B52, tagged `v27.2.0`) and 27.3 RC (27C47)**, committed in the mirror (not pushed, so the pin stays at 27.2 RC). 27.3 adds five skills (`foundation-models-specialist`, `localization`, `macos-touch-gestures`, `siri-app-integration`, `siri-evaluations`) and rewrites `modernize-tests`, `translation`, `translation-coordinator` and `xctrace`'s overview. **`check` now lists installed Xcodes without a snapshot** (decision 22; `XcodeSnapshots.swift`, three tests). Lesson: don't take a snapshot while `upgrade` re-checks a skill, since the guard that puts back changes outside the skill folder also resets submodule HEADs that moved, and it detached the mirror back to its pin (the commits stayed on `main`) |
| 2026-12-11 | **xcode-skills pin moved to the Xcode 27.3 RC snapshot, and its five new skills added** (`foundation-models-specialist`, `localization`, `macos-touch-gestures`, `siri-app-integration`, `siri-evaluations`; Markdown only). Apple shortened most skill descriptions in 27.2 final and 27.3, so 10 of the 13 skills' patches stopped applying at their first hunk. Each was rebuilt on the new text (replayed in a scratch repo, rejected hunks redone by hand): the authority and choreography rewrites still apply word for word; the description rewrites of `app-intents-specialist`, `app-intents-whats-new-27` and `swiftui-whats-new-27` were dropped in favour of Apple's new short ones; `app-resizability` keeps its routing to `swiftui-expert-skill` on Apple's new description; and Apple's `modernize-tests` rewrite fixed the example's `@Test`, the naming rule and the multi-agent line, so that patch now only adds the routing to `swift-testing-pro`. `localization` routes translation to Apple's `translation` and `translation-coordinator` skills, so both were added too (Markdown only; they lean on Xcode's MCP tools such as `LocalizationStatus`, so they work fully only with those connected) |
| 2026-12-14 | **manzanero v0.4.0 → v0.5.0** (agent re-check; plugin 1.0.5). manzanero's history had been rewritten upstream: `v0.4.0` now names a different commit (one line less in its `docs/decisions.md`), and the old pin was on no remote branch, so `check` reported it as untagged and 155 commits behind; the upgrade moved past it all the same. The flow skill gained `crashes` (crash reports grouped by process and signature over a window, `--fail-on-crash` exiting 2, readable with the simulator shut down), a wait-and-retry for crash reports the Mac writes late, the slow Home Screen tree (launch apps rather than pressing icons), and iOS 26 simulators under Xcode 27 (locked ones refuse touch; `button home` twice unlocks). `crashes` passed `--dry-run` against the 0.5.0 binary |
| 2026-12-15 | **Upgrade round.** mise v2026.12.6 → v2026.12.8 (agent re-check; plugin 0.4.14), Swift-Concurrency-Agent-Skill 2.4.0, SwiftUI-Agent-Skill 5.3.1, xcsift v1.7.6 (its security patch still applies, so upstream has not fixed it), app-icon-skill 872530d (Markdown only; the reinstall also cleared the `node_modules` its own `npm ci` had left in the installed copy, which the owner wants cleaned rather than ignored), and swift-ios-skills v3.11.0. Three swift-ios-skills patches were rebuilt (by a delegated agent, checked here): `debugging-instruments` keeps upstream's new description minus its routing to four uninstalled skills, and still defers command-line xctrace to the `xctrace` skill; `ios-simulator` 0001 lost three hunks because upstream itself dropped `erase all` and the cache deletion and now asks to preserve data before an erase. **Decisions:** the VoiceOver audit now exempts only non-interactive hidden elements (new patch 0003 for `accessibility-voiceover-specialist`); `axe` stays disabled rather than removed |
| 2026-12-16 | **Xcode 27.3 final snapshotted** in the mirror (`v27.3.0`), and the pin moved to it. It is the RC's build (27C47), so `check` could not report it; it now prints a hint for that case (decision 22) and the skills are identical; only `snapshot.json`'s `prerelease` changed. **Four quiet pins moved** (`ehmo`, `awesome-copilot`, `rshankras`, `wshobson/agents`; their commits change none of the installed skills) so `check` lists only what matters. **`translation` and `translation-coordinator` patched** to name each other without Xcode's `xcode-integration:` plugin prefix, which doesn't resolve outside Xcode; the coordinator told every subagent to use the prefixed name |
| 2026-12-16 | **mise v2026.12.8 → v2026.12.10** (agent re-check; plugin 0.4.15): task `retry`, `shard` and `matrix`, runs over SSH (`mise run --on`), the built-in `shell = "mise"`, `mise sbom`, `mise upgrade --pr`, `[completions]`, skills `exclude`/`frontmatter`, per-tool uninstall commands, and corrections to trust, `http:` headers and `!@gitignore`. A sample of the new options was checked against the pinned upstream docs |
| 2026-12-17 | **Third prompt audit**, a focused pass over the new and rewritten skills: 11 findings, all fixed, in ten third-party patches and `ios-simulator-ui-flow` 1.0.6. Details in [prompt-audit.md](prompt-audit.md) |
| 2026-12-19 | **Global agent instructions.** Full `sync` and `sync --instructions-only` render the [shared rules](../../tools/config/global-agents.md) and optional per-agent additions into self-contained files. The 2026-12-18 control test with Codex 0.178.0 and Vibe 3.2.4 showed both read inline text and skipped an `@rules.md` import. Claude Code keeps its permission guidance and RTK hook instructions. Codex keeps its explicit RTK prefix rule. OpenCode and Vibe receive just the shared rules. `doctor` compares the files with the sources and the last installed contents. See [migration and conflict handling](../cli/agent-instructions.md). |
| 2026-12-19 | **Security disclosures discarded** by the human owner. Keep the local patches for apple-hig-designer and xcsift. |
| 2026-12-19 | **[Instruction verification](../cli/verify.md#check-the-rules).** The opt-in `verify-instructions` command starts fresh CLI sessions and tests recall of the naming rule. Codex, Claude Code and Vibe returned both names. OpenCode reported that the configured model was unavailable on the current subscription. Routine checks remain offline. |
| 2026-12-19 | **Documentation skills.** Anthropic’s `documentation` covers READMEs, runbooks, HTTP APIs, architecture and onboarding. GitHub’s `documentation-writer` covers Diátaxis guides and information architecture without an outline approval gate. GitHub’s `docs-sync-audit` checks existing documentation against the implementation, with optional scanning of trusted, bounded inputs. The `swift-docc` skill from tonytins covers Swift comments, catalogs, tutorials and local builds. Local patches keep this work in the project and preserve sandbox settings. The audit scanner passed its 25 tests. A small catalog with an article, tutorial overview and lesson compiled with warnings as errors after adding the mandatory chapter image. |
| 2026-12-20 | **[Skill selection checks](../cli/verify.md#check-the-skills).** `verify-skills` starts a fresh Codex or Claude Code session per request. The first eight cases pair an expected trigger with a near miss for each documentation skill. A successful direct read or Claude Skill invocation counts as evidence. A negative case without a corresponding observed positive stays inconclusive. An explicit Codex request naming a skill produced no read event, while a direct shell read produced one. The Codex run returned four mismatches and four inconclusive negatives. Claude Code recorded a load for the Diátaxis guide and none for the incident runbook or CLI audit. |
| 2026-12-22 | **README cut to a page.** It had grown from 892 to 1,963 words by documenting each feature in place. The detail is now in three plain guides under `docs/cli/`: [local names](../cli/local-names.md), [agent instructions](../cli/agent-instructions.md) and [checks](../cli/verify.md). `AGENTS.md` and a patch to the `documentation` skill keep new features out of the README. |
| 2026-12-22 | **Docs for people.** The first-sync tutorial and the command reference were rewritten in plain language. The design document was split into [How it works, and why](../how-it-works.md), the [detailed design](skills-repo-design.md) and this roadmap. |
| 2026-12-22 | **Nothing is replaced silently.** `sync` deleted a foreign link in a mirror without saving it; it now goes to backups. `add` replaced a foreign or edited copy without asking; it now asks (`--yes` to skip), and a no leaves the repo unchanged. |
| 2026-12-22 | **Documentation skills selected by Claude Code.** `verify-skills --agent claude` verified all eight documentation cases, one trial each: four expected loads, no unexpected ones. |
| 2026-12-22 | **Why the README kept growing.** Claude (Opus 5.6) got the 892-word README of `1d616cc` and was asked to update the project's documentation for `verify-skills`. It loaded `docs-sync-audit`, not `documentation`, and the README reached 1,362 and 1,329 words (1,309 and 1,250 without skills). With both descriptions patched it loaded `documentation`, wrote a separate guide of 555 and 519 words, and the README ended at 917 and 914. One kind of request, two sessions per variant. The new `project-readme` case and both `docs-sync-audit` cases verified. |
| 2026-12-22 | **`remove` and a failed `add` clean up.** `remove` deletes the source's git folder, so it can be added again, and stops first if the source has uncommitted or unpushed work. `add`, `browse` and `import --apply` take out a source they added when nothing is written to `skills.json`. `add` reuses a folder left by an older `remove`. |
| 2026-12-23 | **Detailed design corrected.** The folder tree, skill lookup, status table, ownership and `browse` sections match the code again, global instructions are described, and counts that kept changing are gone. |
| 2026-12-23 | **Documentation skills work together.** Patches for the three findings D1 to D3 in [prompt-audit.md](prompt-audit.md). With Claude (Opus 5.6), one session each: the five selection cases verified; asked to update the 892-word README project for `verify-skills`, it loaded `documentation` and `documentation-writer` (README 924 words, guide 620); asked to audit and fix it, it loaded all three (README 931, reference page 765). The audit-and-fix request was not tried before the patch. |
| 2026-12-23 | **An added source is found in any letter case.** `add ACME/tools` and `import --apply` use a source already added as `acme/tools` instead of stopping (macOS), and `browse` adds under the existing folder name. |
| 2026-12-23 | **`add` and `browse` menus driven in a simulated terminal**, in a throwaway clone: choosing nothing, refusing and accepting a replacement, marking and confirming in `browse`, and quitting. All as designed except Ctrl-C in `add`, fixed the same day. The owner then tried both in a real terminal. |
| 2026-12-23 | **Ctrl-C in a menu cleans up.** `add` takes the new source out again and `browse` deletes its download at once (`ExitCleanup`, run by `atexit`). Three tests press Ctrl-C on a pseudo-terminal. |
| 2026-12-26 | **Documentation skills checked with Codex again**, one trial per case. Of five requests that should load a skill, `swift-docc` loaded alone, the README request loaded `documentation` with `documentation-writer`, and the runbook, guide and CLI audit requests loaded nothing. No request loaded a skill by mistake; two controls were inconclusive. On 2026-12-20 four such requests all missed. Claude Code verified the same cases on 2026-12-22 and 2026-12-23. |
| 2026-12-26 | **`swiftui-expert-skill` uses the installed `xctrace` skill** instead of exporting Xcode's skills to `/tmp` (patch 0006). |
| 2026-12-26 | **Ctrl-C while `add` or `browse` downloads cleans up.** git kept running after the command had ended and staged the new submodule without a `skills.json` entry. Ctrl-C now stops git first and then undoes the change (`Interruption`), and exits with status 130. Not covered by a test: a git that ignores SIGTERM. |
| 2026-12-26 | **Fourth prompt audit applied**: 11 fixes to the global rules, the `visionos-engineer` agent, `AGENTS.md`, the re-check prompt and six skills. The effect on real tasks was not measured. |
| 2026-12-26 | **Reports of finished work have headings.** The global rules ask for Done, Decisions and Pending, installed for the four agents. |
| 2026-12-26 | **Four third-party sources upgraded** (`platform-design-skills`, `wshobson/agents`, `awesome-copilot`, `tonytins/skills`). None of the installed skills changed. |
| 2026-12-26 | **mise skill re-checked against v2026.12.19**: 11 files updated, with corrections to upgrade pull requests, Nix flakes, trust, dotfiles and PyPI registries. |
| 2026-12-26 | **`upgrade` no longer erases other edits.** It refuses to start while anything outside `tmp/` is uncommitted. Files changed outside the skill during a re-check are kept and listed, and `--commit` then waits. Before, they were put back, whoever made them. |
| 2026-12-27 | **mise skill re-checked against v2026.12.20** (five reference files), and the disabled `axe` source moved to v2.4.1. |
| 2026-12-28 | **Ctrl-C during `upgrade` undoes it.** Before, the new pin stayed staged without a record, so `commit` did not know about it, and git and the re-check agent went on running. Now both stop, the source in progress goes back to its old version, and unsaved edits are kept. Ctrl-C while `add` installs leaves the skill added, for `sync` to install, and no temporary folders. |
| 2026-12-28 | **UI tests in Swift Testing confirmed** on Xcode 27.3 with a small app in the iOS 27.3 simulator: the test drove the app through XCUIAutomation. `swift-testing-pro` now also passes source locations with public API, as Apple's `modernize-tests` does (patch 0003). |
| 2026-12-28 | **A failed `upgrade` no longer leaves a pin nobody knows about.** If the agent or anything else fails, the source goes back to its old version and edits to the skill are kept. If only the validator fails, the upgrade is recorded: correct the skill, and `commit` checks it again. |
| 2026-12-28 | **Two old audit flags fixed.** Five Xcode build skills call their scripts by the skill's own folder, so they work from the project. `watchos` no longer says that ClockKit was removed in watchOS 11: the watchOS 27.3 SDK has it, marked for future deprecation. |
| 2026-12-28 | **Codex really skips some documentation skills.** `verify-skills` now recognises a skill however Codex reads it; before, it missed reads with `rg` and others. `--case` runs one case and `--keep-output` saves the raw output. One session each with Codex 0.180.0: the runbook and CLI audit requests opened no skill, confirmed in the raw output, and both answers were still correct. The guide request opened `documentation-writer` and also `documentation`. Codex gets only skill names by default, and its rules say not to use a skill on "superficial relevance"; whether that is the cause is not known. |

## Skill discovery check (2026-12-20)

Codex CLI 0.179.0 listed the four documentation skills in `codex debug prompt-input`.
The default preview showed all four paths and zero descriptions, consistent with the
[CLI default since 0.176.0](https://learn.chatgpt.com/docs/build-skills#skill-descriptions-in-codex-cli).
With `--disable omit_skill_descriptions`, the preview showed all four descriptions. Repeating
the four positive requests with that flag still produced only agent messages in `codex exec --json`.

A disposable project skill contained a random code absent from the initial catalog and both
requests. A task-only prompt and an explicit skill invocation each returned the correct code
and emitted a command execution event. This establishes that implicit selection can work
in the test environment. It leaves the reason for the four missing reads unresolved.
Keep the default configuration and compare real documentation tasks before revising triggers.

The [skill name audit](skill-name-audit.md) covers all 85 enabled entries. Six isolated
Codex sessions on documentation tasks with project files showed the intended skill in
each case. The two writing tasks opened an additional skill under the current names.
Keep the identifiers stable while checking whether the difference repeats.

## Repeated skill checks (2026-12-20)

[`verify-skills`](../cli/verify.md#check-the-skills) now runs the eight
documentation cases against the same synthetic Finch project in separate working directories.
`--trials` repeats the selected cases. The report counts target selection, false positives,
overlap with other configured skills and excluded results. A positive with overlap is a
selection hit and a strict mismatch. The ordinary JSON array remains available. Add
`--summary` to include rates. A read counts when its output has the skill's name
and the beginning of its body.

The live Codex run of `verify-skills documentation --trials 2 --json --summary` observed
no target load on either runbook request. Both incident-message controls were inconclusive,
so no false-positive rate was available. The [name comparison](skill-name-audit.md) used
project-local skill copies and different prompts. The two runs cannot establish a naming effect.

A subsequent [location comparison](skill-name-audit.md#installed-versus-project-local-skills)
held the four positive prompts, fixture and skill contents constant. Codex loaded the
target in two of four globally installed cases and three of four project-local cases.
The runbook request accounted for the difference. Keep the shared installation while
evaluating the remaining selection questions.

The [SwiftUI and concurrency experiment](skill-name-audit.md#swiftui-and-concurrency-name-experiment)
added ten cases to the verifier, for a total of 18. The installed-name Codex run observed
one of five expected positive loads. In the matched project-local comparison, clearer
names improved target selection from three of five to five of five and reduced overlap.
Repeat the comparison before migrating public identifiers. The SwiftUI and concurrency
fixtures passed their type-check or expected-diagnostic checks.

The [repeated name comparison](skill-name-audit.md#repeat-with-negative-controls) added
20 fresh sessions. Across both paired positive rounds, target selection was 7/10 with
current names and 10/10 with proposed names. Exclusive selection was 3/10 and 8/10.
One original-name negative control loaded its target unexpectedly, and another was
inconclusive. All five proposed-name negative controls passed. The human owner's
decision on configurable installation names remains open.

The human owner approved the four developer-skill names from the experiment. The
optional `installAs` field keeps the original manifest keys, source resolution and
patch folders. The installer records the physical name and applied name mapping, renders
standalone references in installed Markdown and Codex sidecars, and migrates hub copies
and mirror links with backups. Patch capture reverses the recorded rendering. The verifier
normalises observed local names to canonical keys. The macOS and Linux suites passed with
113 library and 41 CLI tests on Linux. See [local skill names](../cli/local-names.md).
The migration refreshed 85 managed copies. A subsequent dry-run sync and doctor returned
empty results. Codex's catalog preview showed the four new names and no original paths.
The installed-name [live check](skill-name-audit.md#repeat-with-negative-controls) observed
three of five intended loads, with two exclusive concurrency selections.

## Implementation notes

0. **Restructure** (section 4), one `refactor!` commit, validator green.
1. **Read-only MVP**: `list`, `check` (including first-party upstream tags), `doctor`, plus the Linux CI
   job from day one. Notes from implementing it:
   - `skills.json` lists the 27 first-party skills plus `axe`, taken from the existing
     `first-party/ios-simulator-ui-flow/upstream` pin. AXe ships two `axe` skills (`Skills/CLI/axe` and
     the copy bundled in `Sources/AXe/Resources/skills/axe`), so `axe` uses `path: "Skills/CLI/axe"`,
     the fuller one with `references/`.
   - When stdout is not a terminal, tables print as plain aligned columns; Noora would otherwise
     truncate cells to 80 columns.
   - `doctor` finds a Claude Code plugin's skills the way Claude Code does: the marketplace entry's
     `skills` list first, then the plugin's `plugin.json`, then its `skills/` folder.
   - Tasks run through a root `mise.toml` (mise's own format, like `.gitmodules` is git's).
2. **Write ops**: `add`, `install`, `sync`, `remove`, `upgrade`, `commit`, `show`, `sources`, `import`,
   and the automated re-check (5.6). Notes from implementing it:
   - Install status compares git **tree ids**, not commits, so unrelated commits never mark a skill
     "not synced". Submodule skills install from the pin in the index, so a staged `upgrade` counts.
   - `add`, `remove`, and `upgrade` record what they staged in `.git/laiaskills/pending.json` (inside
     `.git/`, never committed); `commit` turns that into messages and then clears it.
   - Shallow sources read tags and branch heads with `git ls-remote`, so `check`, `add`, and `upgrade`
     never download history or one snapshot per release.
   - `recheck.json` configures Claude Code only (`claude -p … --permission-mode acceptEdits` with a
     restricted `--allowedTools` list). Codex is one more `commands` entry once its flags are verified.
   - An earlier version drained subprocess output on GCD's shared pool, which deadlocked under parallel
     tests; `Shell` now uses dedicated threads.
   - Verified end to end in a throwaway clone with a sandboxed `HOME`: sync of all 28 skills, edit
     detection, `add` of a real GitHub source, `upgrade` of the AXe pin, `remove`, and `commit` (three
     commits, plugin version bumped). The agent re-check itself is covered by tests with a stub agent.
   - That manual run is now automated: `LaiaSkillsCLITests` runs the built binary end to end (sync,
     drift, add, upgrade, remove, commit, import, doctor, and the agent re-check through a stub
     script), offline, on Linux CI as well.
   - Writing those tests surfaced two bugs, both fixed: `add` rejected `file://` and nested-group URLs
     (owner/repo are now the last two path segments), and library tests that commit only passed on
     machines with a global git identity (fixtures now set one for the whole test process).
3. **Migration prep**: the per-skill mirror opt-out and `import --prune`. Notes from implementing it:
   - `sync` used to compare only the hub copy, so a deleted mirror link or a new `skipMirrors` entry
     went unnoticed. An up-to-date copy whose links don't match now gets a `relink` step.
   - `uninstall` now removes only mirror links that point at the hub copy, so a skill's own folder or
     link in a mirror it skips (e.g. one from a Claude plugin) is never touched.
   - `doctor` reads `claude` as the mirror Claude Code uses: a skill that skips it is left out of the
     duplicate-plugin check.
   - The lock file is rewritten pretty-printed with sorted keys, the layout `npx skills` writes, with
     unknown top-level keys kept.
4. **Migration and what it surfaced**: notes from running it on the real machine.
   - `import` only knows the names in the lock file. Four repos had since been renamed or recased, so
     they were added first with `add` under their current names; `import` then skips skills already
     in `skills.json`.
   - Comparing the pre-migration snapshot with the new copies (20 identical, 5 packaging-only, 13 real
     upgrades) found three problems, all fixed: the Japanese ECC copies (alphabetical choice among
     duplicates), the nested `swiftui-pro` plugin copy, and the lost `printf -v` audit fix that led to
     local patches.
   - Patches are applied with `git apply` in a plain folder. `GIT_CEILING_DIRECTORIES` stops git from
     discovering an enclosing repository (the test fixtures live inside this one), which would make it
     read patch paths relative to that repository.
   - Commit by hand only with a pathspec (`git commit -- <paths>`): `laiaskills` stages its own
     changes (patches, `skills.json`, pins), and a bare `git commit` sweeps them into an unrelated
     commit.
5. **Browse and find** (5.9): notes from implementing them.
   - A `--no-checkout` clone followed by `sparse-checkout set` alone leaves the working tree empty; an
     explicit `git checkout` is what fetches the `SKILL.md` blobs, in one batch.
   - `curl` ignores the query string of a `file://` URL, so one fixture file serves any search and
     `find` is tested end to end offline.
   - Noora appends its own colon to a prompt's question, so questions carry none.
   - Discovery returns folders in path order, which put translated copies (`docs/ja/…`) first; browse
     rows are sorted by name instead.
6. **Interaction rework** (2026-10-07): notes from the owner's first interactive run.
   - Scripted pseudo-terminal runs had passed, but a person found the screens hard to read. The
     interactive screens need a human try before they count as done.
   - A row at the bottom of a long picker list can scroll out of view: an exit row there went unseen,
     which is why `← New search` is the first row.
   - `textPrompt` with `collapseOnAnswer` redraws the answer as "<prompt>: <answer>", so a prompt that
     ends in a colon (`Search for:`) is not collapsed.
   - `relativePath(of:to:)` returns `""` for the base folder itself; before, it returned the absolute
     path, which broke skills at a repo's root everywhere a pin path is built.
   - Long-running work inside an interactive command goes through `ui.progress`, which runs it directly
     without a terminal; `browse` adds a `--json` guard (`slow`) so the spinner never mixes into JSON.
