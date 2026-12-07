// What a session is actually doing right now, read from the end of its transcript:
// the command and its description, the file being edited (and how many times), what it searches for,
// the current plan step, a fresh error, test results, your last request. The pet's lines are made from these.
import Foundation

struct Facts {
    var kind = ""        // bash | edit | read | grep | web | agent | "" (thinking / other)
    var act = ""         // what it does, in words (command description, pattern, query…)
    var file = ""        // file name being edited / read
    var edits = 0        // edits to that file in this turn
    var calls = 0        // tool calls in this turn
    var step = ""        // current plan step
    var stepNo = 0, steps = 0
    var lastDone = ""    // last finished plan step
    var err = ""         // what failed (in the last minute)
    var errAt = 0.0      // when (unix seconds)
    var passed = 0, failed = 0
    var prompt = ""      // your last request, short

    init() {}

    init(_ d: [String: Any]) {
        func s(_ k: String) -> String { d[k] as? String ?? "" }
        func i(_ k: String) -> Int { (d[k] as? NSNumber)?.intValue ?? 0 }
        kind = s("kind"); act = s("act"); file = s("file"); step = s("step"); lastDone = s("lastDone")
        err = s("err"); prompt = s("prompt")
        edits = i("edits"); calls = i("calls"); stepNo = i("stepNo"); steps = i("steps"); passed = i("passed"); failed = i("failed")
        errAt = (d["errAt"] as? NSNumber)?.doubleValue ?? 0
    }

    var dict: [String: Any] {
        ["kind": kind, "act": act, "file": file, "edits": edits, "calls": calls, "step": step, "stepNo": stepNo,
         "steps": steps, "lastDone": lastDone, "err": err, "errAt": errAt, "passed": passed, "failed": failed, "prompt": prompt]
    }

    var freshError: Bool { !err.isEmpty && Date().timeIntervalSince1970 - errAt < 90 }

    static func short(_ s: String, _ n: Int = 38) -> String {
        let t = s.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        guard t.count > n else { return t }
        var cut = String(t.prefix(n - 1))
        if let sp = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: sp) > n / 2 { cut = String(cut[..<sp]) }
        return cut.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters)) + "…"
    }

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()

    /// Reads the last ~300 KB of a transcript.
    static func read(_ url: URL) -> Facts {
        var f = Facts()
        guard let h = try? FileHandle(forReadingFrom: url) else { return f }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        try? h.seek(toOffset: size > 300_000 ? size - 300_000 : 0)
        guard let data = try? h.readToEnd() else { return f }
        let text = String(decoding: data, as: UTF8.self)
        var plan: [(String, String)] = []
        var editCount: [String: Int] = [:]
        var pending: [String: String] = [:]                    // tool_use id -> what it was, for errors

        func applyPlan(_ input: [String: Any]) {
            if let items = input["items"] as? [[String: Any]] ?? input["todos"] as? [[String: Any]] {
                plan = items.map { ($0["content"] as? String ?? "", $0["status"] as? String ?? "pending") }
                return
            }
            func setStatus(_ i: Int, _ s: String) { if i >= 0 && i < plan.count { plan[i].1 = s } }
            if input["advance"] as? Bool == true, let cur = plan.firstIndex(where: { $0.1 == "in_progress" }) {
                setStatus(cur, "completed")
                if let next = plan.indices.first(where: { $0 > cur && plan[$0].1 == "pending" }) { setStatus(next, "in_progress") }
            }
            for n in input["done"] as? [NSNumber] ?? [] { setStatus(n.intValue - 1, "completed") }
            if let n = (input["start"] as? NSNumber)?.intValue {
                for i in plan.indices where plan[i].1 == "in_progress" { plan[i].1 = "pending" }
                setStatus(n - 1, "in_progress")
            }
        }

        for line in text.split(separator: "\n").dropFirst() {
            guard let j = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let m = j["message"] as? [String: Any] else { continue }
            let type = j["type"] as? String
            let at = (j["timestamp"] as? String).flatMap { iso.date(from: $0) }?.timeIntervalSince1970 ?? 0
            if type == "user" {
                // Your own message starts a new turn.
                var said: String?
                if let s = m["content"] as? String { said = s }
                else if let c = m["content"] as? [[String: Any]] {
                    if c.contains(where: { $0["type"] as? String == "tool_result" }) {
                        for r in c where r["type"] as? String == "tool_result" {
                            let what = pending[r["tool_use_id"] as? String ?? ""] ?? ""
                            if r["is_error"] as? Bool == true { f.err = what; f.errAt = at; continue }
                            var out = r["content"] as? String ?? ""
                            if out.isEmpty, let parts = r["content"] as? [[String: Any]] { out = parts.compactMap { $0["text"] as? String }.joined(separator: " ") }
                            Facts.tests(out, &f)
                        }
                    } else {
                        said = c.first { $0["type"] as? String == "text" }?["text"] as? String
                    }
                }
                if let s = said?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty, !s.hasPrefix("<"), !s.hasPrefix("Caveat"), s.count <= 140,
                   j["isMeta"] as? Bool != true {
                    f.prompt = short(s, 34); f.calls = 0; editCount = [:]; f.passed = 0; f.failed = 0
                }
                continue
            }
            guard type == "assistant", let content = m["content"] as? [[String: Any]] else { continue }
            for c in content where c["type"] as? String == "tool_use" {
                let name = c["name"] as? String ?? "", input = c["input"] as? [String: Any] ?? [:]
                let id = c["id"] as? String ?? ""
                f.calls += 1
                func base(_ k: String) -> String { ((input[k] as? String) ?? "").split(separator: "/").last.map(String.init) ?? "" }
                switch name {
                case "Bash":
                    let d = input["description"] as? String ?? ""
                    let cmd = (input["command"] as? String ?? "").split(separator: "\n").first.map(String.init) ?? ""
                    f.kind = "bash"; f.act = short(d.isEmpty ? cmd : d); f.file = ""
                    pending[id] = f.act
                case "Edit", "Write", "MultiEdit", "NotebookEdit":
                    let file = base(input["file_path"] != nil ? "file_path" : "notebook_path")
                    editCount[file, default: 0] += 1
                    f.kind = "edit"; f.file = file; f.edits = editCount[file] ?? 1; f.act = ""
                    pending[id] = file
                case "Read":
                    f.kind = "read"; f.file = base("file_path"); f.act = ""; pending[id] = f.file
                case "Grep", "Glob":
                    f.kind = "grep"; f.act = short(input["pattern"] as? String ?? "", 26); f.file = ""; pending[id] = f.act
                case "WebSearch":
                    f.kind = "web"; f.act = short(input["query"] as? String ?? "", 30); pending[id] = f.act
                case "WebFetch":
                    f.kind = "web"; f.act = URL(string: input["url"] as? String ?? "")?.host ?? ""; pending[id] = f.act
                case "Agent", "Task":
                    f.kind = "agent"; f.act = short(input["description"] as? String ?? "", 32); pending[id] = f.act
                case "TodoWrite", "mcp__ccd_turn__update_plan":
                    applyPlan(input)
                default:
                    pending[id] = name
                }
            }
        }
        if let cur = plan.firstIndex(where: { $0.1 == "in_progress" }) {
            f.step = short(plan[cur].0, 34); f.stepNo = cur + 1; f.steps = plan.count
        }
        if let done = plan.lastIndex(where: { $0.1 == "completed" }) { f.lastDone = short(plan[done].0, 34) }
        return f
    }

    /// "12 passed, 2 failed" (pytest, jest, vitest, go, swift…) in a command's output.
    static func tests(_ out: String, _ f: inout Facts) {
        guard out.count < 400_000 else { return }
        func num(_ pattern: String) -> Int? {
            guard let r = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let m = r.firstMatch(in: out, range: NSRange(out.startIndex..., in: out)),
                  let g = Range(m.range(at: 1), in: out) else { return nil }
            return Int(out[g])
        }
        let p = num("(\\d+) (?:tests? )?passed") ?? num("(\\d+) passing")
        let x = num("(\\d+) (?:tests? )?failed") ?? num("(\\d+) failing")
        if p != nil || x != nil { f.passed = p ?? 0; f.failed = x ?? 0 }
    }
}
