# Skill name audit

20 December 2026

Keep the current installation identifiers. Prioritise tests where similar names hide different tasks, especially choosing a documentation deliverable, separating SwiftUI implementation from review and distinguishing Swift concurrency diagnosis from review.

## Scope and method

Compared the 85 enabled keys in [skills.json](../../skills.json) with each installed `SKILL.md` frontmatter name and description in the skills hub. This includes local patches. Disabled entries, marketplace tools and built-in skills are outside the inventory. Only one frontmatter name differs from the manifest, by case. The watchOS row below records the exact spellings.

The review follows the skill-creator principle that the name and description together should identify when a skill applies. Three different problems merit different checks.

- **Discoverability** means a task is hard to infer from the name alone, for example a tool named after a project. Try a request without the tool name.
- **Ambiguity** means a generic term or suffix gives little indication of the job. Check whether the description supplies the missing distinction.
- **Overlap** means two descriptions plausibly fit one request. Change one detail of the request and compare the expected choices. Multiple skills can be appropriate for a mixed task.

**Keep** means the metadata gives a useful selection cue. **Test** identifies a proposed check before considering changes. The tables contain 36 keep and 49 test recommendations. These judgments describe the metadata. The experiment below measures a smaller subset.

## What the clients see

The local Codex 0.179.0 preview (`codex debug prompt-input`) included all 85 installed skill paths.
All 85 Claude Code mirror entries resolved to the matching hub folders. These checks establish
availability. The [Codex CLI default](https://learn.chatgpt.com/docs/build-skills#skill-descriptions-in-codex-cli)
omits descriptions from the initial catalog. Descriptions still explain scope once a skill opens.
The [source resolver](../../tools/laiaskills/Sources/LaiaSkillsKit/Sources.swift) compares names
case-insensitively. The watchOS spelling difference alone gives no evidence of a failed load.

## Documentation name experiment

Both sets of names led to the intended skill in all three trials. The proposed names reduced
extra reads in the two writing tasks. Each combination ran once. A second read may help a
mixed task, and the experiment did not score the quality of the answer.

| Request | Current names read | Proposed names read |
|---|---|---|
| Draft an on-call runbook from deployment notes | `documentation-writer`, `documentation` | `write-engineering-documentation` |
| Turn a setup guide and CLI help into a Diátaxis lesson and reference | `documentation`, `documentation-writer` | `write-diataxis-documentation` |
| Audit the setup guide against CLI help with a changed flag | `docs-sync-audit` | `audit-documentation-against-code` |

Six fresh read-only Codex sessions used two isolated Git repositories containing the same
fictional Finch operations notes, setup guide and help transcript. The guide used `--preview`
where the CLI accepted `--dry-run`. Each repository had project-local Markdown copies of
the four documentation skills. Only the three directory names and corresponding frontmatter
names changed between copies. Swift DocC kept its name. The experiment excluded the audit
scanner and measured selection only.

Process-local settings hid the four user copies. Prompt previews confirmed one path per
target in each catalog. Identical prompts within each pair omitted skill names. The order
alternated between pairs. A read counted when a successful shell command named the skill
file and returned its matching frontmatter name. Repeated reads counted once. This manual
review included commands that also returned project files. The automated verifier treats
ambiguous combined output as unavailable.

The [earlier empty-project checks](skills-repo-design.md#skill-discovery-check-2026-12-20)
showed no loads. This experiment also changed the prompts and skill locations, so it cannot
isolate the effect of adding project files. Repeat the writing comparisons across projects
before changing identifiers. Keep the existing audit name unless further tests show a benefit.

## Installed versus project-local skills

The four positive Finch probes from [skill-probes.json](../../tools/config/skill-probes.json)
ran once per location in Codex CLI 0.179.0. All eight sessions completed successfully.
Both conditions used fresh Git repositories, identical fixture files, identical skill contents,
the same configured provider and the same prompts and response instructions.
The project-local condition used full copies in `.agents/skills` and disabled the four
corresponding global paths through a process-level configuration override. Local prompt
previews confirmed each expected path was listed and the alternative path was absent.
The location order alternated between pairs.

| Positive case | Global skills read | Project-local skills read |
|---|---|---|
| Incident runbook | None observed | `documentation` |
| Diátaxis guide | `documentation`, `documentation-writer` | `documentation`, `documentation-writer` |
| CLI documentation drift | None observed | None observed |
| Swift symbol comment | `swift-docc` | `swift-docc` |

Target selection was 2/4 globally and 3/4 locally. One case in each group opened both writing
skills. A successful command had to name the skill file and return the installed frontmatter
and first nonempty body line. Every session showed a read of relevant fixture content.
The run covered positive cases only and did not score answer quality.

The difference comes from a single runbook request. This sample leaves the effect of
installation location uncertain. Keep the existing shared installation and prioritise
the skill comparisons below. Revisit location if repeated trials reproduce a material
difference. Selection can vary across both locations.

## SwiftUI and concurrency name experiment

The verifier now has five positive and five negative cases for SwiftUI and concurrency,
using the [SwiftUI fixtures](../../tools/config/skill-fixtures/swiftui-study) and
[concurrency fixtures](../../tools/config/skill-fixtures/concurrency-study). The SwiftUI
sources and actor example type-check with Swift 6. The compiler-error example reproduces
the diagnostic recorded alongside it.

One live Codex run with the installed names observed the intended skill only on the
compiler diagnostic (1/5 positive cases). Layout implementation and the code review each
opened `swiftui-specialist`. The update case showed no load. The actor review opened
`swift-concurrency`. Four negative cases were inconclusive, and the diagnostic skill
also loaded on its actor-review control, giving one observed false activation.

The matched name comparison used ten additional fresh sessions with identical project-local
skill copies, fixture files, prompts and configured provider. Only four folder names and
frontmatter names changed. The bodies and descriptions, including their cross-references,
were held constant, and `swiftui-specialist` kept its name. Process-local settings disabled
the five original global paths. Before each session the catalog preview confirmed the
expected project-local paths and absence of the corresponding global paths. The order
alternated between pairs. A read counted when a successful command returned the matching
skill frontmatter and first body line.

| Positive request | Current names observed | Proposed names observed |
|---|---|---|
| Navigation split view | `swiftui-specialist` | `swiftui-view-patterns` |
| Broad SwiftUI code review | `swiftui-expert-skill`, `swiftui-pro`, `swiftui-specialist` | `swiftui-code-review` |
| View identity and state | `swiftui-expert-skill`, `swiftui-specialist` | `swiftui-code-review`, `swiftui-specialist` |
| Sendable compiler diagnostic | `swift-concurrency` | `swift-concurrency-diagnostics` |
| Actor reentrancy review | `swift-concurrency` | `swift-concurrency-review` |

Target selection rose from 3/5 to 5/5, and cases selecting only the intended member of
this group rose from 1/5 to 4/5. The comparison used one trial per combination, positive
cases only, and did not score answer quality. It supports repeating the naming tests
before adding local installation aliases. Keep the existing installation names until
the remaining routing and negative-control evidence warrants a migration.

### Repeat with negative controls

A second matched experiment ran all ten cases, with one new session per condition and
case. The four proposed names, project-local copies, fixtures, provider configuration,
prompts and read criteria were the same as in the first comparison. The positive pairs
reversed their earlier order and the negative pairs alternated order. Two independent
pairs ran concurrently. All 20 sessions completed and no read was classified as ambiguous.
The [verification configuration](../../tools/config/skill-probes.json) supplies the prompts.

| Metric | Current names | Proposed names |
|---|---:|---:|
| Target selected, repeat positives | 4/5 | 5/5 |
| Target selected, both positive rounds | 7/10 | 10/10 |
| Exclusive selection within the five-skill group, both rounds | 3/10 | 8/10 |
| Unexpected target load, eligible negative controls | 1/4 | 0/5 |
| Inconclusive negative controls | 1 | 0 |

| Positive skill | Current target loads | Proposed target loads |
|---|---:|---:|
| `swiftui-expert-skill` | 1/2 | 2/2 |
| `swiftui-pro` | 2/2 | 2/2 |
| `swiftui-specialist` | 2/2 | 2/2 |
| `swift-concurrency` | 2/2 | 2/2 |
| `swift-concurrency-pro` | 0/2 | 2/2 |

The renamed layout and review skills each selected exclusively in both positive rounds.
The renamed concurrency review skill selected on both actor reviews. The original
concurrency review skill was absent on both positive reviews, so its negative control
without an observed load remained inconclusive. The diagnostic skill loaded unexpectedly
on the actor-review control under its original name and stayed inactive under its proposed
name. The unchanged SwiftUI specialist still overlapped with the renamed code-review skill
on the state-update task in both rounds.

These are observed activation rates for two small rounds. The comparison did not score
answer quality, and the original skill bodies still reference the original names.
The result supports a configurable installation-name feature for the layout, SwiftUI
review and concurrency review skills. The diagnostic name can be tested alongside the
review name. Keep the public identifiers stable until the human owner decides on migration
and the installer can preserve upstream resolution, patches and cross-skill references.

The human owner approved the four proposed names. The manifest now sets `installAs`
for `swiftui-view-patterns`, `swiftui-code-review`, `swift-concurrency-diagnostics`
and `swift-concurrency-review` on their original keys. The CLI continues to operate on those
canonical keys. See [local skill names](../../README.md#local-skill-names) for the installation
and patch workflow.

The first live run after global installation used the ten configured cases. Target selection
was 3/5 and exclusive selection was 2/5. Both concurrency positives selected their intended
skill exclusively, as did their corresponding negative controls when asked about the other
concurrency task. The SwiftUI review selected its target with the specialist. The layout and
state-update positives showed no load, leaving their negative controls inconclusive. There
were zero unexpected loads of the target on the three eligible controls. The globally installed
baseline before the rename had one of five expected loads. These runs differ from the
project-local matched experiment, and the sample is too small to establish a population rate.

## Next comparisons

Use the same small Swift project for both requests in each pair. Inspect the selected skill
and the resulting work before changing a public name.

- **SwiftUI** — implement a navigation split view, then review that view for defects.
  Compare the implementation and review skills with `swiftui-view-patterns` and
  `swiftui-code-review`. Keep the specialist for a separate state-update diagnosis.
- **Swift concurrency** — explain a specific Sendable error, then audit the same actor for
  correctness. Try `swift-concurrency-diagnostics` and `swift-concurrency-review`.
- **Tool names** — ask for offline Apple API lookup and Swift HTTP fixture playback without
  naming a tool, then repeat with the tool named. Preserve direct tool lookup in any proposed name.

## Documentation and authoring

| Skill | Scope | Recommendation |
|---|---|---|
| `documentation` | Engineering deliverables and HTTP endpoint docs | Test a README versus a tutorial. |
| `documentation-writer` | Diátaxis, how-to guides, CLI reference and explanations | Test CLI reference versus HTTP reference. The writer suffix alone gives no boundary. |
| `docs-sync-audit` | Compare existing docs with implementation | Test a stale README audit versus a rewrite. |
| `swift-docc` | Swift symbol comments, catalogs and local builds | Test a DocC tutorial versus a general tutorial. |
| `cupertino` | Offline Apple documentation lookup | Test lookup without the tool name. |
| `tkr-skill-writer` | Author and maintain agent skills | Test a SKILL.md change versus project documentation. The prefix is opaque. |

## SwiftUI implementation and review

| Skill | Scope | Recommendation |
|---|---|---|
| `swiftui-expert-skill` | Worked UI patterns and SwiftUI trace analysis | Test navigation implementation and trace diagnosis. Expert gives no task cue. |
| `swiftui-specialist` | State flow, identity and update performance | Test repeated view updates versus trace recording. |
| `swiftui-pro` | Existing code review with file and line findings | Test review versus writing the same view. Pro obscures the review role. |
| `swiftui-whats-new-27` | SDK 27 changes and migration errors | Keep the version qualifier for targeted requests. |
| `swiftui-chart3d-developer` | Three-dimensional Swift Charts | Keep the Chart3D cue. |
| `building-document-based-swiftui-applications` | DocumentGroup and file lifecycle | Keep the long but explicit app scope. |
| `app-resizability` | Window adaptation and device assumptions | Test app-wide window support versus a single layout. |

## Concurrency, data and tests

| Skill | Scope | Recommendation |
|---|---|---|
| `swift-concurrency` | Compiler diagnostics, callback conversion and Swift 6 migration | Test a Sendable error versus an audit. |
| `swift-concurrency-pro` | Concurrency correctness reviews and async API use | Test reviewing existing actor code. Pro alone does not distinguish diagnosis. |
| `coding-standards-enforcer` | Swift repository conventions for visionOS | Test a general Swift review outside visionOS. The name hides platform scope. |
| `kotlin-coroutines-flows` | Kotlin asynchronous work and Flow | Keep the language qualifier. |
| `swiftdata-pro` | SwiftData models and persistence | Keep the distinct framework cue. |
| `modernize-tests` | XCTest migration and existing suite improvements | Test migration versus new Swift tests. |
| `swift-testing-pro` | Author and review Swift Testing tests | Test a new suite versus modernising an existing one. |
| `replay` | Swift HTTP recording and stubbing | Test HAR fixture playback without the framework name. |

## Apple platforms and design

| Skill | Scope | Recommendation |
|---|---|---|
| `apple-appstore-reviewer` | iOS rejection risks | Keep the review role. |
| `apple-hig-designer` | iOS interface design | Test a Mac design request. Apple is broader than iOS. |
| `macos-design-guidelines` | Mac interface conventions | Keep the platform cue. |
| `macos-touch-gestures` | Touch alongside mouse input on Mac | Keep the input cue. |
| `watchos` | Watch apps, connectivity and complications | Test exact invocation and discovery on case-sensitive systems. Frontmatter says `watchOS`. |
| `ui-ux-pro-max` | Cross-platform styles, palettes and typography | Test platform-specific design versus visual exploration. |
| `app-icon-gen` | Create and repair layered icons | Test one icon versus a reusable template. |
| `app-icon-template-creator` | Extract reusable icon styles | Keep the template cue. |

## Accessibility and languages

| Skill | Scope | Recommendation |
|---|---|---|
| `ios-accessibility` | Broad accessibility implementation and testing | Test a general review versus a single label audit. |
| `accessibility-dynamic-type-specialist` | Dynamic Type label audit | Keep the specific criterion. |
| `accessibility-sufficient-contrast-specialist` | Contrast label audit | Keep the specific criterion. |
| `accessibility-voiceover-specialist` | VoiceOver label audit | Test VoiceOver implementation versus compliance review. |
| `localization` | Prepare user-facing Apple UI strings | Test a new label versus translating catalog entries. |
| `translation` | Translate a small set of known catalog keys | Test a single key. The name hides the Xcode scope. |
| `translation-coordinator` | Manage languages and whole String Catalogs | Test adding a language versus translating a key. |

## Intents, models and Siri

| Skill | Scope | Recommendation |
|---|---|---|
| `app-intents-specialist` | Implement or review App Intents and Shortcuts | Test intent creation versus Siri integration. |
| `app-intents-whats-new-27` | App Intents API changes across iOS 26 and 27 | Test an iOS 26 migration despite the suffix. |
| `foundation-models-specialist` | Apple FoundationModels, structured output and tools | Keep the framework cue. |
| `siri-app-integration` | Expose app capabilities to Siri | Keep the integration cue. |
| `siri-evaluations` | Evaluate Siri intent selection and parameters | Keep the evaluation cue. |

## Simulator and diagnostics

| Skill | Scope | Recommendation |
|---|---|---|
| `ios-simulator` | Manage devices and simctl state | Test installation alone versus a full UI check. |
| `ios-simulator-ui-flow` | Build, drive and verify a simulated app | Test an end-to-end interaction versus a command lookup. |
| `manzanero` | Inspect or control Apple devices from the CLI | Test physical device interaction without the tool name. |
| `debugging-instruments` | LLDB, memory graph and interactive profiling | Test graphical profiling versus trace export. |
| `xctrace` | Record and inspect traces on the command line | Test broad performance requests. The description also claims general optimisation. |
| `protocol-reverse-engineering` | Analyse network protocols and packet formats | Keep the protocol qualifier. |

## Build tools and development workflow

| Skill | Scope | Recommendation |
|---|---|---|
| `mise` | Development tool versions and task configuration | Keep the CLI name. |
| `formatting-build-output` | Format Swift and Xcode output with xcsift | Test log formatting versus diagnosing a failed build. |
| `using-tuist-generated-projects` | Daily work in generated Xcode projects | Keep the generator name. |
| `debug-generated-project` | Debug Tuist generation problems | Test a non-Tuist project. The generator is missing from the name. |
| `xcode-build-orchestrator` | Coordinate build performance improvement | Test a full optimisation cycle versus a single benchmark. |
| `xcode-build-benchmark` | Measure clean and incremental build times | Keep the measurement role. |
| `xcode-build-fixer` | Apply approved build speed improvements | Test a compilation failure. Fixer may suggest error repair. |
| `xcode-compilation-analyzer` | Compiler and type-checking hotspots | Keep the compilation focus. |
| `xcode-project-analyzer` | Build settings, phases and schemes | Test project configuration versus compiler diagnostics. |
| `spm-build-analysis` | Swift package dependencies and build overhead | Keep the package qualifier. |
| `audit-xcode-security-settings` | Xcode build hardening and analysis settings | Keep the security qualifier. |
| `adopt-c-bounds-safety` | C pointer annotations and bounds diagnostics | Keep the language and feature cues. |

## Android and multiplatform

| Skill | Scope | Recommendation |
|---|---|---|
| `android-ci-cd-release-playstore` | Android release pipelines and distribution | Keep the destination cue. |
| `android-clean-architecture` | Android and Kotlin Multiplatform module boundaries | Keep the architecture cue. |
| `android-gradle-build-logic` | Gradle conventions, plugins and toolchains | Keep the tool cue. |
| `compose-multiplatform-patterns` | Compose state and navigation across platforms | Test shared UI versus Android Material styling. |
| `mobile-android-design` | Android Material design and native UI | Keep the platform cue. |

## Spatial platform and presentation

| Skill | Scope | Recommendation |
|---|---|---|
| `visionos-agents` | Choose a visionOS specialist | Test a general platform question versus a known framework. |
| `visionos-design-guidelines` | Vision Pro interface conventions | Keep the platform cue. |
| `spatial-app-architecture` | Scene boundaries and state ownership | Test design of scene boundaries versus implementation. |
| `spatial-swiftui-developer` | SwiftUI scenes and RealityKit integration | Test scene layout versus entity behaviour. |
| `visionos-immersive-media-developer` | Spatial and immersive video | Keep the media qualifier. |
| `visionos-widgetkit-developer` | Spatial widgets | Keep the framework cue. |
| `shareplay-developer` | GroupActivities on visionOS | Test non-spatial SharePlay requests. The platform is implicit. |

## ARKit

| Skill | Scope | Recommendation |
|---|---|---|
| `arkit-visionos-developer` | Choose providers and configure sessions | Test multi-provider setup versus a known provider. |
| `arkit-camera-access-providers` | Camera frames and regions | Keep the camera qualifier. |
| `arkit-hand-tracking-provider` | Hand anchors and joint transforms | Keep the tracking target. |
| `arkit-reference-tracking-providers` | Image, object and marker tracking | Test barcode detection without the reference terminology. |
| `arkit-rendering-context-providers` | Light estimation and stereo properties | Test light estimation versus RealityKit lighting. |
| `arkit-spatial-tracking-providers` | World, plane and scene tracking | Test a plane anchor versus a reference image. |

## RealityKit and assets

| Skill | Scope | Recommendation |
|---|---|---|
| `realitykit-visionos-developer` | Select RealityKit workflows and set up entities | Test baseline entity setup versus custom systems. |
| `realitykit-animation-physics` | Animation, poses and physics | Keep the domain cues. |
| `realitykit-audio-spatial` | Spatial audio and playback | Keep the audio cue. |
| `realitykit-ecs-systems` | Custom components, systems and queries | Keep the ECS cue. |
| `realitykit-rendering-materials` | Rendering, lighting and materials | Test material configuration versus authoring a graph. |
| `shadergraph-editor` | Reality Composer Pro Shader Graph authoring | Keep the editor cue. |
| `usd-editor` | USD text editing and CLI workflows | Test a USDA edit versus runtime editing. |
| `usdkit-runtime-developer` | Edit USD stages in Swift at runtime | Keep the runtime cue. |
