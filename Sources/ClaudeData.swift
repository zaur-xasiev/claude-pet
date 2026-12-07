// Reads what Claude Code is doing on this Mac, from its own files (no network, no account access):
//   ~/.claude/sessions/<pid>.json         running sessions: name, status busy / idle, ...
//   ~/.claude/projects/*/<id>.jsonl       transcripts: the tool in use right now
//   ~/.claude/projects/*/<id>/subagents/  transcripts of helpers (subagents) while they work
// Works for the Claude desktop app (Code tab) and for `claude` in a terminal.
import Foundation

enum ClaudeData {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let claudeDir = home.appendingPathComponent(".claude")
    private static var transcripts: [String: URL] = [:]
    private static var lastStatus: [String: String] = [:]
    private static var finishedAt: [String: Int] = [:]
    private static var factsCache: [String: (Date, Facts)] = [:]

    /// Facts of a transcript, re-read only when the file changed.
    static func facts(_ url: URL) -> Facts {
        let m = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
        if let c = factsCache[url.path], c.0 == m { return c.1 }
        let f = Facts.read(url)
        factsCache[url.path] = (m, f)
        return f
    }

    static func load() -> Status {
        let fm = FileManager.default
        let now = Int(Date().timeIntervalSince1970)
        var out: [Session] = []
        let files = (try? fm.contentsOfDirectory(at: claudeDir.appendingPathComponent("sessions"), includingPropertiesForKeys: nil)) ?? []
        for f in files where f.pathExtension == "json" {
            guard let d = try? Data(contentsOf: f),
                  let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let sid = j["sessionId"] as? String else { continue }
            if let pid = (j["pid"] as? NSNumber)?.int32Value, kill(pid, 0) != 0 { continue }   // not running any more
            var status = j["status"] as? String ?? "idle"
            var tool: String?
            var facts: Facts?
            if let t = transcript(sid) {
                facts = Self.facts(t)
                if status == "busy" { tool = currentTool(t) }
                if helpersWorking(t) { status = "busy"; tool = "Agent" }
            }
            // A turn that just ended: the mascot celebrates for a moment.
            if lastStatus[sid] == "busy" && status == "idle" { finishedAt[sid] = now }
            lastStatus[sid] = status
            let ms = (j["statusUpdatedAt"] as? NSNumber)?.intValue ?? 0
            let state: String
            switch status {
            case "busy": state = "working"
            case "idle": state = finishedAt[sid].map { now - $0 < 45 } == true ? "attention" : "idle"
            default: state = "permission"
            }
            let bridge = j["bridgeSessionId"] as? String
            out.append(Session(id: sid, title: j["name"] as? String ?? "Claude", state: state, tool: tool,
                               workStart: ms > 0 ? ms / 1000 : nil, edge: finishedAt[sid],
                               url: bridge.map { "https://claude.ai/code/\($0)" }, facts: facts))
        }
        return Status(sessions: out, localOpen: !out.isEmpty)
    }

    /// The transcript of a session: ~/.claude/projects/<any project>/<session id>.jsonl
    static func transcript(_ sid: String) -> URL? {
        if let u = transcripts[sid] { return u }
        let projects = claudeDir.appendingPathComponent("projects")
        for p in (try? FileManager.default.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil)) ?? [] {
            let u = p.appendingPathComponent(sid + ".jsonl")
            if FileManager.default.fileExists(atPath: u.path) { transcripts[sid] = u; return u }
        }
        return nil
    }

    /// Name of the last tool Claude called ("" while it is thinking or writing text).
    static func currentTool(_ url: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        try? h.seek(toOffset: size > 200_000 ? size - 200_000 : 0)
        guard let data = try? h.readToEnd(), let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) else { return nil }
        for line in text.split(separator: "\n").reversed() {
            guard let j = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  j["type"] as? String == "assistant",
                  let m = j["message"] as? [String: Any] else { continue }
            let content = m["content"] as? [[String: Any]] ?? []
            return content.last { $0["type"] as? String == "tool_use" }?["name"] as? String ?? ""
        }
        return nil
    }

    /// Helpers (subagents) of this session wrote to their transcripts in the last 20 seconds.
    static func helpersWorking(_ url: URL) -> Bool {
        let dir = url.deletingPathExtension().appendingPathComponent("subagents")
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.contains { f in
            guard f.pathExtension == "jsonl",
                  let d = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { return false }
            return Date().timeIntervalSince(d) < 20
        }
    }
}
