// What the mascot shows right now, from the state of the Claude Code sessions on this Mac.
import AppKit

enum SceneModel {
    static var mood: Mood = .idle
    static var moodSince = CACurrentMediaTime()

    static let verbs = ["Думаю", "Колдую", "Мастерю", "Кумекаю", "Шуршу", "Химичу", "Творю", "Варю",
                        "Мудрю", "Тружусь", "Сочиняю", "Пыхчу", "Корплю", "Строю"]

    static func label(_ tool: String?) -> String {
        switch Activity.from(tool: tool ?? "") {
        case .command: return "Команда"
        case .write: return "Пишет код"
        case .read: return "Читает"
        case .search: return "Ищет"
        case .web: return "Интернет"
        case .agent: return "Помощник"
        case .think: return "Думает"
        case .build: return "Инструмент"
        }
    }

    static func duration(_ s: Double) -> String {
        let s = Int(max(0, s))
        return s < 60 ? "\(s)с" : s < 3600 ? "\(s / 60)м \(s % 60)с" : "\(s / 3600)ч \(s % 3600 / 60)м"
    }

    static func short(_ s: String, _ n: Int) -> String { s.count > n ? String(s.prefix(n - 1)) + "…" : s }

    /// Builds the scene for this moment; `error` replaces the text when the data cannot be read.
    static func scene(_ st: Status?, error: String?) -> Scene {
        let now = Date().timeIntervalSince1970
        let sessions = st?.sessions ?? []
        let working = sessions.filter { $0.state == "working" }.sorted { $0.workStart ?? 0 > $1.workStart ?? 0 }
        let asking = sessions.filter { $0.state == "permission" }
        let attention = asking + sessions.filter { $0.state == "attention" }
        let justDone = sessions.filter { $0.state == "attention" }.filter { now - Double($0.edge ?? 0) < 45 }.max { ($0.edge ?? 0) < ($1.edge ?? 0) }
        let h = Calendar.current.component(.hour, from: Date())
        let night = h >= 23 || h < 6

        let m: Mood = st == nil ? .idle : !working.isEmpty ? .working : justDone != nil ? .done : !attention.isEmpty ? .waiting : .idle
        if m != mood { mood = m; moodSince = CACurrentMediaTime() }
        let t = CACurrentMediaTime() - moodSince

        switch m {
        case .working:
            let s = working[0]
            let secs = now - Double(s.workStart ?? Int(now))
            let dots = String(repeating: ".", count: Int(t * 2.5) % 4)
            let verb = verbs[((s.workStart ?? 0) + Int(t / 3.2) * 7) % verbs.count]
            var sub = "\(label(s.tool)) · \(duration(secs))"
            if working.count > 1 { sub += " · сессий: \(working.count)" }
            var sc = Scene(mood: .working, t: t, title: verb + dots, subtitle: sub)
            sc.activity = Activity.from(tool: s.tool ?? ""); sc.workSecs = secs
            return sc
        case .done:
            let s = justDone!
            let took = Double((s.edge ?? 0) - (s.workStart ?? 0))
            return Scene(mood: .done, t: t, title: "Готово!",
                         subtitle: (took > 0 && took < 86400 ? "за \(duration(took)) · " : "") + short(s.title, 30))
        case .waiting:
            if let a = asking.first { return Scene(mood: .waiting, t: t, title: "Нужно разрешение", subtitle: short(a.title, 36) + "") }
            return Scene(mood: .waiting, t: t, title: "Ждёт тебя",
                         subtitle: attention.count > 1 ? "сессий: \(attention.count) · \(short(attention[0].title, 26))" : short(attention[0].title, 36))
        case .idle:
            if let e = error, st == nil { return Scene(mood: .idle, t: t, title: "Нет связи", subtitle: e) }
            var sc = Scene(mood: .idle, t: t, title: night ? "Сплю" : "Готов", subtitle: night ? "zzz…" : "Жду задачу")
            sc.night = night
            return sc
        }
    }
}

/// Latest state, read by the view every frame.
final class Shared {
    static var status: Status?
    static var error: String?
}
