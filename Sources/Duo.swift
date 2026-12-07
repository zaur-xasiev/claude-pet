// Several sessions at once: one smaller helper per extra working session.
// The big one hands out the tasks and they chat in comic bubbles, with moods.
// Also says "done" (with your name), nudges when a session waits for you, and the odd
// night / morning / Friday remark.
import AppKit

final class Duo {
    struct Helper {
        let id: String
        var title: String
        var tool: String?
        var state: String
        var since: Double                 // when it came on stage
        var leaveAt: Double? = nil        // runs off at this time
        var x: CGFloat = 0                // current stage x (eased towards its slot)
    }
    struct Line {                                   // who: "" = the big one, "pop" = the little one that pops in, else helper / figure id
        let who: String; let text: String; let mood: PetMood
        var pic: String? = nil                      // a dream: thought cloud with this picture
        var popEnd = false                          // the little one runs off after this line
    }

    static let k: CGFloat = 0.62                  // helper size
    static let firstX: CGFloat = 250              // stage x of the first helper
    static let gap: CGFloat = 150                 // between helpers (shrinks near the screen edge)
    static let runOut = 1.6

    var helpers: [Helper] = []
    var queue: [Line] = []
    var current: (line: Line, start: Double, dur: Double)?
    var moods: [String: (PetMood, Double)] = [:]  // who -> mood until
    var nextChat = 0.0
    var lastPair = -1
    var spacing = Duo.gap
    /// Figures of an idle scene that may talk (besides the big one and the helpers).
    var extras: Set<String> = []
    /// Where each speaker's head is this frame (view points), filled while drawing.
    var heads: [String: CGPoint] = [:]

    // Session watching (done lines, permission nudges, time-of-day remarks)
    private var lastState: [String: String] = [:]
    private var askingSince: [String: Double] = [:]
    private var nudged: [String: Double] = [:]
    private var nextRemark = 0.0
    private var morningDay = ""
    // Real work, for lines made from it (see Talk)
    private var seen: [String: Facts] = [:]
    private var nextSolo = 0.0
    /// The last session that worked and what it did, for idle remarks.
    var lastFacts: Facts?
    var lastTitle = ""

    var active: Bool { !helpers.isEmpty }
    /// The little one that pops in when the big one works alone and daydreams (or brags).
    var pop: (start: Double, leave: Double?)?
    static let popX: CGFloat = 215, popK: CGFloat = 0.5

    /// Your first name, from this Mac's account (stays on this Mac).
    static let name: String = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
    static func named(_ with: String, _ without: String) -> String { name.isEmpty ? without : with.replacingOccurrences(of: "{N}", with: name) }

    static func short(_ s: String) -> String {
        let w = s.split(separator: " ").prefix(3).joined(separator: " ")
        return w.count > 18 ? String(w.prefix(17)) + "…" : w
    }

    func reset() { helpers = []; queue = []; current = nil; moods = [:]; extras = []; pop = nil }

    func say(_ who: String, _ text: String, _ mood: PetMood = .none) { queue.append(Line(who: who, text: text, mood: mood)) }
    var quiet: Bool { current == nil && queue.isEmpty }

    static func duration(_ l: Line) -> Double { max(2.6, 1.1 + Double(l.text.count) * 0.065) }
    var queueTime: Double {
        queue.reduce(0) { $0 + Duo.duration($1) } + (current.map { max(0, $0.dur) } ?? 0)
    }

    /// Follows the sessions: helpers come for extra working sessions and go when theirs is done.
    func update(_ st: Status?, now: Double, enabled: Bool) {
        guard enabled, let st else { reset(); return }
        let byId = Dictionary(st.sessions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let working = st.sessions.filter { $0.state == "working" }.sorted { $0.workStart ?? 0 > $1.workStart ?? 0 }
        let main = working.first
        let busy = st.sessions.filter { ($0.state == "working" || $0.state == "permission") && $0.id != main?.id }

        // Gone or finished: says so and runs off.
        for i in helpers.indices where helpers[i].leaveAt == nil {
            let h = helpers[i]
            guard !busy.contains(where: { $0.id == h.id }) else { continue }
            if h.id == main?.id { helpers[i].leaveAt = now; continue }        // its session became the big one's
            if byId[h.id]?.state == "attention" {
                let p = Duo.helperDone.randomElement()!
                say(h.id, p.0, .happy); say("", Duo.named(p.1, p.2), .happy)
            } else {
                say(h.id, "Всё, я побежал!", .none)
            }
            helpers[i].leaveAt = now + queueTime
        }
        // Still working: keep the title and tool fresh; asking for permission gets a line.
        for i in helpers.indices where helpers[i].leaveAt == nil {
            guard let s = byId[helpers[i].id] else { continue }
            if s.state == "permission" && helpers[i].state != "permission" {
                let p = Duo.permission.randomElement()!
                say(helpers[i].id, p.0, .tired); say("", Duo.named(p.1, p.2), .none)
            }
            helpers[i].title = s.title; helpers[i].tool = s.tool; helpers[i].state = s.state
        }
        // New working sessions: a helper each, and the big one hands out the task.
        // (One that only waits for permission brings no helper; a helper already on stage stays while it asks.)
        if let main {
            for s in busy where s.state == "working" && !helpers.contains(where: { $0.id == s.id && $0.leaveAt == nil }) {
                var h = Helper(id: s.id, title: s.title, tool: s.tool, state: s.state, since: now)
                h.x = 100
                helpers.append(h)
                let g = Duo.greet.randomElement()!
                say("", g.0.replacingOccurrences(of: "{B}", with: Duo.short(s.title)).replacingOccurrences(of: "{A}", with: Duo.short(main.title)))
                say(s.id, g.1, g.2)
                nextChat = max(nextChat, now + 8)
            }
        }

        // The big one's own session finished: "Done, <name>! Check it".
        for s in st.sessions {
            let was = lastState[s.id]
            if was == "working" && s.state == "attention" && !helpers.contains(where: { $0.id == s.id }) {
                let took = Double((s.edge ?? 0) - (s.workStart ?? 0))
                let l = took > 30 * 60 ? Duo.doneLong.randomElement()! : Duo.done.randomElement()!
                say("", Talk.done(s.facts) ?? Duo.named(l.0, l.1), .happy)
                if let h = helpers.first(where: { $0.leaveAt == nil }) {
                    say(h.id, ["Наконец-то!", "Я помогал, если что", "А я свой ещё раньше", "Хвастун", "Проверь дважды, он любит ошибаться", "Ну хоть что-то"].randomElement()!, .proud)
                }
            }
            lastState[s.id] = s.state
        }
        // A session waits for you for over a minute: knock on the screen (again every 2 minutes).
        let asking = Set(st.sessions.filter { $0.state == "permission" }.map(\.id))
        askingSince = askingSince.filter { asking.contains($0.key) }
        for id in asking {
            let since = askingSince[id] ?? now
            askingSince[id] = since
            if now - since > 60, now - (nudged[id] ?? 0) > 120, quiet {
                let l = Duo.nudge.randomElement()!
                say("", Duo.named(l.0, l.1), .tired)
                if let h = helpers.first(where: { $0.leaveAt == nil }) {
                    say(h.id, ["Может, он обедает?", "Нажми за него, шеф", "Он нас игнорирует", "Давай громче!"].randomElement()!, .none)
                }
                nudged[id] = now
            }
        }
        // Real events in the sessions on stage: errors, tests, plan steps, the same file again.
        let staying0 = helpers.filter { $0.leaveAt == nil }
        for s in st.sessions {
            guard let f = s.facts else { continue }
            defer { seen[s.id] = f }
            if s.state == "working" { lastFacts = f; lastTitle = s.title }
            let me: String
            if s.id == main?.id { me = "" } else if staying0.contains(where: { $0.id == s.id }) { me = s.id } else { continue }
            let other = me.isEmpty ? staying0.randomElement()?.id : ""
            if queueTime < 6 {
                for l in Talk.events(old: seen[s.id], new: f, me: me, other: other) { queue.append(l) }
            }
        }

        // Time of day, while working.
        if main != nil, quiet, now >= nextRemark {
            let d = Date(), cal = Calendar.current
            let h = cal.component(.hour, from: d), wd = cal.component(.weekday, from: d)
            let day = "\(cal.component(.year, from: d))-\(cal.ordinality(of: .day, in: .year, for: d) ?? 0)"
            let helper = helpers.first { $0.leaveAt == nil }?.id
            if h >= 5 && h < 12 && morningDay != day {
                morningDay = day
                say("", Duo.named("Доброе утро, {N}! Кофе есть?", "Доброе утро! Кофе есть?"), .happy)
                if let helper { say(helper, "Я уже третью пью", .proud) }
                nextRemark = now + 600
            } else if h >= 23 || h < 5 {
                say("", Duo.named("{N}, может спать? Код подождёт", "Может спать? Код подождёт"), .tired)
                if let helper { say(helper, "Он не подождёт…", .tired) }
                nextRemark = now + 900
            } else if wd == 6 && h >= 16 {
                say("", "Только не деплой в пятницу!", .angry)
                if let helper { say(helper, "Поздно…", .tired) }
                nextRemark = now + 1800
            } else { nextRemark = now + 300 }
        }

        tidy(now)

        // Every 20 seconds or so, a bit of banter.
        let staying = helpers.filter { $0.leaveAt == nil }
        if quiet && !staying.isEmpty && now >= nextChat, Double.random(in: 0...1) < 0.8, let t = factLine(st, main: main, staying: staying, now: now) {
            for l in t { queue.append(l) }
            nextChat = now + Double.random(in: 7...12)
        }
        if quiet && !staying.isEmpty && now >= nextChat {
            var i = Int.random(in: 0..<Duo.pairs.count)
            if i == lastPair { i = (i + 1) % Duo.pairs.count }
            lastPair = i
            let p = Duo.pairs[i], h = staying.randomElement()!.id
            if p.helperFirst { say(h, p.a, p.am); say("", p.b, p.bm) } else { say("", p.a, p.am); say(h, p.b, p.bm) }
            nextChat = now + Double.random(in: 7...12)
        }
        // Alone at work: talks to itself, daydreams — and the little one pops in to spoil it.
        if let main, staying.isEmpty, quiet, pop == nil, now >= nextSolo {
            if nextSolo > 0 {
                let r = Double.random(in: 0...1)
                var t: [Line] = []
                if r < 0.35 { t = Talk.dream() }
                else if let f = main.facts { t = Talk.about(f, title: main.title, minutes: minutes(main, now), me: "", other: r < 0.75 ? "pop" : nil) }
                if t.isEmpty { t = Talk.dream() }
                if t.contains(where: { $0.who == "pop" }) { t[t.count - 1].popEnd = true }
                queue += t
            }
            nextSolo = now + queueTime + Double.random(in: 7...12)
        } else if main == nil { nextSolo = 0 }
    }

    private func minutes(_ s: Session, _ now: Double) -> Int { s.workStart.map { Int(now - Double($0)) / 60 } ?? 0 }

    /// A remark about one of the sessions on stage, with a reply from someone else on stage.
    private func factLine(_ st: Status, main: Session?, staying: [Helper], now: Double) -> [Line]? {
        var who: [(Session, String, String)] = []
        if let main, main.facts != nil { who.append((main, "", staying.randomElement()!.id)) }
        for h in staying { if let s = st.sessions.first(where: { $0.id == h.id }), s.facts != nil { who.append((s, h.id, "")) } }
        guard let (s, me, other) = who.randomElement() else { return nil }
        let t = Talk.about(s.facts!, title: s.title, minutes: minutes(s, now), me: me, other: other)
        return t.isEmpty ? nil : t
    }

    func tidy(_ now: Double) {
        helpers.removeAll { h in h.leaveAt.map { now > $0 + Duo.runOut } ?? false }
        queue.removeAll { l in !l.who.isEmpty && l.who != "pop" && !extras.contains(l.who) && !helpers.contains { $0.id == l.who } }
        if let c = current, now - c.start > c.dur {
            if c.line.popEnd, pop != nil { pop?.leave = now }
            current = nil
        }
        if let p = pop, let l = p.leave, now > l + 0.8 { pop = nil }
        if current == nil, !queue.isEmpty {
            let l = queue.removeFirst()
            if l.who == "pop" && pop == nil { pop = (now, nil) }
            current = (l, now, Duo.duration(l))
            if l.mood != .none { moods[l.who] = (l.mood, now + Duo.duration(l) + 2) }
        }
    }

    func mood(_ who: String, _ now: Double) -> PetMood {
        guard let m = moods[who], now < m.1 else { return .none }
        return m.0
    }

    /// Stage units the helpers need to the right of the big one.
    func neededUnits() -> CGFloat { Duo.firstX + CGFloat(max(helpers.count, 1)) * Duo.gap + 20 }

    /// Draws the helpers and the speech bubble. `b` is the mascot strip of the view (flipped).
    func draw(_ c: CGContext, _ b: CGRect, view: CGRect, now: Double) {
        let s = Renderer.stageScale(b)
        let maxUnits = (view.width - Renderer.stageOrigin(b).x) / s
        spacing = helpers.count > 1 ? min(Duo.gap, max(85, (maxUnits - Duo.firstX - 140) / CGFloat(helpers.count - 1))) : Duo.gap
        var slot = 0
        for i in helpers.indices {
            let h = helpers[i]
            let target = Duo.firstX + CGFloat(slot) * spacing
            var run: Double? = nil, dir: CGFloat = 1
            if let l = h.leaveAt, now > l {
                let u = (now - l) / Duo.runOut
                helpers[i].x = target + CGFloat(u * u) * (maxUnits + 80 - target)
                run = now - l
            } else {
                slot += 1
                let dx = target - h.x
                if abs(dx) > 1 {
                    helpers[i].x += max(-12, min(12, dx * 0.2))
                    run = now - h.since; dir = dx > 0 ? 1 : -1
                } else { helpers[i].x = target }
            }
            Renderer.drawHelper(c, bounds: b, x: helpers[i].x, k: Duo.k, run: run, dir: dir,
                                activity: Activity.from(tool: h.tool ?? ""), t: now - h.since, mood: mood(h.id, now))
            heads[h.id] = Renderer.headPoint(b, x: helpers[i].x, k: Duo.k)
        }
        if let p = pop {
            let s = Renderer.stageScale(b), o = Renderer.stageOrigin(b)
            let u = now - p.start
            var x = Duo.popX, pose: FigPose = u < 2.5 ? .pumpFist : .stand, flip = true
            if u < 0.45 {
                let e = CGFloat(u / 0.45); x = 345 + (Duo.popX - 345) * e; pose = .run
            } else if let l = p.leave, now > l {
                let e = CGFloat((now - l) / 0.8); x = Duo.popX + e * e * 220; pose = .run; flip = false
            }
            c.saveGState(); c.clip(to: b)
            c.translateBy(x: o.x, y: o.y); c.scaleBy(x: s, y: s)
            Renderer.drawFig(c, x: x, k: Duo.popK, flip: flip, pose: pose, t: u, mood: mood("pop", now))
            c.restoreGState()
            heads["pop"] = Renderer.headPoint(b, x: x, k: Duo.popK)
        }
        if let cur = current {
            let who = cur.line.who
            guard let p = heads[who] ?? (who.isEmpty ? Renderer.headPoint(b, x: 0, k: 1) : nil) else { return }
            let u = now - cur.start
            let a = CGFloat(min(1, u / 0.15, max(0, (cur.dur - u) / 0.25)))
            Duo.bubble(cur.line.text, tipX: p.x, tipY: p.y - 4, alpha: a, in: view, pic: cur.line.pic)
        }
    }

    static func bubble(_ text: String, tipX: CGFloat, tipY: CGFloat, alpha: CGFloat, in view: CGRect, pic: String? = nil) {
        let font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        let a = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor(white: 0.1, alpha: alpha)])
        if let pic { return thought(a, pic: pic, tipX: tipX, tipY: tipY, alpha: alpha, in: view) }
        let sz = a.size()
        let w = sz.width + 18, h = sz.height + 9
        var x = tipX - 26
        x = min(max(2, x), view.maxX - w - 2)
        let r = NSRect(x: x, y: max(1, tipY - 9 - h), width: w, height: h)
        let tail = NSBezierPath()
        let tx = min(max(r.minX + 12, tipX), r.maxX - 12)
        tail.move(to: NSPoint(x: tx - 6, y: r.maxY - 1)); tail.line(to: NSPoint(x: tx, y: tipY)); tail.line(to: NSPoint(x: tx + 6, y: r.maxY - 1)); tail.close()
        let body = NSBezierPath(roundedRect: r, xRadius: 9, yRadius: 9)
        NSColor(white: 0.15, alpha: alpha).setStroke()
        body.lineWidth = 2; tail.lineWidth = 2
        body.stroke(); tail.stroke()
        NSColor(white: 1, alpha: alpha).setFill()
        body.fill(); tail.fill()
        NSRect(x: tx - 5, y: r.maxY - 3, width: 10, height: 4).fill()
        a.draw(at: NSPoint(x: r.minX + 9, y: r.minY + 4))
    }

    /// A daydream: a cloud with a little picture, joined to the head by bubbles.
    static func thought(_ a: NSAttributedString, pic: String, tipX: CGFloat, tipY: CGFloat, alpha: CGFloat, in view: CGRect) {
        let sz = a.size(), pw: CGFloat = 32, ph: CGFloat = 22
        let w = pw + sz.width + 26, h = max(ph, sz.height) + 6
        var x = tipX - 10
        x = min(max(4, x), view.maxX - w - 4)
        let r = NSRect(x: x, y: max(6, tipY - 14 - h), width: w, height: h)
        let ink = NSColor(white: 0.15, alpha: alpha), paper = NSColor(white: 1, alpha: alpha)
        // bumpy edge: circles along the border, outlined first, then all filled
        var bumps: [NSRect] = []
        var bx = r.minX + 6
        while bx < r.maxX - 6 { bumps.append(NSRect(x: bx - 7, y: r.minY - 4, width: 14, height: 10)); bumps.append(NSRect(x: bx - 7, y: r.maxY - 8, width: 14, height: 12)); bx += 11 }
        let body = NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10)
        let dots = [NSRect(x: tipX - 4, y: tipY - 9, width: 6, height: 6), NSRect(x: tipX - 1, y: tipY - 4, width: 4, height: 4)]
        ink.setStroke()
        for p in [body] + bumps.map({ NSBezierPath(ovalIn: $0) }) + dots.map({ NSBezierPath(ovalIn: $0) }) { p.lineWidth = 2; p.stroke() }
        paper.setFill()
        body.fill(); for q in bumps { NSBezierPath(ovalIn: q).fill() }; for q in dots { NSBezierPath(ovalIn: q).fill() }
        drawPic(pic, NSRect(x: r.minX + 8, y: r.midY - ph / 2, width: pw, height: ph), alpha)
        a.draw(at: NSPoint(x: r.minX + 14 + pw, y: r.midY - sz.height / 2))
    }

    /// Tiny pictures for dreams (view is flipped: y grows down).
    static func drawPic(_ pic: String, _ p: NSRect, _ al: CGFloat) {
        func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: al) }
        func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor) { c.setFill(); NSBezierPath(ovalIn: NSRect(x: p.minX + x, y: p.minY + y, width: w, height: h)).fill() }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor, _ rr: CGFloat = 1.5) { c.setFill(); NSBezierPath(roundedRect: NSRect(x: p.minX + x, y: p.minY + y, width: w, height: h), xRadius: rr, yRadius: rr).fill() }
        func poly(_ pts: [(CGFloat, CGFloat)], _ c: NSColor) {
            let b = NSBezierPath(); b.move(to: NSPoint(x: p.minX + pts[0].0, y: p.minY + pts[0].1))
            for q in pts.dropFirst() { b.line(to: NSPoint(x: p.minX + q.0, y: p.minY + q.1)) }
            b.close(); c.setFill(); b.fill()
        }
        func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ c: NSColor) {
            NSAttributedString(string: s, attributes: [.font: NSFont.boldSystemFont(ofSize: size), .foregroundColor: c]).draw(at: NSPoint(x: p.minX + x, y: p.minY + y))
        }
        switch pic {
        case "palm":
            oval(22, 1, 9, 9, col(1, 0.8, 0.2))                                    // sun
            box(0, 18, 34, 6, col(0.3, 0.6, 0.95), 2)                              // sea
            oval(4, 16, 20, 6, col(0.95, 0.83, 0.55))                              // island
            let t = NSBezierPath(); t.move(to: NSPoint(x: p.minX + 13, y: p.minY + 18)); t.curve(to: NSPoint(x: p.minX + 12, y: p.minY + 6), controlPoint1: NSPoint(x: p.minX + 16, y: p.minY + 13), controlPoint2: NSPoint(x: p.minX + 15, y: p.minY + 9))
            t.lineWidth = 2.2; col(0.55, 0.35, 0.18).setStroke(); t.stroke()
            for (dx, dy) in [(-7.0, 1.0), (1.0, 0.0), (-4.0, -2.0), (3.0, 3.0), (-8.0, 4.0)] { oval(12 + CGFloat(dx) - 2, 3 + CGFloat(dy), 9, 4, col(0.2, 0.65, 0.3)) }
        case "pizza":
            poly([(4, 3), (30, 3), (17, 23)], col(0.98, 0.78, 0.35))
            box(3, 1, 28, 4, col(0.8, 0.5, 0.25), 2)
            for (x, y) in [(10.0, 7.0), (20.0, 8.0), (15.0, 14.0)] { oval(CGFloat(x), CGFloat(y), 5, 5, col(0.85, 0.2, 0.15)) }
        case "bed":
            box(2, 13, 30, 7, col(0.45, 0.55, 0.85))
            box(3, 9, 9, 5, col(0.95, 0.95, 0.95), 2)
            box(2, 20, 2, 4, col(0.4, 0.3, 0.2), 0); box(30, 20, 2, 4, col(0.4, 0.3, 0.2), 0)
            text("z", 17, 1, 8, col(0.3, 0.3, 0.6)); text("Z", 24, -3, 10, col(0.3, 0.3, 0.6))
        case "coffee":
            box(8, 9, 15, 13, col(0.95, 0.95, 0.95), 3)
            box(9, 10, 13, 3, col(0.45, 0.28, 0.15), 1)
            let h = NSBezierPath(ovalIn: NSRect(x: p.minX + 20, y: p.minY + 12, width: 7, height: 6)); h.lineWidth = 1.8; col(0.6, 0.6, 0.6).setStroke(); h.stroke()
            for x in [12.0, 17.0] {
                let s = NSBezierPath(); s.move(to: NSPoint(x: p.minX + CGFloat(x), y: p.minY + 7)); s.curve(to: NSPoint(x: p.minX + CGFloat(x), y: p.minY + 0), controlPoint1: NSPoint(x: p.minX + CGFloat(x) + 3, y: p.minY + 5), controlPoint2: NSPoint(x: p.minX + CGFloat(x) - 3, y: p.minY + 2))
                s.lineWidth = 1.4; col(0.6, 0.6, 0.6).setStroke(); s.stroke()
            }
        case "money":
            box(2, 6, 28, 14, col(0.45, 0.75, 0.4), 2)
            box(5, 9, 22, 8, col(0.6, 0.85, 0.55), 1)
            text("$", 12, 6, 11, col(0.15, 0.45, 0.15))
            oval(24, 1, 8, 8, col(1, 0.8, 0.2))
        case "rocket":
            poly([(17, 0), (23, 8), (23, 17), (11, 17), (11, 8)], col(0.85, 0.87, 0.92))
            oval(14, 6, 6, 6, col(0.3, 0.6, 0.95))
            poly([(11, 12), (6, 19), (11, 17)], col(0.9, 0.3, 0.25)); poly([(23, 12), (28, 19), (23, 17)], col(0.9, 0.3, 0.25))
            poly([(13, 17), (21, 17), (17, 24)], col(1, 0.6, 0.1))
        case "heart":
            oval(6, 4, 12, 12, col(0.95, 0.3, 0.4)); oval(16, 4, 12, 12, col(0.95, 0.3, 0.4))
            poly([(7, 12), (27, 12), (17, 23)], col(0.95, 0.3, 0.4))
        default:
            text("?", 12, 2, 16, col(0.4, 0.4, 0.4))
        }
    }

    // MARK: Lines

    static let greet: [(String, String, PetMood)] = [
        ("Бери «{B}», а я добью «{A}»", "Есть, шеф! Уже бегу", .happy),
        ("Ты на «{B}», я на «{A}». Кто первый — тому печенька", "Печенька моя!", .proud),
        ("Малой, «{B}» на тебе!", "А можно что-нибудь попроще?", .tired),
        ("«{B}» — твоё. Не подведи", "Понял, принял!", .proud),
        ("Сделаешь «{B}»? Я пока «{A}»", "Уже делаю!", .happy),
        ("Новая задача! «{B}». Кто смелый?", "Ну я, ну я!", .happy),
    ]
    static let done: [(String, String)] = [
        ("Готово, {N}! Проверяй 👀", "Готово! Проверяй 👀"),
        ("{N}, принимай работу!", "Принимай работу!"),
        ("Сделано! Можно печеньку?", "Сделано! Можно печеньку?"),
        ("{N}, оно работает. Я сам в шоке", "Оно работает. Я сам в шоке"),
        ("Готово! {N}, с тебя лайк", "Готово! С тебя лайк"),
        ("Та-дам! {N}, смотри", "Та-дам! Смотри"),
    ]
    static let doneLong: [(String, String)] = [
        ("Фух… Готово, {N}. Я заслужил отпуск", "Фух… Готово. Я заслужил отпуск"),
        ("{N}, это было долго, но красиво", "Это было долго, но красиво"),
    ]
    static let helperDone: [(String, String, String)] = [
        ("Готово! Я свободен?", "Свободен. {N}, проверяй и его!", "Свободен. Спасибо, малой!"),
        ("Сделал! Где моя печенька?", "Держи. Заслужил!", "Держи. Заслужил!"),
        ("Всё, закрыл задачу!", "Красавчик! {N}, глянь", "Красавчик!"),
    ]
    static let permission: [(String, String, String)] = [
        ("Шеф, тут разрешение просят!", "{N}, нажми «Да», а?", "Зови хозяина!"),
        ("Мне нужно «да» от человека…", "{N} скоро придёт", "Жди, он скоро придёт"),
    ]
    static let nudge: [(String, String)] = [
        ("{N}? Ау? Тут кнопка «Да» скучает", "Ау? Тут кнопка «Да» скучает"),
        ("{N}, я жду разрешения… уже давно", "Я жду разрешения… уже давно"),
        ("Тук-тук! {N}, нужно твоё «да»", "Тук-тук! Нужно твоё «да»"),
    ]
    struct Pair { let a: String; let am: PetMood; let b: String; let bm: PetMood; var helperFirst = false }
    static let pairs: [Pair] = [
        Pair(a: "Только без rm -rf, понял?", am: .none, b: "Я что, похож на стажёра?", bm: .angry),
        Pair(a: "Тесты не забудь", am: .none, b: "Какие тесты? А, эти… конечно!", bm: .tired),
        Pair(a: "Как там у тебя?", am: .none, b: "Почти готово. Ну, почти-почти", bm: .tired),
        Pair(a: "Не трогай прод!", am: .angry, b: "Я только посмотреть…", bm: .tired),
        Pair(a: "Кофе будешь?", am: .happy, b: "Я на токенах работаю", bm: .proud),
        Pair(a: "Это баг или фича?", am: .none, b: "Если спросят — фича", bm: .proud),
        Pair(a: "Опять сорок файлов поменял?", am: .angry, b: "Сорок один. Рефакторинг!", bm: .proud),
        Pair(a: "Коммить аккуратно", am: .none, b: "git push --force… шучу!", bm: .happy),
        Pair(a: "У тебя контекст не кончился?", am: .none, b: "Я компактный", bm: .proud),
        Pair(a: "Блин, опять переделывать!", am: .angry, b: "Заказчик опять передумал?", bm: .tired),
        Pair(a: "Кто это написал?!", am: .angry, b: "…Ты. Вчера.", bm: .proud),
        Pair(a: "Тесты зелёные!", am: .happy, b: "Дай пять!", bm: .happy),
        Pair(a: "Ты там не уснул?", am: .none, b: "Я думаю! Это другое", bm: .angry),
        Pair(a: "У меня контекст кончается…", am: .tired, b: "Держись! Сейчас /compact сделаем", bm: .none, helperFirst: true),
        Pair(a: "Шеф, можно я всё перепишу?", am: .happy, b: "Нет!", bm: .angry, helperFirst: true),
        Pair(a: "Шеф, а зачем тут три if подряд?", am: .none, b: "Так исторически сложилось", bm: .tired, helperFirst: true),
        Pair(a: "Работает — не трогай", am: .proud, b: "Я уже потрогал…", bm: .tired),
        Pair(a: "Шеф, тут TODO от 2019 года", am: .none, b: "Не трогай, это наследие", bm: .proud, helperFirst: true),
        Pair(a: "Сколько у тебя ошибок?", am: .none, b: "Ноль! …Предупреждений сорок", bm: .proud),
        Pair(a: "Ты точно прочитал задачу?", am: .angry, b: "Я прочитал заголовок!", bm: .proud),
    ]
}
