import Foundation
import Testing
@testable import LaiaSkillsKit
import LaiaSkillsTestSupport

@Suite struct SkillTraceTests {
    let fixture: Fixture
    let roots: [URL]
    let answer = #"{"type":"item.completed","item":{"type":"agent_message","text":"read ~/.agents/skills/alpha/SKILL.md"}}"#
    let turn = #"{"type":"turn.completed"}"#
    let result = #"{"type":"result","subtype":"success","is_error":false}"#

    init() throws {
        fixture = try Fixture()
        roots = [fixture.url("home/.agents/skills"), fixture.url("home/.claude/skills")]
        for name in ["alpha", "beta"] {
            try fixture.skill("home/.agents/skills/\(name)", name: name)
            try fixture.symlink("home/.claude/skills/\(name)", to: "../../.agents/skills/\(name)")
        }
    }

    func command(_ line: String, code: Int = 0, skill: String = "alpha", text: String? = nil) throws -> String {
        let output = try text ?? fixture.read("home/.agents/skills/\(skill)/SKILL.md")
        let item: [String: Any] = ["type": "command_execution", "command": line,
                                   "aggregated_output": output, "exit_code": code]
        let data = try JSONSerialization.data(withJSONObject: ["type": "item.completed", "item": item])
        return String(decoding: data, as: UTF8.self)
    }

    func observe(_ agent: String, _ events: [String]) throws -> [String] {
        try SkillTrace.observed(agent: agent, output: events.joined(separator: "\n"), roots: roots)
    }

    @Test func codexReadsAreValidatedAgainstTheInstalledCopy() throws {
        let path = roots[0].appendingPathComponent("alpha/SKILL.md").path
        let beta = try command("rtk cat ~/.agents/skills/beta/SKILL.md", skill: "beta")
        for line in ["rtk head -n 40 \(path)", "/bin/zsh -lc \"rtk sed -n '1,120p' \(path)\"",
                     "/bin/bash -lc 'rtk proxy cat ~/.agents/skills/alpha/SKILL.md'"] {
            let read = try command(line)
            #expect(try observe("codex", [beta, read, read, answer, turn]) == ["alpha", "beta"])
        }
    }

    @Test func codexDoesNotCreditMentionsFailedCommandsOrOtherFiles() throws {
        let path = "~/.agents/skills/alpha/SKILL.md"
        let events = try [
            command("rtk echo \(path)"), command("rtk ls \(path)"), command("rtk grep name \(path)"),
            command("rtk cat \(path)", code: 1), command("rtk cat \(path)", skill: "beta"),
            command("cat ~/elsewhere/alpha/SKILL.md"),
            command("cat \(path)").replacingOccurrences(of: "item.completed", with: "item.started"),
            answer, turn,
        ]
        #expect(try observe("codex", events).isEmpty)
    }

    @Test func combinedDirectReadsRequireInstalledFrontmatterAndBody() throws {
        let skill = try fixture.read("home/.agents/skills/alpha/SKILL.md")
        let read = "rtk cat ~/.agents/skills/alpha/SKILL.md"
        let first = "/bin/zsh -lc '\(read); rtk cat Setup.md help.txt'"
        let last = "rtk cat Operations.md && \(read)"
        for event in try [command(first, text: skill + "Setup\nHelp"), command(last, text: "Operations\n" + skill)] {
            #expect(try observe("codex", [event, answer, turn]) == ["alpha"])
        }
        for output in [skill.replacingOccurrences(of: "# alpha", with: "# beta"),
                       skill.replacingOccurrences(of: "name: alpha", with: "name: beta"), "Setup\nHelp"] {
            let event = try command(first, text: output)
            #expect(throws: SkillTrace.Failure.invalid) { try observe("codex", [event, answer, turn]) }
        }
    }

    @Test func mixedOutputCannotVerifyANegativeCase() throws {
        let path = "~/.agents/skills/alpha/SKILL.md"
        for line in ["rtk ls && rtk cat \(path)", "rtk cat \(path) | rtk head -n 40",
                     "rtk cat \(path) ~/.agents/skills/beta/SKILL.md", "rtk cat \(path); echo Setup.md",
                     "rtk cat \(path); rtk cat ~/.agents/skills/beta/SKILL.md",
                     "rtk cat \(path); rtk cat $(echo Setup.md)"] {
            let mixed = try command(line)
            #expect(throws: SkillTrace.Failure.invalid) { try observe("codex", [mixed, answer, turn]) }
        }
    }

    @Test func claudeMatchesResultsByToolID() throws {
        let skill = #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"a","name":"Skill","input":{"skill":"alpha"}}]}}"#
        let path = roots[1].appendingPathComponent("beta/SKILL.md").path
        let read = #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"b","name":"Read","input":{"file_path":"\#(path)"}}]}}"#
        let ok = #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"b","content":"read"}]}}"#
        let failed = #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"a","is_error":true}]}}"#
        #expect(try observe("claude", [skill, read, ok, failed, result]) == ["beta"])
        let success = failed.replacingOccurrences(of: "true", with: "false")
        let body = #"{"type":"user","message":{"role":"user","content":"Base directory for this skill: ~/.claude/skills/alpha\n# Alpha"}}"#
        #expect(try observe("claude", [skill, success, body, result]) == ["alpha"])
        #expect(try observe("claude", [body, result]).isEmpty)
        #expect(throws: SkillTrace.Failure.self) { try observe("claude", [skill, ok, result]) }
    }

    @Test func incompleteOrFailedTracesCannotVerifyNegativeCases() throws {
        for events in [[answer], [turn], ["invalid", answer, turn], [answer, #"{"type":"turn.failed"}"#]] {
            #expect(throws: SkillTrace.Failure.self) { try observe("codex", events) }
        }
        #expect(throws: SkillTrace.Failure.self) {
            try observe("claude", [#"{"type":"result","subtype":"error_during_execution","is_error":true}"#])
        }
        #expect(throws: SkillTrace.Failure.provider) {
            try observe("claude", [#"{"type":"result","subtype":"success","is_error":true}"#])
        }
    }
}
