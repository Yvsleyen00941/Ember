import AppKit
import Combine
import ServiceManagement

let args = CommandLine.arguments
let fast = args.contains("--fast")      // demo: seconds instead of a minute
let logging = args.contains("--log")
let only = args.first { $0.hasPrefix("--only=") }?.dropFirst(7).description   // dev: watch one app
let autoOpen = args.contains("--open"), autoQuit = args.contains("--quit-hot")   // dev: press the buttons ourselves

struct Win { let id: CGWindowID; let pid: pid_t; let rect: CGRect }

final class Ember: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let sampler = Sampler()
    let model = CardModel()
    var status: NSStatusItem!
    let line = NSMenuItem(title: "Your Mac is doing fine", action: nil, keyEquivalent: "")
    var fire: (fire: Fire, win: CGWindowID)?
    var told: [String: Date] = [:]   // when each app was last pointed out
    var until = Date.distantPast, waiter: Timer?
    var card: GhostPanel?
    var cardKey: String?
    var leftAlone: [String: Date] = [:], dousing: [String: Bool] = [:]   // value: still open after we asked
    var follower: Timer?, lastLook = "", movedAt = 0.0
    var watch: AnyCancellable?
    var markHeat = 0.0

    func applicationDidFinishLaunching(_ n: Notification) {
        if fast { sampler.rise = 5; sampler.fall = 3; sampler.patience = (2, 3) }
        if let f = args.first(where: { $0.hasPrefix("--pressure=") })?.dropFirst(11) {   // dev: read the pressure from a file, so the Mac need not really run out
            sampler.pressure = { Int((try? String(contentsOfFile: String(f), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 1 }
        }
        sampler.quittable = { Set(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier != "com.apple.finder" }.compactMap { $0.bundleURL?.path }).filter { only == nil || $0.hasSuffix("/\(only!).app") } }
        if let own = Procs.bundle(Bundle.main.executablePath ?? "") { sampler.excluded = [own] }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = Mark.image(0); status.button?.setAccessibilityLabel("Ember")
        line.isEnabled = false; line.target = self; line.action = #selector(showNow)
        let menu = NSMenu(); menu.autoenablesItems = false; menu.addItem(line); menu.addItem(.separator())
        login.target = self; menu.addItem(login)
        for (t, a) in [("Welcome to Ember…", #selector(welcome)), ("Buy me a coffee…", #selector(coffee))] { menu.addItem(withTitle: t, action: a, keyEquivalent: "").target = self }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Ember", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        menu.delegate = self; status.menu = menu
        model.quit = { [weak self] in if let k = self?.cardKey { self?.douse(k) } }
        model.leave = { [weak self] in guard let self, let k = cardKey else { return }; leftAlone[k] = Date(timeIntervalSinceNow: 3600); dropCard() }
        watch = model.$open.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.sizeCard() } }
        beat()
        if only == nil, !UserDefaults.standard.bool(forKey: "welcomed") { UserDefaults.standard.set(true, forKey: "welcomed"); WelcomeWindow.show() }
        if args.contains("--menu") {   // dev: print the menu as it would open, and the memory per app
            DispatchQueue.main.asyncAfter(deadline: .now() + 7) { [self] in
                menuNeedsUpdate(menu); menu.items.forEach { print($0.isSeparatorItem ? "---" : $0.title + ($0.attributedTitle.map { " => " + $0.string } ?? "")) }; exit(0)
            }
        }
    }

    // MARK: heartbeat
    func beat() {
        sampler.tick()
        let hot = sampler.trouble
        if logging {
            let top = sampler.apps.values.sorted { $0.watts > $1.watts }.prefix(3).map { String(format: "%@ %.2fc %.2fW heat %.2f%@", $0.name, $0.cores, $0.watts, $0.heat, $0.hot ? " HOT" : "") }
            print(String(format: "busy %.2f unreadable %.2f fires %d |", sampler.busyCores, sampler.systemCores, fire == nil ? 0 : 1), top.joined(separator: " | ")); fflush(stdout)
        }
        let warm = sampler.hot.map(\.name), full = hot.filter(\.forMemory).map(\.name)
        let parts = (warm.isEmpty ? [] : ["Running hot: " + warm.joined(separator: ", ")]) + (full.isEmpty ? [] : ["Filling your memory: " + full[0]])
        let title = !parts.isEmpty ? parts.joined(separator: " · ")
            : sampler.short ? "Short of memory, spread over many apps"
            : sampler.systemCores > 2.5 ? "Busy, but it is macOS itself, not an app" : "Your Mac is doing fine"
        line.title = title; line.isEnabled = !hot.isEmpty
        let shown = ((hot.first?.level ?? 0) * 8).rounded() / 8
        if shown != markHeat { markHeat = shown; status.button?.image = Mark.image(shown) }
        consider()
        fillCard()
        // Calm: look every 5 s, and let macOS bundle that with other work. Getting warm: every 2 s.
        let gap = fast ? 1.0 : sampler.apps.values.contains { $0.heat > 0.02 || $0.heavy } ? 2.0 : 5.0
        let t = Timer(timeInterval: gap, repeats: false) { [weak self] _ in self?.beat() }
        t.tolerance = gap * 0.2
        RunLoop.main.add(t, forMode: .common)
    }
    var burning: [HotApp] {
        Array(sampler.trouble.filter { (leftAlone[$0.key] ?? .distantPast) < Date() && (only == nil || $0.name == only) }.prefix(3))
    }

    // MARK: the menu
    /// Always an answer to "what is using my Mac?", also when nothing is wrong. Built when it opens, so it costs nothing until then.
    func menuNeedsUpdate(_ menu: NSMenu) {
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        for i in menu.items where i.tag == 7 { menu.removeItem(i) }
        let running = Dictionary(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap { a in a.bundleURL.map { ($0.path, a) } }, uniquingKeysWith: { a, _ in a })
        let apps = sampler.apps.values.filter { running[$0.key] != nil }
        func add(_ title: String, _ list: [HotApp], _ value: (HotApp) -> String) {
            guard !list.isEmpty else { return }
            var at = menu.index(of: login)
            let head = NSMenuItem.sectionHeader(title: title); head.tag = 7; menu.insertItem(head, at: at); at += 1
            for a in list {
                let i = NSMenuItem(title: a.name, action: #selector(open(_:)), keyEquivalent: ""); i.target = self; i.tag = 7; i.representedObject = a.key
                let style = NSMutableParagraphStyle(); style.tabStops = [NSTextTab(textAlignment: .right, location: 230)]
                let t = NSMutableAttributedString(string: a.name.count > 22 ? a.name.prefix(21) + "…" : a.name, attributes: [.font: NSFont.menuFont(ofSize: 0), .paragraphStyle: style])
                t.append(NSAttributedString(string: "\t" + value(a), attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: style]))
                i.attributedTitle = t
                let icon = NSWorkspace.shared.icon(forFile: a.key); icon.size = NSSize(width: 18, height: 18); i.image = icon
                menu.insertItem(i, at: at); at += 1
            }
            let s = NSMenuItem.separator(); s.tag = 7; menu.insertItem(s, at: at)
        }
        add("Most memory", Array(apps.sorted { $0.memory > $1.memory }.prefix(3))) { let (n, u) = Words.size($0.memory); return "\(n) \(u)" }
        add("Most power", Array(apps.filter { $0.watts >= 0.1 }.sorted { $0.watts > $1.watts }.prefix(3))) { String(format: "%.1f W", $0.watts) }
    }
    let login = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
    @objc func toggleLogin() { Login.set(SMAppService.mainApp.status != .enabled) }
    @objc func coffee() { NSWorkspace.shared.open(URL(string: "https://yorben.me/coffee/")!) }
    @objc func welcome() { WelcomeWindow.show() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { WelcomeWindow.show(); return false }
    @objc func open(_ i: NSMenuItem) {
        guard let k = i.representedObject as? String else { return }
        NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == k }?.activate()
    }

    // MARK: where it burns
    func windows() -> [Win] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] else { return [] }
        let me = getpid()
        return list.compactMap { d in
            guard d[kCGWindowLayer] as? Int == 0, let pid = d[kCGWindowOwnerPID] as? pid_t, pid != me, let id = d[kCGWindowNumber] as? CGWindowID,
                  (d[kCGWindowAlpha] as? Double ?? 1) > 0.05, let b = d[kCGWindowBounds] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b),
                  r.width >= 120, r.height >= 60 else { return nil }
            return Win(id: id, pid: pid, rect: r)
        }
    }

    // MARK: pointing at an app, once and briefly
    /// Something is wrong: say so once, at a moment you are not in the middle of something.
    func consider() {
        let now = burning
        guard cardKey == nil, waiter == nil, now.contains(where: { Date().timeIntervalSince(told[$0.key] ?? .distantPast) > (fast ? 20 : 1200) }) else { return }
        let t = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in self?.tryNow() }
        RunLoop.main.add(t, forMode: .common); waiter = t; tryNow()
    }
    func tryNow() {
        guard cardKey == nil, let a = burning.first(where: { Date().timeIntervalSince(told[$0.key] ?? .distantPast) > (fast ? 20 : 1200) }) else { waiter?.invalidate(); waiter = nil; return }
        guard !inTheMiddle() else { return }
        waiter?.invalidate(); waiter = nil
        told[a.key] = Date()
        present(a.key, seconds: 11)
    }
    /// Typing, clicking, scrolling, or something covers the whole screen (a film, a presentation, a game).
    func inTheMiddle() -> Bool {
        func ago(_ e: CGEventType) -> Double { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: e) }
        if !fast, ago(.keyDown) < 4 || ago(.leftMouseDown) < 1.5 || ago(.leftMouseDragged) < 1.5 || ago(.scrollWheel) < 1.5 { return true }
        return windows().first.map { w in NSScreen.screens.contains { Geometry.flip($0.frame) == w.rect } } ?? false
    }
    /// Your own click in the menu: always answers at once, with the whole card, without the light.
    @objc func showNow() {
        guard let a = sampler.trouble.first else { return }
        dropCard(); told[a.key] = Date(); present(a.key, seconds: 30, light: false, underIcon: true); model.open = true
    }

    func present(_ key: String, seconds: Double, light: Bool = true, underIcon: Bool = false) {
        guard let a = sampler.apps[key] else { return }
        cardKey = key; atIcon = underIcon; until = Date(timeIntervalSinceNow: seconds)
        model.open = autoOpen; model.icon = NSWorkspace.shared.icon(forFile: key); fillCard()
        let c = GhostPanel(clicks: true); c.contentView = CardHost(rootView: CardView(m: model)); c.alphaValue = 0; card = c
        sizeCard(); lastLook = ""
        if light { swell(a, cooling: false) }
        follow()
        if card?.isVisible == false { card?.orderFrontRegardless() }
        NSAnimationContext.runAnimationGroup { $0.duration = 0.35; c.animator().alphaValue = 1 }
        if autoQuit { DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.douse(key) } }
    }
    var atIcon = false
    /// The front window of the app, if the spot where the label goes is really in sight.
    func home(_ key: String) -> Win? {
        let list = windows()
        guard let i = list.firstIndex(where: { sampler.key(of: $0.pid) == key }) else { return nil }
        let r = list[i].rect, spot = CGRect(x: r.midX - 90, y: r.maxY - 40, width: 180, height: 36)
        return list[..<i].contains { $0.rect.intersects(spot) } ? nil : list[i]
    }
    func swell(_ a: HotApp, cooling: Bool) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, fire == nil || cooling, let w = home(a.key) else { return }
        fire?.fire.die()
        let f = Fire(level: a.level, forMemory: a.forMemory, cooling: cooling)
        f.onDead = { [weak self, weak f] in if self?.fire?.fire === f { self?.fire = nil } }
        f.place(w.rect); fire = (f, w.id)
        f.panel.order(.above, relativeTo: Int(w.id)); lastLook = ""
    }

    /// While the label is up: keep it on its window, and take it away in time.
    func follow() {
        follower?.invalidate(); follower = nil
        guard let key = cardKey, let c = card else { return }
        let alive = NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.path == key }
        if model.open || c.frame.insetBy(dx: 28, dy: 28).contains(NSEvent.mouseLocation) { until = max(until, Date(timeIntervalSinceNow: 3)) }   // you are reading it
        if !alive || Date() > until && dousing[key] == nil { if !alive { fire?.fire.gone = true }; dropCard(); return }

        let w = atIcon ? nil : home(key)
        if let f = fire { if let w, w.id == f.win { f.fire.place(w.rect) } else if !atIcon { f.fire.gone = true } }
        let level: NSWindow.Level = w == nil ? .statusBar : .normal
        if c.level != level { c.level = level; lastLook = ""; if w == nil { c.orderFrontRegardless() } }
        cardWindow = w?.rect; moveCard()
        let look = "\(w?.id ?? 0) \(w?.rect ?? .zero) \(windows().first?.id ?? 0)", now = CACurrentMediaTime()
        if look != lastLook {
            lastLook = look; movedAt = now
            if let w {
                if let f = fire, !f.fire.gone { f.fire.panel.order(.above, relativeTo: Int(w.id)); c.order(.above, relativeTo: f.fire.panel.windowNumber) }
                else { c.order(.above, relativeTo: Int(w.id)) }
            }
        }
        let t = Timer(timeInterval: now - movedAt < 0.5 ? 1.0 / 120 : 0.12, repeats: false) { [weak self] _ in self?.follow() }
        RunLoop.main.add(t, forMode: .common); follower = t
    }

    // MARK: the card
    func dropCard() {
        follower?.invalidate(); follower = nil; cardKey = nil
        guard let c = card else { return }
        card = nil
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; c.animator().alphaValue = 0 }, completionHandler: { c.orderOut(nil) })
    }
    var cardWindow: CGRect?
    /// On the bottom edge of the window, half out when there is room; else just inside. Without a window: under the menu bar icon.
    func moveCard() {
        guard let c = card else { return }
        let size = c.frame.size, visible: CGFloat = size.height - 54   // 22 + 32 points around it are room for the shadow
        var o: CGPoint
        if let r = cardWindow.map(Geometry.flip) {
            let screen = NSScreen.screens.first { $0.frame.contains(CGPoint(x: r.midX, y: r.midY)) } ?? NSScreen.screens[0]
            let y = max(r.minY - 21, screen.visibleFrame.minY + 14)
            o = CGPoint(x: r.midX - size.width / 2, y: y - 32)
        } else {
            let icon = status.button?.window?.frame ?? .zero
            let s = NSScreen.screens.first { $0.frame.intersects(icon) } ?? NSScreen.screens[0]
            o = CGPoint(x: min(icon.midX - size.width / 2, s.frame.maxX - size.width + 12), y: icon.minY - 6 - visible - 32)
        }
        o = CGPoint(x: o.x.rounded(), y: o.y.rounded())
        if c.frame.origin != o { c.setFrameOrigin(o) }
    }
    func sizeCard() { guard let c = card, let v = c.contentView else { return }; c.setContentSize(v.fittingSize); moveCard() }
    func fillCard() {
        guard let k = cardKey, let a = sampler.apps[k] else { return }
        let title, text: String
        if let stillOpen = dousing[k] {
            title = stillOpen ? "Still open" : a.forMemory ? "Making room" : "Cooling down"
            text = stillOpen ? "It may be asking you to save something first." : "Asking it to quit."
        } else { title = a.forMemory ? "Filling your memory" : "Running hot"; text = Words.text(a, ncpu: sampler.ncpu, thermal: ProcessInfo.processInfo.thermalState, ram: sampler.ram) }
        if model.name != a.name { model.name = a.name }
        if model.title != title { model.title = title }
        if model.text != text { model.text = text }
        if model.busy != (dousing[k] != nil) { model.busy = dousing[k] != nil }
        if abs(model.heat - a.level) > 0.01 { model.heat = a.level }
        let (n, unit) = a.forMemory ? Words.size(a.memory) : (String(format: "%.1f", a.watts), "W")
        if model.number != n { model.number = n }
        if model.unit != unit { model.unit = unit }
        if model.forMemory != a.forMemory { model.forMemory = a.forMemory }
        DispatchQueue.main.async { self.sizeCard() }
    }

    // MARK: putting it out
    func douse(_ key: String) {
        guard dousing[key] == nil else { return }
        dousing[key] = false; fillCard()
        if let a = sampler.apps[key] { swell(a, cooling: true) }
        follow()
        // It turns to ice first; then a polite quit, the same as Cmd+Q. Never forced: the app may want to save.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            let mine = NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.path == key }
            let ok = mine.map { $0.terminate() }; self.sampler.recover()
            if logging { print("quit", key, ok) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self.dousing[key] = true; self.fillCard(); self.until = max(self.until, Date(timeIntervalSinceNow: 14)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { self.dousing[key] = nil; self.fillCard() }
    }
}

let app = NSApplication.shared
if let i = args.firstIndex(of: "--shots") { MainActor.assumeIsolated { Shots.run(Array(args[(i + 1)...])) }; exit(0) }
app.setActivationPolicy(.accessory)
let delegate = Ember()
app.delegate = delegate
app.run()
