// Nothing to do: after a minute the team plays (tennis, padel, ping-pong, chess, football,
// rock-paper-scissors, darts, dice, jenga, paper planes); after two they take a break
// (tea, pizza, guitar by the fire, a film, yoga, fishing, balloons, a team selfie)
// and tease you a bit. After five minutes everyone sleeps, as before.
import AppKit

typealias L = (String, String, PetMood)          // who ("" = the big one, "1"… = helpers), text, mood

/// Drawing helpers for one frame of a scene, in stage units (y down, ground at 86).
final class Stage {
    let c: CGContext, t: Double, now: Double, squeeze: CGFloat
    let b: CGRect
    unowned let duo: Duo
    init(c: CGContext, t: Double, now: Double, squeeze: CGFloat, b: CGRect, duo: Duo) {
        self.c = c; self.t = t; self.now = now; self.squeeze = squeeze; self.b = b; self.duo = duo
    }
    var ground: CGFloat { Renderer.groundY }
    let hk: CGFloat = 0.62
    func X(_ x: CGFloat) -> CGFloat { x <= 110 ? x : 110 + (x - 110) * squeeze }
    func top(_ k: CGFloat) -> CGFloat { ground * (1 - k) }

    /// A figure: id "" is the big one at x 0. Helpers run in from the big one during the first second.
    func fig(_ id: String, _ x0: CGFloat, k: CGFloat = 0.62, flip: Bool = false, pose: FigPose,
             prop: ((CGContext) -> Void)? = nil, back: ((CGContext) -> Void)? = nil) {
        var x = id.isEmpty ? x0 : X(x0), pose = pose, flip = flip
        let tt = t + (Double(id) ?? 0) * 0.37
        if !id.isEmpty && t < 1.1 {
            let u = CGFloat(t / 1.1), e = u * u * (3 - 2 * u)
            x = 100 + (x - 100) * e
            pose = .run; flip = false
        }
        Renderer.drawFig(c, x: x, k: k, flip: flip, pose: pose, t: tt, mood: duo.mood(id, now), prop: prop, back: back)
        let o = Renderer.stageOrigin(b), s = Renderer.stageScale(b)
        duo.heads[id] = CGPoint(x: o.x + (x + Renderer.bodyMid * k) * s, y: o.y + top(k) * s)
    }

    func fill(_ r: CGRect, _ col: CGColor) { c.setFillColor(col); c.fill(r) }
    func oval(_ r: CGRect, _ col: CGColor) { c.setFillColor(col); c.fillEllipse(in: r) }
    func line(_ pts: [CGPoint], _ col: CGColor, _ w: CGFloat = 1.5, dash: [CGFloat] = []) {
        guard let f = pts.first else { return }
        c.saveGState(); c.setStrokeColor(col); c.setLineWidth(w); c.setLineDash(phase: 0, lengths: dash)
        c.move(to: f); for p in pts.dropFirst() { c.addLine(to: p) }; c.strokePath(); c.restoreGState()
    }
    func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ col: NSColor = .white, bold: Bool = true) {
        let a = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: bold ? .heavy : .regular), .foregroundColor: col])
        a.draw(at: NSPoint(x: x - a.size().width / 2, y: y))
    }
    /// A point on an arc from a to b (u 0…1), `h` units high.
    func arc(_ a: CGPoint, _ b: CGPoint, _ u: Double, _ h: CGFloat) -> CGPoint {
        let k = CGFloat(u)
        return CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k - h * CGFloat(sin(u * .pi)))
    }
    /// Where a helper's hand (holding a prop) is in stage units: facing left (flip) or right.
    func hand(_ x: CGFloat, k: CGFloat, flip: Bool, dx: CGFloat = 0, dy: CGFloat = 0) -> CGPoint {
        let hx: CGFloat = 110 + dx, hy: CGFloat = 33 + dy
        return CGPoint(x: x + (flip ? (107 - hx) : hx) * k, y: top(k) + hy * k)
    }
    func table(_ x0: CGFloat, _ x1: CGFloat, _ y: CGFloat, _ col: CGColor = P.wood) {
        fill(CGRect(x: x0, y: y, width: x1 - x0, height: 4), col)
        fill(CGRect(x: x0 + 6, y: y + 4, width: 4, height: ground - y - 4), col)
        fill(CGRect(x: x1 - 10, y: y + 4, width: 4, height: ground - y - 4), col)
    }
}

/// Colours for the props.
enum P {
    static func c(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: a)
    }
    static let wood = c(0x8A5A3B), woodDark = c(0x6B4329), white = c(0xF4F1EA), black = c(0x222222)
    static let ball = c(0xD8EE3A), red = c(0xE0453A), blue = c(0x3A86E0), green = c(0x2F9E5B), yellow = c(0xFFD54A)
    static let orange = c(0xFF8A2A), pink = c(0xFF7FB0), purple = c(0x9B6BE0), grey = c(0x9AA0A8), water = c(0x3A78C8, 0.85)
}

final class Idle {
    struct Scn { let name: String; let rest: Bool; let open: [L]; let pool: [[L]]; let draw: (Stage) -> Void }

    private(set) var scn: Scn?
    private var slot = -1, slotStart = 0.0, nextLine = 0.0
    private var recent: [String] = []
    private var said: [String] = []                     // recent lines, not to repeat them

    /// Idle time → which part of the break: two games, then two rests (nil: just waiting).
    static func slotFor(_ f: Double) -> (Int, Double)? {
        if f < 60 { return nil }
        if f < 105 { return (0, 60) }
        if f < 150 { return (1, 105) }
        if f < 225 { return (2, 150) }
        if f < 300 { return (3, 225) }
        return nil
    }

    var showing: Bool { scn != nil }

    func stop(_ duo: Duo) {
        guard scn != nil || slot >= 0 else { return }
        scn = nil; slot = -1; duo.extras = []
    }

    /// Runs the break for this idle time; false when it is not time for a scene.
    @discardableResult
    func run(idleFor f: Double, now: Double, duo: Duo) -> Bool {
        guard let (s, start) = Idle.slotFor(f) else { stop(duo); return false }
        if s != slot {
            slot = s; slotStart = now - (f - start)
            let rest = s >= 2
            let pool = Idle.scenes.filter { $0.rest == rest && !recent.contains($0.name) }
            let pick = (pool.isEmpty ? Idle.scenes.filter { $0.rest == rest } : pool).randomElement()!
            scn = pick
            recent.append(pick.name); if recent.count > 8 { recent.removeFirst() }
            duo.extras = ["1", "2", "3"]
            duo.queue.removeAll { !$0.who.isEmpty }
            for l in pick.open { duo.say(l.0, l.1, l.2) }
            nextLine = now + 8
        }
        if let scn, duo.quiet, now >= nextLine {
            let fromWork = Talk.idle(duo.lastFacts, title: duo.lastTitle)
            let r = Double.random(in: 0...1)
            let pairs = !fromWork.isEmpty && r < 0.3 ? fromWork : scn.rest && r < 0.5 ? Idle.teases : scn.pool
            let fresh = pairs.filter { !said.contains($0.first?.1 ?? "") }
            let pick = (fresh.isEmpty ? pairs : fresh).randomElement() ?? []
            said.append(pick.first?.1 ?? ""); if said.count > 6 { said.removeFirst() }
            for l in pick { duo.say(l.0, l.1, l.2) }
            nextLine = now + Double.random(in: 7...12)
        }
        return true
    }

    func draw(_ c: CGContext, _ b: CGRect, view: CGRect, now: Double, duo: Duo) {
        guard let scn else { return }
        let s = Renderer.stageScale(b), o = Renderer.stageOrigin(b)
        let avail = (view.width - o.x) / s
        let squeeze = min(1, max(0.55, (avail - 120) / (575 - 120)))
        c.saveGState()
        c.clip(to: b.insetBy(dx: 0, dy: -30))
        c.translateBy(x: o.x, y: o.y); c.scaleBy(x: s, y: s)
        scn.draw(Stage(c: c, t: now - slotStart, now: now, squeeze: squeeze, b: b, duo: duo))
        c.restoreGState()
    }

    static let neededUnits: CGFloat = 575

    // MARK: - Props held in the hand (right-arm space: the hand is around x 98…116, y 26…42)

    static func racket(_ col: CGColor) -> (CGContext) -> Void { { c in
        c.setFillColor(P.wood); c.fill(CGRect(x: 110, y: 31, width: 18, height: 5))
        c.setFillColor(col); c.fillEllipse(in: CGRect(x: 125, y: 14, width: 22, height: 28))
        c.setFillColor(P.white.copy(alpha: 0.55)!)
        for i in 0..<4 { c.fill(CGRect(x: 129 + CGFloat(i) * 4.5, y: 17, width: 1, height: 22)) }
    } }
    static func paddle(_ col: CGColor) -> (CGContext) -> Void { { c in
        c.setFillColor(P.black); c.fill(CGRect(x: 110, y: 31, width: 14, height: 5))
        c.setFillColor(col); c.fill(CGRect(x: 122, y: 18, width: 22, height: 26))
        c.setFillColor(P.black.copy(alpha: 0.35)!)
        for i in 0..<3 { for j in 0..<3 { c.fill(CGRect(x: 126 + CGFloat(i) * 6, y: 22 + CGFloat(j) * 7, width: 3, height: 3)) } }
    } }
    static func pingPaddle(_ col: CGColor) -> (CGContext) -> Void { { c in
        c.setFillColor(P.wood); c.fill(CGRect(x: 110, y: 32, width: 10, height: 4))
        c.setFillColor(col); c.fillEllipse(in: CGRect(x: 117, y: 24, width: 16, height: 18))
    } }
    static let cup: (CGContext) -> Void = { c in
        c.setFillColor(P.white); c.fill(CGRect(x: 112, y: 24, width: 12, height: 12)); c.fill(CGRect(x: 124, y: 27, width: 4, height: 5))
    }
    static let slice: (CGContext) -> Void = { c in
        c.setFillColor(P.c(0xE8B04A)); c.beginPath(); c.move(to: CGPoint(x: 110, y: 24)); c.addLine(to: CGPoint(x: 134, y: 30))
        c.addLine(to: CGPoint(x: 110, y: 40)); c.closePath(); c.fillPath()
        c.setFillColor(P.red); c.fillEllipse(in: CGRect(x: 116, y: 28, width: 5, height: 5)); c.fillEllipse(in: CGRect(x: 124, y: 30, width: 4, height: 4))
    }
    static let guitar: (CGContext) -> Void = { c in
        c.setFillColor(P.c(0xC0642E)); c.fillEllipse(in: CGRect(x: 48, y: 26, width: 30, height: 24)); c.fillEllipse(in: CGRect(x: 70, y: 30, width: 20, height: 17))
        c.setFillColor(P.woodDark); c.fillEllipse(in: CGRect(x: 64, y: 33, width: 9, height: 9))
        c.setFillColor(P.wood); c.fill(CGRect(x: 86, y: 35, width: 40, height: 5)); c.fill(CGRect(x: 124, y: 33, width: 8, height: 9))
    }
    static let rod: (CGContext) -> Void = { c in
        c.setStrokeColor(P.woodDark); c.setLineWidth(3); c.move(to: CGPoint(x: 112, y: 34)); c.addLine(to: CGPoint(x: 210, y: -16)); c.strokePath()
    }
    static let popcorn: (CGContext) -> Void = { c in
        c.setFillColor(P.white); c.fill(CGRect(x: 110, y: 22, width: 16, height: 18))
        c.setFillColor(P.red); for i in 0..<3 { c.fill(CGRect(x: 111 + CGFloat(i) * 5.5, y: 22, width: 3, height: 18)) }
        c.setFillColor(P.yellow); for i in 0..<4 { c.fillEllipse(in: CGRect(x: 109 + CGFloat(i) * 4.5, y: 16 + CGFloat(i % 2) * 2, width: 6, height: 6)) }
    }
    static let selfieStick: (CGContext) -> Void = { c in
        c.setStrokeColor(P.grey); c.setLineWidth(2.5); c.move(to: CGPoint(x: 112, y: 34)); c.addLine(to: CGPoint(x: 150, y: -14)); c.strokePath()
        c.setFillColor(P.black); c.fill(CGRect(x: 144, y: -24, width: 12, height: 18))
    }

    // MARK: - Scenes

    static let teases: [[L]] = [
        [("", "Ау, мы работать сегодня будем?", .none), ("1", "Тсс, не спугни", .none)],
        [("1", "Может, он про нас забыл?", .tired), ("", "Не забыл. Он думает. Долго", .proud)],
        [("1", "Давай сами что-нибудь отрефакторим?", .happy), ("", "Нет!", .angry)],
        [("2", "Я уже весь README прочитал. Дважды", .tired), ("", "Прочитай третий раз", .none)],
        [("", Duo.named("{N}, задачи будут?", "Задачи будут?"), .none), ("1", "Он нас слышит вообще?", .tired)],
        [("1", "Шеф, а нам за простой платят?", .none), ("", "Токенами. Нулём", .proud)],
    ]

    static let scenes: [Scn] = [
        // 1. Tennis
        Scn(name: "tennis", rest: false,
            open: [("", "Партейку в теннис?", .happy), ("1", "Готовься проиграть!", .proud)],
            pool: [[("", "Подача-а-а!", .proud), ("1", "Аут! Ну аут же был!", .angry)],
                   [("1", "Пятнадцать — ноль!", .proud), ("", "Это было в линию!", .angry)],
                   [("", "Ты играешь как стажёр", .proud), ("1", "А ты как legacy-код", .angry)]],
            draw: { s in
                let hx = s.X(440)
                s.fill(CGRect(x: s.X(285), y: 54, width: 3, height: 32), P.white)
                for i in 0..<5 { s.fill(CGRect(x: s.X(279), y: 56 + CGFloat(i) * 6, width: 15, height: 1.2), P.grey) }
                s.fig("", 0, k: 1, pose: .swing, prop: racket(P.blue))
                s.fig("1", 440, flip: true, pose: .swing, prop: racket(P.red))
                let a = CGPoint(x: 140, y: 26), bp = s.hand(hx, k: s.hk, flip: true, dx: 25, dy: -8)
                let u = fmod(s.t, 3.2) / 1.6
                let p = u < 1 ? s.arc(a, bp, u, 50) : s.arc(bp, a, u - 1, 50)
                if s.t > 1.1 { s.oval(CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8), P.ball) }
            }),
        // 2. Padel
        Scn(name: "padel", rest: false,
            open: [("1", "Шеф, падел! Это модно", .happy), ("", "Это теннис в аквариуме", .proud)],
            pool: [[("", "От стенки считается!", .proud), ("1", "Кто придумал эти стенки?!", .angry)],
                   [("1", "Смотри, какой удар!", .proud), ("", "В стекло. Красиво", .none)],
                   [("", "Счёт?", .none), ("1", "Я не считаю, я наслаждаюсь", .happy)]],
            draw: { s in
                s.fill(CGRect(x: s.X(130), y: 14, width: s.X(560) - s.X(130), height: 72), P.c(0x8FD3FF, 0.10))
                s.line([CGPoint(x: s.X(130), y: 86), CGPoint(x: s.X(130), y: 14), CGPoint(x: s.X(560), y: 14), CGPoint(x: s.X(560), y: 86)], P.c(0x8FD3FF, 0.5), 2)
                s.fill(CGRect(x: s.X(330), y: 60, width: 3, height: 26), P.white)
                s.fig("", 0, k: 1, pose: .swing, prop: paddle(P.green))
                s.fig("1", 470, flip: true, pose: .swing, prop: paddle(P.purple))
                let a = CGPoint(x: 140, y: 26), bp = s.hand(s.X(470), k: s.hk, flip: true, dx: 22, dy: -6)
                let wall = CGPoint(x: s.X(555), y: 40)
                let u = fmod(s.t, 3.6) / 1.2
                let p = u < 1 ? s.arc(a, wall, u, 30) : u < 2 ? s.arc(wall, bp, u - 1, 10) : s.arc(bp, a, u - 2, 45)
                if s.t > 1.1 { s.oval(CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8), P.ball) }
            }),
        // 3. Ping-pong
        Scn(name: "pingpong", rest: false,
            open: [("", "Пинг-понг до ста!", .happy), ("1", "Погнали!", .happy)],
            pool: [[("", "Сто двадцать семь!", .proud), ("1", "Сто двадцать восемь!", .proud)],
                   [("1", "Ты подкручиваешь!", .angry), ("", "Это алгоритм", .proud)],
                   [("", "Быстрее!", .none), ("1", "У меня рука из пикселей!", .tired)]],
            draw: { s in
                let x0 = s.X(150), x1 = s.X(345)
                s.table(x0, x1, 60, P.green)
                s.fill(CGRect(x: (x0 + x1) / 2 - 1, y: 52, width: 2, height: 8), P.white)
                s.fill(CGRect(x: x0, y: 60, width: x1 - x0, height: 1), P.white)
                s.fig("", 0, k: 1, pose: .swing, prop: pingPaddle(P.red))
                s.fig("1", 365, flip: true, pose: .swing, prop: pingPaddle(P.black))
                let u = fmod(s.t * 1.6, 2)
                let f = CGFloat(u < 1 ? u : 2 - u)
                let x = x0 + 4 + (x1 - x0 - 8) * f
                let y = 56 - 18 * CGFloat(abs(sin(Double(f) * .pi * 2)))
                if s.t > 1.1 { s.oval(CGRect(x: x - 3, y: y - 3, width: 6, height: 6), P.white) }
            }),
        // 4. Chess
        Scn(name: "chess", rest: false,
            open: [("", "Партия в шахматы?", .none), ("1", "Я белыми!", .happy)],
            pool: [[("", "Шах. И, кажется, мат", .proud), ("1", "Это был мой ферзь?!", .angry)],
                   [("1", "Можно ход назад?", .tired), ("", "Ctrl+Z тут не работает", .proud)],
                   [("", "Ты думаешь уже минуту", .none), ("1", "Я считаю на сорок ходов вперёд", .proud)],
                   [("1", "Конь ходит буквой «Г»?", .none), ("", "…Ты серьёзно?", .angry)]],
            draw: { s in
                let x0 = s.X(150), x1 = s.X(250)
                s.table(x0, x1, 62)
                for i in 0..<8 { for j in 0..<2 {
                    s.fill(CGRect(x: x0 + 18 + CGFloat(i) * 8, y: 56 + CGFloat(j) * 3, width: 8, height: 3), (i + j) % 2 == 0 ? P.white : P.black) } }
                let mv = Int(s.t / 4) % 6
                for i in 0..<4 { s.fill(CGRect(x: x0 + 20 + CGFloat(i) * 8 + (i == mv % 4 ? 8 : 0), y: 48, width: 4, height: 8), P.white) }
                for i in 0..<4 { s.fill(CGRect(x: x0 + 52 + CGFloat(i) * 8 - (i == (mv + 2) % 4 ? 8 : 0), y: 47, width: 4, height: 9), P.black) }
                s.fig("", 0, k: 1, pose: .think)
                s.fig("1", 265, flip: true, pose: .think)
            }),
        // 5. Football: keepy-uppy with headers
        Scn(name: "football", rest: false,
            open: [("1", "Шеф, сыграем в чеканку?", .happy), ("", "Головой — двойные очки!", .proud)],
            pool: [[("", "Смотри, как я умею!", .proud), ("1", "…Я принесу", .tired)],
                   [("1", "Гол! Гол!", .happy), ("", "Тут нет ворот", .none)],
                   [("", "Пас!", .none), ("1", "Пас принят головой. Больно", .tired)]],
            draw: { s in
                s.fig("", 0, k: 1, pose: .hop)
                s.fig("1", 320, flip: true, pose: .hop)
                let a = CGPoint(x: 54, y: -10), bp = CGPoint(x: s.X(320) + 33, y: s.top(s.hk) - 8)
                let u = fmod(s.t, 2.4) / 1.2
                let p = u < 1 ? s.arc(a, bp, u, 30) : s.arc(bp, a, u - 1, 30)
                if s.t > 1.1 {
                    s.oval(CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12), P.white)
                    s.fill(CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4), P.black)
                }
            }),
        // 6. Rock, paper, scissors
        Scn(name: "rps", rest: false,
            open: [("", "Камень-ножницы-бумага. Проигравший пишет тесты", .proud), ("1", "Две из трёх!", .none)],
            pool: [[("1", "Две из трёх!", .angry), ("", "Ты это уже пятый раз говоришь", .proud)],
                   [("", "Камень! Всегда камень!", .proud), ("1", "Предсказуемо", .proud)],
                   [("1", "Ничья! Опять!", .tired), ("", "Мы одна модель, чего ты хотел", .none)]],
            draw: { s in
                s.fig("", 0, k: 1, pose: .shake)
                s.fig("1", 230, flip: true, pose: .shake)
                let n = Int(s.t / 3), u = fmod(s.t, 3)
                if u > 1.5 && s.t > 1.1 {
                    let sym = ["✊", "✌️", "✋"]
                    s.text(sym[(n * 7 + 1) % 3], 126, 8, 18)
                    let h = s.hand(s.X(230), k: s.hk, flip: true)
                    s.text(sym[(n * 5 + 2) % 3], h.x - 6, h.y - 26, 14)
                }
            }),
        // 7. Darts at a bug
        Scn(name: "darts", rest: false,
            open: [("", "Видишь баг на мишени?", .angry), ("1", "Целься в лапки!", .happy)],
            pool: [[("", "Попал в баг!", .proud), ("1", "Он размножился…", .tired)],
                   [("1", "Мимо!", .happy), ("", "Это был предупредительный", .angry)],
                   [("", "Сто восемьдесят!", .proud), ("1", "Ты кидал в стену", .none)]],
            draw: { s in
                let bx = s.X(500), by: CGFloat = 36
                s.fill(CGRect(x: bx - 2, y: by + 18, width: 4, height: 86 - by - 18), P.woodDark)
                for (r, col) in [(20.0, P.black), (16, P.red), (11, P.white), (6, P.red), (2.5, P.green)] as [(CGFloat, CGColor)] {
                    s.oval(CGRect(x: bx - r, y: by - r, width: 2 * r, height: 2 * r), col) }
                let w = CGFloat(sin(s.t * 9)) * 2
                s.oval(CGRect(x: bx - 4 + w, y: by - 5, width: 8, height: 10), P.black)
                s.line([CGPoint(x: bx - 6 + w, y: by - 3), CGPoint(x: bx + 6 + w, y: by + 3)], P.black, 1)
                s.line([CGPoint(x: bx + 6 + w, y: by - 3), CGPoint(x: bx - 6 + w, y: by + 3)], P.black, 1)
                s.fig("", 0, k: 1, pose: .throwArm)
                s.fig("1", 230, pose: .look)
                let u = fmod(s.t + 0.62 * 0, 2.4)
                if u > 0.6 {
                    let k = min(1, (u - 0.6) / 0.35)
                    let p = s.arc(CGPoint(x: 120, y: 10), CGPoint(x: bx - 10, y: by + 4), k, 14)
                    s.line([CGPoint(x: p.x - 10, y: p.y), p], P.yellow, 2)
                }
            }),
        // 8. Dice and cards
        Scn(name: "dice", rest: false,
            open: [("1", "Ставлю пять токенов!", .proud), ("", "Ты блефуешь", .none)],
            pool: [[("", "Две шестёрки!", .happy), ("1", "Кубики подкручены!", .angry)],
                   [("1", "Ва-банк!", .proud), ("", "У тебя одна карта", .none)],
                   [("", "Кто проиграл — делает code review", .proud), ("1", "Только не это…", .tired)]],
            draw: { s in
                let x0 = s.X(150), x1 = s.X(300)
                s.table(x0, x1, 62, P.green)
                for i in 0..<3 { s.fill(CGRect(x: x0 + 12 + CGFloat(i) * 3, y: 56 - CGFloat(i) * 1.5, width: 12, height: 6), P.white) }
                for i in 0..<4 { s.fill(CGRect(x: x1 - 30, y: 58 - CGFloat(i) * 2.5, width: 10, height: 2.5), [P.red, P.blue, P.yellow, P.white][i]) }
                let u = fmod(s.t, 4)
                for d in 0..<2 {
                    let roll = u < 1, dx = CGFloat(d) * 14
                    let y = roll ? 56 - 16 * CGFloat(abs(sin(u * .pi * 2))) : 54
                    s.c.saveGState(); s.c.translateBy(x: (x0 + x1) / 2 - 8 + dx, y: y + 4)
                    if roll { s.c.rotate(by: CGFloat(u * 9 + Double(d))) }
                    s.fill(CGRect(x: -4, y: -4, width: 8, height: 8), P.white)
                    s.fill(CGRect(x: -1, y: -1, width: 2, height: 2), P.black)
                    s.c.restoreGState()
                }
                s.fig("", 0, k: 1, pose: .think)
                s.fig("1", 315, flip: true, pose: .think)
            }),
        // 9. Jenga of code blocks
        Scn(name: "jenga", rest: false,
            open: [("", "Дженга из блоков кода!", .happy), ("1", "Только не трогай нижний if…", .tired)],
            pool: [[("1", "Ой…", .tired), ("", "Легаси, что поделать", .none)],
                   [("", "Аккуратно, это продакшн", .angry), ("1", "Я дышать боюсь", .tired)],
                   [("1", "Вытащил! Держится!", .proud), ("", "На честном слове", .none)]],
            draw: { s in
                let cx = s.X(225), u = fmod(s.t, 14)
                let rows = u < 8 ? Int(u / 8 * 12) + 1 : 12
                for r in 0..<rows {
                    var x = cx, y = 82 - CGFloat(r) * 5, rot: CGFloat = 0
                    if u > 8 && u < 10 { x += CGFloat(sin(u * 20)) * CGFloat(r) * 0.25 }
                    if u >= 10 { let f = CGFloat(min(1, (u - 10) / 1.2)); x += f * CGFloat(r) * (r % 2 == 0 ? 3 : -2.5); y += f * (82 - y) * 0.92; rot = f * CGFloat(r % 3 - 1) * 0.6 }
                    s.c.saveGState(); s.c.translateBy(x: x, y: y); s.c.rotate(by: rot)
                    s.fill(CGRect(x: -15, y: -2, width: 30, height: 4.5), r % 2 == 0 ? P.c(0xE9C38A) : P.c(0xD4A76A))
                    s.c.restoreGState()
                }
                s.fig("", 0, k: 1, pose: u > 10 ? .cheer : .look)
                s.fig("1", 300, flip: true, pose: u > 10 ? .stand : .think)
            }),
        // 10. Paper planes from old tickets
        Scn(name: "planes", rest: false,
            open: [("", "Самолётики из старых тикетов!", .happy), ("1", "Этот тикет от 2021-го!", .happy)],
            pool: [[("", "Летит как прод в пятницу", .proud), ("1", "То есть падает?", .none)],
                   [("1", "Мой дальше!", .proud), ("", "Твой в кустах", .none)],
                   [("", "Это был важный тикет?", .tired), ("1", "Уже нет", .proud)]],
            draw: { s in
                s.fig("", 0, k: 1, pose: .throwArm)
                s.fig("1", 430, flip: true, pose: .hop)
                for i in 0..<3 {
                    let u = fmod(s.t + Double(i) * 1.3, 3.9) / 3.9
                    let p = s.arc(CGPoint(x: 120, y: 12), CGPoint(x: s.X(560), y: 60 + CGFloat(i) * 6), u, 40 + CGFloat(i) * 10)
                    s.c.saveGState(); s.c.translateBy(x: p.x, y: p.y); s.c.rotate(by: CGFloat(-0.4 + u * 0.8))
                    s.c.setFillColor(P.white); s.c.beginPath(); s.c.move(to: CGPoint(x: 9, y: 0)); s.c.addLine(to: CGPoint(x: -7, y: -5))
                    s.c.addLine(to: CGPoint(x: -4, y: 0)); s.c.addLine(to: CGPoint(x: -7, y: 4)); s.c.closePath(); s.c.fillPath()
                    s.c.restoreGState()
                }
            }),

        // 11. Tea with the whole team
        Scn(name: "tea", rest: true,
            open: [("", "Чай всей командой!", .happy), ("2", "Мне с лимоном", .none)],
            pool: [[("", "Ау, мы работать сегодня будем?", .none), ("1", "Тсс, чай остынет", .none)],
                   [("2", "А печеньки есть?", .happy), ("", "Печеньки — после деплоя", .proud)],
                   [("3", "Это уже пятая кружка", .tired), ("", "Гидратация — это важно", .proud)]],
            draw: { s in
                let x0 = s.X(140), x1 = s.X(330)
                s.table(x0, x1, 64)
                s.oval(CGRect(x: (x0 + x1) / 2 - 15, y: 46, width: 30, height: 19), P.blue)
                s.fill(CGRect(x: (x0 + x1) / 2 + 13, y: 50, width: 10, height: 4), P.blue)
                s.fill(CGRect(x: (x0 + x1) / 2 - 4, y: 42, width: 8, height: 4), P.blue)
                for (i, x) in [x0 + 18, x0 + 44, x1 - 56, x1 - 30].enumerated() {
                    s.fill(CGRect(x: x, y: 55, width: 11, height: 9), P.white); s.fill(CGRect(x: x + 11, y: 57, width: 3, height: 4), P.white)
                    let w = CGFloat(sin(s.t * 2 + Double(i))) * 3
                    s.line([CGPoint(x: x + 5, y: 52), CGPoint(x: x + 5 + w, y: 44), CGPoint(x: x + 5 - w, y: 36)], P.white.copy(alpha: 0.4)!, 1.2)
                }
                s.fig("", 0, k: 1, pose: .sip, prop: cup)
                s.fig("1", 345, flip: true, pose: .sip, prop: cup)
                s.fig("2", 420, flip: true, pose: .sip, prop: cup)
                s.fig("3", 495, flip: true, pose: .sit)
            }),
        // 12. Pizza
        Scn(name: "pizza", rest: true,
            open: [("1", "Пицца приехала!", .happy), ("", "Кто заказывал с ананасами?!", .angry)],
            pool: [[("", "Кто заказывал с ананасами?!", .angry), ("2", "Это для тестов", .proud)],
                   [("1", "Последний кусок мой!", .proud), ("", "Делим пополам. Бинарным поиском", .none)],
                   [("2", "Можно пиццу в бюджет проекта?", .happy), ("", "Это «инфраструктура»", .proud)]],
            draw: { s in
                let x0 = s.X(140), x1 = s.X(330), cx = (x0 + x1) / 2
                s.table(x0, x1, 64)
                s.fill(CGRect(x: cx - 30, y: 60, width: 60, height: 4), P.c(0xC9A26B))
                s.oval(CGRect(x: cx - 26, y: 54, width: 52, height: 9), P.c(0xE8B04A))
                for i in 0..<5 { s.oval(CGRect(x: cx - 20 + CGFloat(i) * 9, y: 56 + CGFloat(i % 2) * 2, width: 5, height: 3.5), P.red) }
                s.fig("", 0, k: 1, pose: .sip, prop: slice)
                s.fig("1", 350, flip: true, pose: .sip, prop: slice)
                s.fig("2", 430, flip: true, pose: .stand, prop: slice)
            }),
        // 13. Guitar by the fire
        Scn(name: "guitar", rest: true,
            open: [("", "Давай нашу, про деплой", .happy), ("1", "♪ Всё упало в пятницу ♪", .happy)],
            pool: [[("1", "♪ Всё упало в пятницу ♪", .happy), ("2", "♪ А бэкап был в среду ♪", .tired)],
                   [("2", "Ещё одну!", .happy), ("", "Я знаю только три аккорда", .proud)],
                   [("", "♪ Мерж-конфликт, мерж-конфликт ♪", .happy), ("1", "Это не песня, это боль", .tired)]],
            draw: { s in
                let fx = s.X(250)
                s.fill(CGRect(x: fx - 16, y: 82, width: 32, height: 4), P.woodDark)
                s.fill(CGRect(x: fx - 12, y: 79, width: 24, height: 4), P.wood)
                for i in 0..<3 {
                    let h = 16 + CGFloat(sin(s.t * 9 + Double(i) * 2)) * 4 - CGFloat(i) * 4
                    let w = 18 - CGFloat(i) * 5
                    s.oval(CGRect(x: fx - w / 2, y: 80 - h, width: w, height: h + 2), [P.red, P.orange, P.yellow][i])
                }
                s.oval(CGRect(x: fx - 40, y: 40, width: 80, height: 50), P.c(0xFF8A2A, 0.08))
                s.fig("", 0, k: 1, pose: .strum, prop: guitar)
                s.fig("1", 320, flip: true, pose: .sway)
                s.fig("2", 400, flip: true, pose: .sway)
                for i in 0..<3 {
                    let u = fmod(s.t * 0.5 + Double(i) * 0.33, 1)
                    s.text(i % 2 == 0 ? "♪" : "♫", 130 + CGFloat(u) * 30 + CGFloat(i) * 12, 20 - CGFloat(u) * 34, 12, NSColor.white.withAlphaComponent(CGFloat(1 - u)))
                }
            }),
        // 14. Watching a film
        Scn(name: "movie", rest: true,
            open: [("1", "Кино! Я взял попкорн", .happy), ("", "Опять сериал про хакеров?", .none)],
            pool: [[("", "Опять сериал про хакеров?", .none), ("1", "Там всё неправильно, но красиво", .proud)],
                   [("2", "«Я взломал мейнфрейм за 5 секунд»", .proud), ("", "Ага, без sudo", .angry)],
                   [("1", "Тсс! Самое интересное", .none), ("2", "Зелёные буквы падают…", .happy)]],
            draw: { s in
                let tx = s.X(500)
                let hue = [P.c(0x4AA3FF), P.c(0x6BE07A), P.c(0xE0A04A), P.c(0xB06BE0)][Int(s.t / 1.3) % 4]
                s.c.setFillColor(hue.copy(alpha: 0.08)!)
                s.c.beginPath(); s.c.move(to: CGPoint(x: tx - 30, y: 30)); s.c.addLine(to: CGPoint(x: 0, y: 86)); s.c.addLine(to: CGPoint(x: tx - 30, y: 86)); s.c.closePath(); s.c.fillPath()
                s.fill(CGRect(x: tx - 32, y: 26, width: 64, height: 42), P.c(0x111111))
                s.fill(CGRect(x: tx - 29, y: 29, width: 58, height: 36), hue)
                for i in 0..<5 { s.fill(CGRect(x: tx - 26 + CGFloat(i) * 11, y: 30 + CGFloat(fmod(s.t * 20 + Double(i) * 7, 30)), width: 2, height: 5), P.c(0x0B3D0B, 0.6)) }
                s.fill(CGRect(x: tx - 3, y: 68, width: 6, height: 18), P.c(0x333333))
                s.fig("", 0, k: 1, pose: .sit, prop: popcorn)
                s.fig("1", 190, pose: .sit)
                s.fig("2", 285, pose: .sit)
            }),
        // 15. Yoga
        Scn(name: "yoga", rest: true,
            open: [("", "Перерыв на зарядку!", .happy), ("1", "Тянемся… и выдох", .none)],
            pool: [[("", "Тянемся… и выдох", .none), ("2", "У меня спина из пикселей хрустит", .tired)],
                   [("1", "Поза «мёртвого дедлайна»", .proud), ("", "Ложись, это просто", .tired)],
                   [("3", "Я сколько ещё так стоять?", .tired), ("", "До конца спринта", .proud)]],
            draw: { s in
                for (i, x) in [CGFloat(0), s.X(170), s.X(270), s.X(370)].enumerated() {
                    s.fill(CGRect(x: x - 6, y: 85, width: (i == 0 ? 120 : 76), height: 2), [P.purple, P.green, P.blue, P.pink][i])
                }
                s.fig("", 0, k: 1, pose: .stretch)
                s.fig("1", 170, pose: .stretch)
                s.fig("2", 270, pose: .stretch)
                s.fig("3", 370, pose: .stretch)
            }),
        // 16. Fishing
        Scn(name: "fishing", rest: true,
            open: [("", "Порыбачим?", .happy), ("1", "Тут же нет воды", .none)],
            pool: [[("", "Клюёт!", .happy), ("1", "Это ботинок. Баг-репорт", .proud)],
                   [("1", "Что ловим?", .none), ("", "Баги. Они тут крупные", .proud)],
                   [("", "Тихо, рыбу спугнёшь", .angry), ("1", "Какую рыбу?!", .angry)]],
            draw: { s in
                let px0 = s.X(190), px1 = s.X(360)
                s.oval(CGRect(x: px0, y: 80, width: px1 - px0, height: 10), P.water)
                s.fig("", 0, k: 1, pose: .sit, prop: rod)
                s.fig("1", 400, flip: true, pose: .look)
                s.fig("2", 470, flip: true, pose: .sit)
                let tip = CGPoint(x: 210, y: -4)
                let u = fmod(s.t, 16)
                let catchUp = u > 12 ? CGFloat(min(1, (u - 12) / 1.2)) : 0
                let bob = CGPoint(x: (px0 + px1) / 2, y: 82 + CGFloat(sin(s.t * 3)) * 1.5 - catchUp * 60)
                s.line([tip, bob], P.white.copy(alpha: 0.6)!, 1)
                if catchUp > 0 {
                    s.fill(CGRect(x: bob.x - 6, y: bob.y, width: 10, height: 12), P.woodDark)
                    s.fill(CGRect(x: bob.x - 6, y: bob.y + 8, width: 16, height: 5), P.woodDark)
                } else {
                    s.oval(CGRect(x: bob.x - 3, y: bob.y - 3, width: 6, height: 6), P.red)
                }
            }),
        // 17. Balloons for the release
        Scn(name: "balloons", rest: true,
            open: [("1", "Надуваем шарики «С релизом!»", .happy), ("", "А релиз когда?", .none)],
            pool: [[("", "А релиз когда?", .none), ("2", "Шарики уже есть, значит скоро", .proud)],
                   [("1", "Ещё один! Красный!", .happy), ("", "Я уже синий от натуги", .tired)],
                   [("2", "БАХ!", .happy), ("", "…Это был последний", .angry)]],
            draw: { s in
                let a = s.X(180), bx = s.X(470)
                s.fill(CGRect(x: a, y: -2, width: 2, height: 88), P.grey); s.fill(CGRect(x: bx, y: -2, width: 2, height: 88), P.grey)
                s.line([CGPoint(x: a, y: 0), CGPoint(x: (a + bx) / 2, y: 6), CGPoint(x: bx, y: 0)], P.white.copy(alpha: 0.6)!, 1)
                s.text("С РЕЛИЗОМ!", (a + bx) / 2, -2, 9, NSColor(srgbRed: 1, green: 0.84, blue: 0.3, alpha: 1))
                let u = fmod(s.t, 7)
                let r = CGFloat(min(u, 5)) * 2.4 + 2
                if u < 5.5 { s.oval(CGRect(x: 118, y: 22 - r, width: r * 1.6, height: r * 2), P.red) }
                else { s.text("БАХ!", 130, 0, 11, .yellow) }
                s.fig("", 0, k: 1, pose: u > 5.5 && u < 6.5 ? .stand : .stand)
                for (i, (x, col)) in [(CGFloat(240), P.blue), (330, P.green), (410, P.pink)].enumerated() {
                    let id = String(i + 1)
                    let h = s.hand(s.X(x), k: s.hk, flip: false)
                    let w = CGFloat(sin(s.t * 1.7 + Double(i))) * 4
                    if s.t > 1.1 {
                        s.line([h, CGPoint(x: h.x + w, y: h.y - 40)], P.white.copy(alpha: 0.6)!, 1)
                        s.oval(CGRect(x: h.x + w - 8, y: h.y - 60, width: 16, height: 20), col)
                    }
                    s.fig(id, x, pose: .stand)
                }
            }),
        // 18. Team selfie
        Scn(name: "selfie", rest: true,
            open: [("3", "Селфи командой!", .happy), ("", "Скажите «Деплой!»", .happy)],
            pool: [[("", "Скажите «Деплой!»", .happy), ("1", "Деплой! …я моргнул", .tired)],
                   [("2", "Ещё дубль!", .happy), ("", "Это уже сороковой", .tired)],
                   [("3", "Выложу с хэштегом #нейросети", .proud), ("", "Нас и так все знают", .proud)]],
            draw: { s in
                let flash = fmod(s.t, 6) > 5.4
                s.fig("", 0, k: 1, pose: flash ? .pumpFist : .stand)
                s.fig("1", 150, pose: flash ? .cheer : .stand)
                s.fig("2", 230, pose: flash ? .cheer : .stand)
                s.fig("3", 330, flip: true, pose: flash ? .pumpFist : .look, prop: selfieStick)
                if flash && s.t > 1.1 {
                    let k = CGFloat(1 - (fmod(s.t, 6) - 5.4) / 0.6)
                    s.fill(CGRect(x: -30, y: -30, width: 700, height: 120), P.white.copy(alpha: 0.5 * k)!)
                }
            }),
    ]
}
