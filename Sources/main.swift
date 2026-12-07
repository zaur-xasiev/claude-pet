// ClaudePet: the Claude mascot as a desktop pet.
// Drag it anywhere; it walks back and forth there while Claude is idle and works
// (laptop, easel, wall, globe...) while a session works. Three times the Touch Bar size.
import AppKit

final class PetView: NSView {
    var scene = Scene(mood: .idle, t: 0, title: "", subtitle: "")
    var onDrag: ((NSPoint) -> Void)?
    var onDrop: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var duo: Duo?
    var idle: Idle?
    var idleOn = false                                     // an idle scene (games, tea…) replaces the usual picture
    private var grab = NSPoint.zero

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }

    override func draw(_ r: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        let now = CACurrentMediaTime()
        duo?.heads = [:]
        // Room above the mascot for speech bubbles.
        if idleOn, let idle, let d = duo {
            idle.draw(c, NSRect(x: 0, y: Pet.talkRoom, width: bounds.width, height: Pet.height), view: bounds, now: now, duo: d)
        } else {
            if let d = duo, scene.pet == .none { Renderer.overlay = Renderer.moodOverlay(d.mood("", now), scene.t) }
            Renderer.draw(c, bounds: NSRect(x: 0, y: Pet.talkRoom, width: bounds.width + 400, height: Pet.height), scene: scene, compact: false)
            Renderer.overlay = nil
        }
        if let d = duo, d.active || d.current != nil {
            d.draw(c, NSRect(x: 0, y: Pet.talkRoom, width: bounds.width, height: Pet.height), view: bounds, now: now)
        }
    }

    override func mouseDown(with e: NSEvent) {
        if e.clickCount == 2 { onDoubleClick?(); return }
        grab = e.locationInWindow
    }
    override func mouseDragged(with e: NSEvent) {
        let p = NSEvent.mouseLocation
        onDrag?(NSPoint(x: p.x - grab.x, y: p.y - grab.y))
    }
    override func mouseUp(with e: NSEvent) { onDrop?() }
}

final class Pet: NSObject, NSApplicationDelegate {
    static let height: CGFloat = 90                        // the Touch Bar picture is 30 high
    static var scale: CGFloat { height / 110 }             // view units -> points
    static var width: CGFloat { ceil(8 + 228 * scale) + 8 }        // the stage it walks
    static var helpersRoom: CGFloat { ceil(370 * scale) }          // room on the right for busy helpers
    static let standFor = 120.0                              // idle: stands and waits this long, then walks about
    static let sleepAfter = 300.0                            // idle this long: cap on, sleeps
    static let talkRoom: CGFloat = 34                      // above the mascot: speech bubbles
    static let roam: CGFloat = 260                         // how far it wanders from where it was put

    var window: NSWindow!
    let view = PetView()
    let duo = Duo()
    let idle = Idle()
    var home = NSPoint(x: 200, y: 200)                     // where it was dropped (window origin)
    var offset: CGFloat = 0
    var dir: CGFloat = 1
    var idleStart = CACurrentMediaTime()
    var lastHalf = 0
    var wasIdle = false
    var dragging = false
    /// The window it was put on: it rides on that window's top edge and walks its whole width.
    var host: (id: Int, frame: CGRect, rel: CGFloat)?
    var hostVisible = true
    /// Standing on the Dock / bottom of the screen: keeps its feet on it when the Dock changes size.
    var onFloor = true

    /// Claude closed: cap on, walks off the screen; opened: peeks in from the edge, runs back, cap off.
    enum Life { case awake, capOn, walkOut, away, peek, walkIn, capOff }
    var life = Life.away                                   // starts off screen and comes in
    var lifeSince = CACurrentMediaTime()
    var leftEdge = false                                   // which side it went off / comes in from
    var appOpen = true
    var asleep = false                                     // idle for 5 minutes: sleeping where it stands
    static let walkSpeed: CGFloat = 150                    // points per second, walking off / back
    var mainH: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    func applicationDidFinishLaunching(_ n: Notification) {
        if let s = UserDefaults.standard.string(forKey: "home") {
            home = NSPointFromString(s)
            onFloor = UserDefaults.standard.object(forKey: "onFloor") as? Bool ?? false
            if onFloor { home.y = floorY(at: home) }
        } else if let f = NSScreen.main?.visibleFrame { home = NSPoint(x: f.midX - Pet.width / 2, y: floorY(at: f.origin)) }

        window = NSWindow(contentRect: NSRect(origin: home, size: NSSize(width: Pet.width + Pet.helpersRoom, height: Pet.height + Pet.talkRoom)),
                          styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.contentView = view
        Renderer.busyHelpers = true
        view.duo = duo
        view.idle = idle
        view.menu = makeMenu()
        view.onDrag = { [weak self] p in
            guard let self else { return }
            self.dragging = true
            self.window.setFrameOrigin(p)
        }
        view.onDrop = { [weak self] in
            guard let self, self.dragging else { return }
            self.dragging = false
            self.home = self.window.frame.origin
            self.offset = 0
            self.onFloor = false                                  // decided below, after looking for a window
            self.attach()
            // Let go near the Dock or the bottom of the screen: stand exactly on it.
            let fy = self.floorY(at: self.home)
            self.onFloor = self.host == nil && abs(self.home.y - fy) < 40
            if self.onFloor { self.home.y = fy; self.place() }
            UserDefaults.standard.set(NSStringFromPoint(self.home), forKey: "home")
            UserDefaults.standard.set(self.onFloor, forKey: "onFloor")
        }
        view.onDoubleClick = { [weak self] in self?.openClaude() }
        attach()
        window.orderOut(nil)
        appOpen = Pet.claudeAppRunning
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.followHost() }
        // Riding a window that is being dragged: read just that window's position every screen frame.
        let fast = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in self?.trackHost() }
        RunLoop.main.add(fast, forMode: .common)

        refresh()
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
        Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
    }

    func makeMenu() -> NSMenu {
        let m = NSMenu()
        m.addItem(withTitle: "Открыть Claude", action: #selector(openClaude), keyEquivalent: "").target = self
        m.addItem(withTitle: "Вернуть в центр", action: #selector(recenter), keyEquivalent: "").target = self
        m.addItem(.separator())
        m.addItem(withTitle: "Убрать человечка", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        return m
    }

    @objc func openClaude() {
        let s = Shared.status?.sessions
        let pick = s?.first { $0.state == "working" } ?? s?.first { $0.state != "idle" } ?? s?.first
        if let u = pick?.url, let url = URL(string: u.replacingOccurrences(of: "https://", with: "claude://")) {
            NSWorkspace.shared.open(url)
        } else if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop") {
            NSWorkspace.shared.openApplication(at: app, configuration: .init())
        }
    }

    @objc func recenter() {
        guard let f = NSScreen.main?.visibleFrame else { return }
        host = nil; window.level = .floating
        home = NSPoint(x: f.midX - Pet.width / 2, y: floorY(at: f.origin)); offset = 0; onFloor = true
        UserDefaults.standard.set(NSStringFromPoint(home), forKey: "home")
        UserDefaults.standard.set(true, forKey: "onFloor")
    }

    /// Window y at which its feet stand on the top of the Dock (or the bottom of the screen, if the Dock hides or sits aside).
    func floorY(at p: NSPoint) -> CGFloat {
        let probe = NSPoint(x: p.x + Pet.width / 2, y: p.y + Pet.height / 2)
        let screen = NSScreen.screens.first { $0.frame.contains(probe) } ?? NSScreen.main
        guard let f = screen?.visibleFrame else { return p.y }
        return f.minY - 3 * Pet.scale
    }

    /// Normal windows of other apps, front to back, in top-left (CG) coordinates.
    func windows() -> [(id: Int, frame: CGRect)] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { w in
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  (w[kCGWindowOwnerPID as String] as? Int32) != ProcessInfo.processInfo.processIdentifier,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat], let id = w[kCGWindowNumber as String] as? Int else { return nil }
            let f = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
            return f.width > 200 && f.height > 100 ? (id, f) : nil
        }
    }

    /// Dropped with its feet near a window's top edge: sit on that window. Otherwise stay free.
    func attach() {
        let f = window.frame
        let feet = mainH - (f.minY + 3 * Pet.scale)            // CG y of the feet
        let mid = f.minX + Pet.width / 2
        host = nil
        for w in windows() where abs(feet - w.frame.minY) < 30 && mid > w.frame.minX && mid < w.frame.maxX {
            host = (w.id, w.frame, f.minX - w.frame.minX)
            break
        }
        window.level = host == nil ? .floating : .normal
        followHost()
    }

    /// Keeps up with the host window: moves with it, hides while it is minimised or closed.
    func followHost() {
        if life == .away || life == .peek { return }
        if host == nil, onFloor, !dragging {
            let fy = floorY(at: home)
            if abs(home.y - fy) > 0.5 { home.y = fy; place() }      // the Dock was resized, shown or hidden
        }
        guard let h = host, !dragging else { return }
        if let w = windows().first(where: { $0.id == h.id }) {
            host?.frame = w.frame
            if !hostVisible { hostVisible = true; window.orderFront(nil) }
            window.order(.above, relativeTo: h.id)
        } else {
            let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
            if !all.contains(where: { ($0[kCGWindowNumber as String] as? Int) == h.id }) {
                // The window was closed: get off it and stay free where it was.
                host = nil; hostVisible = true
                home = window.frame.origin; offset = 0
                window.level = .floating
                window.orderFrontRegardless()
            } else if hostVisible {
                hostVisible = false                              // minimised or on another desktop
                window.orderOut(nil)
            }
        }
    }

    /// Fast path: position of the host window only (cheap), then move along with it in the same frame.
    func trackHost() {
        guard let h = host, hostVisible, !dragging,
              let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(h.id)) as? [[String: Any]])?.first,
              let b = info[kCGWindowBounds as String] as? [String: CGFloat] else { return }
        let f = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
        guard f != h.frame else { return }
        host?.frame = f
        place()
    }

    func place() {
        if [.walkOut, .away, .peek, .walkIn].contains(life) { return }
        let o = targetOrigin()
        if abs(window.frame.minX - o.x) > 0.5 || abs(window.frame.minY - o.y) > 0.5 { window.setFrameOrigin(o) }
    }

    /// Where it belongs right now: its spot, or on top of its window.
    func targetOrigin() -> NSPoint {
        var o = NSPoint(x: home.x + offset, y: home.y)
        if let h = host {
            let (lo, hi) = roamRange
            offset = min(max(offset, lo), hi)
            o = NSPoint(x: h.frame.minX + h.rel + offset, y: mainH - h.frame.minY - 3 * Pet.scale)
        }
        return o
    }

    /// The screen its spot is on.
    var homeScreen: NSRect {
        let p = NSPoint(x: home.x + Pet.width / 2, y: home.y + Pet.height / 2)
        return (NSScreen.screens.first { $0.frame.contains(p) } ?? NSScreen.main)?.frame ?? .zero
    }

    /// Window x where the mascot is just out of sight past the edge (or, peeking, shows its head).
    func edgeX(peek: Bool) -> CGFloat {
        let s = homeScreen
        let bodyL = 8 + 22 * Pet.scale, bodyW = 110 * Pet.scale      // the mascot within the window
        if leftEdge { return s.minX - bodyL - bodyW + (peek ? bodyW * 0.45 : -4) }
        return s.maxX - bodyL + (peek ? -bodyW * 0.45 : 4)
    }

    /// Runs the comings and goings; returns the scene to show instead of the usual one, if any.
    func lifeScene(_ now: Double, _ sc: Scene) -> Scene? {
        // Claude open on this Mac (the app, or a session running here). Work on another Mac doesn't keep it here.
        let open = appOpen
        let t = now - lifeSince
        func go(_ l: Life) { life = l; lifeSince = now }
        func scene(_ a: PetAct, _ dir: CGFloat = 1, _ t: Double) -> Scene {
            var s = Scene(mood: .idle, t: t, title: "", subtitle: ""); s.pet = a; s.dir = dir; return s
        }
        func walk(to x: CGFloat) -> Bool {                               // true when there
            let dx = x - window.frame.minX, step = Pet.walkSpeed / 30
            let y = life == .walkIn ? targetOrigin().y : window.frame.minY
            window.setFrameOrigin(NSPoint(x: abs(dx) <= step ? x : window.frame.minX + (dx > 0 ? step : -step), y: y))
            return abs(dx) <= step
        }
        switch life {
        case .awake:
            if !open && !dragging {
                let s = homeScreen
                leftEdge = window.frame.midX - s.minX < s.maxX - window.frame.midX
                go(asleep ? .walkOut : .capOn)
                return lifeScene(now, sc)
            }
            return nil
        case .capOn:
            if open { go(.capOff); return scene(.capOff, 1, 0) }
            if t >= Renderer.capOnDuration { go(.walkOut); return lifeScene(now, sc) }
            return scene(.capOn, 1, t)
        case .walkOut:
            if open { go(.walkIn); return lifeScene(now, sc) }
            let dir: CGFloat = leftEdge ? -1 : 1
            if walk(to: edgeX(peek: false)) { go(.away); window.orderOut(nil); return nil }
            return scene(.walk, dir, t)
        case .away:
            guard open else { return nil }
            asleep = false
            window.setFrameOrigin(NSPoint(x: edgeX(peek: false), y: targetOrigin().y))
            window.orderFrontRegardless()
            go(.peek); return lifeScene(now, sc)
        case .peek:
            let dir: CGFloat = leftEdge ? 1 : -1
            if !open { go(.walkOut); return lifeScene(now, sc) }
            if t < 0.6 { _ = walk(to: edgeX(peek: true)); return scene(.walk, dir, t) }
            if t < 2.0 { return scene(.peek, dir, t - 0.6) }
            go(.walkIn); return lifeScene(now, sc)
        case .walkIn:
            if !open { go(.walkOut); return lifeScene(now, sc) }
            let target = targetOrigin()
            if walk(to: target.x) { go(.capOff); if host != nil { window.level = .normal }; return scene(.capOff, 1, 0) }
            return scene(.walk, target.x > window.frame.minX ? 1 : -1, t)
        case .capOff:
            if t >= Renderer.capOffDuration { go(.awake); wasIdle = false; return nil }   // idle clock starts afresh
            return scene(.capOff, 1, t)
        }
    }

    func refresh() {
        DispatchQueue.global(qos: .utility).async {
            let st = ClaudeData.load()
            DispatchQueue.main.async {
                Shared.status = st; Shared.error = nil
                self.appOpen = Pet.claudeAppRunning || st.localOpen
            }
        }
    }

    /// The Claude desktop app is open.
    static var claudeAppRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "com.anthropic.claudefordesktop").isEmpty
    }

    /// How far it may walk from where it was put: a fixed patch, or the whole top edge of its window.
    var roamRange: (CGFloat, CGFloat) {
        guard let h = host else { return (-Pet.roam, Pet.roam) }
        return (-h.rel, max(-h.rel, h.frame.width - h.rel - Pet.width))
    }

    /// Wide enough for every helper on stage (but not past the edge of the screen).
    func fitWidth() {
        let s = Pet.scale
        var w = Pet.width + Pet.helpersRoom
        if duo.active || idle.showing {
            let need = ceil(8 + 22 * s + max(duo.active ? duo.neededUnits() : 0, idle.showing ? Idle.neededUnits : 0) * s + 10)
            let room = (NSScreen.screens.first { $0.frame.contains(NSPoint(x: window.frame.minX + 20, y: window.frame.minY + 20)) } ?? NSScreen.main)
                .map { $0.frame.maxX - window.frame.minX } ?? need
            w = max(w, min(need, room))
        }
        if abs(window.frame.width - w) > 0.5 {
            window.setFrame(NSRect(origin: window.frame.origin, size: NSSize(width: w, height: Pet.height + Pet.talkRoom)), display: false)
        }
    }

    func tick() {
        var sc = SceneModel.scene(Shared.status, error: Shared.error)
        sc.title = ""; sc.subtitle = ""
        let now = CACurrentMediaTime()
        duo.update(Shared.status, now: now, enabled: life == .awake && !asleep)
        Renderer.hideMinis = duo.active
        fitWidth()
        if let s = lifeScene(now, sc) {
            idle.stop(duo); view.idleOn = false
            view.scene = s; view.needsDisplay = true
            return
        }
        if life == .away { return }
        let step = Renderer.idleWalkUnits * Pet.scale
        let idleFor = now - idleStart
        if sc.mood != .idle && asleep {
            // Work came in while it slept: off with the cap first.
            asleep = false; life = .capOff; lifeSince = now
            var c = Scene(mood: .idle, t: 0, title: "", subtitle: ""); c.pet = .capOff
            view.scene = c; view.needsDisplay = true
            return
        }
        var scene = false
        if sc.mood == .idle && !sc.night && !dragging {
            if !wasIdle { idleStart = now; wasIdle = true }
            let f = now - idleStart
            if f >= Pet.sleepAfter {
                // Nothing to do for a long time: cap on, lies down and sleeps right there.
                idle.stop(duo)
                asleep = true
                let k = f - Pet.sleepAfter
                if k < Renderer.capOnDuration { sc.pet = .capOn; sc.t = k } else { sc.night = true; sc.t = k }
            } else if idle.run(idleFor: f, now: now, duo: duo) {
                scene = true                                     // after a minute: games, then a break with the team
            } else {
                sc.pet = .stand; sc.t = f                        // waits for the next task
            }
        } else {
            if !(sc.mood == .idle && dragging) { wasIdle = false }
            idle.stop(duo)
        }
        view.idleOn = scene
        view.scene = sc
        view.needsDisplay = true
        if !dragging {
            place()
        }
    }
}

let app = NSApplication.shared
let pet = Pet()
app.delegate = pet
app.setActivationPolicy(.accessory)
app.run()
