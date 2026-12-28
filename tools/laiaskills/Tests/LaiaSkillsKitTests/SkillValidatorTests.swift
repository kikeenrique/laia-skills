import Foundation
import Testing
@testable import LaiaSkillsKit
import LaiaSkillsTestSupport

@Suite struct SkillValidatorTests {
    let setup: SkillsRepoFixture
    let skill = "first-party/alpha/skills/alpha"

    init() throws {
        setup = try SkillsRepoFixture()
        try setup.publishAlpha()
    }

    func write(_ path: String, _ content: String) throws {
        try setup.fixture.write("repo/\(path)", content)
    }

    func errors() -> [String] { SkillValidator.run(repo: setup.repo).errors }

    @Test func aCompleteRepoIsValid() throws {
        try write("\(skill)/agents/openai.yaml", """
        interface:
          display_name: Alpha
          short_description: "Test: skill"
          icon_small: ./icon.png
          brand_color: "#A1b2C3"
        """)
        try write("\(skill)/references/a b.md", "[up](../SKILL.md#alpha) [site](https://example.com) [here](#x) ![icon](<../icon.png> \"t\")")
        try write("README.md", "[alpha](\(skill)/SKILL.md) [encoded](\(skill)/references/a%20b.md)")
        let report = SkillValidator.run(repo: setup.repo)
        #expect(report.errors == [])
        #expect(report.warnings == [])
        // README, SKILL, its link and the reference.
        #expect(report.skills == 1 && report.markdownFiles == 4)
    }

    @Test(arguments: [
        ("no frontmatter", "missing YAML frontmatter"),
        ("---\nname: alpha\n", "invalid YAML frontmatter delimiter"),
        ("---\nname: [alpha\n---\n", "invalid YAML frontmatter:"),
        ("---\n- alpha\n---\n", "must be a YAML mapping"),
        ("---\nname: 12\ndescription: A.\n---\n", "missing string frontmatter field `name`"),
        ("---\nname: beta\ndescription: A.\n---\n", "`beta` must match folder `alpha`"),
        ("---\nname: Al--pha\ndescription: A.\n---\n", "lowercase hyphen-case"),
        ("---\nname: alpha\ndescription: ' '\n---\n", "missing string frontmatter field `description`"),
        ("---\nname: alpha\ndescription: Use <b>.\n---\n", "angle brackets"),
        ("---\nname: alpha\ndescription: \(String(repeating: "a", count: 1025))\n---\n", "too long (1025, max 1024)"),
        ("---\nname: alpha\ndescription: A.\nversion: 1\n---\n", "unexpected frontmatter keys: version"),
        ("---\nname: alpha\ndescription: A.\n---\n\nTodo: finish\n", "SKILL.md:6: unresolved TODO marker"),
        ("---\nname: alpha\ndescription: A.\n---\n[x](gone.md)\n", "broken local Markdown link: gone.md"),
    ])
    func brokenSkillsAreReported(_ content: String, _ expected: String) throws {
        try write("\(skill)/SKILL.md", content)
        #expect(errors().contains { $0.contains(expected) }, "\(errors())")
    }

    @Test func agentSpecificKeysFailOnlyWhenStrict() throws {
        try write("\(skill)/SKILL.md", "---\nname: alpha\ndescription: A.\nallowed-tools: Read\n---\n")
        let report = SkillValidator.run(repo: setup.repo)
        #expect(report.isValid && report.warnings.count == 1)
        #expect(!SkillValidator.run(repo: setup.repo, strict: true).isValid)
    }

    @Test(arguments: [
        ("interface: [", "invalid YAML:"),
        ("policy: {}", "missing mapping field `interface`"),
        ("extra: 1\ninterface: {display_name: A, short_description: B}", "unexpected top-level keys: extra"),
        ("interface: {display_name: A, size: 1}", "unexpected interface keys: size"),
        ("interface: {display_name: A}", "`interface.short_description`"),
        ("interface: {brand_color: red}", "#RRGGBB"),
        ("interface: {default_prompt: ''}", "`interface.default_prompt` must be"),
        ("interface: {icon_small: icon.png}", "starting with `./`"),
        ("interface: {icon_small: ./../icon.png}", "cannot contain `..`"),
        ("interface: {icon_large: ./gone.png}", "missing asset: ./gone.png"),
        ("interface: {icon_large: ./SKILL.md}", "PNG, SVG, JPEG, or WebP"),
    ])
    func brokenSidecarsAreReported(_ content: String, _ expected: String) throws {
        try write("\(skill)/agents/openai.yaml", content)
        #expect(errors().contains { $0.contains(expected) }, "\(errors())")
    }

    @Test(arguments: [
        ("first-party/alpha/.claude-plugin/plugin.json", "{", "invalid JSON"),
        ("first-party/alpha/.claude-plugin/plugin.json", "[]", "must be a JSON object"),
        ("first-party/alpha/.claude-plugin/plugin.json", #"{"name": "beta", "version": "1.0"}"#, "`beta` must match folder"),
        ("first-party/alpha/.claude-plugin/plugin.json", #"{"name": "alpha", "version": "1.0"}"#, "not valid semver"),
        ("first-party/alpha/.claude-plugin/plugin.json", #"{"name": "alpha", "version": "1.0.0-rc.1"}"#, "field `description`"),
        (".claude-plugin/marketplace.json", "{}", "`plugins` array"),
        (".claude-plugin/marketplace.json", #"{"plugins": [{"name": "gone"}]}"#, "plugin `alpha` not listed"),
        (".claude-plugin/marketplace.json", #"{"plugins": [{"name": "gone"}]}"#, "unknown plugin `gone`"),
        (".claude-plugin/marketplace.json", #"{"plugins": [{"name": "alpha", "skills": ["./x"]}]}"#, "missing skill path `./x`"),
        ("README.md", "Nothing here.", "missing skill link to first-party/alpha/skills/alpha/SKILL.md"),
        ("tools/config/recheck.json", #"{"agent": "b", "commands": {"a": ["x"]}, "timeoutMinutes": 0}"#, "containing \"{prompt}\""),
        ("tools/config/recheck.json", #"{"agent": "b", "commands": {"a": ["x"]}, "timeoutMinutes": 0}"#, "agent `b` has no command"),
        ("tools/config/recheck.json", #"{"agent": "b", "commands": {}, "timeoutMinutes": true}"#, "positive integer"),
        ("tools/config/agents.json", #"{"hub": {"path": ""}, "mirrors": {}}"#, "`hub` needs a non-empty string `path`"),
        ("tools/config/agents.json", #"{"hub": {"path": "~/a"}, "mirrors": {"c": {"path": "~/c", "x": 1}}}"#, "`mirrors.c`: unexpected keys: x"),
        ("tools/config/agents.json", #"{"hub": {"path": "~/a"}}"#, "needs a `mirrors` object"),
    ])
    func brokenConfigsAreReported(_ file: String, _ content: String, _ expected: String) throws {
        try write(file, content)
        #expect(errors().contains { $0.contains(expected) }, "\(errors())")
    }

    @Test(arguments: [
        (#""Bad": {"source": "first-party"}"#, "`Bad` must be lowercase hyphen-case"),
        (#""x": {}"#, "`x` needs a string `source`"),
        (#""x": {"source": "first-party"}"#, "`x` is not a first-party skill"),
        (#""x": {"source": "elsewhere"}"#, "invalid source `elsewhere`"),
        (#""x": {"source": "third-party/gone"}"#, "is not a submodule path"),
        (#""x": {"source": "third-party/o__beta", "extra": 1}"#, "`x`: unexpected keys: extra"),
        (#""x": {"source": "third-party/o__beta", "disabled": false}"#, "disabled must be true"),
        (#""x": {"source": "third-party/o__beta", "disabled": 1}"#, "disabled must be true"),
        (#""x": {"source": "third-party/o__beta", "installAs": "alpha"}"#, "conflicts with `alpha`"),
        (#""x": {"source": "third-party/o__beta", "installAs": "No"}"#, "installAs must be"),
        (#""x": {"source": "third-party/o__beta", "path": 1}"#, "path must be a string"),
        (#""x": {"source": "third-party/o__beta", "skipMirrors": []}"#, "skipMirrors must be"),
    ])
    func brokenManifestEntriesAreReported(_ entry: String, _ expected: String) throws {
        try write("skills.json", #"{"skills": {"alpha": {"source": "first-party"}, \#(entry)}}"#)
        #expect(errors().contains { $0.contains(expected) }, "\(errors())")
    }

    @Test func unlistedSkillsWarnAndRepeatedPluginsFail() throws {
        try write("skills.json", #"{"claudePlugins": ["a@b", "a@b"], "skills": {}}"#)
        let report = SkillValidator.run(repo: setup.repo)
        #expect(report.errors.count == 1 && report.errors[0].contains("claudePlugins"))
        #expect(report.warnings.count == 1 && report.warnings[0].contains("`alpha` is not listed"))
    }
}
